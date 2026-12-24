import Foundation

extension Library {
    /// Brings the library up to date: joins the versions a cloud drive kept of a file, applies the logs to the
    /// restricted tags and to the records, lets records follow files that moved, and reads first records, in this
    /// order. Afterwards this library has the rules and the tag list that its files hold.
    @discardableResult
    public mutating func bringUpToDate() throws -> UpToDateReport {
        try bringUpToDateWithFolders().report
    }

    /// Does the same, and gives also what each folder holds afterwards: the names of its files, and its records, or nil
    /// where its tag file cannot be read.
    package mutating func bringUpToDateWithFolders() throws -> (
        report: UpToDateReport, folders: [String: (names: Set<String>, records: [Record]?)]
    ) {
        try whereItIsThere {
            try checkFiles()
            // The logs first: a change that is written meanwhile is then in neither, or in the tag files alone.
            let logs = try DeviceLogs(in: self)
            let snapshot = try PhotoFolders(in: self)
            // What the last refresh knows to carry nothing is not opened again.
            var files = KnownFiles(snapshot.files)
            if cloudDrive.isDownloaded(try metadataURL(PhotoListCache.list)), let last = try? storedPhotoList(),
                let thumbnails = try? Thumbnails(in: self)
            {
                files = KnownFiles(snapshot.files, last: last, thumbnails: thumbnails)
            }
            let report = try bringUpToDate(logs: logs, folders: snapshot, files: &files)
            let folders = snapshot.files.map { path, files in
                let tags = snapshot.folders[path]?.tags
                return (
                    path,
                    (names: Set(files.keys), records: tags.map { tags in tags.names.compactMap { tags[$0]?.record } })
                )
            }
            return (report, Dictionary(uniqueKeysWithValues: folders))
        }
    }

    /// Reads the tag list and the settings before an update writes anything: one that the drive cannot fetch stops all
    /// of it (LIBRARY-31.1). While somebody saves a tag list, this waits, and the update then reads the records that
    /// this save wrote.
    func checkFiles() throws {
        _ = try readTagList()
        _ = try Settings(in: self)
    }

    /// Does the same, after `checkFiles`, with folders that were listed already. Opens no file that is known to carry
    /// nothing, and keeps in `files` which ones carry nothing.
    mutating func bringUpToDate(logs: DeviceLogs, folders snapshot: PhotoFolders, files: inout KnownFiles) throws
        -> UpToDateReport
    {
        // None of these steps appends to a log or assigns a new time.
        var report = UpToDateReport(unreadable: logs.unreadable + snapshot.unreadable)
        try mergeTagList(report: &report)
        try mergeSettings(report: &report)
        try mergeTemplates(report: &report)

        // What is restricted is in the settings before a record changes, and what no longer is stays there until
        // every record has changed (LIBRARY-26.1).
        try applyRestrictions(of: logs, takingOff: false)
        for folder in snapshot.ordered {
            let path = TagFile.path(in: folder.path)
            try mergeVersions(of: path, report: &report) { object in
                folder.tags.merge(try TagFile(json: object))
            } save: {
                try folder.tags.writeIfChanged(in: self, folder: folder.path)
            }
        }
        var records = UpToDateRecords(snapshot, logs.lines)
        report.notMoved = records.withoutFile
        var changes = records.changesOfAll()
        records.readFirstRecords(in: self, files: &files, into: &changes)
        if changesMade.hasTwice(changes, in: snapshot) {
            snapshot.withhold(changes)
        } else {
            do {
                try records.write(changes, in: self)
            } catch {
                // What the photos would have now is all that a refresh, which starts over, can know of them.
                snapshot.withhold(changes)
                throw error
            }
        }
        tagList = try readTagList()
        try applyRestrictions(of: logs, takingOff: true)
        return report
    }

    /// Applies the logs, with what came to them since the update read them, to the restricted tags of the settings as
    /// they are now. Those that are no longer restricted stay in them, unless `takingOff` is true. One that only a later
    /// line ended stays even then: records can still have it that another line gives its new name.
    private mutating func applyRestrictions(of logs: DeviceLogs, takingOff: Bool) throws {
        try holding(Self.settingsFile) {
            var settings = try Settings(in: self)
            let file = settings.object
            settings.apply(try logs.current(in: self), takingOff: takingOff ? logs.restrictedTags.ended : [])
            if settings.object != file { try write(settings) }
            rules = settings.rules
        }
    }

    private mutating func mergeTagList(report: inout UpToDateReport) throws {
        try holding(Self.tagListFile) {
            let current = try readTagList()
            var merged = current
            try mergeVersions(of: Self.tagListFile, report: &report) { object in
                try merged.addMissing(from: TagList(json: object))
            } save: {
                try write(merged, over: current)
            }
        }
    }

    private mutating func mergeSettings(report: inout UpToDateReport) throws {
        try holding(Self.settingsFile) {
            let current = try Settings(in: self)
            var merged = current
            try mergeVersions(of: Self.settingsFile, report: &report) { object in
                let other = try Settings(json: object)
                let added = other.restrictedTags.distinct.without(merged.restrictedTags)
                merged.restrict(merged.restrictedTags + added, changed: nil)
            } save: {
                if merged.object != current.object { try write(merged) }
            }
        }
    }

    /// A template holds nothing up: the core reports one that it cannot read, with the folder of them all, and goes on
    /// (LIBRARY-30.1, LIBRARY-31.1).
    private func mergeTemplates(report: inout UpToDateReport) throws {
        let names: [String]
        do {
            names = try templateNames()
        } catch LibraryError.unreadable(let folder) {
            report.unreadable.append(folder)
            return
        }
        for name in names {
            let path = Self.templateFile(name)
            do {
                _ = try template(named: name)
                try mergeVersions(of: path, report: &report) { object in
                    _ = try Template(name: name, json: object)
                } save: {
                }
            } catch LibraryError.noTemplate {
                // Somebody deleted it just now.
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
        }
    }

    /// Only remove versions accepted in full, after the merged contents have reached the file.
    private func mergeVersions(
        of path: String, report: inout UpToDateReport, take: (JSONObject) throws -> Void, save: () throws -> Void
    ) throws {
        let file = try metadataURL(path)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        var accepted: [FileVersion] = []
        for version in try cloudDrive.otherVersions(of: file) {
            do {
                try take(JSONObject(data: version.contents))
                accepted.append(version)
            } catch TagListError.nameTaken(let item) {
                if !report.tagListCollisions.contains(item) { report.tagListCollisions.append(item) }
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
        }
        guard !accepted.isEmpty else { return }
        try save()
        try cloudDrive.remove(accepted, of: file)
    }
}
