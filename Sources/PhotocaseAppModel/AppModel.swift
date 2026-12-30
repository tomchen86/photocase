import Foundation
import Observation
import PhotocaseCore

/// The app without its views: what is on the screen, and what a person can do there (`docs/specs/browse/spec.md`,
/// ADR-0013). What a person does shows at once. What needs the library's files goes on afterwards, and nobody waits
/// for it.
@MainActor @Observable
public final class AppModel {
    // MARK: What is on the screen

    /// The libraries at the top of the sidebar.
    public private(set) var libraries: [LibraryEntry] = []
    public private(set) var main = MainArea.noLibrary
    /// Whether the library that is `unavailable` lacks only one of its two files, so that a person can open it without.
    /// Not where it is open and lost the file since.
    public private(set) var canOpenWithoutFile = false
    public private(set) var sidebar: [SidebarSection] = []
    /// The tab that a person is in, or nil in a wide window, which has the sidebar.
    public internal(set) var tab: AppTab?
    /// What the page of `選集` has. It is on the screen while `tab` is `collections` and `places` is empty. Empty in a wide
    /// window, and while nothing of the library can be shown: then `main` says why, there too.
    public private(set) var collections: [SidebarSection] = []
    /// Another number each time that the view scrolls to the top of the tab that a person is in.
    public internal(set) var topRequest = 0
    /// The place that was chosen in the sidebar, and those that were opened from there, one after another. The last one
    /// is on the screen. In a narrow window they are those of the tab that a person is in, and in `選集` they lie over its
    /// page, so that there is none while that is shown.
    public private(set) var places = [Place.allPhotos]
    /// One for each of `places`, since a swipe back shows the one below while the finger moves.
    public private(set) var grids = [Grid()]
    /// That of the last place.
    public var grid: Grid { grids.last ?? Grid() }
    /// The photo that is selected, or, of several, the one from which the arrow keys go on. It changes with every arrow
    /// key, so it is not in `grid` with all the photos.
    public internal(set) var selected: PhotoPath?
    /// All that are selected.
    public internal(set) var selection: Set<PhotoPath> = []
    /// Whether a tap selects on an iPhone or an iPad, from `選取` to `完成`.
    public internal(set) var isSelecting = false
    /// How many are selected, such as `已選取 3 張`.
    public internal(set) var selectionText: String?
    /// What the view hands to the system now, or what the system's sharing has while it is open.
    public internal(set) var handover: Handover? {
        didSet { stillGiven.request = handover?.request }
    }
    @ObservationIgnored public let stillGiven = StillGiven()
    /// Whether something is on its way to another app, from the command until the system has it. An iPhone and an iPad stay
    /// awake for that (SELECTION-13.1).
    public private(set) var isTakingAlong = false
    /// The photo that the view brings on the screen, and keeps there while two fingers change the size. Where a menu or
    /// a key changes it, the view keeps the photo in the middle.
    public internal(set) var inView: PhotoInView?
    /// The size that the grid has, or would go to if the fingers rested and were lifted, as it is at rest.
    var restingLayout = GridLayout(size: 2, columns: 1, width: 0, spacing: 0, edge: 0, scale: 1)
    public private(set) var allTags: [PlaceRow] = []
    public private(set) var sortMenu = SortMenu(order: PhotoOrder(.taken, ascending: false), keys: [], directions: [])
    public private(set) var folderSortMenu = FolderSortMenu(.first)
    /// The lines for sets of the menu on the folder that is open, which `排序` has too. Empty in every other place.
    public private(set) var setMenu: [FileMenuItem] = []
    /// The screen for the organizing rules, or nil while it is closed.
    public private(set) var settings: SettingsScreen?
    public internal(set) var question: Question?
    /// What a person enters for a category or a tag, or nil while they do not.
    public internal(set) var tagForm: TagForm?
    /// The templates to choose from.
    public internal(set) var templates: [TemplateRow] = []
    /// What a person enters to save the library as a template, or nil while they do not.
    public internal(set) var templateForm: TemplateForm?
    /// Whether and how to apply a template, while the app asks that.
    public internal(set) var templateQuestion: TemplateQuestion?
    /// The file for the system's sharing, until `endSharing`.
    public internal(set) var sharedTemplate: URL?
    public private(set) var activity: Activity?
    public private(set) var notice: Notice?
    /// Whether a refresh is under way, which `activity` tells only once it takes long. The sign that the grid was pulled
    /// down stays until then.
    public private(set) var isRefreshing = false

    /// What stands in the search field.
    public internal(set) var searchText = ""
    /// What is offered under it.
    public internal(set) var suggestions: [SearchSuggestion] = []
    /// Another number each time that the view puts the cursor into the search field.
    public internal(set) var searchRequest = 0
    /// The row above the grid, or nil while it is not there.
    public internal(set) var filterBar: FilterBar?
    /// The panel that is open under one of its capsules.
    public internal(set) var filterPanel: FilterPanel?
    /// Whether a condition is set, so that the icon of the button for the row is marked.
    public internal(set) var isFiltered = false
    /// What the conditions are, in words, which that button tells too.
    public internal(set) var filterText: String?

    /// The photo that is open, or nil while the grid is there.
    public internal(set) var viewer: Viewer?
    /// The photos that a person can go to, the open one among them, in order. The row of small pictures shows them.
    public internal(set) var viewedPhotos: [PhotoPath] = []
    /// How large the open photo is. Nil until the view has told how large the picture and the window are.
    public internal(set) var zoom: Zoom?
    /// Whether something else is in front of the app on an iPhone or an iPad. No video plays meanwhile (VIEWER-21.2).
    public private(set) var isAway = false
    /// Whether the app has the sound of the device, for which the system stops the music of another app (VIEWER-25.1).
    ///
    /// The view needs no more than this and `viewer`, but it has to keep an order. While this is true, it takes the sound
    /// each time before a video begins to play: the system can have taken it away since. Once this is false, it stops
    /// every player, also the page of a WebM, which needs a moment for it, gives the sound back so that the music goes
    /// on, goes back to the category that leaves the music alone, also where giving it back failed, and only then lets a
    /// video without sound play on.
    public internal(set) var hasSound = false
    /// Whether the window shows nothing of the library, for the picture that the system keeps of it.
    public private(set) var isCovered = false

    /// Whether nothing is left to save, or to ask, after `quit`. The view then ends the app.
    public internal(set) var quits = false
    /// Whether the app still saves, or asks, after `quit`. Once it does not, `quits` says whether the app may end.
    public internal(set) var isQuitting = false

    /// Whether the system asks for less motion.
    public var reducesMotion = false { didSet { playInGrid() } }
    public var savesPower = false { didSet { playInGrid() } }
    public var isWindowVisible = true { didSet { if isWindowVisible != oldValue { playInGrid() } } }

    // MARK: What it is made from

    private(set) var kept: Kept
    private(set) var open: OpenLibrary?
    /// Those that were open and have changes that are not saved. Each saves them itself.
    @ObservationIgnored private(set) var left: [OpenLibrary] = []
    /// The photos that are shown, from which everything about photos comes. `PhotosToShow` decides which these are.
    private(set) var shown: ShownPhotos? { didSet { cellsOfStacks = [:] } }
    private(set) var cellFiles = CellFileTable() { didSet { cellsOfStacks = [:] } }
    private var canOpenSettings = false
    /// What `open` says of it, so that a view that asked is told when it changes.
    var canChangeTags = false
    /// Whether the photos came before the end of the first refresh, so that nothing can be changed (BROWSE-50.3).
    private var isPartlyRead = false
    /// Whether the first refresh has succeeded, for a view with a button of its own.
    public var canChangePhotos: Bool { !isPartlyRead }
    /// The open photo, or nil while the grid is there.
    var viewing: Viewing?
    /// The animated images that play in the grid.
    var moving: Set<PhotoPath> = []
    /// Whether `selection` has more than one photo or one stack, for whoever does not want to hear of each change of it.
    var areSeveralSelected = false
    /// The folders that the screen has as sets.
    private(set) var sets: Set<String> = []
    /// Whether the open photo, or all that are selected, are private by their tags, which `Command.makePrivate` ends then.
    var arePrivate = false
    /// Whether they all have a heart, which `Command.favorite` takes away then.
    var areFavorite = false

    /// What a person narrows the photos down with. What the screen has of it is made in `showResult` and `showFilters`.
    @ObservationIgnored var narrowing = Narrowing()
    @ObservationIgnored var searching: Task<Void, Never>?

    @ObservationIgnored let surroundings: Surroundings
    @ObservationIgnored let work = Work()
    /// `places`, also while nothing of the library can be shown.
    @ObservationIgnored var path = [Place.allPhotos]
    /// Those of the tabs that a person is not in, as they left them. Some may be gone or hidden since: only
    /// `places(in:)` reads them.
    var otherPaths: [AppTab: [Place]] = [:]
    /// Whether a person asked for the row of a narrow window with `篩選` (FILTERBAR-25.1).
    @ObservationIgnored var asksForRow = false
    /// The photos of each of `places`, in order.
    @ObservationIgnored private(set) var photos = [GridPhotos()] {
        didSet {
            let old = gridOrder
            gridOrder = GridOrder(photos.last ?? GridPhotos())
            cellsOfStacks = [:]
            holdOn(from: old)
        }
    }
    /// Those of the last place.
    @ObservationIgnored private(set) var gridOrder = GridOrder(GridPhotos())
    /// What was asked of stacks since the photos or their thumbnails were others: the zoom asks for hundreds in one picture.
    @ObservationIgnored var cellsOfStacks: [PhotoPath: (stack: PhotoStack, cell: Cell)] = [:]
    /// What `selection` and `selected` are made from.
    @ObservationIgnored var chosen = PhotoSelection()
    @ObservationIgnored private var drawn: Drawn?
    /// The grid of the last place, in the sections of each size that was asked for.
    @ObservationIgnored private var gridsByPeriod: [DatePeriod?: Grid] = [:]
    @ObservationIgnored private(set) var sizes = GridSizes()
    /// How far apart two fingers are, by what they were when they came down, while they are there.
    @ObservationIgnored var fingers: Double?
    /// From the first movement away from a size until the next one is reached. The view asks for it before each picture,
    /// and is not told.
    @ObservationIgnored var sizeChange: SizeChange?
    /// The photo that is held, and by which the columns stay as they are afterwards (BROWSE-55.1).
    var holding: Holding?
    /// The one from the change before, until the size is reached.
    @ObservationIgnored var heldBefore: Holding?
    @ObservationIgnored var textsShown = 1.0
    /// The sections of the grid that were asked for, as places in it, until the photos are others.
    @ObservationIgnored var sections: [DatePeriod?: [Range<Int>]] = [:]
    @ObservationIgnored private(set) var wish: Wish?
    @ObservationIgnored private var wishProblem: String?
    @ObservationIgnored private(set) var writing: Task<Void, Never>?
    /// Whether restricted photos are hidden at the next start, by what is on the device now.
    @ObservationIgnored private var hidesNextTime: Bool
    /// Whether the device could not keep that they are (BROWSE-45.1).
    @ObservationIgnored private var isHidingNotKept = false
    /// How many photos have a change that is not saved, as the app keeps it. Not in `kept`, which the grid observes.
    @ObservationIgnored private var unsaved = 0
    /// Whether the person agreed to lose what is not saved, with which the app then ends.
    @ObservationIgnored var losesUnsaved = false
    /// How many photos had such a change when the app ended the last time, until the app has said so.
    @ObservationIgnored private var unsavedLastTime = 0
    /// The photos that went before their changes were saved, until the app has said so.
    @ObservationIgnored var lost: [LostPhoto] = []
    @ObservationIgnored private var lostFolders: [LostFolders] = []
    @ObservationIgnored private var sortedFolders: SortedFolders?
    /// The views are drawn once before `start`.
    @ObservationIgnored private var isStarted = false

    // Those of the open photo that `viewing` does not have: they are there also without one, or change with the window.
    @ObservationIgnored var isFullScreen = false
    @ObservationIgnored lazy var showsRow = surroundings.device != .mac
    @ObservationIgnored var scales: Scales?
    @ObservationIgnored var gone: GonePhoto?
    /// Whether the switch was turned on, and the person has not gone on since (BROWSE-47.1).
    @ObservationIgnored var saysHowToMakePrivate = false
    @ObservationIgnored var looking: Task<Void, Never>?
    @ObservationIgnored var downloading: Task<Void, Never>?
    @ObservationIgnored let downloads: Downloads
    @ObservationIgnored var typing: Typing?
    /// What `tagForm` is made from.
    @ObservationIgnored var editedTag: EditedTag?
    @ObservationIgnored var tagTexts = TagTexts()
    /// Whether the category or the tag that is being added is shown then: not where the person went on meanwhile.
    @ObservationIgnored var showsAddedItem = false
    @ObservationIgnored let savedTemplates: SavedTemplates
    /// What `templateForm` is made from.
    @ObservationIgnored var typedTemplate: TypedTemplate?
    /// What the field in which the person is holds at this moment, also of a word that an input method has not finished.
    /// The view sets it for as long as somebody is there.
    @ObservationIgnored public var textInField: (() -> String)?
    /// Whether a finger or a glide moves the grid of the last place at this moment. The view sets it for as long as that grid
    /// is there.
    @ObservationIgnored public var isGridMoving: (() -> Bool)?
    /// Whether the pointer moved, or one of the commands of a video was used, within the last 3 seconds, and whether the
    /// controls are held (VIEWER-41.1).
    @ObservationIgnored var hasPointer = false
    @ObservationIgnored var areControlsHeld = false
    @ObservationIgnored var hidingControls: Task<Void, Never>?
    /// The player of the open video. The view sets it for as long as there is one.
    @ObservationIgnored public weak var player: (any VideoPlayer)?
    /// Waits until nothing does, to draw what has come meanwhile (BROWSE-51.2).
    @ObservationIgnored private var waitingForRest: Task<Void, Never>?

    /// What is copied, shared, or opened in another app, from the command until the system has the files.
    @ObservationIgnored var taking: Taking? {
        didSet { if isTakingAlong != (taking != nil) { isTakingAlong = taking != nil } }
    }
    /// What the app says of photos that did not go along.
    @ObservationIgnored var leftOut: LeftOut?
    /// The number of the last `handover`, or of the last drag.
    @ObservationIgnored var lastRequest = 0
    /// The drags that began in the open library, by their numbers.
    @ObservationIgnored var drags: [Int: Drag] = [:]
    /// The files that were dropped and are looked for.
    @ObservationIgnored var drops: [ObjectIdentifier: FileSearch] = [:]
    @ObservationIgnored let placesForDrops = Places()
    @ObservationIgnored let placesForCopies = Places()
    /// The copies whose addresses are given to other apps (`lend`).
    @ObservationIgnored let lentCopies: LentCopies
    /// Those of an earlier start that were changed there, until the app has said so.
    @ObservationIgnored var changedCopies: [URL] = []
    /// Whoever waits for the end of a refresh.
    @ObservationIgnored var refreshes: [CheckedContinuation<Void, Never>] = []

    /// The photos on the screen in the grid, the one nearest the middle first.
    @ObservationIgnored var seen: [PhotoPath] = []
    /// What was found of their files, while each is on the screen.
    @ObservationIgnored var foundInGrid: [PhotoPath: FileInPlace] = [:]
    @ObservationIgnored var lookingAtGrid: Set<PhotoPath>?
    /// Tells the one nearest the middle at this moment. The view sets it, which tells the others only now and then.
    @ObservationIgnored public var photoInMiddle: (() -> PhotoPath?)?

    /// What `photos` and `grids` were made from.
    private struct Drawn {
        var shown: ShownPhotos
        var path: [Place]
        var look: Look
        /// For each place whether each of `shown` is found, or nil where all are.
        var isFound: [[Bool]?]
        /// What each grid without photos says was looked for. Empty where it has some, and nil where nothing was.
        var wanted: [String?] = []
        /// What was looked for in each place, in words.
        var narrowedTo: [String?]
        /// Whether `photos` and the lines above them are older, since two fingers were on the grid.
        var isWaiting = false

        func hasPhotos(of other: Drawn) -> Bool {
            shown === other.shown && path == other.path && look.order == other.look.order
                && look.withSubfolders == other.look.withSubfolders && isFound == other.isFound
                && look.stacksSets == other.look.stacksSets && look.sets == other.look.sets
        }

        /// Whether the person did nothing between the two but to change the size, or to fold or sort the folders, so that
        /// only the library can have other photos or sets.
        func isSameLook(as other: Drawn) -> Bool {
            var look = look
            (look.sets, look.size) = (other.look.sets, other.look.size)
            (look.folderOrder, look.folded) = (other.look.folderOrder, other.look.folded)
            return path == other.path && look == other.look && narrowedTo == other.narrowedTo
        }

        func hasGrids(of other: Drawn) -> Bool {
            hasPhotosAndTexts(of: other) && look.period == other.look.period
        }

        /// Whether nothing but the length of the sections can differ.
        func hasPhotosAndTexts(of other: Drawn) -> Bool {
            hasPhotos(of: other) && look.tab == other.look.tab && look.folderOrder == other.look.folderOrder
                && look.folded == other.look.folded && isWaiting == other.isWaiting && wanted == other.wanted
        }

        /// The order of the last place. That of a set is its own.
        private var order: PhotoOrder { path.last.map(look.at)?.order ?? look.order }

        /// Whether the last grid is that of another place, or has another order, in which no photo is held (BROWSE-55.1). What
        /// `搜尋` finds in a place is not the grid of that place.
        func isElsewhere(than other: Drawn) -> Bool {
            path.last != other.path.last || look.tab != other.look.tab || order != other.order
        }
    }

    /// What a person wants to do with a folder or a library, or what the app asks before it does it, until it is done.
    final class Wish {
        enum Kind {
            case add(URL)
            case locate(KeptLibrary.ID, at: URL)
            /// The app has asked whether to do it.
            case make(name: String, access: Data)
            case remove(KeptLibrary.ID)
            case quit
            /// The app has asked whether to begin a new record for the open photo (EDITING-9.1).
            case beginRecord(for: PhotoPath, with: Editing)
            /// The app has asked about a change of the categories and tags, and named these (TAGMANAGER-7.1), or finds out
            /// what to ask before a template is applied.
            case change(TagEdit, naming: [TagPath])
            /// The app reads the file of a template, to import it or to share it.
            case readTemplate
            /// The app has asked whether to delete this template of the open library (TEMPLATES-9.1).
            case deleteTemplate(String)
            /// The app has asked whether to share this file of a template (TEMPLATES-7.1).
            case share(Data, named: String)
            /// The app has asked whether to take other private tags off these photos too (EDITING-18.1).
            case endPrivate([PhotoPath])
        }
        let kind: Kind
        /// The folder on a network share that lists nothing yet.
        var waitsFor: String?

        init(_ kind: Kind) { self.kind = kind }
    }

    public init(_ surroundings: Surroundings) {
        self.surroundings = surroundings
        downloads = Downloads(surroundings.photoDownloads)
        savedTemplates = SavedTemplates(surroundings, work)
        lentCopies = LentCopies(in: surroundings.ownFolder)
        // A small file of the app's own, and the only one that is read here: before it is, nobody knows whether
        // restricted photos are hidden.
        let read = Kept.read(in: surroundings.ownFolder, on: surroundings.device)
        (kept, hidesNextTime) = (read, read.hidesRestricted)
        (unsavedLastTime, kept.unsaved) = (kept.unsaved ?? 0, nil)
        restingLayout = sizes.layout(kept.size)
        // However it is held, and before a view has told of any width.
        if surroundings.device == .iPhone { tab = .library }
        showEverything()
        savedTemplates.tell = { [weak self] in
            self?.showTemplates()
            self?.showTemplateForm()
        }
    }

    public func state(of command: Command) -> CommandState {
        let isOn: Bool? =
            switch command {
            case .square: kept.isSquare
            case .playsAnimated: kept.playsAnimated == true
            case .includeSubfolders: kept.withSubfolders
            case .hideRestricted: kept.hidesRestricted
            case .stackSets: stacksSets
            case .loop: loops
            case .details: viewer?.details != nil
            case .row: viewer?.showsRow == true
            case .filter: tab == nil ? kept.hidesFilterBar != true : filterBar != nil
            case .favorite: areFavorite
            default: nil
            }
        let isViewing = viewer != nil
        let isSelecting = command == .select && isSelecting
        var help = command.help(
            isViewing: isViewing, isSelecting: isSelecting, arePrivate: arePrivate, areFavorite: areFavorite)
        if command == .filter, let filterText { help += text("。現在的條件：\(filterText)") }
        return CommandState(
            title: command.title(
                isViewing: isViewing, isSelecting: isSelecting, arePrivate: arePrivate, areFavorite: areFavorite,
                skip: skipSeconds),
            help: help, key: command.key, isEnabled: isEnabled(command), isOn: isOn)
    }

    /// Whether a person is typing in a form, or is asked something, over the rest of the app.
    private var isAsking: Bool {
        settings != nil || question != nil || tagForm != nil || templateForm != nil || templateQuestion != nil
            || sharedTemplate != nil
    }

    private func isEnabled(_ command: Command) -> Bool {
        // The others are keys of the text (EDITING-8.1).
        if typing != nil || isAsking, let key = command.key, !key.contains("⌘") { return false }
        switch command {
        // Another library would take the place of the one whose settings a person is changing.
        case .addLibrary, .libraryMenu: return settings == nil
        case .square, .playsAnimated, .hideRestricted: return true
        case .stackSets: return shown != nil && !sets.isEmpty
        // What is set keeps the row there in a narrow window (FILTERBAR-25.1).
        case .filter: return hasGrid && viewer == nil && (tab == nil || !isFiltered && filterBar?.expression == nil)
        case .search: return tab == nil ? hasSearchField : shown != nil && viewer == nil
        case .larger where viewer != nil: return zoom.map { $0.scale < Self.largestScale } ?? false
        case .smaller where viewer != nil: return zoom?.isZoomed ?? false
        case .larger: return restingLayout.size < GridSizes.largest
        case .smaller: return restingLayout.size > 0
        case .settings: return canOpenSettings
        case .refresh: return open != nil
        case .back: return viewer != nil || places.count > (tab == .collections ? 0 : 1)
        case .showAllPhotos, .showUnfiled, .showUntagged, .showAllTags, .sortMenu: return shown != nil
        case .folderSortMenu: return shown?.folders.isEmpty == false
        // The form would take the place of what a person is typing or is asked.
        case .addTag, .addCategory, .saveAsTemplate, .importTemplate:
            return shown != nil && canChangeTags && !isAsking
        case .includeSubfolders:
            if case .folder = places.last { return shown != nil && !isSet(places.last) }
            return false
        case .openPhoto: return viewer == nil && selected != nil && !areSeveralSelected
        case .previous: return viewer?.previous != nil
        case .next: return viewer?.next != nil
        case .details: return viewer?.isFullScreen == false
        case .row: return viewer?.isFullScreen == false && surroundings.device == .mac
        case .tags: return viewer?.canChange == true && surroundings.device != .mac
        case .actualSize: return zoom != nil
        case .playPause, .skipBack, .skipForward, .loop: return isVideoOpen
        case .rate0, .rate1, .rate2, .rate3, .rate4, .rate5, .fewerStars, .moreStars: return viewer?.canChange == true
        case .select: return surroundings.device != .mac && viewer == nil && (isSelecting || !grid.sections.isEmpty)
        case .selectAll: return viewer == nil && !grid.sections.isEmpty
        case .selectNone: return viewer == nil && selected != nil
        case .copy, .share: return viewer != nil || selected != nil
        case .makePrivate, .favorite: return !isPartlyRead && (viewer != nil || selected != nil)
        }
    }

    /// How a photo of the grid is drawn. It is asked for each thumbnail that scrolls in, so it answers from memory: each
    /// refresh finds out which thumbnails there are. `Observation` tells a view that asked when the answer changes, also
    /// where the refresh gave an equal list.
    public func cell(of photo: PhotoPath) -> Cell? {
        guard let item = shown?.item(photo) else { return nil }
        let files = cellFiles.files(of: photo, moves: cellFiles.hasLooked && moving.contains(photo))
        return Cell(item, files: files, isSquare: kept.isSquare)
    }

    /// Whether a place is there, also one that a person has just left. One that is hidden is not (BROWSE-28.2).
    public func isThere(_ place: Place) -> Bool {
        shown?.path(from: [place]) == [place]
    }

    /// The menu on a photo or a stack, by a right click or a long press, or that of the open photo. On one of several selected
    /// photos, it is about all of them.
    public func menu(on photo: PhotoPath) -> [FileMenuItem] {
        let photos = together(with: photo)
        // A view that draws the menu of the open photo hears when this changes.
        let arePrivate = viewer != nil ? arePrivate : open?.arePrivate(photos) == true
        let stack = viewer == nil ? gridOrder.stack(with: photo) : nil
        let isStack = stack?.pages.count == photos.count
        var items = menu(on: photos, isOpen: viewer != nil, isAlone: photos.count == 1, arePrivate: arePrivate)
        // What several photos have, and what is about the stack (BROWSE-82.1).
        if isStack, let files = items.first?.files {
            items.insert(FileMenuItem(action: .open, title: text("打開"), files: files), at: 0)
            if !isPartlyRead { items.append(FileMenuItem(action: .endSet, title: text("取消套圖"), files: files)) }
        }
        return items
    }

    /// What `更多` has while the selecting goes on (SELECTION-17.1). A line of it is done with `choose` on any of the
    /// selected photos.
    public var selectionMenu: [FileMenuItem] {
        guard isSelecting else { return [] }
        // A view draws this one too.
        return menu(on: selectedPhotos, isOpen: false, isAlone: false, arePrivate: arePrivate)
            .filter { $0.action != .share }
    }

    /// - Parameter isAlone: Whether it has the lines that are only about one photo.
    private func menu(on photos: [PhotoPath], isOpen: Bool, isAlone: Bool, arePrivate: Bool) -> [FileMenuItem] {
        guard let photo = photos.first, shown?.item(photo) != nil, let folder = open?.folder else { return [] }
        let files = photos.map { folder.appendingPathComponent($0.path, isDirectory: false) }
        func item(_ action: FileMenuItem.Action, _ title: String) -> FileMenuItem {
            FileMenuItem(action: action, title: title, files: files)
        }
        let isMac = surroundings.device == .mac
        var items = isAlone && !isOpen ? [item(.open, text("打開"))] : []
        items += [item(.copy, text("拷貝")), item(.share, text("分享…"))]
        // A view that draws one of these menus hears when this changes.
        if canChangePhotos {
            let areFavorite = isOpen ? areFavorite : areFavorite(photos)
            let heart = Command.favorite.title(isViewing: isOpen, areFavorite: areFavorite)
            items.append(item(areFavorite ? .unfavorite : .favorite, heart))
        }
        if isAlone || isMac { items.append(item(.openElsewhere, text("用其他 App 打開"))) }
        // The Finder opens a window for each folder.
        if isMac, photos.allSatisfy({ $0.folder == photo.folder }) { items.append(Self.showInFinder(files)) }
        if isOpen || isAlone && places.last != Place(folderOf: photo) {
            items.append(item(.showInFolder, text("在資料夾中顯示")))
        }
        guard canChangePhotos else { return items }
        let title = Command.makePrivate.title(isViewing: isOpen, arePrivate: arePrivate)
        return items + [item(arePrivate ? .endPrivate : .makePrivate, title)]
    }

    /// The menu on a folder in the sidebar or above the photos. Empty for every other place.
    public func menu(on place: Place) -> [FileMenuItem] {
        guard case .folder(let path) = place, let shown, shown.row(of: place) != nil,
            let folder = open?.folder?.appendingPathComponent(path, isDirectory: true)
        else { return [] }
        var items = surroundings.device == .mac ? [Self.showInFinder([folder])] : []
        if isPartlyRead { return items }
        if shown.hasPhotos(inFolder: path) {
            let (action, title) = sets.contains(path) ? (Action.endSet, text("取消套圖")) : (.makeSet, text("設為套圖"))
            items.append(FileMenuItem(action: action, title: title, files: [folder]))
        }
        let inside = shown.foldersWithPhotos(in: path)
        if !inside.isEmpty {
            let (action, title) =
                sets.isSuperset(of: inside)
                ? (Action.endSetsInside, text("取消裡面的套圖")) : (.makeSetsInside, text("將裡面的資料夾設為套圖"))
            items.append(FileMenuItem(action: action, title: title, files: [folder]))
        }
        return items
    }

    /// Does what a line of the menu on a folder says, but for `showInFinder`, which the view does with its files.
    public func choose(_ action: FileMenuItem.Action, on place: Place) {
        guard let path = place.folder, let shown, !isPartlyRead else { return }
        let isOfOne = action == .makeSet || action == .endSet
        let folders = isOfOne ? [path].filter(shown.hasPhotos) : shown.foldersWithPhotos(in: path)
        switch action {
        case .makeSet, .makeSetsInside: open?.change(folders, areSets: true)
        case .endSet, .endSetsInside: open?.change(folders, areSets: false)
        default: return
        }
        // What the person does is there at once, also while the grid still glides.
        showPhotos(atOnce: true)
    }

    private typealias Action = FileMenuItem.Action

    private static func showInFinder(_ files: [URL]) -> FileMenuItem {
        FileMenuItem(action: .showInFinder, title: text("在 Finder 中顯示"), files: files)
    }

    // MARK: The app

    /// The app was started.
    public func start() {
        isStarted = true
        forgetSharedTemplates()
        forgetLent()
        let unsavedLastTime = unsavedLastTime
        if let last = kept.libraries.first { open(last.id) }
        guard unsavedLastTime > 0 else { return }
        self.unsavedLastTime = unsavedLastTime
        showTexts()
        // After one more start, the app says nothing of these.
        write(forgetting: [])
    }

    /// The app came back to the front.
    /// - Parameter wasAway: Whether another app was in front. It was not where only an alert of the system was.
    public func comeToFront(wasAway: Bool = true) {
        isAway = false
        showCover()
        lookAgainAtWebVideo()
        showSound()
        if wasAway {
            if surroundings.device != .mac, case .setPrivate = gone {
                gone = nil
                showTexts()
            }
            open?.comeToFront()
            readTemplates()
        }
    }

    /// The app is not in front any more.
    public func leaveFront() {
        saveTyped()
        isAway = true
        showCover()
        showSound()
    }

    /// The part of the window for the photos has this width, in points. `isCompact` is the system's narrow layout, as on
    /// an iPhone held upright.
    public func fit(width: Double, isCompact: Bool) {
        let new = GridSizes(width: width, isCompact: isCompact)
        if new != sizes {
            sizes = new
            letGo()
            restingLayout = sizes.layout(restingLayout.size)
        }
        let isNarrow = surroundings.device == .iPhone || surroundings.device == .iPad && isCompact
        if isNarrow != (tab != nil) { changeWidth(isNarrow: isNarrow) }
    }

    public func perform(_ command: Command) {
        guard isEnabled(command) else { return }
        switch command {
        // The view opens the menu, or the system's picker.
        case .addLibrary, .libraryMenu, .sortMenu, .folderSortMenu, .importTemplate: break
        case .saveAsTemplate: askForTemplateName()
        case .addTag: addItem(.addTag)
        case .addCategory: addItem(.addCategory)
        case .filter where tab != nil:
            asksForRow.toggle()
            showFilters()
        case .filter:
            change { $0.hidesFilterBar = $0.hidesFilterBar != true }
            showFilters()
        case .search: goToSearch()
        case .openPhoto: selected.map(view)
        case .previous: viewer?.previous.map(jump)
        case .next: viewer?.next.map(jump)
        case .details: toggleDetails()
        case .row: toggleRow()
        case .tags: goToTags()
        case .actualSize: showActualSize()
        case .playPause:
            setPlaying(viewer?.isPlaying == false)
            movePointer()
        case .skipBack: skip(by: -skipSeconds)
        case .skipForward: skip(by: skipSeconds)
        case .loop: setLoops(!loops)
        case .rate0: rate(0)
        case .rate1: rate(1)
        case .rate2: rate(2)
        case .rate3: rate(3)
        case .rate4: rate(4)
        case .rate5: rate(5)
        case .fewerStars: rate(max(rating - 1, 0))
        case .moreStars: rate(min(rating + 1, 5))
        case .select: if isSelecting { endSelecting() } else { beginSelecting() }
        case .selectAll:
            beginSelecting()
            select { $0.selectAll() }
        case .selectNone: select { $0.selectNone() }
        case .copy: take(.copy)
        case .share: take(.share)
        case .makePrivate: performMakePrivate()
        case .favorite: changeHearts(of: viewer.map { [$0.photo] } ?? selectedPhotos, gives: !areFavorite)
        case .settings: open?.openSettings()
        case .back where viewer != nil: closePhoto()
        case .back: go(to: path.dropLast())
        case .showAllPhotos: show(.allPhotos)
        case .showUnfiled: show(.unfiled)
        case .showUntagged: show(.untagged)
        case .showAllTags: show(.allTags)
        case .refresh:
            noteRefreshAsked()
            open?.refresh()
        case .larger where viewer != nil: zoom(by: 1.5)
        case .smaller where viewer != nil: zoom(by: 1 / 1.5)
        case .larger: setSize(restingLayout.size + 1, around: photoInTheMiddle)
        case .smaller: setSize(restingLayout.size - 1, around: photoInTheMiddle)
        case .square: change { $0.isSquare.toggle() }
        case .playsAnimated:
            change { $0.playsAnimated = $0.playsAnimated != true }
            open?.playsAnimated = kept.playsAnimated == true
            playInGrid()
        case .includeSubfolders:
            change { $0.withSubfolders.toggle() }
            showPhotos()
        case .stackSets:
            change { $0.libraries[0].stacksSets = !stacksSets }
            showPhotos()
        case .hideRestricted:
            change { $0.hidesRestricted.toggle() }
            noteHidingChanged()
            tagTexts = TagTexts()
            if kept.hidesRestricted { dropTagWork() }
            showEverything()
            if kept.hidesRestricted { open?.hidingWasTurnedOn() }
        }
    }

    /// Returns once no opening, refresh, update, or save that the app began is under way. Waiting for a time to pass, or
    /// for another program to change something, is none of these.
    public func finishWork() async {
        await work.finish()
    }

    /// Whether a video begins again at its end (VIEWER-43.1).
    var loops: Bool { kept.stopsVideos != true }

    /// How many seconds `skipBack` and `skipForward` go.
    public var skipSeconds: Int { kept.skip ?? 5 }

    public func setSkipSeconds(_ seconds: Int) {
        if Self.skipChoices.contains(seconds) { change { $0.skip = seconds } }
    }

    public func setLoops(_ loops: Bool) {
        change { $0.stopsVideos = !loops }
        showViewer()
        movePointer()
    }

    /// Changes what the app keeps on the device, and writes it. What the core keeps of a library goes where no library in
    /// the list is any more (BROWSE-42.1).
    func change(_ change: (inout Kept) -> Void) {
        var new = kept
        change(&new)
        guard new != kept else { return }
        let placesLeft = kept.paths.subtracting(new.paths)
        kept = new
        write(forgetting: placesLeft)
    }

    /// Writes what the app keeps on the device, one time after another.
    private func write(forgetting paths: Set<String>) {
        var kept = kept
        kept.unsaved = unsaved > 0 ? unsaved : nil
        work.begin()
        writing = Task { [writing, folder = surroundings.ownFolder] in
            await writing?.value
            let isWritten = await Self.write(kept, in: folder, forgetting: paths)
            if isWritten { hidesNextTime = kept.hidesRestricted }
            let isNotKept = !isWritten && self.kept.hidesRestricted && !hidesNextTime
            if isNotKept != isHidingNotKept {
                isHidingNotKept = isNotKept
                showTexts()
            }
            work.end()
        }
    }

    /// Keeps how many photos have a change that is not saved, for the next start.
    func noteUnsaved() {
        let count =
            losesUnsaved ? 0 : (left + [open].compactMap(\.self)).reduce(0) { $0 + $1.changes.unsavedPhotos.count }
        guard count != unsaved else { return }
        unsaved = count
        write(forgetting: [])
    }

    /// Gives whether the device has it.
    @concurrent private static func write(_ kept: Kept, in folder: URL, forgetting paths: Set<String>) async -> Bool {
        // First, so that an app that is ended meanwhile still has the paths in its list. Where it fails, the app goes on.
        for path in paths { try? Library.forget(URL(fileURLWithPath: path, isDirectory: true), keptIn: folder) }
        // Where the device has no room, the app goes on, and the next change is another try.
        return (try? kept.write(in: folder)) != nil
    }

    /// The folder of a library was found, and the library is not opened there yet. Returns once the list says so, and what
    /// was kept at the place before is gone: to most disks, `Trip` and `TRIP` are one place.
    private func note(_ folder: URL, of library: KeptLibrary.ID) async {
        guard let place = kept.libraries.firstIndex(where: { $0.id == library }),
            kept.libraries[place].path != folder.path
        else { return }
        change { $0.libraries[place].path = folder.path }
        await writing?.value
    }

    // MARK: Libraries

    /// A person chose a folder to add as a library.
    public func choose(_ folder: URL) {
        begin(Wish(.add(folder)))
        lookAtTheFolder(folder)
    }

    /// A person showed where the folder of a library in the list is now.
    public func locate(_ library: LibraryEntry.ID, at folder: URL) {
        guard kept.libraries.contains(where: { $0.id == library }) else { return }
        begin(Wish(.locate(library, at: folder)))
        lookAtTheFolder(folder)
    }

    public func open(_ library: LibraryEntry.ID) {
        guard let place = kept.libraries.firstIndex(where: { $0.id == library }) else { return }
        begin(nil)
        if open?.id != library {
            leaveLibrary()
            change { $0.libraries.insert($0.libraries.remove(at: place), at: 0) }
            // What was changed there before goes on in the new opening.
            let changes = left.first { $0.id == library }?.changes ?? PhotoChanges()
            left.removeAll { $0.id == library }
            open = OpenLibrary(
                kept.libraries[0], changes, surroundings, downloads, work,
                noteFolder: { [weak self] in await self?.note($0, of: library) },
                tell: { [weak self] in self?.hear(of: $1, from: $0) })
            open?.playsAnimated = kept.playsAnimated == true
            (path, otherPaths, asksForRow) = ([.allPhotos], [:], false)
            if tab != nil { tab = .library }
            fingers = nil
            letGo()
            readTemplates()
        }
        open?.refresh()
        showEverything()
    }

    /// Nothing is lost by it: what was typed is saved, and a change that is not saved goes on.
    private func leaveLibrary() {
        leavePhoto()
        giveUpTaking()
        giveUpDrops()
        endSelecting()
        tagTexts = TagTexts()
        dropTagWork()
        searching?.cancel()
        (narrowing, searchText) = (Narrowing(), "")
        guard let open else { return }
        open.leave()
        if !open.changes.areDone { left.append(open) }
        self.open = nil
    }

    public func remove(_ library: LibraryEntry.ID) {
        guard kept.libraries.contains(where: { $0.id == library }) else { return }
        if open?.id == library { endTyping() }
        saveFirst(Wish(.remove(library)))
    }

    /// Answers `question`.
    public func answer(agree: Bool) {
        guard let asked = question, let wish else { return }
        begin(agree ? wish : nil)
        guard agree else { return }
        switch wish.kind {
        case .make(let name, let access): makeLibrary(name, access, for: wish)
        case .share(let contents, let name): handOut(contents, named: name, for: wish)
        case .remove(let library):
            for library in libraries(of: wish) { library.forgetChanges() }
            let wasOpen = open?.id == library
            if wasOpen { leaveLibrary() }
            left.removeAll { $0.id == library }
            change { $0.libraries.removeAll { $0.id == library } }
            noteUnsaved()
            if wasOpen, let next = kept.libraries.first { return open(next.id) }
            begin(nil)
            showEverything()
        case .quit:
            begin(nil)
            losesUnsaved = true
            endApp()
        case .change(let edit, _):
            begin(nil)
            change(edit, agreed: asked)
        case .beginRecord(let photo, let editing):
            begin(nil)
            open?.changes.agreed.insert(photo)
            begin(editing)
            // Also what was kept for the photo until the person agreed.
            open?.saveChangesAgain()
        case .deleteTemplate(let name):
            begin(nil)
            deleteTemplate(named: name)
        case .endPrivate(let photos):
            begin(nil)
            endPrivate(photos, agreed: asked)
        case .add, .locate, .readTemplate: break
        }
    }

    /// Takes a new wish in the place of the one before, of which nothing more comes.
    func begin(_ wish: Wish?) {
        (self.wish, question, templateQuestion, wishProblem) = (wish, nil, nil, nil)
        if case .quit = wish?.kind { isQuitting = true } else { isQuitting = false }
        showTexts()
    }

    private func end(_ wish: Wish, problem: String) {
        guard self.wish === wish else { return }
        (self.wish, wishProblem) = (nil, problem)
        showTexts()
    }

    /// Finds out what the folder of `wish` is, and goes on from there.
    private func lookAtTheFolder(_ folder: URL) {
        guard let wish else { return }
        let name = folder.lastPathComponent
        work.begin()
        Task {
            defer { work.end() }
            do {
                let found = try await ChosenFolder.look(
                    at: folder, listed: kept.libraries, surroundings.folderAccess)
                guard self.wish === wish else { return }
                take(found, named: name, for: wish)
                if case .listsNothing = found { lookAgain(at: folder, for: wish) }
            } catch {
                let problem = Problem.folderNotFound.words(library: name, in: nil) { _ in false }
                end(wish, problem: problem)
            }
        }
    }

    /// A share can list a folder as empty while it is not (BROWSE-6.2).
    private func lookAgain(at folder: URL, for wish: Wish) {
        wish.waitsFor = folder.lastPathComponent
        showTexts()
        Task {
            try? await surroundings.clock.sleep(for: .seconds(5))
            if self.wish === wish { lookAtTheFolder(folder) }
        }
    }

    private func take(_ found: ChosenFolder, named name: String, for wish: Wish) {
        switch (found, wish.kind) {
        case (.listsNothing, _): break
        case (.listed(let library), _): open(library)
        case (.library(let access), .locate(let library, _)):
            change { kept in
                guard let place = kept.libraries.firstIndex(where: { $0.id == library }) else { return }
                kept.libraries[place].access = access
            }
            // Another folder can be another library, so nothing is left of the one before.
            if open?.id == library { leaveLibrary() }
            open(library)
        case (.library(let access), _): add(name, access)
        case (.other, .locate(let library, _)):
            let old = kept.libraries.first { $0.id == library }?.name ?? ""
            end(wish, problem: text("「\(name)」不是照片庫，裡面沒有設定，也沒有標籤清單。「\(old)」還是打不開。"))
        case (.other(let access, let isPartOfALibrary), _):
            begin(Wish(.make(name: name, access: access)))
            let warning = text("這個資料夾裡已經有照片庫的檔案，可能是還沒同步完的照片庫。如果是，請等它同步完再加入。")
            question = Question(
                title: text("把「\(name)」變成照片庫？"),
                text: text("會在「\(name)」裡建立資料夾 _photocase，標籤會寫在照片旁邊的檔案 _photocase.json 裡。照片本身不會更動，也不會搬動。")
                    + (isPartOfALibrary ? warning : ""),
                agree: text("變成照片庫"))
        }
    }

    private func makeLibrary(_ name: String, _ access: Data, for wish: Wish) {
        work.begin()
        Task {
            defer { work.end() }
            do {
                try await ChosenFolder.makeLibrary(access, surroundings.folderAccess)
                // A library that was opened meanwhile stays open, and this one is in the list.
                if self.wish === wish { add(name, access) } else { list(name, access) }
            } catch {
                let reason = Problem(error).words(library: name, in: nil) { Library.isOwnFile($0) }
                end(wish, problem: text("沒能把「\(name)」變成照片庫。") + reason)
            }
        }
    }

    @discardableResult private func list(_ name: String, _ access: Data) -> KeptLibrary {
        let library = KeptLibrary(access: access, name: name)
        change { $0.libraries.append(library) }
        showLibraries()
        return library
    }

    private func add(_ name: String, _ access: Data) {
        open(list(name, access).id)
    }

    /// Does once more what `notice` offers, or else tries again the library that is `unavailable`. One that is open stays
    /// open, with its settings.
    public func tryAgain() {
        let isOfChanges =
            isHidingNotKept || unsavedChange != nil || unfinishedTagChange != nil || unsavedSets != nil
        if isHidingNotKept { write(forgetting: []) }
        open?.tryTagsAgain()
        for library in openLibraries { library.saveChangesAgain() }
        downloadAgain()
        if !isOfChanges || open?.problem != nil || open?.settings?.problem != nil { open?.tryAgain() }
        showTexts()
    }

    private func hear(of event: OpenLibrary.Event, from library: OpenLibrary) {
        noteUnsaved()
        left.removeAll { $0.changes.areDone }
        // The text about the last time does not stand before one that offers to try again (EDITING-12.1).
        if unsavedChange != nil { unsavedLastTime = 0 }
        if case .lost(let photo) = event { lost.append(photo) }
        if case .lostFolders(let folders) = event { lostFolders.append(folders) }
        switch event {
        // The opening of a library that was removed meanwhile can have begun to keep it anew.
        case .closed(let folder): if !kept.paths.contains(folder.path) { write(forgetting: [folder.path]) }
        case .changed where library === open: showEverything()
        case .refreshed where library === open:
            wishProblem = nil
            showEverything()
            noteRefreshEnded()
            if library.isRefreshing == false { goOnAfterRefresh() }
            savedTemplates.read(kept.libraries[0])
        case .lost where library === open:
            showViewer()
            showTexts()
        case .followed(let edits) where library === open:
            follow(edits)
            showEverything()
        case .ended(let change, let end) where library === open: take(end, of: change)
        case .cameBack(let tags) where library === open:
            tagTexts.back = tags
            showTexts()
        case .changed, .refreshed, .lost, .lostFolders, .progressed, .followed, .ended, .cameBack: showTexts()
        }
        goOnWithWish()
    }

    /// Opens the library that is `unavailable` without the file that it lacks, until that is there again or the library is
    /// opened the next time (BROWSE-38.2).
    public func openWithoutFile() {
        open?.openWithoutFile()
    }

    // MARK: Places

    /// A person chose a place in the sidebar, or a card in `選集`.
    public func show(_ place: Place) {
        show(path: [place])
    }

    /// A person opened a place from another one, to which they can go back.
    public func enter(_ place: Place) {
        // Beside the open category, a Mac has the list of all of them (TAGMANAGER-1.1).
        if surroundings.device == .mac, place.isBesideCategories, path.last?.isBesideCategories == true {
            return go(to: path.dropLast() + [place])
        }
        go(to: path + [place])
    }

    private func go(to path: [Place]) {
        if shown != nil { move(to: path, in: tab) }
    }

    /// Goes to the last of some places, in a narrow window those of a tab.
    func move(to path: [Place], in tab: AppTab?) {
        if tab != self.tab || path.last != self.path.last {
            giveUpTaking()
            endSelecting()
            asksForRow = false
        }
        if tab != self.tab {
            if let last = self.tab { otherPaths[last] = self.path }
            self.tab = tab
            closePanel()
        }
        self.path = path
        // A Mac asks for another name in the line of the item, which is not there any more.
        (tagTexts, showsAddedItem, editedTag) = (TagTexts(), false, nil)
        leavePhoto()
        showPhotos()
        showTexts()
    }

    /// Goes to the folder that a photo is in, with the photo on the screen.
    public func showInFolder(_ photo: PhotoPath) {
        guard shown?.item(photo) != nil else { return }
        enter(Place(folderOf: photo))
        // The search text or a condition may not find it any more.
        guard place(of: photo) != nil else { return }
        if surroundings.device == .mac {
            chosen.select(only: photo)
            showSelection()
        }
        bringInView(photo)
    }

    public func fold(_ section: SidebarSection.Kind, _ isFolded: Bool) {
        change { kept in
            if isFolded { kept.folded.insert(section.rawValue) } else { kept.folded.remove(section.rawValue) }
        }
        showSidebar()
    }

    /// Folds the folders, or the categories and tags, above the photos of the place that is shown, or shows them again.
    /// It is the same for every folder, and for every category.
    public func foldInside(_ isFolded: Bool) {
        guard grid.insideTitle != nil else { return }
        let word = places.last?.folder == nil ? Look.Folded.tags : Look.Folded.folders
        change { if isFolded { $0.folded.insert(word) } else { $0.folded.remove(word) } }
        showPhotos()
    }

    public func sortFolders(by key: FolderOrder.Key) {
        sortFolders(in: FolderOrder(key, ascending: key.directions[0].value))
    }

    public func sortFolders(ascending: Bool) {
        sortFolders(in: FolderOrder(folderOrder.key, ascending: ascending))
    }

    private func sortFolders(in order: FolderOrder) {
        guard isEnabled(.folderSortMenu) else { return }
        change { $0.libraries[0].folderOrder = order }
        showPhotos()
    }

    // MARK: The grid

    public func sort(by key: PhotoOrder.Key) {
        sort(in: PhotoOrder(key, ascending: key.directions[0].value))
    }

    public func sort(ascending: Bool) {
        sort(in: PhotoOrder(sortMenu.order.key, ascending: ascending))
    }

    private func sort(in order: PhotoOrder) {
        // That of a set is its own, and says nothing of the library's (BROWSE-80.1).
        guard open != nil, !isSet(places.last) else { return }
        change { $0.libraries[0].order = order }
        showPhotos()
    }

    /// A click on a Mac, or a tap.
    public func press(_ photo: PhotoPath, with keys: SelectionKeys = []) {
        guard place(of: photo) != nil else { return }
        if !keys.isEmpty { beginSelecting() }
        switch surroundings.device {
        case .mac: select { $0.press(photo, with: keys) }
        case _ where isSelecting: select { $0.press(photo, with: keys.isEmpty ? .command : keys) }
        case .iPad: view(photo)
        case .iPhone:
            guard restingLayout.size < 2 else { return view(photo) }
            setSize(restingLayout.size + 1, around: photo)
            bringInView(photo)
        }
    }

    public enum Direction: Sendable, CaseIterable {
        case left, right, up, down
    }

    /// An arrow key.
    /// - Parameter extends: Whether ⇧ is held.
    public func moveSelection(_ direction: Direction, extends: Bool = false) {
        guard surroundings.device != .iPhone, let first = grid.sections.first?.items.first else { return }
        var next = first.photo
        if let place = selected.flatMap(place) {
            let (section, item) = direction.next(
                from: place, counts: grid.sections.map(\.items.count), columns: restingLayout.columns,
                empty: emptyPlaces)
            next = grid.sections[section].items[item].photo
        }
        if extends { beginSelecting() }
        select { $0.press(next, with: extends ? .shift : []) }
        bringInView(next)
    }

    /// Where a photo is in the grid on the screen.
    func place(of photo: PhotoPath) -> (section: Int, item: Int)? {
        guard var item = gridOrder.places[photo] else { return nil }
        for (section, count) in grid.sections.map(\.items.count).enumerated() {
            if item < count { return (section, item) }
            item -= count
        }
        return nil
    }

    func bringInView(_ photo: PhotoPath) {
        requests += 1
        inView = PhotoInView(photo: gridOrder.cell(of: photo) ?? photo, request: requests)
    }

    @ObservationIgnored private var requests = 0

    /// Leaves the open photo, and what the app says of photos, for another place.
    private func leavePhoto() {
        forgetPhoto()
        (inView, leftOut, saysHowToMakePrivate) = (nil, nil, false)
        (lost, lostFolders, unsavedLastTime, changedCopies) = ([], [], 0, [])
    }

    // MARK: Settings

    /// Changes what is entered in the settings.
    public func enterSettings(_ change: (inout OrganizingRules) -> Void) {
        open?.enter { change(&$0.entered) }
        showSettings()
    }

    /// Restricts a category or a tag that was picked from the menu.
    public func restrict(_ tag: TagPath) {
        open?.enter { $0.restrict(tag) }
        showSettings()
    }

    /// Takes a tag off the restricted ones, with its old names.
    public func takeOffRestriction(of tag: TagPath) {
        open?.enter { $0.takeOff(tag) }
        showSettings()
    }

    public func saveSettings() {
        open?.save()
    }

    /// Closes the settings and forgets what was entered.
    public func closeSettings() {
        open?.closeSettings()
    }
}

// MARK: - From what is known to what is on the screen

extension AppModel {
    func showEverything() {
        noteTheFolder()
        showLibraries()
        showPhotos()
        showTemplates()
        dropWhatIsHidden()
        showSettings()
        showTexts()
    }

    /// The list says where the open library is now, and whether it could be opened.
    private func noteTheFolder() {
        guard let open else { return }
        change { kept in
            kept.libraries[0].isMissing = open.isMissing
            kept.libraries[0].access = open.access
            if let library = open.library { kept.libraries[0].isFound(at: library.folder) }
        }
    }

    private func showLibraries() {
        libraries = kept.libraries.map { library in
            let hasNamesake = kept.libraries.count { $0.name == library.name } > 1
            return LibraryEntry(
                id: library.id, name: library.name, detail: hasNamesake ? library.above : nil,
                isOpen: library.id == open?.id, isMissing: library.isMissing)
        }
    }

    var libraryName: String { open == nil ? "" : kept.libraries[0].name }

    /// Shows the photos of `path`, where any may be shown, and what goes with them.
    /// - Parameter atOnce: As that of `draw`.
    func showPhotos(atOnce: Bool = false) {
        open?.isHiding = kept.hidesRestricted
        let photos = open?.photos(hiding: kept.hidesRestricted)
        if photos !== shown {
            shown = photos
            if let photos { narrowing.follow(photos) }
            lookForText()
        }
        if let files = open?.files, files !== cellFiles {
            cellFiles = files
            lookAtGridAgain()
        }
        if isPartlyRead != (open?.isPartlyRead == true) { isPartlyRead.toggle() }
        noteSets()
        leaveOutWhatIsHidden()
        if let shown {
            let place = path.last
            leavePlacesThatAreGone(shown)
            if path.last != place {
                endSelecting()
                asksForRow = false
            }
            draw(shown, atOnce: atOnce)
            allTags = shown.allTags
        } else {
            // Not even where the person was is told, but `path` still has it. The page of `選集` says why.
            let isPage = tab == .collections
            (places, grids, self.photos) = isPage ? ([], [], []) : ([.allPhotos], [Grid()], [GridPhotos()])
            (drawn, allTags) = (nil, [])
            letGo()
        }
        showSortMenu()
        showSets()
        showOpenPhoto()
        leaveWhatIsGone()
        showFilters()
        showSidebar()
        showMain()
        showCover()
        playInGrid()
    }

    /// The order of the place, and what can be chosen there: a set has but one (BROWSE-80.1).
    private func showSortMenu() {
        let isInASet = isSet(places.last)
        let order = isInASet ? .byFilename : order
        sortMenu = SortMenu(
            order: order,
            keys: PhotoOrder.Key.allCases.filter { !isInASet || $0 == order.key }.map {
                SortMenu.Choice($0, title: $0.title)
            },
            directions: order.key.directions.filter { !isInASet || $0.value == order.ascending })
        folderSortMenu = FolderSortMenu(folderOrder)
        let lines = places.last.map(menu(on:)) ?? []
        setMenu = lines.filter { $0.action != .showInFinder }
    }

    /// That of the library, which every place has but a set.
    public var order: PhotoOrder {
        open == nil ? PhotoOrder(.taken, ascending: false) : kept.libraries[0].order
    }

    private var folderOrder: FolderOrder { open == nil ? .first : kept.libraries[0].folderOrder }

    /// `shown.folders` as the person has them. It is made anew here where it is of other photos than are shown now, so that
    /// no order and no number is ever that of photos which are hidden since.
    var folders: SortedFolders? {
        if sortedFolders?.shown !== shown || sortedFolders?.order != folderOrder {
            sortedFolders = shown.map { SortedFolders($0, in: folderOrder) }
        }
        return sortedFolders
    }

    /// Shows what the search text and the conditions find now. All that does not depend on them stays as it is.
    func showResult() {
        if let shown { draw(shown) }
        showSets()
        if let photo = viewing?.photo { keepInGrid(photo) }
        leaveWhatIsGone()
        showFilters()
        playInGrid()
    }

    /// Selects no photo that the grid does not have, and brings none on the screen.
    private func leaveWhatIsGone() {
        chosen.follow(gridOrder)
        showSelection()
        if let photo = inView?.photo, place(of: photo) == nil { inView = nil }
    }

    private func showCover() {
        let covers = isAway && open?.restrictsSome == true && surroundings.device != .mac
        if covers != isCovered { isCovered = covers }
    }

    /// Makes the grids, or as much of them as has changed.
    /// - Parameter atOnce: Whether what is new comes also while a finger or a glide moves the grid.
    private func draw(_ shown: ShownPhotos, atOnce: Bool = false) {
        let look = Look(
            order: order, size: restingLayout.size, withSubfolders: kept.withSubfolders,
            hidesRestricted: kept.hidesRestricted, sets: sets, stacksSets: stacksSets,
            folderOrder: folderOrder, folded: Look.Folded(kept.folded), tab: tab)
        // A place that is opened from what `搜尋` found has all of its photos.
        let others = narrowing.result(in: shown, byText: tab == nil)
        var results = path.map { _ in others }
        if tab == .search {
            let looksForNothing = narrowing.found.text.isEmpty && !narrowing.conditions.isSet
            results[0] = looksForNothing ? .nothingYet(shown) : narrowing.result(in: shown)
        }
        var new = Drawn(
            shown: shown, path: path, look: look, isFound: results.map(\.isFound), narrowedTo: results.map(\.wanted))
        if let drawn, new.isElsewhere(than: drawn) {
            forgetFilesInGrid()
            letGo()
        }
        let isPinching = fingers != nil
        if !atOnce, let drawn, drawn.isWaiting || drawn.shown !== shown || drawn.look.sets != sets,
            new.isSameLook(as: drawn), isPinching || isGridMoving?() == true, photos.allSatisfy(shown.hasAll),
            grids.map(\.inside).allSatisfy(shown.hasAll)
        {
            // The photos and the folders stay as they are under the finger, and while the grid glides (BROWSE-51.2). What is
            // gone or hidden goes at once, and so does another order of these folders.
            new = drawn
            (new.look.size, new.look.folderOrder, new.look.folded) = (look.size, look.folderOrder, look.folded)
            // `showSize` lets them in once the fingers are lifted.
            if isPinching { new.isWaiting = true } else { drawAtRest() }
        } else if let drawn, new.hasPhotos(of: drawn), isPinching || !drawn.isWaiting {
            new.isWaiting = drawn.isWaiting
        } else if isPinching, !atOnce, let drawn, path == drawn.path, look.tab == drawn.look.tab {
            // The photos stay until the fingers are lifted, but for those that are hidden now (BROWSE-23.1).
            if look.hidesRestricted { photos = zip(path, photos).map { shown.left(of: $1, at: $0, look) } }
            new.isWaiting = true
        } else {
            photos = zip(path, results).map { shown.inGrid(of: $0, look, found: $1.isFound) }
        }
        new.wanted = zip(photos, results).map { photos, result in result.wanted.map { photos.isEmpty ? $0 : "" } }
        let old = drawn
        drawn = new
        if let old, new.hasGrids(of: old) { return }
        if let old, new.hasPhotosAndTexts(of: old) {} else { gridsByPeriod = [:] }
        if places != path { places = path }
        // The page of `選集` is no place.
        grids = path.isEmpty ? [] : path.indices.dropLast().map { grid(of: $0, new) } + [grid(at: restingLayout.size)]
    }

    /// The grid of one of the places, with the lines of its folders as `showSets` has them.
    private func grid(of index: Int, _ drawn: Drawn) -> Grid {
        var grid = Grid(
            drawn.path[index], photos: photos[index], in: drawn.shown, drawn.look, wanted: drawn.narrowedTo[index],
            isSearched: drawn.look.tab == .search && index == 0)
        _ = grid.inside.mark(sets)
        return grid
    }

    /// The photos of the last place in the sections of a size. The same one each time, until the photos are others.
    public func grid(at size: Int) -> Grid {
        guard var drawn, let place = drawn.path.last else { return grid }
        drawn.look.size = size
        let period = drawn.look.at(place).period
        if let grid = gridsByPeriod[period] { return grid }
        let grid = grid(of: drawn.path.count - 1, drawn)
        gridsByPeriod[period] = grid
        return grid
    }

    /// How long the sections of the last grid are at a size, or nil where it is not divided: in a set, and in a narrow window.
    func sectionPeriod(at size: Int) -> DatePeriod? {
        guard var look = drawn?.look, let place = drawn?.path.last else { return nil }
        look.size = size
        return look.at(place).sectionPeriod
    }

    /// The grid gets the sections of its size, and, where two fingers held them back, the photos that came meanwhile.
    func showSize() {
        if drawn?.isWaiting == true || waitingForRest != nil { showPhotos() } else if let shown { draw(shown) }
    }

    /// Finds out which folders are sets: those with a shown photo of their own (BROWSE-66.1). It is worked out here once for
    /// everything that is drawn.
    private func noteSets() {
        let now: Set<String> = open?.sets.filter { shown?.hasPhotos(inFolder: $0) == true } ?? []
        if now != sets { sets = now }
    }

    /// Has the lines of folders say it.
    private func showSets() {
        if folders != nil { sortedFolders?.mark(sets) }
        // Those for the other sizes, too, which the zoom draws.
        for (period, grid) in gridsByPeriod {
            var inside = grid.inside
            if inside.mark(sets) { gridsByPeriod[period]?.inside = inside }
        }
        for index in grids.indices {
            var inside = grids[index].inside
            if inside.mark(sets) { grids[index].inside = inside }
        }
    }

    func isFolded(_ section: SidebarSection.Kind) -> Bool { kept.folded.contains(section.rawValue) }

    private func drawAtRest() {
        if waitingForRest != nil { return }
        waitingForRest = Task { [weak self] in
            while self?.isGridMoving?() == true { try? await Task.sleep(for: .milliseconds(200)) }
            self?.waitingForRest = nil
            self?.showPhotos()
        }
    }

    private func showSidebar() {
        let rows: [(SidebarSection.Kind, String, [PlaceRow])]
        if let shown {
            rows = [
                (.library, libraryName, shown.library), (.pins, text("釘選"), shown.pins),
                (.folders, text("資料夾"), folders?.rows ?? []),
            ]
        } else if case .reading = mainArea, let library = kept.libraries.first {
            // Before `start` it is not open yet.
            rows = [(.library, library.name, PlaceRow.ofEveryLibrary)]
        } else {
            rows = []
        }
        sidebar = rows.filter { !$0.2.isEmpty }.map { kind, title, rows in
            SidebarSection(kind: kind, title: title, isFolded: isFolded(kind), rows: rows)
        }
        collections = sectionsOfCollections()
    }

    private func showMain() {
        canOpenWithoutFile = open?.lacksOneFile ?? false
        main = mainArea
    }

    private var mainArea: MainArea {
        guard let open else {
            if !isStarted, let next = kept.libraries.first { return .reading(text("正在讀取「\(next.name)」…")) }
            return wish?.waitsFor.map { .reading(words(.listsNothing, library: $0)) } ?? .noLibrary
        }
        if shown != nil {
            switch places.last {
            case .allTags, .category, .sameNames: return .allTags
            case .allPhotos, .unfiled, .untagged, .favorites, .tag, .folder, nil: return .photos
            }
        }
        guard let problem = open.problem else {
            // `activity` says it then, and more of it (BROWSE-48.2).
            return .reading(currentActivity == nil ? text("正在讀取「\(libraryName)」…") : "")
        }
        var words = words(problem, library: libraryName)
        if open.lacksOneFile { words += text("可以不等它就打開，但是私密照片可能會出現。") }
        // Where it is only the switch that keeps the photos away (BROWSE-29.2).
        if open.photos != nil {
            words += text("現在沒辦法知道哪些照片是私密的，所以全部先不顯示。關掉「隱藏私密照片」就看得到。")
        }
        if case .listsNothing = problem { return .reading(words) }
        return .unavailable(words)
    }

    /// What is wrong, without a name that is hidden (BROWSE-28.2).
    func words(_ problem: Problem, library name: String) -> String {
        problem.words(library: name, in: open?.folder, mayName: mayName)
    }

    func mayName(_ file: String) -> Bool {
        !kept.hidesRestricted || shown.mayName(file)
    }

    private func showSettings() {
        settings = open?.settings.map {
            SettingsScreen(
                $0, everything: open?.photos?.whileShowing, restricted: open?.restrictedTags ?? [],
                isSaving: open?.isSaving ?? false)
        }
        canOpenSettings = open?.library != nil && !isPartlyRead
    }

    func showTexts() {
        if open?.restrictsSome == true { saysHowToMakePrivate = false }
        showMain()
        showTagForm()
        showTemplateForm()
        notice = currentNotice
        activity = currentActivity
        isRefreshing = open?.isRefreshing ?? false
    }

    private var currentNotice: Notice? { noticeOfProblem ?? noticeOfNoPrivatePhoto }

    /// The first of several problems (BROWSE-26.2), or what the app says of photos that are gone from the screen.
    private var noticeOfProblem: Notice? {
        if kept.hidesRestricted, isHidingNotKept {
            return Notice(
                text: text("這台裝置沒能存下「隱藏私密照片」，可能是沒有空間了。下次打開時，私密照片會顯示出來。"), offersToTryAgain: true)
        }
        var noticeOfPrivate: Notice?
        if case .setPrivate = gone {
            // A photo that is not saved is not private yet (EDITING-17.1).
            if let noticeOfChanges { return noticeOfChanges }
            noticeOfPrivate = gone.map(notice)
        }
        if let leftOut {
            let texts = [leftOut.text, noticeOfPrivate?.text].compactMap(\.self)
            return Notice(
                text: texts.joined(separator: "\n"), offersToTryAgain: false,
                offersToHide: noticeOfPrivate?.offersToHide == true)
        }
        let losses = lost.map(words) + lostFolders.map(words)
        if !losses.isEmpty { return Notice(text: losses.joined(separator: "\n"), offersToTryAgain: false) }
        if let gone { return notice(of: gone) }
        if unsavedLastTime > 0 {
            return Notice(text: text("上次有 \(unsavedLastTime) 張照片的更改沒有存好。"), offersToTryAgain: false)
        }
        if let wishProblem { return Notice(text: wishProblem, offersToTryAgain: false) }
        if let refusal = tagTexts.refusal { return Notice(text: refusal.text, offersToTryAgain: false) }
        if open != nil, let name = wish?.waitsFor {
            return Notice(text: words(.listsNothing, library: name), offersToTryAgain: false)
        }
        if let editing = open?.settings, let problem = editing.problem, let open {
            return Notice(
                text: text("「\(libraryName)」的設定還沒有存好，剛才輸入的內容都還在。") + words(problem, library: libraryName),
                offersToTryAgain: editing.isRefreshed && !open.isSaving)
        }
        if let noticeOfChanges { return noticeOfChanges }
        if let (library, sets) = unsavedSets { return Notice(text: words(sets, of: library), offersToTryAgain: true) }
        if let notice = noticeOfTags { return notice }
        if let problem = open?.settingsProblem {
            return Notice(
                text: text("沒能打開「\(libraryName)」的設定。") + words(problem, library: libraryName),
                offersToTryAgain: false)
        }
        if let notice = noticeOfCopies { return notice }
        // Without photos, the main part tells it.
        guard let open, shown != nil else { return nil }
        if let problem = open.problem {
            return Notice(text: words(problem, library: libraryName), offersToTryAgain: true)
        }
        if let text = Problem.words(unreadable: open.unreadable, library: libraryName, mayName: mayName) {
            return Notice(text: text, offersToTryAgain: true)
        }
        guard kept.hidesRestricted, open.photos?.hidesNotKnown == true else { return nil }
        return Notice(
            text: text("「\(libraryName)」裡有些照片的標籤還讀不到，所以先不顯示。關掉「隱藏私密照片」就看得到。"),
            offersToTryAgain: true)
    }

    /// The first change that is not saved.
    private var noticeOfChanges: Notice? {
        unsavedChange.map { Notice(text: words($1, of: $0), offersToTryAgain: true) }
    }

    /// What takes long (BROWSE-24.3).
    private var currentActivity: Activity? {
        if let activityOfTaking { return activityOfTaking }
        guard let text = waitingForDownload else { return activityInTheLibrary }
        guard let activity = activityInTheLibrary else { return Activity(text: text) }
        return Activity(text: activity.text + " " + text, progress: activity.progress)
    }

    private var activityInTheLibrary: Activity? {
        guard let open else { return nil }
        if open.isSaveSlow || open.isSaveOfSetsSlow { return Activity(text: text("正在儲存…")) }
        if open.isTagChangeSlow { return changingTags(open.tagProgress) }
        guard open.isRefreshSlow else { return nil }
        let firstTime =
            isPartlyRead ? text("（第一次會比較久，讀完以後才能更改）") : open.isFirstTime ? text("（第一次會比較久）") : ""
        // The numbers count the hidden photos too.
        let hides = kept.hidesRestricted
        guard let progress = open.progress else {
            let finding =
                hides || open.filesFound == 0 ? text("正在找照片…") : text("正在找照片：\(open.filesFound) 個檔案")
            return Activity(text: finding + firstTime)
        }
        guard !hides, progress.total > 0 else { return Activity(text: text("正在更新照片清單…") + firstTime) }
        // Before the first photo and after the last one, the refresh is at the tag files of all folders.
        let updating =
            switch progress.done {
            case 0: text("正在更新照片清單：先讀標籤，共 \(progress.total) 張")
            case progress.total: text("正在更新照片清單：再核對標籤，共 \(progress.total) 張")
            default: text("正在更新照片清單：\(progress.done)／\(progress.total)")
            }
        return Activity(text: updating + firstTime, progress: progress)
    }
}
