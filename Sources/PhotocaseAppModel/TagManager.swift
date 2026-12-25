import Foundation
import PhotocaseCore

// What a person sees and enters while they arrange the categories and tags (`docs/specs/tag-manager/spec.md`), as
// values.

/// All Tags, or a category that was opened there.
public struct TagPage: Equatable, Sendable {
    public struct Lines: Equatable, Sendable {
        public var title: String
        public var rows: [PlaceRow]

        public init(title: String, rows: [PlaceRow]) {
            self.title = title
            self.rows = rows
        }
    }

    public var title: String
    /// The path of the category that this one is in. Nil at the top.
    public var path: String?
    /// The line that shows the photos of the category. Nil for All Tags.
    public var photos: PlaceRow?
    /// The categories directly in it, each with those in it as `inside`, for the list of a Mac.
    public var categories: Lines
    /// The tags directly in it.
    public var tags: Lines
    /// The line that leads to the names that are used more than once, with how many there are, or nil where there are
    /// none.
    public var sameNames: PlaceRow?
    /// What stands there when there is nothing in it.
    public var emptyText: String?

    public init(
        title: String, path: String? = nil, photos: PlaceRow? = nil, categories: Lines, tags: Lines,
        sameNames: PlaceRow? = nil, emptyText: String? = nil
    ) {
        self.title = title
        self.path = path
        self.photos = photos
        self.categories = categories
        self.tags = tags
        self.sameNames = sameNames
        self.emptyText = emptyText
    }
}

/// The names that are used more than once, with who has them.
public struct SameNames: Equatable, Sendable {
    public struct Group: Equatable, Sendable {
        /// Each with its path as the title, and whether it is a category or a tag as the detail.
        public var rows: [PlaceRow]

        public init(rows: [PlaceRow]) {
            self.rows = rows
        }
    }

    public var title: String
    /// What counts as the same name, and what can be left as it is.
    public var text: String
    public var groups: [Group]
    /// What stands there when there is none.
    public var emptyText: String?

    public init(title: String, text: String, groups: [Group], emptyText: String? = nil) {
        self.title = title
        self.text = text
        self.groups = groups
        self.emptyText = emptyText
    }
}

/// What a person can do with a category or a tag.
public enum TagAction: Hashable, Sendable {
    case showPhotos, addTag, addCategory, pin, unpin
    /// Opens the menu for its colour and its icon (`AppModel.styleMenu`).
    case style
    case rename, move
    /// Merges it into another one of the same name.
    case merge(into: TagPath)
    case delete
}

public struct TagMenuItem: Equatable, Sendable {
    public var action: TagAction
    public var title: String

    public init(action: TagAction, title: String) {
        self.action = action
        self.title = title
    }
}

/// The colours and icons for a category, with those that it has.
public struct StyleMenu: Equatable, Sendable {
    public var style: CategoryStyle
    /// By the name that the tag list keeps, such as `red`.
    public var colors: [SortMenu.Choice<String>]
    /// By the name of the system's symbol, which is also what the tag list keeps.
    public var icons: [String]

    public init(style: CategoryStyle, colors: [SortMenu.Choice<String>], icons: [String]) {
        self.style = style
        self.colors = colors
        self.icons = icons
    }
}

/// What a person enters while they add, rename, or move a category or a tag. A Mac shows the name of one that is renamed as
/// a field in its line.
public struct TagForm: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case addTag, addCategory
        case rename(TagPath)
        case move(TagPath)
    }

    public var kind: Kind
    public var title: String
    /// What a category, or a tag, is for, or how many photos change with one that is renamed or moved.
    public var text: String?
    public var name: String
    /// The category that it goes into. Nil is none.
    public var category: TagPath?
    /// The categories to choose from. Empty where it is renamed.
    public var categories: [SortMenu.Choice<TagPath?>]
    /// Why it cannot be saved like this.
    public var problem: String?
    /// What the button that saves it says.
    public var agree: String
    /// False while it is saved.
    public var canEnter: Bool
    public var canSave: Bool

    public init(
        kind: Kind, title: String, text: String? = nil, name: String = "", category: TagPath? = nil,
        categories: [SortMenu.Choice<TagPath?>] = [], problem: String? = nil, agree: String, canEnter: Bool = true,
        canSave: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.text = text
        self.name = name
        self.category = category
        self.categories = categories
        self.problem = problem
        self.agree = agree
        self.canEnter = canEnter
        self.canSave = canSave
    }
}

extension AppModel {
    /// What All Tags shows at one of `places`, or nil for a place that is none of its pages.
    public func tagPage(at place: Place) -> TagPage? { nil }

    /// What `Place.sameNames` shows.
    public var sameNames: SameNames? { nil }

    /// The menu on a category or a tag, by a right click or a long press, and on the page of a category. Empty for every
    /// other place.
    public func tagMenu(on place: Place) -> [TagMenuItem] { [] }

    /// A person chose a line of `tagMenu`, or pressed its key. `style` is the view's.
    public func perform(_ action: TagAction, on tag: TagPath) {}

    /// Nil for all but a top-level category.
    public func styleMenu(of category: TagPath) -> StyleMenu? { nil }

    public func setStyle(_ style: CategoryStyle, of category: TagPath) {}

    /// The field of `tagForm` has this name now.
    public func enterTag(name: String) {}

    /// A person chose the category in `tagForm`.
    public func enterTag(category: TagPath?) {}

    public func saveTagForm() {}

    public func closeTagForm() {}

    /// Whether a category or a tag that is dragged can go into a category, or out of all of them. A view marks only these.
    public func canDrop(_ tag: TagPath, on category: TagPath?) -> Bool { false }

    /// A category or a tag was dragged onto a category, or out of all of them.
    public func drop(_ tag: TagPath, on category: TagPath?) {}

    /// A pin was dragged before another one, or to the end.
    public func movePin(_ pin: TagPath, before next: TagPath?) {}
}
