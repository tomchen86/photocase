import Foundation

// The title, the description, the rating, and the source of a photo, its heart, and what a person has said of it, each as its last
// change left it (RECORDS-61.1). `ValueHistory.way` alone says from where a record has such a value, by the three steps in the Purpose
// of `docs/specs/records/spec.md`.

extension PhotoHistory {
    /// What the photo has beside its tags, and whether it has no record by that. `isGiven` says whether a logged change gave the
    /// newest its time. Where none did, and the newest says that there is no record, it only gets what the photo carries
    /// (RECORDS-51.1).
    func latestValues(of newest: StoredRecord, isGiven: Bool) -> (RecordValues, isNone: Bool) {
        func latest<Value: Hashable>(_ read: @escaping (RecordValues) -> Value) -> Origin<Value> {
            var history = ValueHistory(self, read)
            return history.latest(of: newest, isGiven: isGiven)
        }
        let (title, description, source) = (latest { $0.title }, latest { $0.description }, latest { $0.source })
        let (rating, answer) = (latest { $0.rating }, latest { $0.isNotRestricted })
        let values = RecordValues(
            tags: newest.record.values.tags, title: title.value, description: description.value, rating: rating.value,
            source: source.value,
            isNotRestricted: answer.value && newestThatCounts?.isNotRestricted == true && !isInDoubt(answer))
        // "Where no change that counts left it one, none of these values is from one".
        let isNowhere =
            title.isNowhere && description.isNowhere && source.isNowhere && rating.isNowhere && answer.isNowhere
        return (values, isNowhere && !(isGiven && all.contains { counts($0) && !$0.entry.state.hasNone }))
    }

    /// When the newest record got one of these values, or nil where nothing says it. An empty value in a record that no logged
    /// change gave its time is none that somebody changed.
    func time<Value: Hashable>(
        of value: KeyPath<RecordValues, Value>, in newest: StoredRecord, isGiven: Bool
    ) -> Date? {
        if value == \RecordValues.isFavorite { return heart?.time }
        guard isGiven else {
            let isEmpty = newest.record.values[keyPath: value] == RecordValues()[keyPath: value]
            return isEmpty ? nil : newest.record.changed
        }
        var history = ValueHistory(self) { $0[keyPath: value] }
        return history.latest(of: newest, isGiven: true).time
    }

    /// Whether the photo has a heart, and when it got it or lost it, or nil where nothing says anything of one (RECORDS-65.1).
    var heart: (value: Bool, time: Date?)? {
        guard let (hearts, newest) = ofHearts else { return nil }
        var history = ValueHistory(hearts) { $0.isFavorite }
        let latest = history.latest(of: newest, isGiven: true)
        return (latest.value, latest.time)
    }

    /// "The newest of all that the library holds for the photo, of one time a record or a `before` first, but without undone
    /// changes, undos, and records with the time of one of these."
    private var newestThatCounts: RecordValues? {
        var newest: (time: Date?, values: RecordValues)?
        func add(_ values: RecordValues, at time: Date?) {
            if newest.map({ time.isLater(than: $0.time) }) ?? true { newest = (time, values) }
        }
        for record in records.map(\.record) where !isGone(at: record.changed) { add(record.values, at: record.changed) }
        for entry in all.map(\.entry) where !isGone(at: entry.state.since) { add(entry.before, at: entry.state.since) }
        for change in all where counts(change) { add(change.entry.after, at: change.entry.changed) }
        return newest?.values
    }

    /// Whether no line gave an answer that an undone change had given before: a device can have only found it, and its log may
    /// not have come yet. In doubt, the photo is hidden.
    private func isInDoubt(_ answer: Origin<Bool>) -> Bool {
        !answer.isOfLine
            && all.contains {
                undone.contains($0.line) && !$0.entry.before.isNotRestricted && $0.entry.after.isNotRestricted
                    && !Optional($0.entry.changed).isLater(than: answer.time)
            }
    }
}

/// A value that the photo's record has, and from where.
private struct Origin<Value> {
    enum Place: Equatable {
        /// Another program wrote it into the record, or the photo carries it.
        case record
        /// The same of the `before` of a line, by the number of this among those about the photo.
        case before(Int)
        /// The line that gave it, or from which the core goes on.
        case line(Int)
        /// The photo had no record.
        case nowhere
    }

    let value: Value
    let isEmpty: Bool
    /// Nil for what the photo carries, and where it had no record.
    let time: Date?
    let place: Place

    var isNowhere: Bool { place == .nowhere }
    var isOfLine: Bool { if case .line = place { true } else { false } }

    /// "Of one time the first counts: what is from another program or from the photo, in the order of this list, then what the
    /// changes left, in the order of RECORDS-18.3, and last an empty value without a time."
    func isLater(than other: Origin) -> Bool {
        if time != other.time { return time.isLater(than: other.time) }
        if time == nil, isEmpty != other.isEmpty { return other.isEmpty }
        return order < other.order
    }
    private var order: Int {
        switch place {
        case .record, .before: -1
        case .line(let line): line
        case .nowhere: .max
        }
    }
}

/// One of the values of a photo beside its tags, in all that the library holds for the photo.
private struct ValueHistory<Value: Hashable> {
    let history: PhotoHistory
    let read: (RecordValues) -> Value
    /// What `merged` has found for a line and a value.
    private var answers: [Int: [Value: Origin<Value>?]] = [:]
    private var lines: [PhotoHistory.Change] { history.all }

    init(_ history: PhotoHistory, _ read: @escaping (RecordValues) -> Value) {
        (self.history, self.read) = (history, read)
    }

    private func origin(_ value: Value, _ time: Date?, _ place: Origin<Value>.Place) -> Origin<Value> {
        Origin(value: value, isEmpty: value == read(RecordValues()), time: time, place: place)
    }
    private func before(_ line: Int) -> Origin<Value> {
        origin(read(lines[line].entry.before), lines[line].entry.state.since, .before(line))
    }
    private func left(by line: Int) -> Origin<Value> { origin(after(line), lines[line].entry.changed, .line(line)) }
    private var nowhere: Origin<Value> { origin(read(RecordValues()), nil, .nowhere) }
    private func after(_ line: Int) -> Value { read(lines[line].entry.after) }
    private func isChanged(by line: Int) -> Bool { read(lines[line].entry.before) != after(line) }

    // MARK: - From where a record has the value

    /// "The core goes back, line by line, to where a record has such a value from." With `then`, it goes as far back as the
    /// lines until that time can lead. `undos` are the lines on the way that go back to another one.
    private mutating func way(
        from start: Origin<Value>, asOf then: Date? = nil
    ) -> (origin: Origin<Value>, undos: [Int]) {
        var (origin, undos) = (start, [Int]())
        while case .line(let line) = origin.place {
            // Step 2.
            guard isChanged(by: line) else {
                origin = source(of: before(line))
                continue
            }
            guard let root = history.root(of: line) else { break }
            if root != line { undos.append(line) }
            if isChanged(by: root), !history.isUndone(root, from: line, asOf: then) { return (left(by: root), undos) }
            let old = before(root)
            // What another program wrote during a run, only the line that takes this back can state (RECORDS-42.1).
            if root != line, old.value != after(line), merged(after(line), by: line) == nil {
                return (self.origin(after(line), old.time, old.place), undos)
            }
            origin = source(of: old)
        }
        return (origin, undos)
    }

    /// Of what a record states: what the line has left from which the core goes on, or the same where no line says more.
    private mutating func source(of stated: Origin<Value>) -> Origin<Value> {
        // Each step goes to an earlier line, whatever another program has written.
        let end = if case .before(let line) = stated.place { line } else { lines.count }
        let givers = history.lines(at: stated.time, before: end)
        // "Of several […] the one that gave it the value, or else […] one whose `after` has it", or else, by step 3, one with
        // whose time a device can have put the record together.
        if let line = givers.first(where: { after($0) == stated.value && isChanged(by: $0) }) { return left(by: line) }
        if let line = givers.first(where: { after($0) == stated.value }) { return left(by: line) }
        for line in givers {
            if let source = merged(stated.value, by: line) { return source }
        }
        // Step 1, and the end of step 3.
        if end < lines.count, lines[end].entry.state.hadNone { return nowhere }
        let isCarried = !givers.isEmpty && givers.allSatisfy { lines[$0].entry.state.hasNone }
        return isCarried ? origin(stated.value, nil, stated.place) : stated
    }

    /// The same where "a device has put the record together", out of what the library held until the time that a line gave it, of
    /// which not all had come to the device: the core goes on from that line, or the value is that of a `before` which the device
    /// had. Nil where another program wrote it. Of a line that has the value itself, the same of the record that it gave back in
    /// place of what the undone change had found.
    private mutating func merged(_ value: Value, by line: Int) -> Origin<Value>? {
        if let answer = answers[line]?[value] { return answer }
        let answer = source(of: value, mergedBy: line)
        answers[line, default: [:]].updateValue(answer, forKey: value)
        return answer
    }

    private mutating func source(of value: Value, mergedBy line: Int) -> Origin<Value>? {
        let then = lines[line].entry.changed
        var start = left(by: line)
        if start.value == value, let root = history.root(of: line) { start = source(of: before(root)) }
        let (origin, undos) = way(from: start, asOf: then)
        if origin.value == value { return left(by: line) }

        /// Whether the device knew that the change of a line was undone. An undo that left no record has left no time either,
        /// where its line had not come (RECORDS-51.1).
        func isGone(_ other: Int) -> Bool {
            undos.contains {
                $0 >= other && lines[$0].root == lines[other].root
                    && (!lines[$0].entry.state.hasNone || history.isOfOneLog($0, line))
            }
        }
        // Where the line of a record had not come, the device took what this had only found for another program's.
        let isLeftByAnother = lines.indices.contains { other in
            other != line && after(other) == value && !lines[other].entry.state.hasNone
                && lines[other].entry.changed <= then && left(by: other).isLater(than: origin) && !isGone(other)
        }
        if isLeftByAnother { return left(by: line) }
        for before in lines.indices.map(before) where before.value == value && before.time.map({ $0 < then }) ?? true {
            let found = source(of: before)
            if !found.isOfLine, found.isLater(than: origin) { return found }
        }
        return nil
    }

    // MARK: - Which one is the latest

    /// "The latest in the list below, by the times that they are from" (RECORDS-61.1).
    mutating func latest(of newest: StoredRecord, isGiven: Bool) -> Origin<Value> {
        // From the first line on, so that each finds the answers for those to which it leads back. Without them, a damaged log with
        // hundreds of lines that do not follow from one another would end the program: it has no room for so many calls at once.
        let finders = Dictionary(grouping: lines.indices) { lines[$0].entry.state.since }
        for line in lines.indices {
            if lines[line].isUndo, isChanged(by: line) { _ = merged(after(line), by: line) }
            for finder in finders[lines[line].entry.changed, default: []] { _ = source(of: before(finder)) }
        }
        func stated(by record: StoredRecord) -> Origin<Value> {
            origin(read(record.record.values), record.record.changed, .record)
        }
        // Point 1.
        var latest = isGiven ? way(from: source(of: stated(by: newest))).origin : nowhere
        // Point 2.
        let records = (history.records + history.versions + history.recordsOfMoves).filter { !$0.saysNone }
        for stated in records.map(stated(by:)) + lines.indices.map(before) {
            let origin = source(of: stated)
            guard !origin.isOfLine, isGiven || origin.time == nil, origin.isLater(than: latest) else { continue }
            if history.lines(at: stated.time, before: lines.count).isEmpty, origin.isEmpty || isStatedEarlier(origin) {
                continue
            }
            latest = origin
        }
        // Point 3.
        for line in lines.indices where isGiven && history.counts(lines[line]) && isChanged(by: line) {
            if left(by: line).isLater(than: latest) { latest = left(by: line) }
        }
        return latest
    }

    /// Whether a line before a record states its value: "a device can have only found it, and its log may not have come yet".
    /// One in a line that does not say how old it is comes right before this line.
    private func isStatedEarlier(_ origin: Origin<Value>) -> Bool {
        lines.indices.contains { line in
            let isEarlier =
                if let time = origin.time {
                    lines[line].entry.changed < time
                } else if case .before(let other) = origin.place {
                    line < other
                } else {
                    false
                }
            return isEarlier && (before(line).value == origin.value || after(line) == origin.value)
        }
    }
}

extension RecordValues {
    /// Whether the two differ at most in their tags and in a heart, which is worked out alone (`PhotoHistory.ofHearts`).
    func isSameBesideTags(as other: RecordValues) -> Bool {
        title == other.title && description == other.description && rating == other.rating && source == other.source
            && isNotRestricted == other.isNotRestricted
    }

    /// Whether the two differ at most in these tags and in a heart.
    func isSame(as other: RecordValues, but tags: [TagPath] = []) -> Bool {
        isSameBesideTags(as: other) && self.tags.without(other.tags + tags).isEmpty
            && other.tags.without(self.tags + tags).isEmpty
    }
}
