import Foundation

extension Library {
    /// Changes what is recorded for photos, as one change in the device's log. `edit` is given each photo's values
    /// as its record holds them at that moment, empty where it has no record, and changes them: more than once where a
    /// tag file turns out to hold something else than this device remembers. Returns the change as the log holds it, or
    /// nil when no record changed.
    ///
    /// Where a photo gets a tag that only a log restricts, the settings restrict it first (LIBRARY-26.2). The rules of this
    /// library value have it once it is brought up to date.
    ///
    /// `originalFilenames` are the names that some of these photos had before, as an older library kept them (RECORDS-54.1).
    /// A name that is none, `RecordsError.invalidFilename`, refuses the whole change.
    @discardableResult
    public func change(
        _ photos: [PhotoPath],
        at time: Date = Date(),
        originalFilenames: [PhotoPath: String] = [:],
        _ edit: (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> LoggedChange? {
        try withoutActuallyEscaping(edit) { edit in
            try change(photos, at: time, originalFilenames: originalFilenames) { _ in edit }
        }
    }

    /// The same where the edit asks for more than the values of a photo: `edit` makes it of the records as they are before.
    func change(
        _ photos: [PhotoPath], at time: Date, originalFilenames: [PhotoPath: String] = [:],
        by edit: (UpToDateRecords) -> (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> LoggedChange? {
        // Edits the latest values of each distinct photo in the order requested. Throws before writing anything
        // if any photo, tag file or edit is invalid.
        guard let device else { throw RecordsError.noDevice }
        var seen = Set<PhotoPath>()
        let distinct = photos.filter { seen.insert($0).inserted }
        guard !distinct.isEmpty else { return nil }
        for photo in distinct where !photo.isValid { throw RecordsError.notAPhoto(photo) }
        for name in originalFilenames.values where !PhotoPath.isFilename(name) {
            throw RecordsError.invalidFilename(name)
        }
        return try whereItIsThere {
            let (logs, records, changes, entries) = try workingOut {
                // Which photo a file is can depend on any other file and record. The logs come first, as in an update.
                let logs = try DeviceLogs(in: self)
                let restricted = restrictedTags(after: logs)
                var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines, restricted: restricted)
                try records.folders.checkTagFiles(of: distinct)
                let edit = edit(records)
                var (changes, entries) = try records.edit(distinct, at: time, names: originalFilenames, edit)
                records.followPhotos(restricted, changedBy: entries, in: &changes)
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
        try undo(id, at: time, onStep: nil)
    }

    mutating func undoLogged(
        _ id: String, at time: Date, restricted: RestrictedPhotos, onStep: @escaping (OrganizingStep) -> Void
    ) throws -> UndoReport {
        typealias Work = (logs: DeviceLogs, original: LoggedChange, records: UpToDateRecords, undo: UndoneRecords)
        let work: Work? = try workingOut {
            let logs = try DeviceLogs(in: self)
            guard let line = logs.lines.firstIndex(where: { $0.id == id }) else {
                throw RecordsError.noLoggedChange(id: id)
            }
            // The undo of a run finds out on its own what it changes.
            guard logs.lines[line].moves.isEmpty else { return (nil, []) }
            var records = UpToDateRecords(
                try PhotoFolders(in: self), logs.lines, restricted: restrictedTags(after: logs))
            var undo = try records.undo(line, of: logs, at: time)
            records.followPhotos(
                restrictedTags(after: logs, undoing: logs.lines[line], undo.entries), changedBy: undo.entries,
                in: &undo.changes)
            return ((logs, logs.lines[line], records, undo), undo.changes.files)
        }
        guard let (logs, original, records, undo) = work else {
            return try undoMoves(of: id, at: time, restricted: restricted, onStep: onStep)
        }
        let line = try logUndo(
            of: original, logs, undo.entries, tagChanges: undo.tagChanges.distinct, before: undo.changes.tags, at: time,
            restricted: restricted, onStep: onStep)
        try records.write(undo.changes, in: self) { onStep(.writeTagFile(in: $0)) }
        return UndoReport(undo: line, left: undo.left)
    }
}

/// What the undo of a change that moved nothing does to records, how the log states it, and the photos that it leaves as they
/// are.
private typealias UndoneRecords = (
    changes: RecordChanges, entries: [LoggedRecord], tagChanges: [LoggedTagChange], left: [PhotoPath]
)

extension UpToDateRecords {
    /// What undoing a line of the logs does.
    fileprivate mutating func undo(_ line: Int, of logs: DeviceLogs, at time: Date) throws -> UndoneRecords {
        let original = logs.lines[line]
        try folders.checkTagFiles(of: original.records.map(\.photo))
        var left: [PhotoPath] = []
        var changes = RecordChanges()
        var entries: [LoggedRecord] = []
        var tagChanges: [LoggedTagChange] = []
        for (entry, photo) in zip(original.records, which.stated.photos(ofEntriesIn: line)) {
            // It only gave the photo its first name, which stays (RECORDS-54.1).
            guard entry.before != entry.after else { continue }
            guard place(of: photo) == entry.photo else {
                left.append(entry.photo)
                continue
            }
            var own = self.changes(at: entry.photo)
            if which.stated.file(at: entry.photo)?.stamp.size == entry.size,
                let current = record(at: entry.photo, after: own)?.record,
                current.changed == entry.changed, entry.isStill(in: current.values)
            {
                let undo = try edit(entry.photo, at: time, in: &own, leavesNone: entry.state.hadNone) {
                    $0 = $0.changed(from: entry.after, to: entry.before)
                }
                if let undo {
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

extension RecordValues {
    /// These, with each value that differs between two others as the new one of them has it, without the tags that only the old
    /// one has, and with those that only the new one has.
    func changed(from old: RecordValues, to new: RecordValues) -> RecordValues {
        var values = self
        func change<Value: Equatable>(_ value: WritableKeyPath<RecordValues, Value>) {
            if old[keyPath: value] != new[keyPath: value] { values[keyPath: value] = new[keyPath: value] }
        }
        change(\.title)
        change(\.description)
        change(\.rating)
        change(\.source)
        change(\.isNotRestricted)
        values.tags = new.tags.without(old.tags.without(tags)) + tags.without(old.tags + new.tags)
        return values
    }
}

extension LoggedRecord {
    /// Whether a record still has what the change gave it (RECORDS-21.2), whatever else it has got.
    func isStill(in values: RecordValues) -> Bool {
        values.changed(from: before, to: after).isSame(as: values)
    }
}
