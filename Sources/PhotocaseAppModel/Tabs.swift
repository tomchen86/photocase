import PhotocaseCore

// The tabs of a narrow window (BROWSE-60.1): which one a person is in, and what each of them has. A wide window has the
// sidebar instead, and `tab` is nil.

extension AppTab {
    /// The one that has a place as its own, and not only on the way from another one: All Photos is a tab itself.
    init(of path: [Place]) { self = path.first == .allPhotos ? .library : .collections }

    /// Where it begins. The page of `選集` is no place, and `搜尋` begins with the place that it looks in.
    fileprivate func beginning(of path: [Place]) -> [Place] {
        switch self {
        case .library: [.allPhotos]
        case .collections: []
        case .search: [path.first ?? .allPhotos]
        }
    }
}

extension AppModel {
    /// A person pressed a tab, also the one that they are in.
    public func choose(_ tab: AppTab) {
        guard let last = self.tab else { return }
        if tab == last {
            let beginning = tab.beginning(of: path)
            if path != beginning || viewer != nil { return move(to: beginning, in: tab) }
            if tab == .search { searchRequest += 1 } else { topRequest += 1 }
        } else {
            // While nothing can be shown, what it had stays as it is.
            let before = shown == nil ? otherPaths[tab] : nil
            move(to: tab == .search ? pathOfSearch : before ?? places(in: tab), in: tab)
        }
    }

    /// Those of a tab, also of one that is not on the screen, whose views stay for when a person comes back.
    public func places(in tab: AppTab) -> [Place] {
        if tab == self.tab { return places }
        let beginning = tab.beginning(of: [])
        guard let shown, let path = otherPaths[tab], !path.isEmpty else { return beginning }
        let there = shown.path(from: path)
        // All Photos is there for a place that is gone, and is no place to come back to.
        return there.last == .allPhotos && there != beginning ? there.dropLast() : there
    }

    /// Goes where a person looks for photos, with the cursor in the field.
    func goToSearch() {
        if tab != nil {
            let place = tab == .search ? path.first : pathOfSearch.first
            if tab != .search || path.count > 1 { move(to: [place ?? .allPhotos], in: .search) }
        }
        searchRequest += 1
    }

    /// `搜尋` looks in the place that a person comes from, and is as they left it where it did so before (FILTERBAR-26.1).
    private var pathOfSearch: [Place] {
        let place = path.last.flatMap { $0.isOfAllTags ? nil : $0 } ?? .allPhotos
        let last = places(in: .search)
        return last.first == place ? last : [place]
    }

    /// Shows places that a person did not open from the one where they are.
    func show(path: [Place]) {
        guard shown != nil else { return }
        move(to: path, in: tab.map { _ in AppTab(of: path) })
    }

    /// Whether the search text narrows the last of `places` down: in a narrow window only what `搜尋` begins with.
    var looksForText: Bool { tab == nil || tab == .search && places.count == 1 }

    /// The window got narrow or wide. The place stays, with those to go back to, and so does the open photo.
    func changeWidth(isNarrow: Bool) {
        if isNarrow {
            tab = AppTab(of: path)
            otherPaths = [:]
            if !searchText.isEmpty {
                let place = pathOfSearch
                if let tab { otherPaths[tab] = path }
                (tab, path) = (.search, place)
            }
        } else {
            if tab == .search {
                // Where the person came from has the places to go back to.
                let before = [AppTab.collections, .library].map(places).first { $0.last == path.first }
                path = (before ?? []) + path.dropFirst(before == nil ? 0 : 1)
            } else if !searchText.isEmpty {
                searchText = ""
                narrowing.look(for: "")
                lookForText()
            }
            if path.isEmpty { path = [.allPhotos] }
            (tab, otherPaths) = (nil, [:])
        }
        asksForRow = false
        // The new grid stands where the last one did, and not at the photo that was open before.
        if viewing == nil { inView = nil }
        showPhotos()
        showTexts()
    }

    /// Leaves the places that are gone. All Photos, which is shown for one without any above it, is a tab of its own
    /// (BROWSE-11.1).
    func leavePlacesThatAreGone(_ shown: ShownPhotos) {
        // The page of `選集` is always there.
        if path.isEmpty { return }
        path = shown.path(from: path)
        guard let tab, path.last == .allPhotos, tab == .collections || path.count > 1 else { return }
        otherPaths[tab] = path.dropLast()
        (self.tab, path) = (.library, [.allPhotos])
    }
}

// MARK: - What `選集` has

extension AppModel {
    /// The sections of the page, or none where the window has none or nothing can be shown (BROWSE-61.2).
    func sectionsOfCollections() -> [SidebarSection] {
        guard tab != nil, let shown else { return [] }
        var folders = shown.cards.folders
        _ = folders.mark(sets)
        let sections: [(SidebarSection.Kind, String, [PlaceRow])] = [
            (.pins, text("已釘選"), (shown.cards.favorites.map { [$0] } ?? []) + shown.cards.pins),
            (.folders, text("資料夾"), folders),
            (.tags, Place.allTags.title, shown.cards.tags), (.organizing, text("整理"), shown.cards.organizing),
        ]
        // All Tags is where the first tag is made.
        return sections.filter { !$0.2.isEmpty || $0.0 == .tags }.map { kind, title, rows in
            var section = SidebarSection(kind: kind, title: title, isFolded: isFolded(kind), rows: rows)
            if kind == .tags { section.place = .allTags }
            return section
        }
    }
}
