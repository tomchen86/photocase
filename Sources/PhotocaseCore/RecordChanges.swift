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
        try snapshot.replay(DeviceLogs(in: self), only: seen)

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
    /// restricted again where the undone change had replaced it by a restricted one (LIBRARY-25.1).
    @discardableResult
    public mutating func undo(_ id: String, at time: Date = Date()) throws -> UndoReport {
        // An undo is itself a new record change. Neither the original line nor restrictions are modified.
        guard device != nil else { throw RecordsError.noDevice }
        let logs = try DeviceLogs(in: self)
        guard let original = logs.lines.first(where: { $0.id == id }) else {
            throw RecordsError.noLoggedChange(id: id)
        }
        let photos = Set(original.records.map(\.photo))
        let snapshot = try PhotoFolders(in: self, only: photos)
        snapshot.replay(logs, only: photos)

        var left: [PhotoPath] = []
        var entries: [LoggedRecord] = []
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
            }
        }
        let undo = try log(entries, undoing: id, at: time)
        try snapshot.writeChanges(in: self)
        return UndoReport(undo: undo, left: left)
    }
}
