import PhotocaseCore

// What a person narrows the photos of a place down with, as values (`docs/specs/filter-bar/spec.md`). The views draw
// these and decide nothing (ADR-0013).

/// One of the four capsules, each with a panel of its own.
public enum FilterFacet: Hashable, Sendable, CaseIterable {
    case kind, rating, tags, other
}

/// The row above the grid.
public struct FilterBar: Equatable, Sendable {
    /// The capsule before the others. Nil where the search text is plain.
    public var expression: Expression?
    /// One for each `FilterFacet`, in their order.
    public var capsules: [Capsule]
    /// How many photos the grid has, such as `12 張`, beside the button that clears everything. Nil while no condition is
    /// set.
    public var count: String?

    /// How the search text was understood, or what is wrong with it.
    public struct Expression: Equatable, Sendable {
        public var text: String
        public var state: State
        /// What the pointer on it, and assistive technology, tell: how white space, `OR`, `-`, and brackets are read.
        public var help: String

        public enum State: Sendable {
            /// It applies, and is marked as a capsule is in which something is set.
            case marked
            /// Nothing of it applies yet.
            case unfinished
            case mistake
        }

        public init(text: String, state: State, help: String) {
            self.text = text
            self.state = state
            self.help = help
        }
    }

    public struct Capsule: Equatable, Sendable {
        public var facet: FilterFacet
        /// What is set in it, or its name.
        public var title: String
        /// Whether something is set.
        public var isMarked: Bool
        /// What the pointer on it, and assistive technology, tell.
        public var help: String

        public init(facet: FilterFacet, title: String, isMarked: Bool, help: String) {
            self.facet = facet
            self.title = title
            self.isMarked = isMarked
            self.help = help
        }
    }

    public init(expression: Expression? = nil, capsules: [Capsule], count: String? = nil) {
        self.expression = expression
        self.capsules = capsules
        self.count = count
    }
}

/// What is open under a capsule.
public struct FilterPanel: Equatable, Sendable {
    public var facet: FilterFacet
    /// The options, each group under its title. Empty for the tags.
    public var groups: [Group]
    /// Only for the tags.
    public var tags: TagChoices?
    /// The app's own switches that stand there too (`AppModel.state(of:)`).
    public var switches: [Command]
    /// What explains the panel, at its end.
    public var footer: String?

    public struct Group: Equatable, Sendable {
        public var title: String
        public var options: [Option]

        public init(title: String, options: [Option]) {
            self.title = title
            self.options = options
        }
    }

    public struct Option: Equatable, Sendable {
        public var option: FilterOption
        public var title: String
        /// How many photos it finds. Nil until that is known.
        public var count: Int?
        public var isChosen: Bool

        public init(option: FilterOption, title: String, count: Int?, isChosen: Bool) {
            self.option = option
            self.title = title
            self.count = count
            self.isChosen = isChosen
        }
    }

    public init(
        facet: FilterFacet, groups: [Group] = [], tags: TagChoices? = nil, switches: [Command] = [],
        footer: String? = nil
    ) {
        self.facet = facet
        self.groups = groups
        self.tags = tags
        self.switches = switches
        self.footer = footer
    }
}

/// The categories and tags in their panel.
public struct TagChoices: Equatable, Sendable {
    /// What is entered in the panel's field.
    public var searchText: String
    public var requirement: PhotoFilter.TagRequirement
    public var requirements: [SortMenu.Choice<PhotoFilter.TagRequirement>]
    /// Whether a person can choose one of `requirements` now.
    public var canChooseRequirement: Bool
    /// The tree, or what was found by `searchText`.
    public var lines: [Line]
    /// What stands there without a line.
    public var emptyText: String?

    public enum State: Sendable {
        case off, required, excluded
    }

    public struct Line: Equatable, Sendable {
        public var tag: TagPath
        public var title: String
        /// How many photos have it. Nil until that is known.
        public var count: Int?
        /// The name of the system's symbol beside it, and that of its colour, as `PlaceRow` has them.
        public var symbol: String
        public var color: String?
        public var state: State
        /// What assistive technology calls the state, such as `要有`.
        public var stateText: String
        /// What the pointer on its box tells: what a press does.
        public var help: String
        /// How many tags inside it are required or excluded.
        public var chosenInside: Int
        /// Whether `inside` is unfolded.
        public var isOpen: Bool
        public var inside: [Line]

        public init(
            tag: TagPath, title: String, count: Int?, symbol: String, color: String? = nil, state: State,
            stateText: String, help: String, chosenInside: Int = 0, isOpen: Bool = false, inside: [Line] = []
        ) {
            self.tag = tag
            self.title = title
            self.count = count
            self.symbol = symbol
            self.color = color
            self.state = state
            self.stateText = stateText
            self.help = help
            self.chosenInside = chosenInside
            self.isOpen = isOpen
            self.inside = inside
        }
    }

    public init(
        searchText: String = "", requirement: PhotoFilter.TagRequirement,
        requirements: [SortMenu.Choice<PhotoFilter.TagRequirement>], canChooseRequirement: Bool, lines: [Line],
        emptyText: String? = nil
    ) {
        self.searchText = searchText
        self.requirement = requirement
        self.requirements = requirements
        self.canChooseRequirement = canChooseRequirement
        self.lines = lines
        self.emptyText = emptyText
    }
}

/// What is offered under the search field for a text that is typed there: a tag, or a folder.
public struct SearchSuggestion: Hashable, Sendable {
    public var place: Place
    /// Whether the tag is offered to be excluded, and not to be required.
    public var isExcluded: Bool
    /// Such as `不含 類型 › 漫畫` or `旅行 › 京都`.
    public var title: String
    /// The name of the system's symbol beside it. A tag and a folder can have one title.
    public var symbol: String
    /// What assistive technology says of it, such as `資料夾 旅行 › 京都`.
    public var spokenTitle: String

    public init(place: Place, isExcluded: Bool = false, title: String, symbol: String, spokenTitle: String) {
        self.place = place
        self.isExcluded = isExcluded
        self.title = title
        self.symbol = symbol
        self.spokenTitle = spokenTitle
    }
}

/// What a search text can be, and what it finds, for a person who has typed nothing yet.
public struct SearchExample: Equatable, Sendable {
    /// Such as `京都 OR 大阪`.
    public var text: String
    /// Such as `有京都，或有大阪`.
    public var meaning: String

    public init(text: String, meaning: String) {
        self.text = text
        self.meaning = meaning
    }
}

// MARK: - What a person does

extension AppModel {
    /// The search field has this text now.
    /// - Parameter isFinished: Whether no input method is still at work in it: the system's field knows
    ///   (`markedTextRange`, `hasMarkedText()`).
    public func search(_ text: String, isFinished: Bool = true) {
        if text != searchText { searchText = text }
        narrowing.isUnfinished = !isFinished
        guard isFinished, text != narrowing.sought else { return }
        narrowing.look(for: text)
        lookForText()
        showResult()
    }

    /// Return was pressed in the search field.
    public func submitSearch() {
        guard hasSearchField, !narrowing.isUnfinished, !narrowing.expression.hasSigns, let shown else { return }
        var taken: [SearchWord] = []
        for word in narrowing.expression.words where word.isExcluded {
            // A condition on the tag alone would bring back the photos of such a folder.
            let looked = ComparedText(word.text)
            if shown.namedFolders.contains(where: { $0.names.contains(where: looked.isIn) }) { continue }
            let named = shown.namedTags.filter { $0.isNamed(word.text) }
            for tag in named.compactMap(\.place.tag) { narrowing.set(tag, .excluded) }
            if !named.isEmpty { taken.append(word) }
        }
        if !taken.isEmpty { search(narrowing.rest(without: taken)) }
    }

    public func accept(_ suggestion: SearchSuggestion) {
        guard suggestions.contains(suggestion) else { return }
        let rest = narrowing.rest(without: narrowing.suggestingWords)
        if let tag = suggestion.place.tag {
            narrowing.set(tag, suggestion.isExcluded ? .excluded : .required)
        } else {
            enter(suggestion.place)
            // The text narrows nothing down there, and has its result again when the person goes back (FILTERBAR-26.1).
            if tab != nil { return }
        }
        search(rest)
    }

    /// What stands in the search field while it is empty.
    public var searchPrompt: String {
        guard tab != nil, let shown, let place = places(in: .search).first, place != .allPhotos else {
            return text("搜尋")
        }
        return text("在「\(shown.title(of: place, isNarrow: true))」中搜尋")
    }

    /// The examples that stand in the place of the suggestions while the search field has the cursor, or in a narrow window
    /// in that of the photos, which are there where a tag was chosen from the suggestions, or another condition is set.
    public var searchExamples: [SearchExample] {
        hasSearchField && searchText.isEmpty && (tab == nil || !isFiltered) ? SearchExample.all : []
    }

    /// An example was chosen.
    public func accept(_ example: SearchExample) {
        if searchExamples.contains(example) { search(example.text) }
    }

    /// A capsule was pressed.
    public func openPanel(_ facet: FilterFacet) {
        (narrowing.facet, narrowing.unfolded, narrowing.tagText) = (facet, [], "")
        // The row, and the panel with it, stays when the last condition is taken off there.
        if tab != nil { asksForRow = true }
        showFilters()
    }

    public func closePanel() {
        narrowing.facet = nil
        showFilters()
    }

    /// Sets an option of the open panel, or takes it off.
    public func toggle(_ option: FilterOption) {
        switch option {
        case .kind(let kind): narrowing.conditions.kinds.formSymmetricDifference([kind])
        case .format(let format): narrowing.conditions.formats.formSymmetricDifference([format])
        case .minimumRating(let rating):
            narrowing.conditions.minimumRating = rating == narrowing.conditions.minimumRating ? 0 : rating
        case .tag(let tag): return pressBox(of: tag)
        case .untagged: narrowing.conditions.untaggedOnly.toggle()
        case .favorite: narrowing.conditions.favoritesOnly.toggle()
        }
        showResult()
    }

    /// The box of a category or a tag was pressed.
    public func pressBox(of tag: TagPath) {
        guard let line = filterPanel?.tags?.line(tag) else { return }
        narrowing.set(tag, line.state.next)
        showResult()
    }

    /// Its name, or any other part of its line, was pressed.
    public func pressName(of tag: TagPath) {
        guard filterPanel?.tags?.line(tag)?.inside.isEmpty == false else { return pressBox(of: tag) }
        narrowing.unfolded.formSymmetricDifference([tag.key])
        showFilters()
    }

    public func require(_ requirement: PhotoFilter.TagRequirement) {
        narrowing.conditions.requirement = requirement
        showResult()
    }

    /// The field of the panel for tags has this text now.
    public func findTags(_ text: String) {
        narrowing.tagText = text
        showFilters()
    }

    /// Takes every condition off.
    public func clearFilters() {
        (narrowing.conditions, asksForRow) = (PhotoFilter(), false)
        showResult()
    }
}

// MARK: - From there to what is on the screen

extension AppModel {
    /// Whether the grid is on the screen, with the search field above it (FILTERBAR-3.2), or on the page of `搜尋`.
    var hasSearchField: Bool { hasGrid && viewer == nil && looksForText }

    var hasGrid: Bool { shown != nil && places.last?.isOfAllTags == false }

    /// Looks for the search text, and gives up any search before this one (FILTERBAR-14.2).
    func lookForText() {
        searching?.cancel()
        let (text, expression) = (narrowing.sought, narrowing.expression)
        // Nothing of it applies, so it finds every photo.
        if expression.summary.isEmpty { return narrowing.take(FoundByText(text, expression, nil)) }
        let last = narrowing.found
        guard let shown, last.text != text || last.isOld || last.photos?.among !== shown else { return }
        work.begin()
        searching = Task {
            defer { work.end() }
            let found = await FoundByText.look(for: text, expression, among: shown)
            guard let found, !Task.isCancelled else { return }
            narrowing.take(found)
            showResult()
        }
    }

    /// Shows the row, the open panel, and what is offered under the search field.
    func showFilters() {
        var bar = hasGrid ? FilterBar(narrowing, count: photos.last?.count ?? 0) : nil
        if !looksForText { bar?.expression = nil }
        // In a narrow window it is there only while it is of use (FILTERBAR-25.1).
        let isHidden = tab == nil ? kept.hidesFilterBar == true : !asksForRow && !narrowing.conditions.isSet
        if isHidden, bar?.expression == nil { bar = nil }
        if bar != filterBar { filterBar = bar }

        if bar == nil || viewing != nil { narrowing.facet = nil }
        var panel: FilterPanel?
        if let facet = narrowing.facet, let shown, let place = places.last {
            let isThere = shown.isThere(
                place, withSubfolders: kept.withSubfolders && !isSet(place),
                found: looksForText ? narrowing.found.photos?.isFound : nil)
            panel = FilterPanel(facet, narrowing, in: shown, isThere: isThere)
        }
        if panel != filterPanel { filterPanel = panel }

        let suggestions =
            hasGrid && looksForText
            ? folders.map { narrowing.suggestions(in: $0.shown, $0.named, at: places.last) } ?? [] : []
        if suggestions != self.suggestions { self.suggestions = suggestions }

        if narrowing.conditions.isSet != isFiltered { isFiltered.toggle() }
        // Another device could have restricted any tag that nobody knows of (FILTERBAR-9.1).
        let text = narrowing.conditions.text(namesTags: shown != nil)
        if text != filterText { filterText = text }
    }
}
