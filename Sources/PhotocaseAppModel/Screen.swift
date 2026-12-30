import Foundation
import PhotocaseCore

// What is on the screen, as values. The views draw these and decide nothing (ADR-0013).

/// A library in the app's list.
public struct LibraryEntry: Identifiable, Equatable, Sendable {
    public var id: UUID
    /// The name of the library's folder.
    public var name: String
    /// The folder above it, where another library in the list has the same name.
    public var detail: String?
    public var isOpen: Bool
    /// Whether the app could not open it the last time it tried.
    public var isMissing: Bool

    public init(id: UUID, name: String, detail: String? = nil, isOpen: Bool, isMissing: Bool) {
        self.id = id
        self.name = name
        self.detail = detail
        self.isOpen = isOpen
        self.isMissing = isMissing
    }
}

/// What the main part of the window shows.
public enum MainArea: Equatable, Sendable {
    /// The app has no library.
    case noLibrary
    /// A library is open and nothing of it can be shown yet, with what the app is doing. Empty while `activity` says it.
    case reading(String)
    /// The library that was chosen cannot be opened, with the reason, which names it.
    case unavailable(String)
    /// `AppModel.grid`.
    case photos
    /// All Tags or one of its pages: `AppModel.tagPage`, or `AppModel.sameNames`.
    case allTags
}

/// Where a person looks.
public enum Place: Hashable, Sendable {
    case allPhotos, unfiled, untagged, allTags
    /// The photos with a heart (BROWSE-57.1).
    case favorites
    /// What is in a category, to arrange it: a page of All Tags.
    case category(TagPath)
    /// The names that are used more than once: a page of All Tags.
    case sameNames
    /// The photos of a category, or of a tag.
    case tag(TagPath)
    /// A folder, by its path in the library.
    case folder(String)

    /// Whether it is All Tags or a page of that, which has lines and no photos.
    public var isOfAllTags: Bool { self == .allTags || isBesideCategories }

    /// Whether a Mac shows it beside the list of all categories, where one takes the place of the other.
    public var isBesideCategories: Bool {
        switch self {
        case .category, .sameNames: true
        case .allPhotos, .unfiled, .untagged, .allTags, .favorites, .tag, .folder: false
        }
    }

    /// The category or the tag that a place is about, whether its photos are shown or what is in it.
    public var item: TagPath? {
        switch self {
        case .tag(let item), .category(let item): item
        case .allPhotos, .unfiled, .untagged, .allTags, .favorites, .sameNames, .folder: nil
        }
    }
}

/// The tabs of a narrow window (BROWSE-60.1).
public enum AppTab: Hashable, Sendable, CaseIterable {
    case library, collections, search

    public var title: String {
        switch self {
        case .library: text("圖庫")
        case .collections: text("選集")
        case .search: text("搜尋")
        }
    }
}

/// A line that leads to a place: in the sidebar, among all tags, and above the photos of a folder or a category. On the
/// page of `選集` it is a card.
public struct PlaceRow: Equatable, Sendable, Identifiable {
    public var place: Place
    public var title: String
    /// What tells it from another of the same name.
    public var detail: String?
    /// The number of photos there. Nil for all tags.
    public var count: Int?
    /// The name of the system's symbol beside it.
    public var symbol: String
    /// The name of its colour, as `CategoryStyle.color` has it.
    public var color: String?
    /// What the pointer on it, and assistive technology, tell.
    public var help: String
    /// Where else its name is used, for the mark that a Mac shows beside a tag in All Tags. Nil where it is nowhere else.
    public var namesakes: String?
    /// The newest photo there, for a line above the photos, and for a card.
    public var cover: PhotoItem?
    /// What stands under the name on a card, such as `1,204` or `12 個標籤`. Nil for a line.
    public var cardText: String?
    /// Whether a card has its symbol over the picture. A folder and a tag need none.
    public var hasMark = false
    public var inside: [PlaceRow]

    public var id: Place { place }

    public init(
        place: Place, title: String, detail: String? = nil, count: Int?, symbol: String, color: String? = nil,
        help: String, namesakes: String? = nil, cover: PhotoItem? = nil, inside: [PlaceRow] = []
    ) {
        self.place = place
        self.title = title
        self.detail = detail
        self.count = count
        self.symbol = symbol
        self.color = color
        self.help = help
        self.namesakes = namesakes
        self.cover = cover
        self.inside = inside
    }
}

/// A row of a tree among those that are seen, one after another.
public struct SeenRow: Equatable, Sendable, Identifiable {
    public var row: PlaceRow
    /// How many rows it is inside.
    public var depth: Int

    public var id: Place { row.place }
}

extension [PlaceRow] {
    /// Those that are seen, from the top down, where a person opened `open`. One of them inside a row that is not open is not seen.
    public func seen(open: Set<Place>) -> [SeenRow] {
        var seen: [SeenRow] = []
        func add(_ rows: [PlaceRow], _ depth: Int) {
            for row in rows {
                seen.append(SeenRow(row: row, depth: depth))
                if open.contains(row.place) { add(row.inside, depth + 1) }
            }
        }
        add(self, 0)
        return seen
    }
}

public struct SidebarSection: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case library, pins, folders
        /// These are only on the page of `選集`.
        case tags, organizing
    }

    public var kind: Kind
    public var title: String
    public var isFolded: Bool
    public var rows: [PlaceRow]
    /// Where a press on the title leads, on the page of `選集`. Nil where it leads nowhere.
    public var place: Place?

    public init(kind: Kind, title: String, isFolded: Bool, rows: [PlaceRow]) {
        self.kind = kind
        self.title = title
        self.isFolded = isFolded
        self.rows = rows
    }
}

/// The photos of a place.
public struct Grid: Equatable, Sendable {
    public var title: String
    /// What the folder, the category, or the tag is in, such as `地點 › 關西`. Nil at the top.
    public var path: String?
    /// The folders, or the categories and tags, that are directly inside the place.
    public var inside: [PlaceRow]
    /// What stands above `inside`, such as `資料夾`. Nil where there is nothing inside.
    public var insideTitle: String?
    /// How many there are, beside that title, such as `1,400 個`.
    public var insideCount: String?
    /// Whether the view shows only the title of them, with the photos right below it. `inside` has them all the same.
    public var isInsideFolded: Bool
    /// What stands above the photos. Nil where there is nothing inside, or no photo.
    public var photosTitle: String?
    public var sections: [GridSection]
    /// Those of `sections` that stand for several photos, by their covers.
    public var stacks: [PhotoPath: PhotoStack]
    /// What stands there when the place has no photo. The first of several lines is the title of the others.
    public var emptyText: String?
    /// Nil in a wide window, whose sections have labels.
    var run: Run?

    /// All photos of a narrow window one after another (BROWSE-62.1).
    struct Run: Equatable, Sendable {
        /// Such as `12 張`. Nil in `搜尋` until something was looked for.
        var count: String?
        /// How long the sections of a wide window are. Nil where that has none.
        var period: DatePeriod?
    }

    public init(
        title: String = "", path: String? = nil, inside: [PlaceRow] = [], insideTitle: String? = nil,
        insideCount: String? = nil, isInsideFolded: Bool = false, photosTitle: String? = nil,
        sections: [GridSection] = [], stacks: [PhotoPath: PhotoStack] = [:], emptyText: String? = nil
    ) {
        self.title = title
        self.path = path
        self.inside = inside
        self.insideTitle = insideTitle
        self.insideCount = insideCount
        self.isInsideFolded = isInsideFolded
        self.photosTitle = photosTitle
        self.sections = sections
        self.stacks = stacks
        self.emptyText = emptyText
    }

    /// What stands under the title while this photo is at the top, such as `2026年8月 · 旅行`.
    /// - Parameters:
    ///   - photo: Nil while a folder, a category, or a tag is at the top.
    ///   - isScrolled: Whether the grid is not at its top. Only that of a narrow window says something else then
    ///     (BROWSE-62.1).
    public func subtitle(at photo: PhotoPath?, isScrolled: Bool = true) -> String? {
        if let run {
            let date = isScrolled ? photo.flatMap { run.date(of: $0, in: sections.first?.items ?? []) } : nil
            return Self.oneLine(date ?? run.count, path)
        }
        let section = photo.flatMap { photo in
            // The view tells the first one of a section, which takes no look at the thousands before it.
            sections.first { $0.items.first?.photo == photo }
                ?? sections.first { $0.items.contains { $0.photo == photo } }
        }
        return Self.oneLine(section?.label?.date, path)
    }

    private static func oneLine(_ texts: String?...) -> String? {
        let texts = texts.compactMap(\.self)
        return texts.isEmpty ? nil : texts.joined(separator: " · ")
    }
}

/// Several pages of a set that stand in the grid as one (BROWSE-67.1). `GridSection.items` has only the cover.
public struct PhotoStack: Equatable, Sendable {
    /// The folder of the set.
    public var place: Place
    /// All that it stands for, by filename: the cover, and then those whose cards are behind it.
    public var pages: [PhotoPath]
    /// How many pages of the set may be shown, also where this place does not have them all.
    public var total: Int

    public init(place: Place, pages: [PhotoPath], total: Int) {
        self.place = place
        self.pages = pages
        self.total = total
    }

    // Made only once somebody asks: a grid can have thousands of stacks.

    /// How many pages it stands for, such as `18 頁`, or `2／18 頁` where the set has more that may be shown.
    public var count: String {
        pages.count < total ? text("\(pages.count)／\(total) 頁") : text("\(pages.count) 頁")
    }
    /// What assistive technology calls it, such as `套圖 第一話，18 頁`.
    public var name: String { text("套圖 \(place.title)，\(count)") }
}

public struct GridSection: Equatable, Sendable {
    /// The date and the number of photos, such as `2026年8月` and `12 張`. Nil where the grid is not divided.
    public var label: Label?
    public var items: [PhotoItem]

    public struct Label: Equatable, Sendable {
        public var date: String
        public var count: String

        public init(date: String, count: String) {
            self.date = date
            self.count = count
        }
    }

    public init(label: Label?, items: [PhotoItem]) {
        self.label = label
        self.items = items
    }
}

/// The photo that the view brings on the screen.
public struct PhotoInView: Equatable, Sendable {
    public var photo: PhotoPath
    /// Another number each time a person asks for a photo, so that the view scrolls again where it is the same one. It
    /// stays while two fingers move.
    public var request: Int

    public init(photo: PhotoPath, request: Int) {
        self.photo = photo
        self.request = request
    }
}

/// How large the thumbnails are. Apart from `Grid`, since it changes with every movement of two fingers.
public struct GridLayout: Equatable, Sendable {
    /// From 0, the smallest, to 4.
    public var size: Int
    public var columns: Int
    /// How wide a thumbnail of this size is, in points, before `scale`.
    public var width: Double
    /// The points between two thumbnails, and those at the left and the right edge of the grid, before `scale`.
    public var spacing: Double
    public var edge: Double
    /// How much larger than that the whole grid is drawn: 1 at rest.
    public var scale: Double
    /// How wide a column is, a thumbnail with the space beside it, before `scale`.
    public var column: Double { width + spacing }

    public init(size: Int, columns: Int, width: Double, spacing: Double, edge: Double, scale: Double) {
        self.size = size
        self.columns = columns
        self.width = width
        self.spacing = spacing
        self.edge = edge
        self.scale = scale
    }
}

/// The photos in the columns of one size, as they are drawn now. While the size changes, two of them or more lie over each
/// other (BROWSE-13.2).
public struct GridLayer: Equatable, Sendable {
    /// `scale` is how much wider a column is drawn than at rest.
    public var layout: GridLayout
    /// From 0 to 1, over what lies beneath.
    public var strength: Double
    /// Where the photo is that is held (BROWSE-55.1), or nil where none is.
    public var held: HeldPlace?
    /// Another section that has empty places from the change before, at the size at which this change began, or nil
    /// (BROWSE-55.1).
    public var earlier: EarlierPlaces?

    public struct EarlierPlaces: Equatable, Sendable {
        /// The photo that was held in that section.
        public var photo: PhotoPath
        /// How many places stay empty before the first photo of its section.
        public var emptyPlaces: Int

        public init(photo: PhotoPath, emptyPlaces: Int) {
            self.photo = photo
            self.emptyPlaces = emptyPlaces
        }
    }

    public struct HeldPlace: Equatable, Sendable {
        /// From 0.
        public var column: Int
        /// How many places stay empty before the first photo of its section.
        public var emptyPlaces: Int
        /// The middle of the photo as it is drawn, in points from the left edge of the grid.
        public var middle: Double

        public init(column: Int, emptyPlaces: Int, middle: Double) {
            self.column = column
            self.emptyPlaces = emptyPlaces
            self.middle = middle
        }
    }

    public init(layout: GridLayout, strength: Double, held: HeldPlace?, earlier: EarlierPlaces? = nil) {
        self.layout = layout
        self.strength = strength
        self.held = held
        self.earlier = earlier
    }
}

/// One photo in the grid.
public struct Cell: Equatable, Sendable {
    public var thumbnail: URL?
    /// The system's symbol that stands there without a thumbnail.
    public var placeholder: String
    /// Whether the thumbnail is cut to a square. Otherwise all of it is seen.
    public var isSquare: Bool
    public var badge: Badge?
    /// The animated image that moves in the grid, or nil for one that stands still.
    public var moving: URL?
    /// What assistive technology calls the photo or the stack.
    public var name: String
    /// Those of a stack, the cover first, which lie there instead of the thumbnail (BROWSE-68.1). Nil for a photo.
    public var cards: [Card]?
    /// Whether the photo has a heart (BROWSE-58.1).
    public var isFavorite: Bool

    public enum Badge: Equatable, Sendable {
        case video
        /// With its text, such as `GIF`.
        case animated(String)
        /// How many pages a stack stands for, such as `18 頁`.
        case pages(String)
    }

    /// One page of a stack, with its thumbnail or a symbol of the system's.
    public struct Card: Hashable, Sendable {
        public var thumbnail: URL?
        public var placeholder: String

        public init(thumbnail: URL?, placeholder: String) {
            self.thumbnail = thumbnail
            self.placeholder = placeholder
        }
    }

    public init(
        thumbnail: URL?, placeholder: String, isSquare: Bool, badge: Badge? = nil, moving: URL? = nil, name: String,
        cards: [Card]? = nil,
        isFavorite: Bool = false
    ) {
        self.thumbnail = thumbnail
        self.placeholder = placeholder
        self.isSquare = isSquare
        self.badge = badge
        self.moving = moving
        self.name = name
        self.cards = cards
        self.isFavorite = isFavorite
    }
}

/// A line of the menu on a photo or on a folder.
public struct FileMenuItem: Equatable, Sendable {
    public enum Action: Sendable {
        case copy, share, showInFinder
        /// Opens the photo here (`AppModel.view`).
        case open
        /// Lets the person choose another app for the file.
        case openElsewhere
        /// Goes to the folder that the photo is in (`AppModel.showInFolder`).
        case showInFolder
        /// Gives the photos a private tag, or takes all of theirs off (EDITING-15.1, EDITING-18.1).
        case makePrivate, endPrivate
        /// Gives the photos a heart, or takes all of theirs away (EDITING-19.1).
        case favorite, unfavorite
        /// Makes the folder a set, or ends that (BROWSE-66.1).
        case makeSet, endSet
        /// The same for all folders directly in it that have a photo of their own (BROWSE-65.1).
        case makeSetsInside, endSetsInside
    }

    public var action: Action
    public var title: String
    /// Those that the line is about, in the order of the grid: one, or all that are selected. For a folder, itself.
    public var files: [URL]
    /// The first of them.
    public var file: URL { files[0] }

    public init(action: Action, title: String, files: [URL]) {
        self.action = action
        self.title = title
        self.files = files
    }
}

/// Everything that has a button, a line in a menu, or a key.
public enum Command: Hashable, Sendable, CaseIterable {
    case addLibrary, libraryMenu, settings
    case back, showAllPhotos, showUnfiled, showUntagged, showAllTags
    case refresh, larger, smaller, square, playsAnimated, includeSubfolders, hideRestricted, sortMenu, stackSets
    /// The menu for the order of the folders.
    case folderSortMenu
    case addTag, addCategory, saveAsTemplate, importTemplate
    case openPhoto, previous, next, details, actualSize, playPause, row
    /// Go back and on in the open video by `AppModel.skipSeconds`, and let every video begin again at its end.
    case skipBack, skipForward, loop
    /// Leads to the field for a tag of the open photo, on an iPhone and an iPad.
    case tags
    case rate0, rate1, rate2, rate3, rate4, rate5, fewerStars, moreStars
    /// Shows and hides the row of capsules, and puts the cursor into the search field.
    case filter, search
    /// `選取`, and `完成` while `AppModel.isSelecting`.
    case select
    case selectAll, selectNone
    /// The open photo, or all that are selected.
    case copy, share
    /// `設為私密`, and `取消私密` where all of these are private by their tags.
    case makePrivate
    /// `加入喜好項目`, and `從喜好項目中移除` where all of these have a heart.
    case favorite
}

public struct CommandState: Equatable, Sendable {
    public var title: String
    /// What the pointer on its button, and assistive technology, tell.
    public var help: String
    /// Its key, as a menu writes it, such as `⇧⌘H`.
    public var key: String?
    public var isEnabled: Bool
    /// Whether it is switched on. Nil for a command that is no switch.
    public var isOn: Bool?

    public init(title: String, help: String, key: String? = nil, isEnabled: Bool, isOn: Bool? = nil) {
        self.title = title
        self.help = help
        self.key = key
        self.isEnabled = isEnabled
        self.isOn = isOn
    }
}

/// The two groups of the menu for sorting, each with one that is chosen.
public struct SortMenu: Equatable, Sendable {
    public var order: PhotoOrder
    public var keys: [Choice<PhotoOrder.Key>]
    /// `true` is ascending.
    public var directions: [Choice<Bool>]

    public struct Choice<Value: Equatable & Sendable>: Equatable, Sendable {
        public var value: Value
        public var title: String

        public init(_ value: Value, title: String) {
            self.value = value
            self.title = title
        }
    }

    public init(order: PhotoOrder, keys: [Choice<PhotoOrder.Key>], directions: [Choice<Bool>]) {
        self.order = order
        self.keys = keys
        self.directions = directions
    }
}

/// The order of the folders at each level of the sidebar, and above the photos. The photos have one of their own.
public struct FolderOrder: Equatable, Sendable {
    public enum Key: String, Sendable, CaseIterable {
        case name
        /// How many photos are in the folder and in those inside it.
        case count
        /// The date of the newest of these photos.
        case newest
    }

    public var key: Key
    public var ascending: Bool

    public init(_ key: Key, ascending: Bool) {
        self.key = key
        self.ascending = ascending
    }
}

/// The two groups of the menu for the order of the folders, each with one that is chosen.
public struct FolderSortMenu: Equatable, Sendable {
    public var order: FolderOrder
    public var keys: [SortMenu.Choice<FolderOrder.Key>]
    /// `true` is ascending.
    public var directions: [SortMenu.Choice<Bool>]

    public init(
        order: FolderOrder, keys: [SortMenu.Choice<FolderOrder.Key>], directions: [SortMenu.Choice<Bool>]
    ) {
        self.order = order
        self.keys = keys
        self.directions = directions
    }
}

/// What the app asks before it does something. Nothing is done until it is answered.
public struct Question: Equatable, Sendable {
    public var title: String
    public var text: String
    /// What the button that agrees says.
    public var agree: String
    /// Whether that button is red.
    public var destroys: Bool

    public init(title: String, text: String, agree: String, destroys: Bool = false) {
        self.title = title
        self.text = text
        self.agree = agree
        self.destroys = destroys
    }
}

/// Something that takes long enough for a person to wonder.
public struct Activity: Equatable, Sendable {
    public var text: String
    /// How far it is, where the app knows.
    public var progress: RefreshProgress?
    /// Whether `AppModel.stopDownloading` ends it.
    public var offersToStop: Bool

    public init(text: String, progress: RefreshProgress? = nil, offersToStop: Bool = false) {
        self.text = text
        self.progress = progress
        self.offersToStop = offersToStop
    }
}

/// Something that a person should know, beside what is on the screen: mostly, that something went wrong.
public struct Notice: Equatable, Sendable {
    public var text: String
    /// Whether `AppModel.tryAgain` does it once more.
    public var offersToTryAgain: Bool
    /// Files that a button beside it shows in the Finder, where there are any. The view then calls
    /// `AppModel.endNoticeOfFiles`.
    public var files: [URL]
    /// Whether a button beside it performs `Command.hideRestricted`, with the title of that (EDITING-17.1).
    public var offersToHide: Bool
    /// Whether something is wrong, so that a sign beside the text warns of it.
    public var isOfProblem: Bool

    public init(
        text: String, offersToTryAgain: Bool, files: [URL] = [], offersToHide: Bool = false, isOfProblem: Bool = true
    ) {
        self.text = text
        self.offersToTryAgain = offersToTryAgain
        self.files = files
        self.offersToHide = offersToHide
        self.isOfProblem = isOfProblem
    }
}

/// The screen for the library's organizing rules, while it is open.
public struct SettingsScreen: Equatable, Sendable {
    /// What a person entered so far.
    public var rules: OrganizingRules
    /// The folder rules to choose from, beside one that is typed.
    public var folderRules: [SortMenu.Choice<String>]
    /// What can be entered in the fields of the three rules.
    public var help: Help
    /// The restricted tags of `rules`, one line for each tag.
    public var restrictedTags: [RestrictedTagRow]
    /// The menu of categories and tags to restrict.
    public var tagsToRestrict: [PlaceRow]
    /// How many photos that are restricted now will not be once this is saved, or nil when that is none.
    public var photosToShow: String?
    /// Whether a person can enter something now: not while a save runs, so that nothing is entered that is then dropped.
    public var canEnter: Bool
    /// Whether it can be saved now: not while a save runs, nor after one that failed until the refresh has ended.
    public var canSave: Bool

    public struct Help: Equatable, Sendable {
        public var folderRule: String
        public var screenshotsFolderRule: String
        public var filenameRule: String

        public init(folderRule: String = "", screenshotsFolderRule: String = "", filenameRule: String = "") {
            self.folderRule = folderRule
            self.screenshotsFolderRule = screenshotsFolderRule
            self.filenameRule = filenameRule
        }
    }

    public init(
        rules: OrganizingRules, folderRules: [SortMenu.Choice<String>] = [], help: Help = Help(),
        restrictedTags: [RestrictedTagRow] = [], tagsToRestrict: [PlaceRow] = [], photosToShow: String? = nil,
        canEnter: Bool = true, canSave: Bool = true
    ) {
        self.rules = rules
        self.folderRules = folderRules
        self.help = help
        self.restrictedTags = restrictedTags
        self.tagsToRestrict = tagsToRestrict
        self.photosToShow = photosToShow
        self.canEnter = canEnter
        self.canSave = canSave
    }
}

public struct RestrictedTagRow: Equatable, Sendable {
    public var tag: TagPath
    /// Its path, such as `分級 › 限制級`.
    public var title: String
    /// Its old names, or that the tag list has it no more. Nil when there is nothing to say.
    public var detail: String?
    /// What the button that takes it off tells.
    public var help: String

    public init(tag: TagPath, title: String, detail: String? = nil, help: String) {
        self.tag = tag
        self.title = title
        self.detail = detail
        self.help = help
    }
}
