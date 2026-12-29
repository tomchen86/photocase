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
            let lists = try lastPhotoLists()
            let (last, own) = (lists.last, lists.own)
            // Those that the first look found, where it starts over.
            var records: StoredPhotoList?
            return try startingOver {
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
                let comings = Comings(
                    after: last, and: own, files: folders.files, isUnlisted: folders.isUnlisted, at: Date())
                var (report, _, now, found) = try bringUpToDate(
                    logs: logs, folders: folders, files: &files, after: last, and: own, comings, records: &records)
                // The settings of another device can come meanwhile, and before its tag files. A run can have begun too.
                let new = now.since(logs)
                restrictOlderNames(in: folders, of: new)
                if !new.lines.isEmpty {
                    (report.notMoved, found) = workOutRecords(in: folders, now, comings, files: &files)
                }
                report.takeTags(from: folders.folders.mapValues(\.tags))
                let list = listWithoutReading(
                    files, (report.notMoved, found), now, in: folders, after: records ?? last, and: own, comings
                ).list
                return RefreshReport(list: PhotoList(list, lacksListOfCache: lists.lacksListOfCache), upToDate: report)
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
    /// of it (LIBRARY-31.2). While somebody saves a tag list, this waits, and the update then reads the records that
    /// this save wrote.
    func checkFiles() throws {
        _ = try readTagList()
        _ = try Settings(in: self)
    }

    /// Does the same, after `checkFiles`, with folders that were listed already, and once. Opens no file that is known to
    /// carry nothing, and keeps in `files` which ones carry nothing. Gives the settings as it leaves them too, the logs that
    /// are applied to them, and the records.
    ///
    /// All is worked out first, and the drive fetches what is to change: what this device only remembers of a file is good
    /// enough to go by, and not to write to it. Without the settings or the tag list, nothing is written, and without a tag
    /// file, none of them.
    /// - Parameter comings: What the photo lists know, where the core goes by one.
    mutating func bringUpToDate(
        logs: DeviceLogs, folders snapshot: PhotoFolders, files: inout KnownFiles, _ comings: Comings? = nil
    ) throws
        -> (report: UpToDateReport, settings: Settings, logs: DeviceLogs, records: UpToDateRecords)
    {
        // None of these steps appends to a log or assigns a new time.
        var report = UpToDateReport(unreadable: logs.unreadable + snapshot.unreadable)
        let settings = try mergeSettings(logs, report: &report)
        // What a log restricts is hidden from here on, also in the first records, and where the update stops.
        rules = settings.merged.rules
        let tagLists = try mergeTagList(report: &report)
        try mergeTagFiles(of: snapshot, report: &report)
        var records = UpToDateRecords(
            snapshot, logs.lines, restricted: rules.restrictedTags, lists: comings.map { ($0, files) })
        report.notMoved = records.withoutFile
        var changes = records.changesOfAll()
        records.readFirstRecords(
            in: self, ended: settings.merged.ended(by: logs), tagList: tagLists.merged, files: &files, into: &changes)
        records.followPhotos(rules.restrictedTags, in: &changes)
        changes.marks = SetMarks(snapshot, logs.lines).missing()
        let isLeft: Bool
        do {
            isLeft = try changesMade.hasTwice(changes, in: snapshot) || !fetchTagFiles(for: changes, in: snapshot)
            var last = settings.merged
            last.apply(logs, afterRecordsOf: isLeft ? nil : logs)
            let changesSettings = settings.merged.isChanged || last.isChanged
            let changesTagList = !tagLists.merged.isWritten(as: tagLists.file)
            let own = (changesSettings ? [Self.settingsFile] : []) + (changesTagList ? [Self.tagListFile] : [])
            if try fetch(own) { throw LibraryError.concurrentChange(file: own[0]) }

            // What is restricted is in the settings before the tag list or a record has it, and what no longer is stays
            // there until every record has changed (LIBRARY-26.2).
            if settings.merged.isChanged || !settings.versions.isEmpty {
                try replace(Self.settingsFile, isChanging: changesSettings) {
                    let settings = try mergeSettings(logs, report: &report)
                    try write(settings.merged)
                    return settings.versions
                }
            }
            if changesTagList || !tagLists.versions.isEmpty {
                try replace(Self.tagListFile, isChanging: changesTagList) {
                    let tagLists = try mergeTagList(report: &report)
                    try write(tagLists.merged, over: tagLists.file)
                    return tagLists.versions
                }
            }
            try mergeTemplates(report: &report)
            if !isLeft {
                try writeVersions(in: snapshot)
                try records.write(changes, in: self)
                _ = try snapshot.write(changes.marks, in: self)
                // Only now is all of what they hold in the tag files (RECORDS-4.2, RECORDS-51.1).
                for folder in snapshot.ordered {
                    try removeVersions(folder.versions, of: TagFile.path(in: folder.path))
                }
            }
        } catch {
            // What the photos would have now is all that a refresh, which starts over, can know of them.
            snapshot.withhold(changes)
            throw error
        }
        if isLeft { snapshot.withhold(changes) }

        tagList = try readTagList()
        var now = logs
        // One that only a later line ended stays: records can still have it that another line gives its new name.
        let left = try changeSettings { settings in
            now = try logs.current(in: self)
            settings.apply(now, afterRecordsOf: isLeft ? nil : logs)
        }
        rules = left.rules
        let own = [Self.settingsFile, Self.tagListFile, PhotoListCache.folder, PhotoListCache.list] + now.files
        let tagFiles = snapshot.folders.keys.map(TagFile.path(in:)) + snapshot.unreadable
        remembered?.forget(allBut: (own + tagFiles).filter { isThere(folder.appendingPathComponent($0)) != false })
        return (report, left, now, records)
    }

    /// The settings with what their other versions hold, and with what the logs restrict, also those lines that came to
    /// them since the update read them.
    func mergeSettings(_ logs: DeviceLogs, report: inout UpToDateReport) throws
        -> (merged: Settings, versions: [FileVersion])
    {
        var settings = try Settings(in: self)
        let versions = try takeVersions(of: Self.settingsFile, report: &report) { object in
            settings.merge(try Settings(json: object))
        }
        settings.apply(try logs.current(in: self))
        return (settings, versions)
    }

    private func mergeTagList(report: inout UpToDateReport) throws
        -> (merged: TagList, file: TagList, versions: [FileVersion])
    {
        let file = try readTagList()
        var merged = file
        let versions = try takeVersions(of: Self.tagListFile, report: &report) { object in
            try merged.addMissing(from: TagList(json: object))
        }
        return (merged, file, versions)
    }

    /// Has the tag files take in their other versions. Returns whether they have any.
    @discardableResult
    func mergeTagFiles(of folders: PhotoFolders, report: inout UpToDateReport) throws -> Bool {
        for folder in folders.ordered {
            folder.outdone = [:]
            folder.versions = try takeVersions(of: TagFile.path(in: folder.path), report: &report) { object in
                for (name, record) in folder.tags.merge(try TagFile(json: object)) {
                    folder.outdone[name, default: []].append(record)
                }
            }
        }
        return folders.folders.values.contains { !$0.versions.isEmpty }
    }

    /// Has `write` replace a file, and then removes the versions that it took in. Where these change nothing in a file that
    /// the drive cannot fetch, they stay, and hold nothing up.
    private func replace(_ file: String, isChanging: Bool, _ write: () throws -> [FileVersion]) throws {
        do {
            try holding(file) { try removeVersions(try write(), of: file) }
        } catch LibraryError.notDownloaded(file, _) where !isChanging {}
    }

    /// Has the drive fetch every tag file that is to change, or to lose a version. Returns false where it cannot fetch one
    /// that is to change (RECORDS-43.2).
    private func fetchTagFiles(for changes: RecordChanges, in snapshot: PhotoFolders) throws -> Bool {
        let changing = changes.folders
        var (canChange, other): (Bool, String?) = (true, nil)
        for folder in snapshot.ordered where changing.contains(folder.path) || !folder.versions.isEmpty {
            let file = TagFile.path(in: folder.path)
            do {
                if try fetch([file]) { other = other ?? file }
            } catch LibraryError.notDownloaded {
                if changing.contains(folder.path) || folder.tags.isChanged {
                    canChange = false
                } else {
                    folder.versions = []
                }
            }
        }
        // The update starts over, as where somebody changed the file just now (RECORDS-45.1).
        if let other { throw LibraryError.concurrentChange(file: other) }
        return canChange
    }

    /// Writes the records that the versions of the tag files hold.
    private func writeVersions(in snapshot: PhotoFolders) throws {
        for folder in snapshot.ordered where !folder.versions.isEmpty {
            let changes = folder.changesOfVersions
            try folder.tags.writeIfChanged(in: self, folder: folder.path)
            changesMade.add(changes)
            folder.beforeVersions = folder.tags
        }
    }

    /// A template holds nothing up: the core reports one that it cannot read, with the folder of them all, and goes on
    /// (LIBRARY-30.1, LIBRARY-31.2).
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
                let versions = try takeVersions(of: path, report: &report) { object in
                    _ = try Template(name: name, json: object)
                }
                try removeVersions(versions, of: path)
            } catch LibraryError.noTemplate {
                // Somebody deleted it just now.
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
        }
    }

    /// Returns the versions that `take` accepted in full. Only these are removed, after what they hold has reached the file.
    private func takeVersions(
        of path: String, report: inout UpToDateReport, _ take: (JSONObject) throws -> Void
    ) throws -> [FileVersion] {
        let file = try metadataURL(path)
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try cloudDrive.otherVersions(of: file).filter { version in
            do {
                try take(JSONObject(data: version.contents))
                return true
            } catch TagListError.nameTaken(let item) {
                if !report.tagListCollisions.contains(item) { report.tagListCollisions.append(item) }
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
            return false
        }
    }

    private func removeVersions(_ versions: [FileVersion], of path: String) throws {
        if !versions.isEmpty { try cloudDrive.remove(versions, of: metadataURL(path)) }
    }
}
