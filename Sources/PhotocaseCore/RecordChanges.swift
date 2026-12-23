import Foundation

extension PhotoFolder {
    /// Stage one edit in memory. No tag file can be written until all edits pass validation and the log
    /// holds the whole change. A missing file can only be edited by following the tag list.
    func edit(_ name: String, at time: Date, _ edit: (inout RecordValues) throws -> Void) throws -> LoggedRecord? {
        let old = tags[name]?.record
        let before = old?.values ?? RecordValues()
        var after = before
        try edit(&after)
        try after.validate()
        after.tags = after.tags.distinct
        guard before != after else { return nil }
        let size = sizes[name] ?? old?.size
        let changed = time.following(old?.changed)
        tags.put(Record(filename: name, size: size, values: after, changed: changed))
        return LoggedRecord(photo: photo(name), size: size, changed: changed, before: before, after: after)
    }
}

extension Library {
    /// Changes what is recorded for photos, as one change in the device's log. `edit` is given each photo's values
    /// as its record holds them at that moment, empty where it has no record, and changes them. Returns the change
    /// as the log holds it, or nil when no record changed.
    @discardableResult
    public func change(
        _ photos: [PhotoPath],
        at time: Date = Date(),
        _ edit: (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> LoggedChange? {
        // Edits the latest values of each distinct photo in the order requested. Throws before writing anything
        // if any photo, tag file or edit is invalid.
        guard device != nil else { throw RecordsError.noDevice }
        var seen = Set<PhotoPath>()
        let distinct = photos.filter { seen.insert($0).inserted }
        guard !distinct.isEmpty else { return nil }
        for photo in distinct where !photo.isValid { throw RecordsError.notAPhoto(photo) }
        let snapshot = try PhotoFolders(in: self, only: seen)
        try snapshot.replay(RecordHistory(DeviceLogs(in: self)), only: seen, yielding: false)

        var entries: [LoggedRecord] = []
        for photo in distinct {
            guard let folder = snapshot.folders[photo.folder], folder.sizes[photo.filename] != nil else {
                throw RecordsError.notAPhoto(photo)
            }
            if let entry = try folder.edit(photo.filename, at: time, { try edit(photo, &$0) }) {
                entries.append(entry)
            }
        }
        let change = try log(entries, at: time)
        try snapshot.writeChanges(in: self)
        return change
    }

    /// Undoes what a change that a log holds did to records, and logs the undo. A tag that a record gets back is
    /// restricted where the undone change, or a later one, had replaced it by a restricted one (LIBRARY-25.1).
    @discardableResult
    public mutating func undo(_ id: String, at time: Date = Date()) throws -> UndoReport {
        // An undo is itself a new change: the line that it undoes stays as it is.
        guard device != nil else { throw RecordsError.noDevice }
        let logs = try DeviceLogs(in: self)
        guard let original = logs.lines.first(where: { $0.id == id }) else {
            throw RecordsError.noLoggedChange(id: id)
        }
        // A newer record of one of these photos can wait in any folder.
        let snapshot = try PhotoFolders(in: self)
        for file in original.records.map({ TagFile.path(in: $0.photo.folder) }) where snapshot.unreadable.contains(file)
        {
            throw LibraryError.unreadable(file: file)
        }
        snapshot.replay(RecordHistory(logs), only: Set(original.records.map(\.photo)))

        var left: [PhotoPath] = []
        var entries: [LoggedRecord] = []
        var tagChanges: [LoggedTagChange] = []
        for entry in original.records {
            let photo = entry.photo
            guard let folder = snapshot.folders[photo.folder],
                let size = folder.sizes[photo.filename], size == entry.size,
                let current = folder.tags[photo.filename]?.record,
                current.changed == entry.changed, current.values == entry.after
            else {
                left.append(photo)
                continue
            }
            if let undo = try folder.edit(photo.filename, at: time, { $0 = entry.before }) {
                entries.append(undo)
                let (gone, back) = (TagSet(undo.before.tags), TagSet(undo.after.tags))
                tagChanges += original.tagChanges.filter { back.contains($0.from) && gone.contains($0.to) }
                    .map { LoggedTagChange(from: $0.to, to: $0.from) }
            }
        }
        let undo = try holding(Self.settingsFile) {
            let restricted = try restrict(
                entries.flatMap(\.after.tags).distinct, givenBackSince: original, logs, at: time)
            let undo = try log(
                entries, tagChanges: tagChanges.distinct, restrictions: restricted?.change, undoing: id, at: time)
            if let settings = restricted?.settings { try write(settings) }
            return undo
        }
        try snapshot.writeChanges(in: self)
        return UndoReport(undo: undo, left: left)
    }

    /// Restricts each of the tags that records have after an undo and in whose place the undone change, or a later one,
    /// had put a restricted one (LIBRARY-25.1). Returns nil where that is none of them. Only a tag that was replaced
    /// needs the settings.
    private func restrict(_ tags: [TagPath], givenBackSince undone: LoggedChange, _ logs: DeviceLogs, at time: Date)
        throws -> (change: LoggedRestrictedTags, settings: Settings)?
    {
        let names = TagNames(logs)
        let replaced = tags.map { ($0, by: names.replacements(of: $0, since: undone.time)) }.filter { !$0.by.isEmpty }
        guard !replaced.isEmpty else { return nil }
        let logs = try logs.current(in: self)
        var settings = try Settings(in: self)
        let restricted = restrictedTags(in: settings, logs)
        let added = replaced.filter { $0.by.contains(where: restricted.covers) }.map(\.0)
        guard !added.isEmpty else { return nil }
        let changed = settings.nextChange(after: logs, at: time)
        settings.restrict(settings.restrictedTags + added.without(settings.restrictedTags), changed: changed)
        return (LoggedRestrictedTags(changed: changed, added: added, removed: []), settings)
    }
}
