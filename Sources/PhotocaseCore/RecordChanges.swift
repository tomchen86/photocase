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
        typealias Work = (
            logs: DeviceLogs, original: LoggedChange, undo: UndoneRecords, sets: (sets: [LoggedSet], left: [String]),
            records: UpToDateRecords, changes: RecordChanges
        )
        let work: Work? = try workingOut {
            let logs = try DeviceLogs(in: self)
            guard let number = logs.lines.firstIndex(where: { $0.id == id }) else {
                throw RecordsError.noLoggedChange(id: id)
            }
            // The undo of a run finds out on its own what it changes.
            let original = logs.lines[number]
            guard original.moves.isEmpty else { return (nil, []) }
            let folders = try PhotoFolders(in: self)
            try folders.checkTagFiles(in: original.sets.map(\.folder))
            let sets = SetMarks(folders, logs.lines).undo(original, at: time, hasPhoto: folders.canBeASet)
            var records = UpToDateRecords(folders, logs.lines, restricted: restrictedTags(after: logs))
            let undo = try records.undo(original, number, at: time)
            // As any update would have the records once the undo is in the log: the photo keeps what it also has from
            // elsewhere (RECORDS-55.1).
            let restricted = restrictedTags(after: logs, undoing: original, undo.entries)
            let line = try line(undo.entries, undoing: id, at: time)
            records = UpToDateRecords(folders, logs.lines + [line].compactMap(\.self), restricted: restricted)
            var changes = RecordChanges()
            for place in undo.places { changes.add(records.changes(at: place), ofPhotoAt: place) }
            records.complete(&changes)
            records.followPhotos(restricted, changedBy: undo.entries, in: &changes)
            for set in sets.sets { changes.marks[set.folder] = set.mark }
            return ((logs, original, undo, sets, records, changes), changes.files)
        }
        guard let (logs, original, undo, sets, records, changes) = work else {
            return try undoMoves(of: id, at: time, restricted: restricted, onStep: onStep)
        }
        let line = try logUndo(
            of: original, logs, undo.entries, sets: sets.sets, tagChanges: undo.tagChanges.distinct,
            before: changes.tags, at: time, restricted: restricted, onStep: onStep)
        try records.write(changes, in: self) { onStep(.writeTagFile(in: $0)) }
        let unsaved = try records.folders.write(changes.marks, in: self) { onStep(.writeTagFile(in: $0)) }
        if let error = unsaved.first?.error { throw error }
        return UndoReport(undo: line, left: undo.left, leftFolders: sets.left)
    }
}

/// The photos of a change that moved nothing which are still where it had them, how the log states its undo, and the photos
/// that this leaves as they are.
private typealias UndoneRecords = (
    places: [PhotoPath], entries: [LoggedRecord], tagChanges: [LoggedTagChange], left: [PhotoPath]
)

extension UpToDateRecords {
    /// What undoing a line of the logs does, given by its number too.
    fileprivate mutating func undo(_ original: LoggedChange, _ line: Int, at time: Date) throws -> UndoneRecords {
        try folders.checkTagFiles(of: original.records.map(\.photo))
        var places: [PhotoPath] = []
        var left: [PhotoPath] = []
        var entries: [LoggedRecord] = []
        var tagChanges: [LoggedTagChange] = []
        for (entry, photo) in zip(original.records, which.stated.photos(ofEntriesIn: line)) {
            // It only gave the photo its first name, which stays (RECORDS-54.1).
            guard entry.before != entry.after else { continue }
            guard place(of: photo) == entry.photo else {
                left.append(entry.photo)
                continue
            }
            places.append(entry.photo)
            var own = changes(at: entry.photo)
            if which.stated.file(at: entry.photo)?.stamp.size == entry.size,
                let current = record(at: entry.photo, after: own)?.record,
                which.stated.history(of: which.stated.photos[photo]).stands(line, in: current)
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
        }
        return (places, entries, tagChanges, left)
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
        change(\.isFavorite)
        values.tags = new.tags.without(old.tags.without(tags)) + tags.without(old.tags + new.tags)
        return values
    }
}

extension LoggedRecord {
    /// Whether a record still has what the change gave it (RECORDS-21.3), whatever else it has got.
    func isStill(in values: RecordValues) -> Bool {
        let now = values.changed(from: before, to: after)
        return now.isSame(as: values) && now.isFavorite == values.isFavorite
    }

    /// Whether another change changed one of the values that this one did, or gave the photo one of its tags or took it off.
    func changesTheSame(as other: LoggedRecord) -> Bool {
        func bothChange<Value: Equatable>(_ value: KeyPath<RecordValues, Value>) -> Bool {
            before[keyPath: value] != after[keyPath: value]
                && other.before[keyPath: value] != other.after[keyPath: value]
        }
        return bothChange(\.title) || bothChange(\.description) || bothChange(\.rating) || bothChange(\.source)
            || bothChange(\.isNotRestricted) || bothChange(\.isFavorite) || !changedTags.of(other.changedTags).isEmpty
    }

    private var changedTags: [TagPath] { after.tags.without(before.tags) + before.tags.without(after.tags) }
}
