// Adding tags by their whole paths (`docs/specs/organize/spec.md`).

extension TagList {
    /// Adds tags, with each category on their paths that is missing, and reports every other place that has the name
    /// of one of them or of a category that was added. Throws `AddingTagsError`, and adds nothing, where one of them
    /// cannot be added.
    @discardableResult
    public mutating func addTags(_ tags: [TagPath]) throws -> TagListReport {
        var list = self
        var (added, refused): ([TagListItem], [RefusedTag]) = ([], [])
        for tag in tags {
            // The next one cannot collide with a category that only a refused one needed.
            var next = list
            do {
                added += try next.addWithCategories(tag)
                list = next
            } catch let reason as TagListError {
                refused.append(RefusedTag(tag: tag, reason: reason))
            }
        }
        guard refused.isEmpty else { throw AddingTagsError(refused: refused) }
        self = list
        var seen = Set<TagListItem>()
        let others = added.flatMap { sameName(as: $0.path.names.last ?? "", except: $0) }
        return TagListReport(sameNameElsewhere: others.filter { seen.insert($0).inserted })
    }

    /// Adds one tag, and returns it after the categories that were missing above it.
    private mutating func addWithCategories(_ tag: TagPath) throws -> [TagListItem] {
        let names = try tag.names.map(Names.valid)
        var above: [String] = []
        var added: [TagListItem] = []
        for (index, name) in names.enumerated() {
            let kind: TagListItem.Kind = index == names.count - 1 ? .tag : .category
            if kind == .category, case .category(let known)? = find(TagPath(names: above + [name])) {
                above = self.names(ofCategory: known)
                continue
            }
            _ = try add(kind, name, in: above.isEmpty ? nil : TagPath(names: above))
            above.append(name)
            added.append(TagListItem(kind, TagPath(names: above)))
        }
        return added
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
