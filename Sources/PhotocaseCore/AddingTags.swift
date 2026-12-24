// Adding tags by their whole paths (`docs/specs/organize/spec.md`).

extension TagList {
    /// Adds tags, with each category on their paths that is missing, and reports every other place that has the name
    /// of one of them or of a category that was added. Throws `AddingTagsError`, and adds nothing, where one of them
    /// cannot be added.
    @discardableResult
    public mutating func addTags(_ tags: [TagPath]) throws -> TagListReport {
        TagListReport()
    }
}

/// Why no tag was added: every one that cannot be, in the order in which they were given.
public struct AddingTagsError: Error, Equatable, Sendable {
    public var refused: [RefusedTag]

    public init(refused: [RefusedTag]) {
        self.refused = refused
    }
}

/// A tag that cannot be added, and why.
public struct RefusedTag: Equatable, Sendable {
    public var tag: TagPath
    public var reason: TagListError

    public init(tag: TagPath, reason: TagListError) {
        self.tag = tag
        self.reason = reason
    }
}
