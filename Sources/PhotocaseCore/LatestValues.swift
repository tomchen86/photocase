import Foundation

// The title, the description, the rating, and the source of a photo, and what a person has said of it, each as its last change
// left it (RECORDS-61.1). `ValueHistory.way` alone says from where a record has such a value, by the three steps in the Purpose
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

    /// "The newest of all that the library holds for the photo, each `before` included, but without undone changes, undos, and
    /// records with the time of one of these."
    private var newestThatCounts: RecordValues? {
        var newest: (time: Date?, values: RecordValues)?
        func add(_ values: RecordValues, at time: Date?) {
            if newest.map({ time.isLater(than: $0.time) }) ?? true { newest = (time, values) }
        }
        for record in records.map(\.record) where !isGone(at: record.changed) { add(record.values, at: record.changed) }
        for change in all where counts(change) { add(change.entry.after, at: change.entry.changed) }
        for entry in all.map(\.entry) where !isGone(at: entry.state.since) { add(entry.before, at: entry.state.since) }
        return newest?.values
    }

    /// Whether no line gave an answer that an undone change had given before: a device can have only found it, and its log may
    /// not have come yet. In doubt, the photo is hidden.
    private func isInDoubt(_ answer: Origin<Bool>) -> Bool {
        if case .line = answer.place { return false }
        return all.contains {
            undone.contains($0.line) && $0.entry.after.isNotRestricted
                && !Optional($0.entry.changed).isLater(than: answer.time)
        }
    }
}

/// From where a record has a value.
private struct Origin<Value> {
    enum Place: Equatable {
        /// Another program wrote it into the record, or the photo carries it.
        case record
        /// The same of the `before` of a line, by the number of this among those about the photo.
        case before(Int)
        /// The line that gave it.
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
    /// A record, or the `before` of a line: its value, the time that it states, and before which line the way goes on from
    /// there. So each step goes to an earlier line, whatever another program has written.
    private struct Point {
        var value: Value
        var time: Date?
        var place = Origin<Value>.Place.record
        var end = Int.max
    }

    /// From where a record has its value: from a line that gave it its time, or from nothing that a line says.
    private enum Source {
        case line(Int)
        case itself(Origin<Value>)
    }

    private struct Question: Hashable {
        let line: Int
        let value: Value
    }

    let history: PhotoHistory
    let read: (RecordValues) -> Value
    /// What `merged` has found.
    private var answers: [Question: Source?] = [:]
    private var lines: [PhotoHistory.Change] { history.all }

    init(_ history: PhotoHistory, _ read: @escaping (RecordValues) -> Value) {
        (self.history, self.read) = (history, read)
    }

    private func after(_ line: Int) -> Value { read(lines[line].entry.after) }
    private func before(_ line: Int) -> Point {
        let entry = lines[line].entry
        return Point(value: read(entry.before), time: entry.state.since, place: .before(line), end: line)
    }
    private func isChanged(by line: Int) -> Bool { read(lines[line].entry.before) != after(line) }

    private func origin(_ value: Value, _ time: Date?, _ place: Origin<Value>.Place) -> Origin<Value> {
        Origin(value: value, isEmpty: value == read(RecordValues()), time: time, place: place)
    }
    private func left(by line: Int) -> Origin<Value> { origin(after(line), lines[line].entry.changed, .line(line)) }
    private var nowhere: Origin<Value> { origin(read(RecordValues()), nil, .nowhere) }

    // MARK: - From where a record has the value

    /// "The core goes back, line by line, to where a record has such a value from." With `then`, it goes as far back as the
    /// lines until that time can lead. `undos` are the lines on the way that go back to another one.
    private mutating func way(from start: Source, asOf then: Date? = nil) -> (origin: Origin<Value>, undos: [Int]) {
        var (source, undos) = (start, [Int]())
        while true {
            let line: Int
            switch source {
            case .itself(let origin): return (origin, undos)
            case .line(let number): line = number
            }
            // Step 2.
            guard isChanged(by: line) else {
                source = self.source(of: before(line))
                continue
            }
            guard let root = history.root(of: line) else { return (left(by: line), undos) }
            if root != line { undos.append(line) }
            if isChanged(by: root), !history.isUndone(root, from: line, asOf: then) { return (left(by: root), undos) }
            let old = before(root)
            // What another program wrote during a run, only the line that takes this back can state (RECORDS-42.1).
            if root != line, old.value != after(line), merged(after(line), by: line) == nil {
                return (origin(after(line), old.time, old.place), undos)
            }
            source = self.source(of: old)
        }
    }

    private mutating func source(of point: Point) -> Source {
        let givers = history.lines(at: point.time, before: min(point.end, lines.count))
        // "Of several […] the one that gave it the value, or else […] one whose `after` has it", or else, by step 3, one with
        // whose time a device can have put the record together.
        if let line = givers.first(where: { after($0) == point.value && isChanged(by: $0) }) { return .line(line) }
        if let line = givers.first(where: { after($0) == point.value }) { return .line(line) }
        for line in givers {
            if let source = merged(point.value, by: line) { return source }
        }
        // Step 1, and the end of step 3.
        if case .before(let line) = point.place, lines[line].entry.state.hadNone { return .itself(nowhere) }
        let isCarried = !givers.isEmpty && givers.allSatisfy { lines[$0].entry.state.hasNone }
        return .itself(origin(point.value, isCarried ? nil : point.time, point.place))
    }

    /// From where a record has its value where "a device has put the record together", out of what the library held until the time
    /// that a line gave it, of which not all had come to the device: the core goes on from that line, or the value is that of a
    /// `before` which the device had. Nil where another program wrote it. Of a line that has the value itself, the same of the
    /// record that it gave back in place of what the undone change had found.
    private mutating func merged(_ value: Value, by line: Int) -> Source? {
        let question = Question(line: line, value: value)
        if let answer = answers[question] { return answer }
        // Another program can have written lines that lead to each other.
        answers.updateValue(nil, forKey: question)
        let answer = source(of: value, mergedBy: line)
        answers.updateValue(answer, forKey: question)
        return answer
    }

    private mutating func source(of value: Value, mergedBy line: Int) -> Source? {
        let then = lines[line].entry.changed
        var start = Source.line(line)
        if after(line) == value, let root = history.root(of: line) { start = source(of: before(root)) }
        let (origin, undos) = way(from: start, asOf: then)
        if origin.value == value { return .line(line) }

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
            other != line && after(other) == value && lines[other].entry.changed <= then
                && left(by: other).isLater(than: origin) && !isGone(other)
        }
        if isLeftByAnother { return .line(line) }
        for before in lines.indices.map(before) where before.value == value && before.time.map({ $0 < then }) ?? true {
            if case .itself(let found) = source(of: before), found.isLater(than: origin) { return .itself(found) }
        }
        return nil
    }

    // MARK: - Which one is the latest

    /// "The latest in the list below, by the times that they are from" (RECORDS-61.1).
    mutating func latest(of newest: StoredRecord, isGiven: Bool) -> Origin<Value> {
        // Point 1.
        var latest = nowhere
        if isGiven {
            let point = Point(value: read(newest.record.values), time: newest.record.changed)
            latest = way(from: source(of: point)).origin
        }
        // Point 2.
        let records = (history.records + history.versions + history.recordsOfMoves).filter { !$0.saysNone }
        let points = records.map { Point(value: read($0.record.values), time: $0.record.changed) }
        for point in points + lines.indices.map(before) {
            guard case .itself(let origin) = source(of: point), isGiven || origin.time == nil,
                origin.isLater(than: latest)
            else { continue }
            if history.lines(at: point.time, before: lines.count).isEmpty, origin.isEmpty || isStatedEarlier(origin) {
                continue
            }
            latest = origin
        }
        // Point 3.
        for line in lines.indices where isGiven && history.counts(lines[line]) && isChanged(by: line) {
            let origin = left(by: line)
            if origin.isLater(than: latest) { latest = origin }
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
    func isSameBesideTags(as other: RecordValues) -> Bool {
        title == other.title && description == other.description && rating == other.rating && source == other.source
            && isNotRestricted == other.isNotRestricted
    }
}
