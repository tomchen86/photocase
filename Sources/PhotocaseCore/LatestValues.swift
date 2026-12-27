import Foundation

// The title, the description, the rating, and the source of a photo, and what a person has said of it, each as its last change
// left it (RECORDS-61.1). `ValueHistory.origin` alone says from where a record has such a value, by the three steps in the
// Purpose of `docs/specs/records/spec.md`.

extension PhotoHistory {
    /// What the photo has beside its tags, and whether it has no record by that. `isGiven` says whether a logged change gave the
    /// newest its time. Where none did, and the newest says that there is no record, it only gets what the photo carries
    /// (RECORDS-51.1).
    func latestValues(of newest: StoredRecord, isGiven: Bool) -> (RecordValues, isNone: Bool) {
        func latest<Value: Equatable>(_ read: @escaping (RecordValues) -> Value) -> Origin<Value> {
            ValueHistory(self, read).latest(of: newest, isGiven: isGiven)
        }
        let (title, description, source) = (latest { $0.title }, latest { $0.description }, latest { $0.source })
        let (rating, answer) = (latest { $0.rating }, latest { $0.isNotRestricted })
        let values = RecordValues(
            tags: newest.record.values.tags, title: title.value, description: description.value, rating: rating.value,
            source: source.value, isNotRestricted: answer.value && newestThatCounts?.isNotRestricted == true)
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
        for entry in all.map(\.entry) where !entry.state.hadNone && !isGone(at: entry.state.since) {
            add(entry.before, at: entry.state.since)
        }
        return newest?.values
    }
}

/// From where a record has a value.
private struct Origin<Value> {
    /// In the order in which those of one time count.
    enum Place: Equatable {
        /// Another program wrote it into the record, or the photo carries it.
        case record
        /// The same of the `before` of a line, by the number of this among those about the photo.
        case before(Int)
        /// The line that gave it.
        case line(Int)
        /// The photo had no record.
        case nowhere

        var order: (Int, Int) {
            switch self {
            case .record: (0, 0)
            case .before: (1, 0)
            case .line(let line): (2, line)
            case .nowhere: (3, 0)
            }
        }
    }

    let value: Value
    let isEmpty: Bool
    /// Nil for what the photo carries, and where it had no record.
    let time: Date?
    let place: Place

    var isNowhere: Bool { if case .nowhere = place { true } else { false } }

    /// "Of one time the first counts: what is from another program or from the photo, in the order of this list, then what the
    /// changes left, in the order of RECORDS-18.3, and last an empty value without a time."
    func isLater(than other: Origin) -> Bool {
        if time != other.time { return time.isLater(than: other.time) }
        if time == nil, isEmpty != other.isEmpty { return other.isEmpty }
        return place.order < other.place.order
    }
}

/// One of the values of a photo beside its tags, in all that the library holds for the photo.
private struct ValueHistory<Value: Equatable> {
    let history: PhotoHistory
    let read: (RecordValues) -> Value
    private var lines: [PhotoHistory.Change] { history.all }

    init(_ history: PhotoHistory, _ read: @escaping (RecordValues) -> Value) {
        (self.history, self.read) = (history, read)
    }

    private func before(_ line: Int) -> Value { read(lines[line].entry.before) }
    private func after(_ line: Int) -> Value { read(lines[line].entry.after) }
    private func isChanged(by line: Int) -> Bool { before(line) != after(line) }

    private func origin(_ value: Value, _ time: Date?, _ place: Origin<Value>.Place) -> Origin<Value> {
        Origin(value: value, isEmpty: value == read(RecordValues()), time: time, place: place)
    }

    // MARK: - From where a record has the value

    /// "The core goes back, line by line, to where a record has such a value from. What stands there counts as the value of the
    /// record, with the time from there." The record is one, or the `before` of a line.
    private func origin(of value: Value, at time: Date?, in record: Origin<Value>.Place = .record) -> Origin<Value> {
        var undos: [Int] = []
        return origin(of: value, at: time, in: record, asOf: nil, &undos)
    }

    /// With `then`, it goes as far back as what the lines until that time say can lead. `undos` get the lines on the way that
    /// lead to the change which they undo, or give again.
    private func origin(
        of value: Value, at time: Date?, in record: Origin<Value>.Place, asOf then: Date?, _ undos: inout [Int]
    ) -> Origin<Value> {
        var (value, time, place, end) = (value, time, record, lines.count)
        while let line = line(at: time, with: value, before: end) {
            // 3.
            if after(line) != value, then == nil, !isPutTogether(value, by: line) {
                return origin(value, lines[line].entry.state.hasNone ? nil : time, place)
            }
            // 2.
            var change = line
            if isChanged(by: line) {
                guard let root = history.root(of: line) else { return left(by: line) }
                if root != line { undos.append(line) }
                if isChanged(by: root), !history.isUndone(root, from: line, asOf: then) { return left(by: root) }
                change = root
            }
            (value, time) = (before(change), lines[change].entry.state.since)
            (place, end) = (.before(change), change)
        }
        // 1.
        if case .before(let line) = place, lines[line].entry.state.hadNone {
            return origin(read(RecordValues()), nil, .nowhere)
        }
        return origin(value, time, place)
    }

    private func left(by line: Int) -> Origin<Value> { origin(after(line), lines[line].entry.changed, .line(line)) }

    /// "The line that gave it its time, of several […] the one that gave it the value, or else […] one whose `after` has it", of
    /// those before `end`: each step goes to an earlier line, whatever another program has written.
    private func line(at time: Date?, with value: Value, before end: Int) -> Int? {
        let lines = history.lines(at: time, before: end)
        return lines.first { after($0) == value && isChanged(by: $0) } ?? lines.first { after($0) == value }
            ?? lines.first
    }

    /// Whether "a device has put the record together" that has its time from a line, but another value than this gave it: out of
    /// lines until that time, of which not all had come to the device.
    private func isPutTogether(_ value: Value, by line: Int) -> Bool {
        let then = lines[line].entry.changed
        var undos: [Int] = []
        let origin = origin(of: after(line), at: then, in: .record, asOf: then, &undos)
        return origin.value == value
            || lines.indices.contains { other in
                after(other) == value && isChanged(by: other) && lines[other].entry.changed <= then
                    && left(by: other).isLater(than: origin)
                    && !undos.contains { $0 >= other && lines[$0].root == lines[other].root }
            }
    }

    // MARK: - Which one is the latest

    /// "The latest in the list below, by the times that they are from" (RECORDS-61.1).
    func latest(of newest: StoredRecord, isGiven: Bool) -> Origin<Value> {
        // 1.
        var latest =
            isGiven
            ? origin(of: read(newest.record.values), at: newest.record.changed)
            : origin(read(RecordValues()), nil, .nowhere)
        func add(_ origin: Origin<Value>) { if origin.isLater(than: latest) { latest = origin } }
        // 2.
        func add(_ values: RecordValues, at time: Date?, in record: Origin<Value>.Place = .record) {
            let origin = origin(of: read(values), at: time, in: record)
            // What another one has that it is from, this one has only found.
            guard origin.place == record, isGiven || origin.time == nil else { return }
            if history.lines(at: time, before: lines.count).isEmpty, origin.isEmpty || isStatedEarlier(origin) {
                return
            }
            add(origin)
        }
        for record in history.records + history.versions + history.recordsOfMoves where !record.saysNone {
            add(record.record.values, at: record.record.changed)
        }
        for (number, entry) in lines.lazy.map(\.entry).enumerated() where !entry.state.hadNone {
            add(entry.before, at: entry.state.since, in: .before(number))
        }
        // 3.
        for line in lines.indices where isGiven && history.counts(lines[line]) && isChanged(by: line) {
            add(left(by: line))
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
            return isEarlier && (before(line) == origin.value || after(line) == origin.value)
        }
    }
}

extension RecordValues {
    func isSameBesideTags(as other: RecordValues) -> Bool {
        title == other.title && description == other.description && rating == other.rating && source == other.source
            && isNotRestricted == other.isNotRestricted
    }
}
