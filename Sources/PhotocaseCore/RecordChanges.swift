import Foundation

extension Library {
    /// Changes what is recorded for photos, as one change in the device's log. `edit` is given each photo's values
    /// as its record holds them at that moment, empty where it has no record, and changes them: more than once where a
    /// tag file turns out to hold something else than this device remembers. Returns the change as the log holds it, or
    /// nil when no record changed.
    ///
    /// Where a photo gets a tag that only a log restricts, the settings restrict it first (LIBRARY-26.2). The rules of this
    /// library value have it once it is brought up to date.
    @discardableResult
    public func change(
        _ photos: [PhotoPath],
        at time: Date = Date(),
        _ edit: (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> LoggedChange? {
        // Edits the latest values of each distinct photo in the order requested. Throws before writing anything
        // if any photo, tag file or edit is invalid.
        guard let device else { throw RecordsError.noDevice }
        var seen = Set<PhotoPath>()
        let distinct = photos.filter { seen.insert($0).inserted }
        guard !distinct.isEmpty else { return nil }
        for photo in distinct where !photo.isValid { throw RecordsError.notAPhoto(photo) }
        return try whereItIsThere {
            let (logs, records, changes, entries) = try workingOut {
                // Which photo a file is can depend on any other file and record. The logs come first, as in an update.
                let logs = try DeviceLogs(in: self)
                var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines)
                try records.folders.checkTagFiles(of: distinct)
                let (changes, entries) = try records.edit(distinct, at: time, edit)
                // The settings are written before the log is.
                let log = entries.isEmpty ? [] : [DeviceLogs.file(of: device, at: time)]
                return ((logs, records, changes, entries), changes.files + log)
            }
            // What hides a photo first. A change that would show one is refused before it is logged (LIBRARY-26.2).
            try restrict(before: changes.tags, after: logs)
            let change = try log(line(entries, at: time))
            try records.write(changes, in: self)
            return change
        }
    }

    /// Undoes what a change that a log holds did to records, and logs the undo. A tag that a record gets back is
    /// restricted where the undone change, or a later one, had replaced it by a restricted one (LIBRARY-25.1).
    @discardableResult
    public mutating func undo(_ id: String, at time: Date = Date()) throws -> UndoReport {
        // An undo is itself a new change: the line that it undoes stays as it is.
        guard device != nil else { throw RecordsError.noDevice }
        return try whereItIsThere { try undoLogged(id, at: time) }
    }

    private mutating func undoLogged(_ id: String, at time: Date) throws -> UndoReport {
        let (logs, original, records, work) = try workingOut {
            let logs = try DeviceLogs(in: self)
            guard let line = logs.lines.firstIndex(where: { $0.id == id }) else {
                throw RecordsError.noLoggedChange(id: id)
            }
            var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines)
            let undo = try records.undo(line, of: logs, at: time)
            return ((logs, logs.lines[line], records, undo), undo.changes.files)
        }
        let (changes, entries, tagChanges, left) = work
        let tags = changes.tags
        let undo: LoggedChange?
        if logs.canRestrict(tags) {
            undo = try logAndRestrict(
                entries, tagChanges: tagChanges.distinct, undoing: id, at: time, before: tags, after: logs
            ) { _, logs, restricted in
                // The tags in whose place the undone change, or a later one, had put a restricted one (LIBRARY-25.1).
                let names = TagNames(logs)
                return entries.flatMap(\.after.tags).distinct.filter {
                    names.replacements(of: $0, since: original.time).contains(where: restricted.covers)
                }
            }
        } else {
            undo = try log(line(entries, undoing: id, at: time))
        }
        try records.write(changes, in: self)
        return UndoReport(undo: undo, left: left)
    }
}

extension UpToDateRecords {
    /// What undoing a line of the logs changes in the tag files, the undo as the log states it, and the photos that it
    /// leaves as they are.
    fileprivate mutating func undo(_ line: Int, of logs: DeviceLogs, at time: Date) throws -> (
        changes: RecordChanges, entries: [LoggedRecord], tagChanges: [LoggedTagChange], left: [PhotoPath]
    ) {
        let original = logs.lines[line]
        try folders.checkTagFiles(of: original.records.map(\.photo))
        var left: [PhotoPath] = []
        var changes = RecordChanges()
        var entries: [LoggedRecord] = []
        var tagChanges: [LoggedTagChange] = []
        for (entry, photo) in zip(original.records, which.stated.photos(ofEntriesIn: line)) {
            guard place(of: photo) == entry.photo else {
                left.append(entry.photo)
                continue
            }
            var own = self.changes(at: entry.photo)
            if which.stated.file(at: entry.photo)?.stamp.size == entry.size,
                let current = record(at: entry.photo, after: own)?.record,
                current.changed == entry.changed, current.values == entry.after
            {
                if let undo = try edit(entry.photo, at: time, in: &own, { $0 = entry.before }) {
                    entries.append(undo)
                    let (gone, back) = (TagSet(undo.before.tags), TagSet(undo.after.tags))
                    tagChanges += original.tagChanges.filter { back.contains($0.from) && gone.contains($0.to) }
                        .map { LoggedTagChange(from: $0.to, to: $0.from) }
                }
            } else {
                left.append(entry.photo)
            }
            changes.add(own, ofPhotoAt: entry.photo)
        }
        complete(&changes)
        return (changes, entries, tagChanges, left)
    }
}
