import Foundation
import Synchronization

/// A text that is compared as the names of tags are (TAGS-5.1), to look for it in others or for others in it.
package struct ComparedText: Sendable {
    /// The scalars of the key of each character. The first of each character has `start` added.
    private let scalars: [UInt32]

    package init(_ text: String) {
        scalars = Self.keys.withLock { $0.scalars(of: text) }
    }

    /// Whether this is the same name as one or more characters of another text that follow each other.
    package func isIn(_ other: ComparedText) -> Bool {
        let others = other.scalars
        guard let first = scalars.first, scalars.count <= others.count else { return false }
        // Where a character starts, both have `start` added.
        for offset in 0...others.count - scalars.count where others[offset] == first {
            if isIn(other, at: offset) { return true }
        }
        return false
    }

    /// Whether another text begins with this one.
    package func begins(_ other: ComparedText) -> Bool {
        !scalars.isEmpty && scalars.count <= other.scalars.count && scalars[0] == other.scalars[0]
            && isIn(other, at: 0)
    }

    /// Whether this is there from one place on, where the first of both is the same.
    private func isIn(_ other: ComparedText, at offset: Int) -> Bool {
        let (others, end) = (other.scalars, offset + scalars.count)
        return (1..<scalars.count).allSatisfy { (others[offset + $0] ^ scalars[$0]) & ~CharacterKeys.start == 0 }
            && (end == others.count || others[end] & CharacterKeys.start != 0)
    }

    /// Whether two names are the same name. Most are not, and differ from the start.
    static func areSame(_ one: String, _ other: String) -> Bool {
        keys.withLock { $0.canBeSame(one, other) } && Names.key(one) == Names.key(other)
    }

    private static let keys = Mutex(CharacterKeys())
}

/// The key of each character, found when it is first needed. One search asks for those of millions of characters, too
/// many to look each up by its name.
private struct CharacterKeys {
    static let start: UInt32 = 1 << 31

    /// In place of the key of a scalar that can be one character with those beside it, or whose key is long.
    private static let special = UInt64.max

    /// By scalar: the first scalar of its key, and from bit 32 on the second one, if any. 0 where it is not known yet.
    private var ofScalars = [UInt64](repeating: 0, count: 0x3_4000)
    private var ofCharacters: [Character: [UInt32]] = [:]

    mutating func scalars(of text: String) -> [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            let key = key(of: scalar)
            if key == Self.special { return scalarsByCharacter(of: text) }
            Self.append(key, to: &result)
        }
        return result
    }

    /// The same for a text in which some characters are several scalars, which takes longer.
    private mutating func scalarsByCharacter(of text: String) -> [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(text.utf8.count)
        var index = text.startIndex
        var key = self.key(at: index, in: text)
        while index < text.endIndex {
            let next = text.unicodeScalars.index(after: index)
            let nextKey = self.key(at: next, in: text)
            if key != Self.special, nextKey != Self.special {
                Self.append(key, to: &result)
                (index, key) = (next, nextKey)
            } else {
                result += self.key(of: text[index])
                index = text.index(after: index)
                key = self.key(at: index, in: text)
            }
        }
        return result
    }

    private static func append(_ key: UInt64, to scalars: inout [UInt32]) {
        scalars.append(UInt32(truncatingIfNeeded: key))
        if key >> 32 != 0 { scalars.append(UInt32(key >> 32)) }
    }

    /// Whether two names have to be looked at closely. Those that differ in a character that stands alone in both do not.
    mutating func canBeSame(_ one: String, _ other: String) -> Bool {
        var (index, otherIndex) = (one.startIndex, other.startIndex)
        while index < one.endIndex, otherIndex < other.endIndex {
            let (key, otherKey) = (key(at: index, in: one), key(at: otherIndex, in: other))
            if key == Self.special || otherKey == Self.special { return true }
            one.unicodeScalars.formIndex(after: &index)
            other.unicodeScalars.formIndex(after: &otherIndex)
            if UInt32(truncatingIfNeeded: key) != UInt32(truncatingIfNeeded: otherKey) {
                return self.key(at: index, in: one) == Self.special
                    || self.key(at: otherIndex, in: other) == Self.special
            }
            if key != otherKey { return true }
        }
        return true
    }

    /// The key of the scalar at an index, and 0 at the end.
    private mutating func key(at index: String.Index, in text: String) -> UInt64 {
        index < text.endIndex ? key(of: text.unicodeScalars[index]) : 0
    }

    private mutating func key(of scalar: Unicode.Scalar) -> UInt64 {
        let index = Int(scalar.value)
        guard index < ofScalars.count else { return Self.special }
        if ofScalars[index] == 0 {
            let character = Character(scalar)
            let isAlwaysAlone = "a\(character)\(character)a".count == 4 && character != "\r"
            let key = Self.findKey(of: character)
            ofScalars[index] =
                isAlwaysAlone && (1...2).contains(key.count)
                ? UInt64(key[0]) | (key.count == 2 ? UInt64(key[1]) << 32 : 0) : Self.special
        }
        return ofScalars[index]
    }

    private mutating func key(of character: Character) -> [UInt32] {
        if let key = ofCharacters[character] { return key }
        let key = Self.findKey(of: character)
        // Scalars can make any number of characters.
        if ofCharacters.count > 20_000 { ofCharacters.removeAll() }
        ofCharacters[character] = key
        return key
    }

    private static func findKey(of character: Character) -> [UInt32] {
        var key = Names.key(String(character)).precomposedStringWithCanonicalMapping.unicodeScalars.map(\.value)
        if !key.isEmpty { key[0] |= start }
        return key
    }
}
