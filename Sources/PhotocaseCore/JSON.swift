/// A JSON value as a library's files hold it. Objects keep their keys in the order the file has them, and numbers
/// keep the text they were written with, so a field the core does not recognize is written back as it was read.
enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(String)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)
}

/// A JSON object whose keys keep their order.
struct JSONObject: Equatable, Sendable {
    private(set) var entries: [(key: String, value: JSONValue)] = []

    init() {}

    /// Where a key comes twice, the last value counts, in the first one's place.
    init(_ entries: [(key: String, value: JSONValue)]) {
        // An update reads millions of objects with a few keys, which are faster compared than hashed. A file from
        // elsewhere can have a hundred thousand.
        let isEachOnce =
            entries.count > 16
            ? Set(entries.lazy.map(\.key)).count == entries.count
            : entries.indices.allSatisfy { index in !entries[..<index].contains { $0.key == entries[index].key } }
        guard !isEachOnce else {
            self.entries = entries
            return
        }
        var places: [String: Int] = [:]
        for entry in entries {
            if let place = places[entry.key] {
                self.entries[place].value = entry.value
            } else {
                places[entry.key] = self.entries.count
                self.entries.append(entry)
            }
        }
    }

    /// Whether the two hold the same, in whatever order: another program can write the fields in its own. Each value is
    /// compared once, however many objects are in each other.
    static func == (lhs: JSONObject, rhs: JSONObject) -> Bool {
        guard lhs.entries.count == rhs.entries.count else { return false }
        for (index, (one, other)) in zip(lhs.entries, rhs.entries).enumerated() {
            guard one.key == other.key else {
                let rest = Dictionary(uniqueKeysWithValues: rhs.entries[index...].map { ($0.key, $0.value) })
                return lhs.entries[index...].allSatisfy { rest[$0.key] == $0.value }
            }
            if one.value != other.value { return false }
        }
        return true
    }

    var keys: [String] { entries.map(\.key) }

    /// The value of a key. Setting nil removes the key; setting a new key adds it at the end.
    subscript(key: String) -> JSONValue? {
        get { entries.first { $0.key == key }?.value }
        set {
            if let index = entries.firstIndex(where: { $0.key == key }) {
                if let newValue {
                    entries[index].value = newValue
                } else {
                    entries.remove(at: index)
                }
            } else if let newValue {
                entries.append((key, newValue))
            }
        }
    }

    /// Adds what another object has under keys that this one lacks. Returns whether that is anything.
    @discardableResult
    mutating func addMissing(from other: JSONObject) -> Bool {
        let missing = other.entries.filter { self[$0.key] == nil }
        entries += missing
        return !missing.isEmpty
    }

    /// The entries whose keys are not among `known`, in order.
    func removingKeys(_ known: Set<String>) -> JSONObject {
        JSONObject(entries.filter { !known.contains($0.key) })
    }
}

// MARK: - Reading

struct JSONSyntaxError: Error {}

extension JSONValue {
    /// How many arrays and objects can be in each other. Each takes room on the stack.
    static let nestingLimit = 512

    /// Parses one JSON text (RFC 8259). Throws `JSONSyntaxError` for anything else, and where more than `nestingLimit`
    /// arrays and objects are in each other.
    static func parse(_ text: String, nestingLimit: Int = nestingLimit) throws -> JSONValue {
        var parser = JSONParser(Array(text.utf8), nestingLimit: nestingLimit)
        parser.skipWhitespace()
        let value = try parser.parseValue(depth: 0)
        parser.skipWhitespace()
        guard parser.isAtEnd else { throw JSONSyntaxError() }
        return value
    }
}

private struct JSONParser {
    let bytes: [UInt8]
    let nestingLimit: Int
    var index = 0

    init(_ bytes: [UInt8], nestingLimit: Int) {
        self.bytes = bytes
        self.nestingLimit = nestingLimit
    }

    var isAtEnd: Bool { index >= bytes.count }

    mutating func skipWhitespace() {
        while index < bytes.count {
            switch bytes[index] {
            case 0x20, 0x09, 0x0A, 0x0D: index += 1
            default: return
            }
        }
    }

    mutating func expect(_ byte: UInt8) throws {
        guard index < bytes.count, bytes[index] == byte else { throw JSONSyntaxError() }
        index += 1
    }

    mutating func expectWord(_ word: String) throws {
        for byte in word.utf8 {
            try expect(byte)
        }
    }

    mutating func parseValue(depth: Int) throws -> JSONValue {
        guard index < bytes.count else { throw JSONSyntaxError() }
        switch bytes[index] {
        case UInt8(ascii: "{"): return .object(try parseObject(depth: depth))
        case UInt8(ascii: "["): return .array(try parseArray(depth: depth))
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "t"):
            try expectWord("true")
            return .bool(true)
        case UInt8(ascii: "f"):
            try expectWord("false")
            return .bool(false)
        case UInt8(ascii: "n"):
            try expectWord("null")
            return .null
        default: return .number(try parseNumber())
        }
    }

    mutating func parseObject(depth: Int) throws -> JSONObject {
        guard depth < nestingLimit else { throw JSONSyntaxError() }
        try expect(UInt8(ascii: "{"))
        var entries: [(key: String, value: JSONValue)] = []
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
            index += 1
            return JSONObject()
        }
        while true {
            skipWhitespace()
            let key = try parseString()
            skipWhitespace()
            try expect(UInt8(ascii: ":"))
            skipWhitespace()
            entries.append((key, try parseValue(depth: depth + 1)))
            skipWhitespace()
            guard index < bytes.count else { throw JSONSyntaxError() }
            if bytes[index] == UInt8(ascii: ",") {
                index += 1
            } else {
                try expect(UInt8(ascii: "}"))
                return JSONObject(entries)
            }
        }
    }

    mutating func parseArray(depth: Int) throws -> [JSONValue] {
        guard depth < nestingLimit else { throw JSONSyntaxError() }
        try expect(UInt8(ascii: "["))
        var array: [JSONValue] = []
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
            index += 1
            return array
        }
        while true {
            skipWhitespace()
            array.append(try parseValue(depth: depth + 1))
            skipWhitespace()
            guard index < bytes.count else { throw JSONSyntaxError() }
            if bytes[index] == UInt8(ascii: ",") {
                index += 1
            } else {
                try expect(UInt8(ascii: "]"))
                return array
            }
        }
    }

    mutating func parseHex4() throws -> UInt32 {
        guard index + 4 <= bytes.count else { throw JSONSyntaxError() }
        var value: UInt32 = 0
        for _ in 0..<4 {
            let byte = bytes[index]
            let digit: UInt8
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = byte - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = byte - UInt8(ascii: "a") + 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = byte - UInt8(ascii: "A") + 10
            default: throw JSONSyntaxError()
            }
            value = value * 16 + UInt32(digit)
            index += 1
        }
        return value
    }

    mutating func parseString() throws -> String {
        try expect(UInt8(ascii: "\""))
        // Most strings are written as they are, and an update reads millions of them.
        let start = index
        while index < bytes.count, bytes[index] >= 0x20, bytes[index] != UInt8(ascii: "\""),
            bytes[index] != UInt8(ascii: "\\")
        {
            index += 1
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "\"") {
            index += 1
            guard let string = String(validating: bytes[start..<index - 1], as: UTF8.self) else {
                throw JSONSyntaxError()
            }
            return string
        }
        var utf8 = Array(bytes[start..<index])
        while true {
            guard index < bytes.count else { throw JSONSyntaxError() }
            let byte = bytes[index]
            index += 1
            switch byte {
            case UInt8(ascii: "\""):
                guard let string = String(validating: utf8, as: UTF8.self) else { throw JSONSyntaxError() }
                return string
            case UInt8(ascii: "\\"):
                guard index < bytes.count else { throw JSONSyntaxError() }
                let escaped = bytes[index]
                index += 1
                switch escaped {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): utf8.append(escaped)
                case UInt8(ascii: "b"): utf8.append(0x08)
                case UInt8(ascii: "f"): utf8.append(0x0C)
                case UInt8(ascii: "n"): utf8.append(0x0A)
                case UInt8(ascii: "r"): utf8.append(0x0D)
                case UInt8(ascii: "t"): utf8.append(0x09)
                case UInt8(ascii: "u"):
                    var scalar = try parseHex4()
                    if (0xD800...0xDBFF).contains(scalar) {
                        try expect(UInt8(ascii: "\\"))
                        try expect(UInt8(ascii: "u"))
                        let low = try parseHex4()
                        guard (0xDC00...0xDFFF).contains(low) else { throw JSONSyntaxError() }
                        scalar = 0x10000 + ((scalar - 0xD800) << 10) + (low - 0xDC00)
                    }
                    guard let unicode = Unicode.Scalar(scalar) else { throw JSONSyntaxError() }
                    utf8.append(contentsOf: String(Character(unicode)).utf8)
                default: throw JSONSyntaxError()
                }
            default:
                guard byte >= 0x20 else { throw JSONSyntaxError() }
                utf8.append(byte)
            }
        }
    }

    mutating func parseNumber() throws -> String {
        let start = index
        func digits() -> Int {
            let before = index
            while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) {
                index += 1
            }
            return index - before
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") {
            index += 1
        }
        guard index < bytes.count else { throw JSONSyntaxError() }
        if bytes[index] == UInt8(ascii: "0") {
            index += 1
        } else if digits() == 0 {
            throw JSONSyntaxError()
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            index += 1
            guard digits() > 0 else { throw JSONSyntaxError() }
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
            index += 1
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") {
                index += 1
            }
            guard digits() > 0 else { throw JSONSyntaxError() }
        }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }
}

// MARK: - Writing

extension JSONValue {
    /// The value as JSON text, indented by two spaces, ending with a line break.
    var text: String {
        var out = ""
        write(to: &out, indent: "")
        out += "\n"
        return out
    }

    /// One complete JSON Lines entry, including its terminating newline.
    var line: String {
        var out = ""
        write(to: &out, indent: nil)
        return out + "\n"
    }

    private func write(to out: inout String, indent: String?) {
        switch self {
        case .null: out += "null"
        case .bool(let value): out += value ? "true" : "false"
        case .number(let literal): out += literal
        case .string(let string): JSONValue.writeString(string, to: &out)
        case .array(let values):
            guard !values.isEmpty else {
                out += "[]"
                return
            }
            let inner = indent.map { $0 + "  " }
            out += indent == nil ? "[" : "[\n"
            for (offset, value) in values.enumerated() {
                out += inner ?? ""
                value.write(to: &out, indent: inner)
                if offset + 1 < values.count { out += "," }
                if indent != nil { out += "\n" }
            }
            out += (indent ?? "") + "]"
        case .object(let object):
            guard !object.entries.isEmpty else {
                out += "{}"
                return
            }
            let inner = indent.map { $0 + "  " }
            out += indent == nil ? "{" : "{\n"
            for (offset, entry) in object.entries.enumerated() {
                out += inner ?? ""
                JSONValue.writeString(entry.key, to: &out)
                out += indent == nil ? ":" : ": "
                entry.value.write(to: &out, indent: inner)
                if offset + 1 < object.entries.count { out += "," }
                if indent != nil { out += "\n" }
            }
            out += (indent ?? "") + "}"
        }
    }

    private static func writeString(_ string: String, to out: inout String) {
        out += "\""
        defer { out += "\"" }
        // Nearly every text is written as it is, and at once: a run writes the tag file of a large folder for each photo.
        if string.utf8.allSatisfy({ $0 >= 0x20 && $0 != 0x22 && $0 != 0x5C }) {
            out += string
            return
        }
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    let hex = String(scalar.value, radix: 16)
                    out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
    }
}
