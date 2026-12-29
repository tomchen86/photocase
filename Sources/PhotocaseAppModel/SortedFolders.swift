import PhotocaseCore

// The order of the folders, which a person chooses for each library (BROWSE-71.1).

/// The folders of some shown photos in that order, made once for everything that lists them.
struct SortedFolders {
    let shown: ShownPhotos
    let order: FolderOrder
    /// The lines of the sidebar.
    private(set) var rows: [PlaceRow]
    /// The cards of `選集`.
    private(set) var cards: [PlaceRow]
    /// Those of `rows`, one after another.
    let named: [NamedPlace]

    init(_ shown: ShownPhotos, in order: FolderOrder) {
        (self.shown, self.order) = (shown, order)
        (rows, cards) = (shown.folders.sortedAtEachLevel(in: order), shown.cards.folders.sorted(in: order))
        if order == .first {
            named = shown.namedFolders
        } else {
            let byPlace = Dictionary(shown.namedFolders.map { ($0.place, $0) }, uniquingKeysWith: { first, _ in first })
            named = rows.places.compactMap { byPlace[$0] }
        }
    }

    /// Has them say which of them are these sets.
    mutating func mark(_ sets: Set<String>) {
        _ = rows.mark(sets)
        _ = cards.mark(sets)
    }
}

extension [PlaceRow] {
    /// The folders directly in one place, which are in the first order, in another one.
    func sorted(in order: FolderOrder) -> [PlaceRow] {
        /// Those with the same number stay as they are, and those without one come last, in both directions.
        func sorted(by number: (PlaceRow) -> Int?) -> [PlaceRow] {
            let numbers = map(number)
            return indices.sorted { one, other in
                switch (numbers[one], numbers[other]) {
                case (let number?, let otherNumber?) where number != otherNumber:
                    order.ascending ? number < otherNumber : number > otherNumber
                case (nil, _?): false
                case (_?, nil): true
                default: one < other
                }
            }.map { self[$0] }
        }
        return switch order.key {
        case .name: order.ascending ? self : reversed()
        case .count: sorted { $0.count ?? 0 }
        case .newest: sorted { $0.cover?.taken?.time.number }
        }
    }

    fileprivate func sortedAtEachLevel(in order: FolderOrder) -> [PlaceRow] {
        if order == .first { return self }
        return sorted(in: order).map { row in
            var row = row
            if !row.inside.isEmpty { row.inside = row.inside.sortedAtEachLevel(in: order) }
            return row
        }
    }

    /// Those of each line and of the lines inside it.
    fileprivate var places: [Place] { flatMap { [$0.place] + $0.inside.places } }
}

extension FolderOrder {
    /// That of a library until a person chooses one, in which `ShownPhotos` has the folders.
    static let first = FolderOrder(.name, ascending: true)
}

extension FolderOrder.Key {
    var title: String {
        switch self {
        case .name: text("名稱")
        case .count: text("照片數量")
        case .newest: text("最新的照片")
        }
    }

    /// The first one is that with which a person begins.
    var directions: [SortMenu.Choice<Bool>] {
        switch self {
        case .name: PhotoOrder.Key.filename.directions
        case .count: [SortMenu.Choice(false, title: text("多的在前")), SortMenu.Choice(true, title: text("少的在前"))]
        case .newest: PhotoOrder.Key.taken.directions
        }
    }
}

extension FolderSortMenu {
    init(_ order: FolderOrder) {
        self.init(
            order: order, keys: FolderOrder.Key.allCases.map { SortMenu.Choice($0, title: $0.title) },
            directions: order.key.directions)
    }
}
