import Foundation
import Synchronization

/// A text to look for in others, compared as the names of tags are (TAGS-5.1).
struct ComparedText: Sendable {
    /// The scalars of the key of each character. The first of each character has `start` added.
    private let scalars: [UInt32]

    init(_ text: String) {
        scalars = Self.scalars(of: text)
    }

    /// Whether this is the same name as one or more characters of a text that follow each other.
    func isIn(_ text: String) -> Bool {
        let others = Self.scalars(of: text)
        let count = scalars.count
        guard count > 0, count <= others.count else { return false }
        return (0...others.count - count).contains { offset in
            (others[offset] ^ scalars[0]) & ~Self.start == 0
                && others[offset] & Self.start != 0
                && (offset + count == others.count || others[offset + count] & Self.start != 0)
                && (1..<count).allSatisfy { (others[offset + $0] ^ scalars[$0]) & ~Self.start == 0 }
        }
    }

    // MARK: - Keys

    private static let start: UInt32 = 1 << 31

    /// In place of the key of a scalar that can be one character with those beside it, or whose key is long.
    private static let special = UInt64.max

    /// The key of each scalar, found when it is first needed: the first scalar of the key, and from bit 32 on the second
    /// one, if any. A search asks for millions of characters at each key that a person types, too many to look each up
    /// by name.
    private static let known = Mutex([UInt64](repeating: 0, count: 0x3_4000))

    private static func scalars(of text: String) -> [UInt32] {
        known.withLock { known in
            var result: [UInt32] = []
            result.reserveCapacity(text.utf8.count)
            for scalar in text.unicodeScalars {
                let index = Int(scalar.value)
                guard index < known.count else { return text.flatMap(key) }
                if known[index] == 0 {
                    known[index] = entry(of: scalar)
                }
                let entry = known[index]
                if entry == special { return text.flatMap(key) }
                result.append(UInt32(truncatingIfNeeded: entry))
                if entry >> 32 != 0 { result.append(UInt32(entry >> 32)) }
            }
            return result
        }
    }

    private static func entry(of scalar: Unicode.Scalar) -> UInt64 {
        let character = Character(scalar)
        let isAlwaysAlone = "a\(character)\(character)a".count == 4 && character != "\r"
        let key = key(of: character)
        guard isAlwaysAlone, (1...2).contains(key.count) else { return special }
        return UInt64(key[0]) | (key.count == 2 ? UInt64(key[1]) << 32 : 0)
    }

    private static func key(of character: Character) -> [UInt32] {
        var key = Names.key(String(character)).precomposedStringWithCanonicalMapping.unicodeScalars.map(\.value)
        if !key.isEmpty { key[0] |= start }
        return key
    }
}
