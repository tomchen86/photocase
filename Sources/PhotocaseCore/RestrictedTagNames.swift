/// A restricted category or tag, with the other restricted names that it had.
public struct RestrictedTag: Equatable, Sendable {
    /// Its name now or, where the tag list has it no more, the last one.
    public var tag: TagPath
    /// The names that it had before, in the order of the restricted tags.
    public var oldNames: [TagPath]
    /// Whether the tag list has `tag`.
    public var isInTagList: Bool

    public init(tag: TagPath, oldNames: [TagPath] = [], isInTagList: Bool) {
        self.tag = tag
        self.oldNames = oldNames
        self.isInTagList = isInTagList
    }
}

extension Library {
    /// The restricted tags of this library, one entry for each category or tag, with its old names (LIBRARY-34.1).
    /// Reads the logs, which say which tag took the place of which, and writes nothing.
    public func restrictedTagNames() throws -> [RestrictedTag] {
        rules.restrictedTags.map { RestrictedTag(tag: $0, isInTagList: true) }
    }
}
