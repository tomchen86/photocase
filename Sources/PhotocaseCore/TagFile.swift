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
        guard Self.isTime(text) else { throw UnexpectedContent() }
        return try Date(text, strategy: .iso8601).atMillisecond
    }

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
    private var baseline: JSONObject?
    private var dirty = false

    init() {}

    init(json: JSONObject) throws {
        guard case .array(let values) = json["records"] else { throw UnexpectedContent() }
        baseline = json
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

    private var object: JSONObject {
        var result = extras
        result["records"] = .array(names.compactMap { entries[$0]?.json })
        return result
    }

    mutating func writeIfChanged(in library: Library, folder: String) throws {
        guard dirty else { return }
        let path = Self.path(in: folder)
        let file = try library.metadataURL(path)
        try coordinatedWrite(to: file) { target in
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
                self = merged
            }
            let result = object
            try Data(JSONValue.object(result).text.utf8).write(to: target, options: .atomic)
            baseline = result
            dirty = false
        }
    }
}
