/// Where a category or a tag is in the tag list: the names of its categories, outermost first, then its own name.
public struct TagPath: Hashable, Sendable {
    /// The names, outermost category first. The last one is the category's or the tag's own name.
    public var names: [String]

    public init(names: [String]) {
        self.names = names
    }

    /// Reads a path as the library's files write it, with `|` between the names: `角色|原神|雷電將軍`.
    public init(_ text: String) {
        names = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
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
    var key: [String] { Names.keys(names) }
}

extension [TagPath] {
    var distinct: [TagPath] {
        var seen = Set<[String]>()
        return filter { seen.insert($0.key).inserted }
    }
}
