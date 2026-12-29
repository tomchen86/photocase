import Foundation

// The newest record of a photo by all that the library holds for it (RECORDS-18.3), with what that says of its tags
// (RECORDS-39.2, RECORDS-55.1, RECORDS-64.1), of its other values (RECORDS-61.1, in `LatestValues.swift`), of its first record
// (RECORDS-51.1), of its heart (RECORDS-65.1), and of fields that the core does not recognize (RECORDS-4.2). What is undone,
// and from where a photo has a tag: the Purpose of `docs/specs/records/spec.md`.
//
// The heart is worked out alone, and all else as if there were none: so it comes out as in a version of the app that does not
// know of hearts, and no heart can take anything from a photo, or bring anything back.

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

extension [StoredRecord] {
    /// The newest by its time, of one time the first.
    var newest: StoredRecord? { reduce(nil) { $1.isNewer(than: $0) ? $1 : $0 } }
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
    /// photo is of one that had this name before, but with `orAlike`, it counts too where that has the size and the time.
    func versions(of photo: StatedPhoto, own: Int?, orAlike: Bool = false) -> [StoredRecord] {
        guard !versions.isEmpty else { return [] }
        let places = [own].compactMap(\.self) + photo.records.filter { $0 != own }
        return places.map { records[$0] }.flatMap { record in
            (versions[record.place] ?? []).filter { version in
                guard let stated = version.stated.photo.flatMap(PhotoIdentifier.init) else {
                    return version.record.size.map { $0 == record.stored.record.size } ?? true
                }
                return version.stated.photo == record.stored.stated.photo || photo.identifier?.isSame(stated) == true
                    || orAlike && photo.stamps.contains { $0.isSame(as: stated.stamp) }
            }
        }
    }

    /// Whether a person has said of a photo that it is not restricted, "by the newest that the library holds for it".
    func isNotRestricted(_ photo: Int) -> Bool {
        newest(
            among: held(for: photo, own: nil).filter { !$0.isOnlyAName }, versions(of: photos[photo], own: nil),
            changedBy: photos[photo])?.record.values.isNotRestricted == true
    }

    /// The newest of the records of a photo, with what the `versions` that gave way to them and the logs say about it. With
    /// `line`, as if this line had been undone, or this undo never made (RECORDS-42.1).
    func newest(
        among records: [StoredRecord], _ versions: [StoredRecord], changedBy photo: StatedPhoto,
        without line: Int? = nil
    ) -> StoredRecord? {
        guard let (found, history, last) = given(among: records, versions, changedBy: photo, without: line) else {
            return nil
        }
        var newest = found
        var (values, isNone) = (newest.record.values, newest.saysNone)
        if !last.isEmpty || isNone {
            if last.isEmpty || !history.isOneAfterTheOther(endingWith: newest) {
                (values, isNone) = history.latestValues(of: newest, isGiven: !last.isEmpty)
            }
            values.tags += history.tags(beside: values.tags, givenBy: last)
            values.tags = history.settled(values.tags, foundBy: last)
        }
        isNone = isNone && values.isNothingButAHeart
        values.favorite = history.heart?.value
        if values != newest.record.values || newest.saysNone != isNone {
            // Always both: beside an answer it says nothing, but that can go again (RECORDS-49.1).
            newest.record.values = values
            newest.saysNone = isNone
        }
        for fields in history.unrecognized { newest.add(fields) }
        return newest
    }

    /// When a value of a photo beside its tags was changed last (RECORDS-61.1), or nil where nothing says it.
    func time<Value: Hashable>(
        of value: KeyPath<RecordValues, Value>, among records: [StoredRecord], _ versions: [StoredRecord],
        changedBy photo: StatedPhoto
    ) -> Date? {
        given(among: records, versions, changedBy: photo).flatMap { newest, history, last in
            history.time(of: value, in: newest, isGiven: !last.isEmpty)
        }
    }

    /// The newest of the records of a photo by its time alone, with all that is known of the photo, and the changes that gave
    /// it this time.
    private func given(
        among records: [StoredRecord], _ versions: [StoredRecord], changedBy photo: StatedPhoto,
        without line: Int? = nil
    ) -> (newest: StoredRecord, history: PhotoHistory, last: [PhotoHistory.Change])? {
        var newest = records.newest
        let history = history(of: photo, records, versions, without: line)
        // Two devices whose clocks are behind can give a record the same time. Then each of the two changes "gave the
        // newest its time", and the record at the photo's place can be from either.
        let time = history.changes.last?.entry.changed
        let isNewer = newest?.record.changed.isLater(than: time) == true
        let last = isNewer ? [] : history.changes.filter { $0.entry.changed == time }
        if let given = last.first(where: { !$0.entry.state.hasNone }) ?? last.first,
            time != newest?.record.changed || newest?.saysNone == true && !given.entry.state.hasNone
        {
            newest = StoredRecord(given.entry, over: newest)
        }
        return newest.map { ($0, history, last) }
    }

    /// What the logs say about a photo, beside what these records of it do.
    func history(
        of photo: StatedPhoto, _ records: [StoredRecord] = [], _ versions: [StoredRecord] = [],
        without line: Int? = nil
    ) -> PhotoHistory {
        // The logs state the changes in the order of the devices and the lines, and so does this order those of one time.
        let all = (photo.moves.isEmpty ? photo.mentions : photo.mentions.filter { !mentions[$0].isMove })
            .map { mentions[$0] }
            .map { (time: lines[$0.line].records[$0.index].changed, line: $0.line, index: $0.index) }
            .sorted { ($0.time, $0.line, $0.index) < ($1.time, $1.line, $1.index) }
            .map {
                PhotoHistory.Change(
                    entry: lines[$0.line].records[$0.index], line: $0.line, root: undos[$0.line]?.change ?? $0.line,
                    isUndoing: undos[$0.line]?.isUndone ?? false)
            }
        let changes = line == nil ? all : all.filter { $0.line != line }
        return PhotoHistory(of: photo, all, changes, records, versions, without: line, in: self)
    }
}

/// What the records and the logs say about a photo, to work out what its newest record holds.
struct PhotoHistory {
    /// An entry of a line about the photo.
    struct Change {
        let entry: LoggedRecord
        /// The number of its line, and that of the change to which this goes back, which is the same where it undoes nothing.
        let line: Int
        let root: Int
        /// Whether that change is undone where no later line goes back to it.
        let isUndoing: Bool
        var isUndo: Bool { line != root }
    }

    /// A move of the photo that a line states, with the record that it had then.
    private struct Move {
        let line: Int
        let root: Int
        let time: Date
        let record: StoredRecord?
    }

    /// What a record, or the `before` of a line, says.
    private struct State {
        let tags: [TagPath]
        let time: Date?
        let isNone: Bool

        static func isNewer(_ one: State, _ other: State) -> Bool {
            one.time.isLater(than: other.time) || one.time == other.time && other.isNone && !one.isNone
        }
    }

    /// In the order of the times that they gave the photo's record (RECORDS-39.2).
    private(set) var all: [Change]
    /// Those that say which tags the photo has: all but the one that is taken back.
    fileprivate var changes: [Change]
    private(set) var records: [StoredRecord]
    /// The records that gave way to one of these where versions of a tag file were joined.
    private(set) var versions: [StoredRecord]
    /// In the order of the changes (RECORDS-35.1).
    private var moves: [Move] = []
    /// The changes that are undone, by the numbers of their lines.
    private(set) var undone: Set<Int> = []
    private let logged: [LoggedChange]

    init(
        of photo: StatedPhoto, _ all: [Change], _ changes: [Change], _ records: [StoredRecord],
        _ versions: [StoredRecord], without line: Int?, in stated: StatedPhotos
    ) {
        (self.all, self.changes, self.records, self.versions) = (all, changes, records, versions)
        logged = stated.lines
        for mention in photo.moves {
            let line = stated.mentions[mention].line
            moves.append(
                Move(
                    line: line, root: stated.undos[line]?.change ?? line, time: stated.lines[line].time,
                    record: stated.move(mention)?.stored))
        }
        guard line != nil || all.contains(where: { $0.isUndo || $0.entry.state.hasNone }) else { return }
        // Of all lines that go back to a change, the last one decides. A run that gives the photo no value gives it no time
        // either, and there the order of the changes says which one that is.
        var isUndone: [Int: Bool] = [:]
        for move in moves { isUndone[move.root] = stated.undos[move.line]?.isUndone ?? false }
        for change in changes { isUndone[change.root] = change.isUndoing }
        undone = Set(isUndone.filter(\.value).keys)
        if let line { undone.insert(line) }
    }

    /// The records that the photo had when a run moved it.
    var recordsOfMoves: [StoredRecord] { moves.compactMap(\.record) }

    // MARK: - What counts, and what gave a record its time

    /// "A change counts where its line is neither undone nor undoes another one."
    func counts(_ change: Change) -> Bool { !change.isUndo && !undone.contains(change.line) }

    /// Whether a record has its time from a line that does not count.
    func isGone(at time: Date?) -> Bool { all[lines(at: time, before: all.count)].contains { !counts($0) } }

    /// The lines before `end` that gave the photo's record this time.
    func lines(at time: Date?, before end: Int) -> Range<Int> {
        guard let time else { return 0..<0 }
        var last = end
        while last > 0, all[last - 1].entry.changed > time { last -= 1 }
        var first = last
        while first > 0, all[first - 1].entry.changed == time { first -= 1 }
        return first..<last
    }

    /// The change to which a line goes back, or nil where the logs do not have it.
    func root(of line: Int) -> Int? {
        all[line].isUndo ? all[..<line].firstIndex { $0.line == all[line].root } : line
    }

    /// Whether a change is undone, or, with `then`, whether a line until then, from `line` on, says so.
    func isUndone(_ change: Int, from line: Int, asOf then: Date?) -> Bool {
        guard let then else { return undone.contains(all[change].line) }
        return all[line...].contains {
            $0.root == all[change].line && $0.isUndoing && $0.entry.changed <= then
        }
    }

    /// Whether one device has logged both lines.
    func isOfOneLog(_ one: Int, _ other: Int) -> Bool {
        logged[all[one].line].device.id == logged[all[other].line].device.id
    }

    /// Whether each line found what the one before it had left, none is undone, and nothing else says anything else. Then the
    /// newest has its values from the last of them, and they are right as they are.
    func isOneAfterTheOther(endingWith newest: StoredRecord) -> Bool {
        guard undone.isEmpty, let first = all.first, let last = all.last, !last.entry.state.hasNone,
            !all.contains(where: \.isUndo)
        else { return false }
        func isStated(_ record: StoredRecord) -> Bool {
            let (values, time) = (record.record.values, record.record.changed)
            return time == first.entry.state.since && values.isSameBesideTags(as: first.entry.before)
                || all[lines(at: time, before: all.count)].contains { values.isSameBesideTags(as: $0.entry.after) }
        }
        return zip(all, all.dropFirst()).allSatisfy {
            $1.entry.state.since == $0.entry.changed && $1.entry.before.isSameBesideTags(as: $0.entry.after)
        } && ([newest] + records + versions + recordsOfMoves).allSatisfy(isStated)
    }

    /// The tags that a record which has its time from one of these changes can have by the logs: those that this one gave it,
    /// and those that lines which go back to another change, and are later than the time in the `before` of the change to which
    /// this one goes back, state after them or in a move. The photo carries any other one. A move whose record has such a time
    /// states what the photo had already.
    private func known(to givers: [Change]) -> [TagPath] {
        givers.flatMap { giver -> [TagPath] in
            let (time, since) = (giver.entry.changed, changes.first { $0.line == giver.root }?.entry.state.since)
            func isLater(_ time: Date) -> Bool { Optional(time).isLater(than: since) }
            let others = changes.filter {
                $0.root != giver.root && isLater($0.entry.changed) && $0.entry.changed <= time
            }
            let moved = moves.filter { $0.root != giver.root && isLater($0.time) }.compactMap(\.record?.record)
                .filter { record in
                    record.changed != time
                        && !changes.contains { $0.entry.changed == record.changed && !counts($0) }
                }
            return giver.entry.after.tags + others.flatMap(\.entry.after.tags) + moved.flatMap(\.values.tags)
        }
    }

    // MARK: - What an undo can take back

    /// Whether what a line did to the photo still stands in its `record`, so that an undo can take it back: all of RECORDS-21.3
    /// but where the photo is.
    func stands(_ line: Int, in record: Record) -> Bool {
        // A line that follows the tag list states each record that the photo has, one that waits for its file too, all alike.
        guard let number = all.lastIndex(where: { $0.line == line }) else { return false }
        let (change, times) = (all[number], Set(all.map { Optional($0.entry.changed) }))
        // What an undo did ends, too, where another line gives the change again.
        guard change.entry.isStill(in: record.values), times.contains(record.changed), !isUndone(line),
            undone.contains(change.root) == change.isUndoing
        else { return false }
        let given = change.entry.after.tags.without(change.entry.before.tags)
        // Two devices can undo the same line. Then each of them gave the photo the tag.
        if let undone = logged[line].undoes, !given.isEmpty,
            all.contains(where: { $0.line != line && logged[$0.line].undoes == undone && !isUndone($0.line) })
        {
            return false
        }
        return !all[(number + 1)...].contains { later in
            counts(later) && later.entry.changesTheSame(as: change.entry)
                // "The photo has the tag from there too."
                || !times.contains(later.entry.state.since) && !later.entry.before.tags.of(given).isEmpty
        }
    }

    /// Whether a line is undone for the photo, which can be an undo itself: the last of all lines that go back to it says so.
    func isUndone(_ line: Int) -> Bool {
        var steps = [logged[line].id: 0]
        var last = 0
        for line in all.map({ logged[$0.line] }) {
            guard let undone = line.undoes.flatMap({ steps[$0] }) else { continue }
            last = undone + 1
            steps[line.id] = last
        }
        return !last.isMultiple(of: 2)
    }

    // MARK: - The tags

    /// Those that devices had read from the photo while nobody had given it a record, the newest first (RECORDS-51.1): of a
    /// record without a time, and what the logs do not explain of one with the time of a change that leaves the photo without
    /// one.
    private var firstTags: [TagPath] {
        let held = (records + versions).map {
            State(tags: $0.record.values.tags, time: $0.record.changed, isNone: $0.saysNone)
        }
        let befores = changes.filter { !$0.isUndo && undone.contains($0.line) }.map {
            State(tags: $0.entry.before.tags, time: $0.entry.state.since, isNone: $0.entry.state.hadNone)
        }
        return (held + befores).sorted(by: State.isNewer).flatMap { state -> [TagPath] in
            guard let time = state.time else { return state.tags }
            let givers = changes.filter { $0.entry.changed == time && $0.entry.state.hasNone }
            return givers.isEmpty ? [] : state.tags.without(known(to: givers))
        }
    }

    /// The tags that the photo keeps beside its `own` ones of the newest, to which `last` gave its time: those that the
    /// logged changes leave (RECORDS-39.2), and those that they would leave without what is undone (RECORDS-55.1).
    func tags(beside own: [TagPath], givenBy last: [Change]) -> [TagPath] {
        // "SHALL keep its tags like those of a record that is older than every change" (RECORDS-51.1).
        let isNone = last.isEmpty || changes.contains { $0.entry.state.hasNone }
        var older = isNone ? firstTags : []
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

    /// From where the photo has a tag: from the line that gave it, by its number among `changes`, or from another program or the
    /// photo, by the time of the record that has it from there.
    private enum TagOrigin: Hashable {
        case line(Int)
        case record(Date?)
    }

    /// The tags of the newest, to which `last` gave its time, without each that one of `last` only found and "that was taken off
    /// wherever the photo had it from", and with each that "was taken off from where the change had found it, but not from
    /// everywhere": "a device can have left it out before it had heard of all" (RECORDS-64.1).
    func settled(_ tags: [TagPath], foundBy last: [Change]) -> [TagPath] {
        // Where each line found the record that the one before it had left, nobody took off what the last one found.
        guard !last.isEmpty,
            zip(changes, changes.dropFirst()).contains(where: { $0.entry.changed != $1.entry.state.since })
        else { return tags }
        var (origins, taken) = ([[String]: Set<TagOrigin>](), [[String]: Set<TagOrigin>]())
        // The origins of the tags that the lines left, by the time that these gave the record.
        var left: [Date: [[String]: TagOrigin]] = [:]
        func origin(of tag: [String], since time: Date?) -> TagOrigin {
            time.flatMap { left[$0]?[tag] } ?? .record(time)
        }
        for (line, entry) in changes.map(\.entry).enumerated() {
            let (before, after) = (Set(entry.before.tags.map(\.key)), Set(entry.after.tags.map(\.key)))
            for tag in before.subtracting(after) {
                taken[tag, default: []].insert(origin(of: tag, since: entry.state.since))
            }
            for tag in after {
                let isGiven = !before.contains(tag)
                let origin = isGiven ? .line(line) : origin(of: tag, since: entry.state.since)
                origins[tag, default: []].insert(origin)
                // "Of several at the one that gave it the value, or else at one whose `after` has it."
                if isGiven || left[entry.changed]?[tag] == nil { left[entry.changed, default: [:]][tag] = origin }
            }
        }
        var settled = tags
        for entry in last.map(\.entry) {
            for tag in entry.after.tags.of(entry.before.tags) {
                let (origins, taken) = (origins[tag.key, default: []], taken[tag.key, default: []])
                guard taken.contains(origin(of: tag.key, since: entry.state.since)) else { continue }
                settled = origins.isSubset(of: taken) ? settled.without([tag]) : settled + [tag].without(settled)
            }
        }
        return settled
    }

    // MARK: - The heart

    /// All that says something of the photo's heart, with this as its only value, and the newest of the records and the changes
    /// among that. Nil where nothing says anything of one (RECORDS-65.1).
    var ofHearts: (history: PhotoHistory, newest: StoredRecord)? {
        func saysOne(_ change: Change) -> Bool {
            change.entry.before.favorite != nil || change.entry.after.favorite != nil
        }
        guard all.contains(where: saysOne) || (records + versions + recordsOfMoves).contains(where: \.saysHeart) else {
            return nil
        }
        let isGiven = all.contains { change in
            let (before, after) = (change.entry.before, change.entry.after)
            return after.favorite != nil && before.isFavorite != after.isFavorite
        }
        /// "WHERE a line has given the photo a heart or taken one away, the core […] SHALL take a record or a `before` to which
        /// only other lines gave its time for one that says nothing of a heart": it can have been carried along unknown. Also
        /// where two devices gave it the same time: it can be from either, and the lines tell which heart is the last.
        func counts(_ time: Date?) -> Bool {
            !isGiven || all[lines(at: time, before: all.count)].allSatisfy(saysOne)
        }
        func ofHearts(_ records: [StoredRecord]) -> [StoredRecord] {
            records.filter { $0.saysHeart && counts($0.record.changed) }.map { record in
                var record = record
                record.saysNone = false
                return record
            }
        }
        func ofHearts(_ changes: [Change]) -> [Change] {
            changes.filter(saysOne).map { change in
                var entry = change.entry
                entry.after.favorite = entry.after.favorite ?? entry.before.favorite
                // Where the `before` says nothing, the photo had none that anything tells of. What it states stays: with the
                // same in its `after`, the line "has only found it".
                let isKnown = entry.before.favorite != nil && counts(entry.state.since)
                if !isKnown { entry.state.since = nil }
                (entry.state.hadNone, entry.state.hasNone) = (!isKnown, false)
                return Change(entry: entry, line: change.line, root: change.root, isUndoing: change.isUndoing)
            }
        }
        var history = self
        (history.all, history.changes) = (ofHearts(all), ofHearts(changes))
        (history.records, history.versions) = (ofHearts(records), ofHearts(versions))
        history.moves = moves.map { move in
            let record = ofHearts([move.record].compactMap(\.self)).first
            return Move(line: move.line, root: move.root, time: move.time, record: record)
        }
        // What a version undoes that does not know of hearts, it undoes without them.
        let isUndone = Dictionary(history.changes.map { ($0.root, $0.isUndoing) }, uniquingKeysWith: { $1 })
        let takenBack = Set(all.map(\.line)).subtracting(changes.map(\.line))
        history.undone = takenBack.union(isUndone.filter(\.value).keys)

        var newest = history.records.newest
        if let last = history.changes.last?.entry, Optional(last.changed).isLater(than: newest?.record.changed) {
            newest = StoredRecord(last, over: nil)
        }
        return (history, newest ?? .empty)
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
