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

    func date() throws -> Date {
        let text = try stringValue()
        guard
            text.wholeMatch(
                of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}:?[0-9]{2})/) != nil
        else { throw UnexpectedContent() }
        return try Date(text, strategy: .iso8601).atMillisecond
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
    init(data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw UnexpectedContent() }
        self = try JSONValue.parse(text).objectValue()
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
            source: json["source"]?.stringValue() ?? ""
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

    var json: JSONObject {
        JSONObject([
            ("tags", .tags(tags)), ("title", .string(title)), ("description", .string(description)),
            ("rating", .number(String(rating))), ("source", .string(source)),
        ])
    }
}

/// A record travels with its original fields. A winning conflict version replaces the whole record.
struct StoredRecord {
    var record: Record {
        didSet { edited = true }
    }
    private var original = JSONObject()
    private var edited = true

    init(_ record: Record) {
        self.record = record
    }

    init(json: JSONObject) throws {
        let filename = try json.required("filename").stringValue()
        guard PhotoPath.isFilename(filename) else { throw UnexpectedContent() }
        record = try Record(
            filename: filename, size: json["size"]?.integer(), values: RecordValues(json: json),
            changed: json["changed"]?.date())
        original = json
        if case .array(let tags) = json["tags"], tags.count != record.values.tags.count {
            original["tags"] = .tags(record.values.tags)
        }
        edited = false
    }

    var json: JSONValue {
        // Keep omitted fields, offset timestamps and field order of untouched, hand-written records.
        if !edited { return .object(original) }
        var object = original
        object["filename"] = .string(record.filename)
        object["size"] = record.size.map { .number(String($0)) }
        for (key, value) in record.values.json.entries { object[key] = value }
        object["changed"] = record.changed.map { .string($0.timestamp) }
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
    private(set) var names: [String] = []
    private var entries: [String: StoredRecord] = [:]
    private var dirty = false

    init() {}

    init(json: JSONObject) throws {
        guard case .array(let values) = json["records"] else { throw UnexpectedContent() }
        extras = json.removingKeys(["records"])
        for value in values {
            let stored = try StoredRecord(json: value.objectValue())
            let name = stored.record.filename
            guard entries[name] == nil else { throw UnexpectedContent() }
            names.append(name)
            entries[name] = stored
        }
    }

    subscript(_ name: String) -> StoredRecord? {
        get { entries[name] }
        set {
            if entries[name] == nil, newValue != nil { names.append(name) }
            if newValue == nil { names.removeAll { $0 == name } }
            entries[name] = newValue
            dirty = true
        }
    }

    mutating func put(_ record: Record) {
        if var stored = entries[record.filename] {
            stored.record = record
            self[record.filename] = stored
        } else {
            self[record.filename] = StoredRecord(record)
        }
    }

    mutating func merge(_ other: TagFile) {
        for (key, value) in other.extras.entries where extras[key] == nil {
            extras[key] = value
            dirty = true
        }
        for name in other.names {
            guard let candidate = other[name] else { continue }
            if let current = entries[name] {
                guard let time = candidate.record.changed else { continue }
                if let previous = current.record.changed, time <= previous { continue }
            }
            self[name] = candidate
        }
    }

    mutating func writeIfChanged(in library: Library, folder: String) throws {
        guard dirty else { return }
        var object = extras
        object["records"] = .array(names.compactMap { entries[$0]?.json })
        try library.write(.object(object), to: Self.path(in: folder))
        dirty = false
    }
}
