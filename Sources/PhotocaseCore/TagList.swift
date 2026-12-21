/// A library's categories and tags, and its pins. Changing a tag list changes no file: `Library.save(_:)` writes it,
/// and a tag list carries what was renamed, moved, merged, and deleted in it, which a save applies once.
/// A path given to name a category or a tag finds it however its names are written (`類型|cosplay` finds
/// `類型|Cosplay`).
public struct TagList: Sendable {
    /// An empty tag list.
    public init() {}

    // MARK: - Reading

    /// Every category, at every depth, in the tag list's order.
    public var categories: [TagPath] {
        []
    }

    /// Every tag, at every depth, in the tag list's order.
    public var tags: [TagPath] {
        []
    }

    /// The pinned categories and tags, in order, each by the names it has in the tag list. Without a list of pins,
    /// the top-level categories.
    public var pins: [TagPath] {
        []
    }

    /// The colour and the icon of a top-level category. Neither for anything else.
    public func style(of category: TagPath) -> CategoryStyle {
        CategoryStyle(color: nil, icon: nil)
    }

    /// Every group of categories and tags that share a name.
    public var sameNameGroups: [[TagListItem]] {
        []
    }

    /// Whether two names count as the same name.
    public static func isSameName(_ one: String, _ other: String) -> Bool {
        false
    }

    // MARK: - Changing

    /// Adds a category to a category, or at the top level when `parent` is nil.
    @discardableResult
    public mutating func addCategory(_ name: String, in parent: TagPath?) throws -> TagListReport {
        TagListReport()
    }

    /// Adds a tag to a category, or at the top level when `parent` is nil.
    @discardableResult
    public mutating func addTag(_ name: String, in parent: TagPath?) throws -> TagListReport {
        TagListReport()
    }

    /// Gives a category or a tag another name.
    @discardableResult
    public mutating func rename(_ item: TagPath, to name: String) throws -> TagListReport {
        TagListReport()
    }

    /// Moves a category or a tag into a category, or to the top level when `parent` is nil.
    @discardableResult
    public mutating func move(_ item: TagPath, to parent: TagPath?) throws -> TagListReport {
        TagListReport()
    }

    /// Merges a tag into another tag, or a category and everything in it into another category. The target keeps its
    /// name, colour, and icon.
    @discardableResult
    public mutating func merge(_ item: TagPath, into target: TagPath) throws -> TagListReport {
        TagListReport()
    }

    /// Deletes a tag, or a category and everything in it.
    @discardableResult
    public mutating func delete(_ item: TagPath) throws -> TagListReport {
        TagListReport()
    }

    /// Replaces the list of pins. An empty list pins nothing. One that is named twice is pinned once.
    public mutating func setPins(_ pins: [TagPath]) throws {
    }

    /// Gives a top-level category a colour and an icon.
    public mutating func setStyle(_ style: CategoryStyle, of category: TagPath) throws {
    }
}

/// A category or a tag in the tag list.
public struct TagListItem: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case category
        case tag
    }

    public var kind: Kind
    public var path: TagPath

    public init(_ kind: Kind, _ path: TagPath) {
        self.kind = kind
        self.path = path
    }
}

/// The colour and the icon of a top-level category, as the names the app gives them, such as `orange` and
/// `person.2.fill`. Nil where the category has none.
public struct CategoryStyle: Equatable, Sendable {
    public var color: String?
    public var icon: String?

    public init(color: String?, icon: String?) {
        self.color = color
        self.icon = icon
    }
}

/// Where one tag went in a change to the tag list.
public struct TagChange: Hashable, Sendable {
    /// The tag's path before the change.
    public var from: TagPath
    /// The tag's path after the change, or nil when the tag was deleted.
    public var to: TagPath?

    public init(from: TagPath, to: TagPath?) {
        self.from = from
        self.to = to
    }
}

/// What a change to the tag list tells its caller.
public struct TagListReport: Equatable, Sendable {
    /// Every other place in the tag list that has the name just added, renamed, or moved.
    public var sameNameElsewhere: [TagListItem]
    /// Each tag whose path changed, so the photos that carry it can follow.
    public var tagChanges: [TagChange]

    public init(sameNameElsewhere: [TagListItem] = [], tagChanges: [TagChange] = []) {
        self.sameNameElsewhere = sameNameElsewhere
        self.tagChanges = tagChanges
    }
}

/// Why the tag list refused a change. A refused change leaves the tag list as it was.
public enum TagListError: Error, Equatable, Sendable {
    /// The name, as it was given, is empty, is only white space, or contains `|`.
    case invalidName(String)
    /// The tag list has no category or tag with this path, as the change named it.
    case notInTagList(TagPath)
    /// This path is a tag, and a tag holds nothing.
    case tagHoldsNothing(TagPath)
    /// A category and a tag with the same parent cannot share a name, and this one already has it.
    case nameTaken(by: TagListItem)
    /// One of the same kind with the same parent already has the name, so no second one was created. `item` is the
    /// one that was being renamed or moved, to merge into `existing`; it is nil when the name was being added.
    case mergeInstead(item: TagPath?, existing: TagPath)
    /// A category cannot be moved into itself or into a category inside it, or merged with itself, with a category
    /// inside it, or with a category it is inside.
    case insideItself
    /// Only a top-level category has a colour and an icon, and this path is a tag or a category inside another.
    case notATopLevelCategory(TagPath)
    /// A tag merges only into a tag, and a category only into a category.
    case differentKinds
}
