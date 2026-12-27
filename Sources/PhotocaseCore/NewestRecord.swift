import Foundation

// The newest record of a photo by all that the library holds for it (RECORDS-18.3), with what that says of its tags
// (RECORDS-39.2, RECORDS-55.1), of its other values once something is undone (RECORDS-61.1), of its first record
// (RECORDS-51.1), and of fields that the core does not recognize (RECORDS-4.2). What is undone, and what a photo would have
// without that: the Purpose of `docs/specs/records/spec.md`.

extension [LoggedChange] {
    /// Of each line that undoes another one, by its number: the change to which it goes back, and whether that is undone where
    /// this line is the last of all that go back to it. One that undoes a line which the logs do not have is a change of its
    /// own here, and so are those of another program that undo each other.
    var undos: [Int: (change: Int, isUndone: Bool)] {
        let undone = Set(compactMap(\.undoes))
        guard !undone.isEmpty else { return [:] }
        var numbers: [String: Int] = [:]
        for (number, line) in enumerated() where undone.contains(line.id) && numbers[line.id] == nil {
            numbers[line.id] = number
        }
        var undoes: [Int: Int] = [:]
        for (number, line) in enumerated() { undoes[number] = line.undoes.flatMap { numbers[$0] } }
        var undos: [Int: (change: Int, isUndone: Bool)] = [:]
        for line in undoes.keys {
            var (change, steps) = (line, 0)
            while let next = undoes[change], steps <= undoes.count { (change, steps) = (next, steps + 1) }
            if steps <= undoes.count { undos[line] = (change, !steps.isMultiple(of: 2)) }
        }
        return undos
    }
}

extension StatedPhotos {
    /// The records that the tag files hold for a photo, the one at its place, `own`, first, and what it had at its last move.
    func held(for photo: Int, own: Int?) -> [StoredRecord] {
        records(of: photo, own: own) + [photos[photo].moves.last.flatMap(move)?.stored].compactMap(\.self)
    }

    func records(of photo: Int, own: Int?) -> [StoredRecord] {
        var held = photos[photo].records
        if let own, held.first != own {
            held.removeAll { $0 == own }
            held.insert(own, at: 0)
        }
        return held.map { records[$0].stored }
    }

    /// The records that gave way to those of a photo where the versions of a tag file were joined. One that is about another
    /// photo is of one that had this name before.
    private func versions(of photo: StatedPhoto) -> [StoredRecord] {
        guard !versions.isEmpty else { return [] }
        return photo.records.map { records[$0] }.flatMap { record in
            (versions[record.place] ?? []).filter { version in
                guard let stated = version.stated.photo.flatMap(PhotoIdentifier.init) else {
                    return version.record.size.map { $0 == record.stored.record.size } ?? true
                }
                return version.stated.photo == record.stored.stated.photo || photo.identifier?.isSame(stated) == true
            }
        }
    }

    /// Whether a person has said of a photo that it is not restricted, "by the newest that the library holds for it".
    func isNotRestricted(_ photo: Int) -> Bool {
        newest(among: held(for: photo, own: nil).filter { !$0.isOnlyAName }, changedBy: photos[photo])?
            .record.values.isNotRestricted == true
    }

    /// The newest of the records of a photo, with what the logs say about it.
    func newest(among records: [StoredRecord], changedBy photo: StatedPhoto) -> StoredRecord? {
        var newest: StoredRecord?
        for record in records where record.isNewer(than: newest) { newest = record }

        // The logs state the changes in the order of the devices and the lines, and so does this order those of one time.
        let changes = (photo.moves.isEmpty ? photo.mentions : photo.mentions.filter { !mentions[$0].isMove })
            .map { mentions[$0] }
            .map { (time: lines[$0.line].records[$0.index].changed, line: $0.line, index: $0.index) }
            .sorted { ($0.time, $0.line, $0.index) < ($1.time, $1.line, $1.index) }
            .map {
                PhotoHistory.Change(
                    entry: lines[$0.line].records[$0.index], line: $0.line, root: undos[$0.line]?.change ?? $0.line)
            }
        // Two devices whose clocks are behind can give a record the same time. Then each of the two changes "gave the
        // newest its time", and the record at the photo's place can be from either.
        let time = changes.last?.entry.changed
        let last = newest?.record.changed.isLater(than: time) == true ? [] : changes.filter { $0.entry.changed == time }
        if let given = last.first(where: { !$0.entry.state.hasNone }) ?? last.first,
            time != newest?.record.changed || newest?.saysNone == true && !given.entry.state.hasNone
        {
            newest = StoredRecord(given.entry, over: newest)
        }
        guard var newest else { return nil }

        let history = PhotoHistory(of: photo, changes, records, versions(of: photo), in: self)
        var (values, isNone) = (newest.record.values, newest.saysNone)
        if let left = history.valuesWithoutWhatIsUndone(of: values, givenBy: last) { (values, isNone) = left }
        if isNone, let first = history.firstRecords.first {
            for value in RecordValue.all { value.copy(first, &values) }
            isNone = false
        }
        if !last.isEmpty || newest.saysNone && !isNone {
            values.tags += history.tags(beside: values.tags, givenBy: last)
        }
        isNone = isNone && values == RecordValues()
        if values != newest.record.values || newest.saysNone != isNone {
            // Always both: beside an answer it says nothing, but that can go again (RECORDS-49.1).
            newest.record.values = values
            newest.saysNone = isNone
        }
        for fields in history.unrecognized { newest.add(fields) }
        return newest
    }
}

/// One of the values of a record beside its tags.
private struct RecordValue: Sendable {
    let isSame: @Sendable (RecordValues, RecordValues) -> Bool
    let copy: @Sendable (_ from: RecordValues, _ to: inout RecordValues) -> Void

    private init<Value: Equatable & Sendable>(_ value: WritableKeyPath<RecordValues, Value> & Sendable) {
        isSame = { $0[keyPath: value] == $1[keyPath: value] }
        copy = { $1[keyPath: value] = $0[keyPath: value] }
    }

    static let all = [
        RecordValue(\.title), RecordValue(\.description), RecordValue(\.rating), RecordValue(\.source),
        RecordValue(\.isNotRestricted),
    ]
}

/// What the records and the logs say about a photo, to work out what its newest record holds.
private struct PhotoHistory {
    /// An entry of a line about the photo.
    struct Change {
        let entry: LoggedRecord
        /// The number of its line, and that of the change to which this goes back, which is the same where it undoes nothing.
        let line: Int
        let root: Int
        var isUndo: Bool { line != root }

        /// Whether it gave the photo this one of its values, and did not only find it.
        func gave(_ value: RecordValue, of values: RecordValues) -> Bool {
            value.isSame(entry.after, values) && !value.isSame(entry.before, values)
        }
    }

    /// A move of the photo that a line states, with the record that it had then.
    private struct Move {
        let line: Int
        let root: Int
        let time: Date
        let record: StoredRecord?
    }

    /// What the photo had at a time, by a record or by a line.
    private struct State {
        let values: RecordValues
        let time: Date?
        let isNone: Bool
        /// What does not count of it, or nil where all of it does.
        var known: [RecordValues]?

        init(_ values: RecordValues, at time: Date?, isNone: Bool, but known: [RecordValues]? = nil) {
            (self.values, self.time, self.isNone, self.known) = (values, time, isNone, known)
        }

        init(_ record: StoredRecord) {
            self.init(record.record.values, at: record.record.changed, isNone: record.saysNone)
        }

        static func isNewer(_ one: State, _ other: State) -> Bool {
            one.time.isLater(than: other.time) || one.time == other.time && other.isNone && !one.isNone
        }
    }

    /// In the order of the times that they gave the photo's record (RECORDS-39.2).
    private let changes: [Change]
    private let records: [StoredRecord]
    /// The records that gave way to one of these where versions of a tag file were joined.
    private let versions: [StoredRecord]
    /// In the order of the changes (RECORDS-35.1).
    private var moves: [Move] = []
    /// The changes that are undone, by the numbers of their lines.
    private var undone: Set<Int> = []

    init(
        of photo: StatedPhoto, _ changes: [Change], _ records: [StoredRecord], _ versions: [StoredRecord],
        in stated: StatedPhotos
    ) {
        (self.changes, self.records, self.versions) = (changes, records, versions)
        guard changes.contains(where: { $0.isUndo || $0.entry.state.hasNone }) else { return }
        // Of all lines that go back to a change, the last one decides. A run that gives the photo no value gives it no time
        // either, and there the order of the changes says which one that is.
        var isUndone: [Int: Bool] = [:]
        for mention in photo.moves {
            let line = stated.mentions[mention].line
            let root = stated.undos[line]?.change ?? line
            isUndone[root] = stated.undos[line]?.isUndone ?? false
            moves.append(
                Move(line: line, root: root, time: stated.lines[line].time, record: stated.move(mention)?.stored))
        }
        for change in changes { isUndone[change.root] = stated.undos[change.line]?.isUndone ?? false }
        undone = Set(isUndone.filter(\.value).keys)
    }

    /// The changes "without each change that is undone, each line that undoes another one" (Purpose), and the undone ones.
    private var left: [Change] { changes.filter { !$0.isUndo && !undone.contains($0.line) } }
    private var undoneChanges: [Change] { changes.filter { !$0.isUndo && undone.contains($0.line) } }

    /// Those that are not left, and that gave the photo's record this time.
    private func gone(at time: Date?) -> [Change] {
        changes.filter { $0.entry.changed == time && ($0.isUndo || undone.contains($0.line)) }
    }

    /// What a record that has its time from one of these changes can hold by the logs: what this one gave it, and what lines
    /// that go back to another change, and are later than the time in the `before` of the change to which this one goes back,
    /// state after them or in a move. If it holds anything else, "another program wrote it, or the photo carries it"
    /// (RECORDS-61.1). So does a move whose record has such a time: it states what the photo had already.
    private func known(to givers: [Change]) -> [RecordValues] {
        givers.flatMap { giver -> [RecordValues] in
            let (time, since) = (giver.entry.changed, changes.first { $0.line == giver.root }?.entry.state.since)
            func isLater(_ time: Date) -> Bool { Optional(time).isLater(than: since) }
            let others = changes.filter {
                $0.root != giver.root && isLater($0.entry.changed) && $0.entry.changed <= time
            }
            let moved = moves.filter { $0.root != giver.root && isLater($0.time) }.compactMap(\.record?.record)
                .filter { $0.changed != time && gone(at: $0.changed).isEmpty }
            return [giver.entry.after] + others.map(\.entry.after) + moved.map(\.values)
        }
    }

    // MARK: - The values beside the tags

    /// "The `before` of each undone change as a record with the time that it states" (Purpose). One with a time that a line
    /// gave which does not count is what that line left. But nobody has undone what another program wrote then, or what the
    /// photo carries.
    private var befores: [State] {
        undoneChanges.map { change in
            let (state, givers) = (change.entry.state, gone(at: change.entry.state.since))
            return State(
                change.entry.before, at: state.since, isNone: state.hadNone,
                but: givers.isEmpty ? nil : known(to: givers))
        }
    }

    /// What the photo would have beside its tags without what is undone, where an undo is among the changes that gave the
    /// newest its time (RECORDS-61.1). Nil where none is, or where the newest has a value that the logs do not explain.
    func valuesWithoutWhatIsUndone(of newest: RecordValues, givenBy last: [Change]) -> (RecordValues, isNone: Bool)? {
        let undos = last.filter(\.isUndo)
        guard !undos.isEmpty else { return nil }
        let known = known(to: undos)
        guard RecordValue.all.allSatisfy({ value in known.contains { value.isSame($0, newest) } }) else { return nil }

        let (left, undone) = (left, undoneChanges)
        let moved = moves.last { $0.line == $0.root && !self.undone.contains($0.line) }?.record
        let held = (records + [moved].compactMap(\.self)).filter { gone(at: $0.record.changed).isEmpty }
        let given = left.map { State($0.entry.after, at: $0.entry.changed, isNone: $0.entry.state.hasNone) }
        let states = (held.map(State.init) + befores + given).sorted(by: State.isNewer)
        func counts(_ value: RecordValue, in state: State) -> Bool {
            if let known = state.known { return !known.contains { value.isSame($0, state.values) } }
            // "Where a value of that is one that an undone change had given earlier, it counts only if the change that it
            // then comes from gave it, too, […]. Otherwise another device had only found it, and the photo has in its place
            // what it would have had just before then."
            return !undone.contains { state.time.isLater(than: $0.entry.changed) && $0.gave(value, of: state.values) }
                || left.contains { $0.entry.changed == state.time && $0.gave(value, of: state.values) }
        }
        let first = states.first { state in
            state.known == nil || RecordValue.all.contains { counts($0, in: state) }
        }
        var values = RecordValues(tags: newest.tags)
        guard let first, !first.isNone else { return (values, isNone: true) }
        for value in RecordValue.all {
            if let state = states.first(where: { counts(value, in: $0) }) { value.copy(state.values, &values) }
        }
        return (values, isNone: false)
    }

    /// What devices had read from the photo while nobody had given it a record, the newest first (RECORDS-51.1): a record
    /// without a time, or what the logs do not explain of one with the time of a change that leaves the photo without one.
    var firstRecords: [RecordValues] {
        ((records + versions).map(State.init) + befores).sorted(by: State.isNewer).compactMap { state in
            var values = state.values
            if let time = state.time {
                let givers = changes.filter { $0.entry.changed == time && $0.entry.state.hasNone }
                guard !givers.isEmpty else { return nil }
                let known = known(to: givers)
                values.tags = values.tags.without(known.flatMap(\.tags))
                for value in RecordValue.all where known.contains(where: { value.isSame($0, values) }) {
                    value.copy(RecordValues(), &values)
                }
            }
            // No photo carries that.
            values.isNotRestricted = false
            return values == RecordValues() ? nil : values
        }
    }

    // MARK: - The tags

    /// The tags that the photo keeps beside its `own` ones of the newest, to which `last` gave its time: those that the
    /// logged changes leave (RECORDS-39.2), and those that they would leave without what is undone (RECORDS-55.1).
    func tags(beside own: [TagPath], givenBy last: [Change]) -> [TagPath] {
        // "SHALL keep its tags like those of a record that is older than every change" (RECORDS-51.1).
        let isNone = last.isEmpty || changes.contains { $0.entry.state.hasNone }
        var older = isNone ? firstRecords.flatMap(\.tags) : []
        guard let first = changes.first?.entry.changed, !last.isEmpty else { return older.distinct.without(own) }
        older += records.filter { Optional(first).isLater(than: $0.record.changed) }.flatMap(\.record.values.tags)

        var tags = tags(leftAfter: older, without: []).without(own).filter { tag in
            last.contains { !TagSet($0.entry.before.tags + $0.entry.after.tags).contains(tag) }
        }
        if changes.contains(where: \.isUndo) {
            tags += self.tags(leftAfter: older, without: undone).without(own + tags).filter { tag in
                last.contains { !TagSet($0.entry.after.tags).contains(tag) }
            }
        }
        return tags
    }

    /// The tags "that the logged changes about the photo leave with it, taken in the order of the times that they gave its
    /// record, and those of one time in the order of RECORDS-18.3: before the first of them it has the tags of that
    /// change's `before` and of every older record, and each of them gives it the tags that only its `after` states, and
    /// those that it states in both and no change before it states, and takes off those that only its `before` states".
    ///
    /// Of the changes `undone`, none gives it a tag or takes one off, and no line that goes back to one takes that back.
    private func tags(leftAfter older: [TagPath], without undone: Set<Int>) -> [TagPath] {
        guard let first = changes.first?.entry, let last = changes.last?.entry else { return older }
        let isOneAfterTheOther =
            undone.isEmpty
            && zip(changes, changes.dropFirst()).allSatisfy { $0.entry.after.tags == $1.entry.before.tags }
        if isOneAfterTheOther, older.allSatisfy(first.before.tags.contains) { return last.after.tags }
        var tags = (first.before.tags + older).distinct
        var stated = TagSet([])
        for change in changes {
            var (before, after) = (change.entry.before.tags, change.entry.after.tags)
            let all = before + after
            if undone.contains(change.line) {
                after = before
            } else if undone.contains(change.root),
                let change = changes.first(where: { $0.line == change.root })?.entry
            {
                let (old, new) = (change.before.tags, change.after.tags)
                let changed = old.without(new) + new.without(old)
                (before, after) = (before.without(changed), after.without(changed))
            }
            tags = tags.without(before.without(after)) + after.without(before.filter(stated.contains) + tags)
            for tag in all { stated.insert(tag) }
        }
        return tags
    }

    // MARK: - Fields of later versions

    /// The fields that the core does not recognize, of all that states any about the photo, the newest first (RECORDS-4.2).
    var unrecognized: [JSONObject] {
        let all =
            (records + versions).map { (time: $0.record.changed, fields: $0.unrecognized) }
            + changes.map { (time: Optional($0.entry.changed), fields: $0.entry.state.unrecognized) }
        return all.filter { !$0.fields.entries.isEmpty }.sorted { $0.time.isLater(than: $1.time) }.map(\.fields)
    }
}
