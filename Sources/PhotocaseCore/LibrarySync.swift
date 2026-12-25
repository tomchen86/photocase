import Foundation

extension Library {
    /// Brings the library up to date: joins the versions a cloud drive kept of a file, applies the logs to the
    /// restricted tags and to the records, lets records follow files that moved, and reads first records. Afterwards this
    /// library has the rules and the tag list that its files hold. Where another program changes a record meanwhile, it
    /// starts over once.
    @discardableResult
    public mutating func bringUpToDate() throws -> UpToDateReport {
        try whereItIsThere {
            try startingOver {
                try checkFiles()
                // The logs first: a change that is written meanwhile is then in neither, or in the tag files alone.
                let logs = try DeviceLogs(in: self)
                let snapshot = try PhotoFolders(in: self)
                var files = KnownFiles(snapshot.files)
                return try bringUpToDate(logs: logs, folders: snapshot, files: &files).report
            }
        }
    }

    /// Does the same, and gives the photo list with the records as they are then, also of a photo whose record is not
    /// known. It is that of a refresh, but it reads no photo and is not kept: of a new photo it says only which record it
    /// has, and of several videos that are one item, any can be the main file.
    ///
    /// Throws `LibraryError.foundNoPhotos`, and writes nothing, where no photo of the last list is at its place.
    package mutating func bringUpToDateWithList() throws -> RefreshReport {
        try whereItIsThere {
            // Those that the first look found, where it starts over.
            var records: StoredPhotoList?
            return try startingOver {
                let last = try storedPhotoList()
                try checkFiles()
                let logs = try DeviceLogs(in: self)
                let folders = try PhotoFolders(in: self)
                if let photos = last?.folders.filter({ !$0.items.isEmpty }), !photos.isEmpty,
                    !photos.contains(where: { folder in
                        folder.items.contains { folders.files[folder.path]?[$0.main] != nil }
                    })
                {
                    throw LibraryError.foundNoPhotos
                }
                // What the last refresh knows to carry nothing is not opened again.
                var files = KnownFiles(
                    folders.files, last: last, thumbnails: try Thumbnails(in: self), isUnlisted: folders.isUnlisted)
                var report = try bringUpToDate(
                    logs: logs, folders: folders, files: &files, after: last, records: &records
                ).report
                let tags = folders.folders.mapValues(\.tags)
                report.takeTags(from: tags)
                // The settings of another device can come meanwhile, and before its tag files.
                restrictOlderNames(in: tags, of: try logs.current(in: self).since(logs))
                let list = listWithoutReading(
                    files, reported: report.notMoved, logs, in: folders, after: records ?? last)
                return RefreshReport(list: PhotoList(list), upToDate: report)
            }
        }
    }

    /// Runs `body`, and once more where another program changes a record meanwhile (RECORDS-45.1). Nobody did anything wrong,
    /// and the next look finds both changes.
    func startingOver<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch LibraryError.concurrentChange {
            return try body()
        }
    }

    /// Reads the tag list and the settings before an update writes anything: one that the drive cannot fetch stops all
    /// of it (LIBRARY-31.1). While somebody saves a tag list, this waits, and the update then reads the records that
    /// this save wrote.
    func checkFiles() throws {
        _ = try readTagList()
        _ = try Settings(in: self)
    }

    /// Does the same, after `checkFiles`, with folders that were listed already, and once. Opens no file that is known to
    /// carry nothing, and keeps in `files` which ones carry nothing. Gives the settings as it leaves them too.
    mutating func bringUpToDate(logs: DeviceLogs, folders snapshot: PhotoFolders, files: inout KnownFiles) throws
        -> (report: UpToDateReport, settings: Settings)
    {
        // None of these steps appends to a log or assigns a new time. What is restricted is in the settings before the tag
        // list or a record has it, and what no longer is stays there until every record has changed (LIBRARY-26.2).
        var report = UpToDateReport(unreadable: logs.unreadable + snapshot.unreadable)
        let ended = try mergeSettings(logs, report: &report)
        try mergeTagList(report: &report)
        try mergeTemplates(report: &report)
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
        records.readFirstRecords(in: self, ended: ended, files: &files, into: &changes)
        let isLeft = changesMade.hasTwice(changes, in: snapshot)
        if isLeft {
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
        // One that only a later line ended stays: records can still have it that another line gives its new name.
        return try holding(Self.settingsFile) {
            var settings = try Settings(in: self)
            settings.apply(try logs.current(in: self), afterRecordsOf: isLeft ? nil : logs)
            try write(settings)
            return (report, settings)
        }
    }

    /// Joins the versions of the settings, and restricts what the logs do, with what came to them since the update read
    /// them. Gives the tags that the update stops restricting once every record is up to date.
    private mutating func mergeSettings(_ logs: DeviceLogs, report: inout UpToDateReport) throws -> [TagPath] {
        try holding(Self.settingsFile) {
            var settings = try Settings(in: self)
            try mergeVersions(of: Self.settingsFile, report: &report) { object in
                settings.merge(try Settings(json: object))
            } save: {
                settings.apply(try logs.current(in: self))
                try write(settings)
            }
            return settings.ended(by: logs)
        }
    }

    private mutating func mergeTagList(report: inout UpToDateReport) throws {
        try holding(Self.tagListFile) {
            let current = try readTagList()
            var merged = current
            try mergeVersions(of: Self.tagListFile, report: &report) { object in
                try merged.addMissing(from: TagList(json: object))
            } save: {
                // First records take the names of their tags from it.
                try write(merged, over: current)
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

    /// Only remove versions accepted in full, after the merged contents have reached the file. Calls `save` also where
    /// there is none.
    private func mergeVersions(
        of path: String, report: inout UpToDateReport, take: (JSONObject) throws -> Void, save: () throws -> Void
    ) throws {
        let file = try metadataURL(path)
        var accepted: [FileVersion] = []
        for version in FileManager.default.fileExists(atPath: file.path) ? try cloudDrive.otherVersions(of: file) : [] {
            do {
                try take(JSONObject(data: version.contents))
                accepted.append(version)
            } catch TagListError.nameTaken(let item) {
                if !report.tagListCollisions.contains(item) { report.tagListCollisions.append(item) }
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
        }
        try save()
        if !accepted.isEmpty { try cloudDrive.remove(accepted, of: file) }
    }
}
