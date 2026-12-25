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
    /// The place that was chosen in the sidebar, and those that were opened from there, one after another. The last one
    /// is on the screen.
    public private(set) var places = [Place.allPhotos]
    /// One for each of `places`, since a swipe back shows the one below while the finger moves.
    public private(set) var grids = [Grid()]
    /// That of the last place.
    public var grid: Grid { grids.last ?? Grid() }
    /// The photo that is selected. It changes with every arrow key, so it is not in `grid` with all the photos.
    public private(set) var selected: PhotoPath?
    /// The photo that the view brings on the screen, and keeps there while two fingers change the size. Where a menu or
    /// a key changes it, the view keeps the photo in the middle.
    public private(set) var inView: PhotoInView?
    public private(set) var layout = GridLayout(size: 2, columns: 1, width: 0, spacing: 0, edge: 0, scale: 1)
    public private(set) var allTags: [PlaceRow] = []
    public private(set) var sortMenu = SortMenu(order: PhotoOrder(.taken, ascending: false), keys: [], directions: [])
    /// The screen for the organizing rules, or nil while it is closed.
    public private(set) var settings: SettingsScreen?
    public private(set) var question: Question?
    public private(set) var activity: Activity?
    public private(set) var notice: Notice?

    /// Whether the system asks for less motion.
    public var reducesMotion = false

    public init(_ surroundings: Surroundings) {}

    public func state(of command: Command) -> CommandState {
        CommandState(title: "", help: "", isEnabled: false)
    }

    /// How a photo of the grid is drawn. It is asked for each thumbnail that scrolls in, so it answers from memory: each
    /// refresh finds out which thumbnails there are and which files are downloaded. `Observation` tells a view that asked
    /// when the answer changes, also where the refresh gave an equal list.
    public func cell(of photo: PhotoPath) -> Cell? { nil }

    /// The menu on a photo, by a right click or a long press.
    public func menu(on photo: PhotoPath) -> [FileMenuItem] { [] }

    /// The menu on a folder in the sidebar or above the photos. Empty for every other place.
    public func menu(on place: Place) -> [FileMenuItem] { [] }

    // MARK: The app

    /// The app was started.
    public func start() {}

    /// The app came back to the front.
    public func comeToFront() {}

    /// The part of the window for the photos has this width, in points. `isCompact` is the system's narrow layout, as on
    /// an iPhone held upright.
    public func fit(width: Double, isCompact: Bool) {}

    public func perform(_ command: Command) {}

    /// Returns once no opening, refresh, update, or save that the app began is under way. Waiting for a time to pass, or
    /// for another program to change something, is none of these.
    public func finishWork() async {}

    // MARK: Libraries

    /// A person chose a folder to add as a library.
    public func choose(_ folder: URL) {}

    /// A person showed where the folder of a library in the list is now.
    public func locate(_ library: LibraryEntry.ID, at folder: URL) {}

    public func open(_ library: LibraryEntry.ID) {}

    public func remove(_ library: LibraryEntry.ID) {}

    /// Answers `question`.
    public func answer(agree: Bool) {}

    /// Does once more what `notice` offers, or else tries again the library that is `unavailable`. One that is open stays
    /// open, with its settings.
    public func tryAgain() {}

    /// Opens the library that is `unavailable` without the file that it lacks, until that is there again or the library is
    /// opened the next time (BROWSE-38.1).
    public func openWithoutFile() {}

    // MARK: Places

    /// A person chose a place in the sidebar.
    public func show(_ place: Place) {}

    /// A person opened a place from another one, to which they can go back.
    public func enter(_ place: Place) {}

    /// Goes to the folder that a photo is in, with the photo on the screen.
    public func showInFolder(_ photo: PhotoPath) {}

    public func fold(_ section: SidebarSection.Kind, _ isFolded: Bool) {}

    // MARK: The grid

    public func sort(by key: PhotoOrder.Key) {}

    public func sort(ascending: Bool) {}

    /// Two fingers are now `scale` times as far apart as when they came down, around a photo.
    public func pinch(to scale: Double, around photo: PhotoPath?) {}

    /// The fingers were lifted.
    public func endPinch() {}

    /// A click on a Mac, or a tap.
    public func press(_ photo: PhotoPath) {}

    public enum Direction: Sendable, CaseIterable {
        case left, right, up, down
    }

    /// An arrow key.
    public func moveSelection(_ direction: Direction) {}

    // MARK: Settings

    /// Changes what is entered in the settings.
    public func enterSettings(_ change: (inout OrganizingRules) -> Void) {}

    /// Restricts a category or a tag that was picked from the menu.
    public func restrict(_ tag: TagPath) {}

    /// Takes a tag off the restricted ones, with its old names.
    public func takeOffRestriction(of tag: TagPath) {}

    public func saveSettings() {}

    /// Closes the settings and forgets what was entered.
    public func closeSettings() {}
}
