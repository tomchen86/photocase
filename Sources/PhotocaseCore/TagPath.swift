/// Where a category or a tag is in the tag list: the names of its categories, outermost first, then its own name.
public struct TagPath: Hashable, Sendable {
    /// The names, outermost category first. The last one is the category's or the tag's own name.
    public var names: [String]

    public init(names: [String]) {
        self.names = names
    }

    /// Reads a path as the library's files write it, with `|` between the names: `角色|原神|雷電將軍`. To Swift, a `|` and
    /// a joining character after it, such as a skin tone, are one character.
    public init(_ text: String) {
        names = text.unicodeScalars.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    }

    /// The path as the library's files write it, with `|` between the names.
    public var text: String {
        names.joined(separator: "|")
    }
}

extension TagPath: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

extension TagPath {
    /// The same for two paths that name one category or tag (TAGS-5.1).
    package var key: [String] { Names.keys(names) }
}

extension [TagPath] {
    package var distinct: [TagPath] {
        var seen = Set<[String]>()
        return filter { seen.insert($0.key).inserted }
    }

    /// Those that name none of `others`.
    package func without(_ others: [TagPath]) -> [TagPath] {
        if isEmpty { return [] }
        let others = TagSet(others)
        return filter { !others.contains($0) }
    }
}

/// Categories and tags, such as the restricted ones, by their names.
package struct TagSet: Sendable {
    private var keys: Set<[String]>

    package init(_ tags: [TagPath]) {
        keys = Set(tags.map(\.key))
    }

    mutating func insert(_ tag: TagPath) {
        keys.insert(tag.key)
    }

    mutating func remove(_ tag: TagPath) {
        keys.remove(tag.key)
    }

    /// Whether a path is one of them.
    package func contains(_ tag: TagPath) -> Bool {
        keys.contains(tag.key)
    }

    /// Whether a path is inside one of them.
    package func holds(_ tag: TagPath) -> Bool {
        let key = tag.key
        return key.indices.dropFirst().contains { keys.contains(Array(key[..<$0])) }
    }

    /// Whether a path is one of them or inside one: with the restricted tags, whether it is restricted.
    package func covers(_ tag: TagPath) -> Bool {
        let key = tag.key
        return key.indices.contains { keys.contains(Array(key[...$0])) }
    }
}
