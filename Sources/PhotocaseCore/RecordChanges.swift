import Foundation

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
        return try whereItIsThere {
            // Which photo a file is can depend on any other file and record. The logs come first, as in an update.
            let logs = try DeviceLogs(in: self)
            var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines)
            try records.folders.checkTagFiles(of: distinct)

            let (changes, entries) = try records.edit(distinct, at: time, edit)
            let change = try log(entries, at: time)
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
        let logs = try DeviceLogs(in: self)
        guard let line = logs.lines.firstIndex(where: { $0.id == id }) else {
            throw RecordsError.noLoggedChange(id: id)
        }
        let original = logs.lines[line]
        var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines)
        try records.folders.checkTagFiles(of: original.records.map(\.photo))

        var left: [PhotoPath] = []
        var changes = RecordChanges()
        var entries: [LoggedRecord] = []
        var tagChanges: [LoggedTagChange] = []
        for (entry, photo) in zip(original.records, records.which.stated.photos(ofEntriesIn: line)) {
            guard records.place(of: photo) == entry.photo else {
                left.append(entry.photo)
                continue
            }
            var own = records.changes(at: entry.photo)
            if records.which.stated.file(at: entry.photo)?.stamp.size == entry.size,
                let current = records.record(at: entry.photo, after: own)?.record,
                current.changed == entry.changed, current.values == entry.after
            {
                if let undo = try records.edit(entry.photo, at: time, in: &own, { $0 = entry.before }) {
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
        records.complete(&changes)
        let undo = try holding(Self.settingsFile) {
            let restricted = try restrict(
                entries.flatMap(\.after.tags).distinct, givenBackSince: original, logs, at: time)
            let undo = try log(
                entries, tagChanges: tagChanges.distinct, restrictions: restricted?.change, undoing: id, at: time)
            if let settings = restricted?.settings { try write(settings) }
            return undo
        }
        try records.write(changes, in: self)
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
