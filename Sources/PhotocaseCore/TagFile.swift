import Foundation

// All comparisons, including undo, are at the precision that survives a round trip through a file.
extension Date {
    var atMillisecond: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 * 1000).rounded() / 1000)
    }

    func following(_ previous: Date?) -> Date {
        let now = atMillisecond
        guard let previous, previous >= now else { return now }
        return previous.addingTimeInterval(0.001).atMillisecond
    }

    var timestamp: String {
        let milliseconds = (timeIntervalSince1970 * 1000).rounded()
        let seconds = floor(milliseconds / 1000)
        let fraction = Int(milliseconds - seconds * 1000)
        let utc = Date(timeIntervalSince1970: seconds).ISO8601Format()
        return utc.dropLast() + String(format: ".%03dZ", fraction)
    }

    /// The whole second that a time is in, since 1970: the one before it, also where time counts backwards.
    var wholeSecond: Int { Int(timeIntervalSince1970.rounded(.down)) }
}

extension Int {
    /// Whole seconds since 1970 as the core writes a time.
    var timestamp: String { Date(timeIntervalSince1970: TimeInterval(self)).timestamp }

    /// The milliseconds since 1970 of a time as the core writes it, `2026-08-14T15:30:05.250Z`. Nil for anything else,
    /// also for a time that is written in another way. The system takes many times as long, and an update reads several
    /// times from every line in the logs.
    init?(timestamp text: some StringProtocol) {
        var bytes = text.utf8.makeIterator()
        func number(_ digits: Int, before end: Unicode.Scalar) -> Int? {
            var value = 0
            for _ in 0..<digits {
                guard let byte = bytes.next(), (0x30...0x39).contains(byte) else { return nil }
                value = value * 10 + Int(byte) - 0x30
            }
            return bytes.next() == UInt8(ascii: end) ? value : nil
        }
        guard let year = number(4, before: "-"), let month = number(2, before: "-"), let day = number(2, before: "T"),
            let hour = number(2, before: ":"), let minute = number(2, before: ":"), let second = number(2, before: "."),
            let milliseconds = number(3, before: "Z"), bytes.next() == nil,
            FileStamp.years.contains(year), let days = LocalTime.days(in: month, of: year), (1...days).contains(day),
            hour < 24, minute < 60, second < 60
        else { return nil }
        // Counted from 1 March of the year 0, so that a leap day is the last day of a year.
        let (month0, year0) = ((month + 9) % 12, month > 2 ? year : year - 1)
        let since0 = 365 * year0 + year0 / 4 - year0 / 100 + year0 / 400 + (153 * month0 + 2) / 5 + day
        self = (((since0 - 719_469) * 24 + hour) * 60 + minute) * 60_000 + second * 1000 + milliseconds
    }
}

extension JSONValue {
    func objectValue() throws -> JSONObject {
        guard case .object(let value) = self else { throw UnexpectedContent() }
        return value
    }

    func integer() throws -> Int {
        guard case .number(let literal) = self, let value = Int(literal), value >= 0 else {
            throw UnexpectedContent()
        }
        return value
    }

    func boolean() throws -> Bool {
        guard case .bool(let value) = self else { throw UnexpectedContent() }
        return value
    }

    func date() throws -> Date {
        let text = try stringValue()
        if let time = Int(timestamp: text) { return Date(timeIntervalSince1970: TimeInterval(time) / 1000) }
        guard Self.isTime(text) else { throw UnexpectedContent() }
        return try Date(text, strategy: .iso8601).atMillisecond
    }

    /// A time cut to whole seconds.
    func wholeSecond() throws -> Date { Date(timeIntervalSince1970: TimeInterval(try date().wholeSecond)) }

    /// Whether a text is written like `2026-12-20T09:00:00Z`, `2026-12-20T09:00:00.123Z` or `2026-12-20T17:00:00+08:00`.
    /// A regular expression takes several times as long, and an update reads the times of every line in the logs.
    private static func isTime(_ text: String) -> Bool {
        var rest = text.utf8[...]
        /// Takes this off the front, where `0` stands for any digit.
        func take(_ form: String) -> Bool {
            let end = rest.index(rest.startIndex, offsetBy: form.utf8.count, limitedBy: rest.endIndex)
            guard let end, zip(rest, form.utf8).allSatisfy({ $1 == 0x30 ? (0x30...0x39).contains($0) : $0 == $1 })
            else { return false }
            rest = rest[end...]
            return true
        }
        guard take("0000-00-00T00:00:00") else { return false }
        if take(".0") { while take("0") {} }
        guard take("Z") || (take("+00") || take("-00")) && (take(":00") || take("00")) else { return false }
        return rest.isEmpty
    }

    func tagPaths() throws -> [TagPath] {
        guard case .array(let array) = self else { throw UnexpectedContent() }
        return try array.map { TagPath(try $0.stringValue()) }
    }

    static func tags(_ tags: [TagPath]) -> JSONValue {
        .array(tags.map { .string($0.text) })
    }
}

extension JSONObject {
    init(data: Data, nestingLimit: Int = JSONValue.nestingLimit) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw UnexpectedContent() }
        self = try JSONValue.parse(text, nestingLimit: nestingLimit).objectValue()
    }

    func required(_ key: String) throws -> JSONValue {
        guard let value = self[key] else { throw UnexpectedContent() }
        return value
    }
}

extension RecordValues {
    init(json: JSONObject) throws {
        try self.init(
            tags: json["tags"]?.tagPaths() ?? [],
            title: json["title"]?.stringValue() ?? "",
            description: json["description"]?.stringValue() ?? "",
            rating: json["rating"]?.integer() ?? 0,
            source: json["source"]?.stringValue() ?? "",
            isNotRestricted: json[Self.notRestricted]?.boolean() ?? false,
            favorite: json[Self.heart]?.boolean()
        )
        try validate()
        tags = tags.distinct
    }

    func validate() throws {
        guard (0...5).contains(rating) else { throw RecordsError.invalidRating(rating) }
        for tag in tags where tag.names.isEmpty || tag.names.contains(where: { (try? Names.valid($0)) == nil }) {
            throw RecordsError.invalidTag(tag)
        }
    }

    /// The field that says that a photo is not restricted. It is there only where a person has said so.
    static let notRestricted = "notRestricted"
    /// The field that says whether the photo has a heart. It is there only where a person has given it one (RECORDS-65.1).
    static let heart = "favorite"

    var json: JSONObject {
        var json = JSONObject([
            ("tags", .tags(tags)), ("title", .string(title)), ("description", .string(description)),
            ("rating", .number(String(rating))), ("source", .string(source)),
        ])
        if isNotRestricted { json[Self.notRestricted] = .bool(true) }
        json[Self.heart] = favorite.map(JSONValue.bool)
        return json
    }
}

extension StatedIdentifier {
    init(json: JSONObject) throws {
        photo = try json["photo"]?.stringValue()
        // The core states none where there are none, and takes a 0 of another program for that.
        copies = try json["copies"]?.integer()
        if copies == 0 { copies = nil }
    }
}

extension Date? {
    /// Whether this time of a last change is the later one. None is before every other time (RECORDS-2.2).
    func isLater(than other: Date?) -> Bool {
        guard let self else { return false }
        return other.map { self > $0 } ?? true
    }
}

/// A record travels with its original fields. A winning conflict version replaces the whole record.
struct StoredRecord: Equatable, Sendable {
    var record: Record {
        didSet { edited = true }
    }
    /// When the photo's file was last modified, in whole seconds since 1970, or nil where the record does not say.
    var modified: Int? {
        didSet { edited = true }
    }
    var stated = StatedIdentifier() {
        didSet { edited = true }
    }
    /// The name that the photo had before the first run that renamed it, or nil where it has that name (RECORDS-40.1).
    var originalFilename: String? {
        didSet { edited = true }
    }
    /// Whether it says that the photo has none (RECORDS-51.1), which one with a value does not, but for a heart
    /// (RECORDS-65.1).
    var saysNone: Bool {
        get { statesNone && record.values.isNothingButAHeart }
        set { (statesNone, edited) = (newValue, true) }
    }
    private var statesNone = false
    /// The fields that the core does not recognize.
    private(set) var unrecognized = JSONObject()
    private var original = JSONObject()
    private var edited = true

    /// The field that says that the photo has no record.
    static let noRecord = "noRecord"
    /// The fields that the core recognizes.
    static let fields: Set<String> = [
        "filename", "size", "modified", "photo", "copies", "originalFilename", "tags", "title", "description",
        "rating", "source", RecordValues.notRestricted, RecordValues.heart, "changed", noRecord,
    ]

    init(_ record: Record) {
        self.record = record
    }

    /// One that states nothing yet.
    static let empty = StoredRecord(Record(filename: "", size: nil, values: RecordValues(), changed: nil))

    /// A record as a logged change made it, over an older one of the photo, without the fields of that one that the core does
    /// not recognize. A change that was logged while the file was missing says no more of the file than the older one did.
    init(_ change: LoggedRecord, over older: StoredRecord?) {
        self = older ?? StoredRecord(Record(filename: "", size: nil, values: RecordValues(), changed: nil))
        for key in unrecognized.keys { original[key] = nil }
        unrecognized = JSONObject()
        add(change.state.unrecognized)
        statesNone = change.state.hasNone
        if change.modified != nil || change.size != nil && change.size != record.size {
            modified = change.modified?.wholeSecond
            stated.copies = change.stated.copies
        }
        record = Record(
            filename: record.filename, size: change.size ?? record.size, values: change.after, changed: change.changed)
        // The observers of the properties do not run here.
        edited = true
    }

    init(json: JSONObject) throws {
        let filename = try json.required("filename").stringValue()
        guard PhotoPath.isFilename(filename) else { throw UnexpectedContent() }
        record = try Record(
            filename: filename, size: json["size"]?.integer(), values: RecordValues(json: json),
            changed: json["changed"]?.date())
        modified = try json["modified"]?.date().wholeSecond
        stated = try StatedIdentifier(json: json)
        originalFilename = try json["originalFilename"]?.stringValue()
        statesNone = try json[Self.noRecord]?.boolean() ?? false
        unrecognized = json.removingKeys(Self.fields)
        original = json
        if case .array(let tags) = json["tags"], tags.count != record.values.tags.count {
            original["tags"] = .tags(record.values.tags)
        }
        edited = false
    }

    /// Whether the two hold the same, however it is written, also in the fields that the core does not recognize.
    static func == (one: StoredRecord, other: StoredRecord) -> Bool {
        one.record == other.record && one.modified == other.modified && one.stated.photo == other.stated.photo
            && one.stated.copies == other.stated.copies && one.originalFilename == other.originalFilename
            && one.saysNone == other.saysNone && one.unrecognized == other.unrecognized
    }

    /// Adds those of these fields that it does not state. The core recognizes none of them.
    mutating func add(_ fields: JSONObject) {
        guard unrecognized.addMissing(from: fields) else { return }
        original.addMissing(from: fields)
        edited = true
    }

    /// Whether it states nothing but the photo's first name. Such a photo has no record in all that asks for one but this
    /// (RECORDS-40.1).
    var isOnlyAName: Bool {
        originalFilename != nil && record.values == RecordValues() && record.changed == nil
            && unrecognized.entries.isEmpty
    }

    /// Whether the photo has none where first records are read (RECORDS-28.4), where the list says what is known of one
    /// (PHOTOLIST-6.4), and where a plan is checked (ORGANIZE-2.1). Everywhere else, one that says so is a record with a time.
    var isNone: Bool { saysNone || isOnlyAName }

    /// Whether it goes before another record of the photo: it changed later, or at the same time, and only the other one says
    /// that there is none (RECORDS-51.1).
    func isNewer(than other: StoredRecord?) -> Bool {
        guard let other else { return true }
        return record.changed.isLater(than: other.record.changed)
            || record.changed == other.record.changed && other.saysNone && !saysNone
    }

    /// Whether it says that the photo has a heart, or that it lost it.
    var saysHeart: Bool { record.values.favorite != nil }

    /// Whether it states which photo it is about. Another program can write "a text that is none".
    var statesPhoto: Bool { stated.photo.flatMap(PhotoIdentifier.init) != nil }

    /// The size and the time that it states of the photo's file, where it states both.
    var stamp: FileStamp? {
        guard let size = record.size, let modified else { return nil }
        return FileStamp(size: size, modified: modified)
    }

    /// That, and those in the identifier that it states.
    var stamps: [FileStamp] {
        [stamp, stated.photo.flatMap(PhotoIdentifier.init)?.stamp].compactMap(\.self)
    }

    var json: JSONValue {
        // Keep omitted fields, offset timestamps and field order of untouched, hand-written records.
        if !edited { return .object(original) }
        var object = original
        object["filename"] = .string(record.filename)
        object["size"] = record.size.map { .number(String($0)) }
        object["modified"] = modified.map { .string($0.timestamp) }
        object["photo"] = stated.photo.map(JSONValue.string)
        object["copies"] = stated.copies.map { .number(String($0)) }
        object["originalFilename"] = originalFilename.map(JSONValue.string)
        for (key, value) in record.values.json.entries { object[key] = value }
        if !record.values.isNotRestricted { object[RecordValues.notRestricted] = nil }
        if record.values.favorite == nil { object[RecordValues.heart] = nil }
        object["changed"] = record.changed.map { .string($0.timestamp) }
        object[Self.noRecord] = saysNone ? .bool(true) : nil
        return .object(object)
    }
}

/// One operation's copy of a folder's file. Lookups use Swift's case-sensitive, canonically equivalent names.
struct TagFile {
    static let name = "_photocase.json"

    static func path(in folder: String) -> String {
        PhotoPath(folder: folder, filename: name).path
    }

    private var extras = JSONObject()
    /// The names of the records in the file's order, or nil where one was taken out.
    private var order: [String?] = []
    private var entries: [String: (index: Int, stored: StoredRecord)] = [:]
    private var baseline: JSONObject?
    private var dirty = false

    /// Whether its records differ from those that were read, or last written.
    var isChanged: Bool { dirty }
    /// Whether it holds no field that the core does not recognize. What it says of its folder goes with that.
    var hasNoField: Bool { extras.keys.allSatisfy { $0 == SetMark.field } }
    /// Whether it holds no record either.
    var isEmpty: Bool { entries.isEmpty && hasNoField }

    init() {}

    init(json: JSONObject) throws {
        guard case .array(let values) = json["records"] else { throw UnexpectedContent() }
        baseline = json
        extras = json.removingKeys(["records"])
        _ = try extras[SetMark.field].map { try SetMark(json: $0.objectValue()) }
        for value in values {
            let stored = try StoredRecord(json: value.objectValue())
            let name = stored.record.filename
            guard entries[name] == nil else { throw UnexpectedContent() }
            entries[name] = (order.count, stored)
            order.append(name)
        }
    }

    /// Whether the file held this when it was read, or written.
    func isRead(from json: JSONObject) -> Bool { baseline == json }

    /// Whether the file held the same when this was read, or written, as when the other one was.
    func isRead(like other: TagFile) -> Bool { baseline == other.baseline }

    var names: [String] { order.compactMap(\.self) }

    /// What it says of its folder (RECORDS-68.1).
    var mark: SetMark? {
        get { try? extras[SetMark.field].map { try SetMark(json: $0.objectValue()) } }
        set {
            extras[SetMark.field] = newValue.map { .object($0.json) }
            dirty = true
        }
    }

    /// The records in the file's order.
    var records: [(name: String, stored: StoredRecord)] {
        order.compactMap { name in name.flatMap { name in entries[name].map { (name, $0.stored) } } }
    }

    subscript(_ name: String) -> StoredRecord? {
        get { entries[name]?.stored }
        set {
            let index = entries[name]?.index
            entries[name] = newValue.map { (index ?? order.count, $0) }
            if index == nil, newValue != nil { order.append(name) }
            if let index, newValue == nil { order[index] = nil }
            dirty = true
        }
    }

    /// Takes in another version of the file (RECORDS-13.1). Returns the record of each photo that gives way to another one,
    /// or that does not take its place.
    @discardableResult
    mutating func merge(_ other: TagFile) -> [(name: String, stored: StoredRecord)] {
        if let mark = other.mark, mark.isNewer(than: self.mark) { self.mark = mark }
        if extras.addMissing(from: other.extras) { dirty = true }
        var outdone: [(name: String, stored: StoredRecord)] = []
        for name in other.names {
            guard var candidate = other[name] else { continue }
            if let current = self[name] {
                guard !candidate.isOnlyAName, current.isOnlyAName || candidate.isNewer(than: current) else {
                    outdone.append((name, candidate))
                    continue
                }
                outdone.append((name, current))
                if candidate.originalFilename == nil,
                    [nil, current.stated.photo].contains(candidate.stated.photo)
                {
                    candidate.originalFilename = current.originalFilename
                }
            }
            self[name] = candidate
        }
        return outdone
    }

    /// What this has and `file` does not: the records, by their names, and, by that of the tag file itself, what it says of its
    /// folder, with the fields that the core does not recognize. Each with what `file` has there.
    func changes(from file: TagFile) -> [(name: String, before: JSONValue?, after: JSONValue?)] {
        let records = names.filter { self[$0] != file[$0] }.map { ($0, file[$0]?.json, self[$0]?.json) }
        return extras == file.extras ? records : records + [(Self.name, .object(file.extras), .object(extras))]
    }

    private var object: JSONObject {
        var result = extras
        result["records"] = .array(records.map(\.stored.json))
        return result
    }

    /// `later` are the names whose records another write is to change. What others change is taken over here, so that write
    /// would no longer find that one of these has changed since it was read (RECORDS-37.1).
    mutating func writeIfChanged(in library: Library, folder: String, before later: Set<String> = []) throws {
        guard dirty else { return }
        let path = Self.path(in: folder)
        try library.write(to: path) { target in
            // Planning may span many folders. Read the current file again under the write claim.
            // Carry over concurrent edits to other records and to fields the core doesn't own.
            let latest: JSONObject?
            if FileManager.default.fileExists(atPath: target.path) {
                let data = try Data(contentsOf: target)
                latest = try Library.parse(path) { try JSONObject(data: data) }
            } else {
                latest = nil
            }
            if latest != baseline {
                guard let latest else { throw LibraryError.concurrentChange(file: path) }
                let old = try baseline.map(Self.init(json:)) ?? TagFile()
                var merged = try Library.parse(path) { try TagFile(json: latest) }
                guard later.allSatisfy({ old[$0]?.json == merged[$0]?.json }) else {
                    throw LibraryError.concurrentChange(file: path)
                }
                for name in names + old.names.filter({ entries[$0] == nil }) {
                    guard old[name]?.json != self[name]?.json else { continue }
                    // Never resolve a concurrent edit to the same record by overwriting it.
                    guard old[name]?.json == merged[name]?.json else {
                        throw LibraryError.concurrentChange(file: path)
                    }
                    merged[name] = self[name]
                }
                for (key, value) in extras.entries where old.extras[key] != value {
                    if merged.extras[key] == old.extras[key] { merged.extras[key] = value }
                }
                // Of what two said of the folder just now, the last counts, as in an update (RECORDS-69.1).
                if let mark, mark != old.mark, mark.isNewer(than: merged.mark) { merged.mark = mark }
                self = merged
            }
            try write(to: target)
        }
    }

    /// Writes it over the file, whatever that holds.
    mutating func write(to file: URL) throws {
        let result = object
        try Data(JSONValue.object(result).text.utf8).write(to: file, options: .atomic)
        baseline = result
        dirty = false
    }
}
