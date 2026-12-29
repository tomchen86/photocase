import Foundation
import PhotocaseCore

/// Photos with each order that a person can choose, and the titles of their dates, made beforehand: to sort tens of
/// thousands of names takes longer than a person waits. The photos themselves are by date taken, the newest first.
final class SortedPhotos: Sendable {
    /// What they were made from.
    let list: PhotoList
    let items: [PhotoItem]
    /// For each key, the places of the photos in `items`, ascending and descending.
    private let places: [PhotoOrder.Key: [Bool: [Int]]]
    let dates: DateTitles

    init(_ list: PhotoList, locale: Locale) {
        let items = list.items.sorted(in: PhotoOrder(.taken, ascending: false), locale: locale)
        (self.list, self.items) = (list, items)
        places = Dictionary(
            uniqueKeysWithValues: PhotoOrder.Key.allCases.map { key in
                let indices = items.indices(by: key, locale: locale)
                return (key, [true: indices.ascending, false: indices.descending])
            })
        dates = DateTitles(of: items)
    }

    /// Mostly the photos of `last`, of which some are not as they were: what is almost in order takes much less time to sort.
    init(_ list: PhotoList, after last: SortedPhotos, locale: Locale) {
        let new = list.items
        let indices = Dictionary(zip(new.map(\.photo), new.indices), uniquingKeysWith: { first, _ in first })
        var isAdded = [Bool](repeating: true, count: new.count)
        // Where each photo of `last` is in the list, each place once: a list that is damaged can have a photo twice.
        let now = last.items.map { item -> Int? in
            guard let index = indices[item.photo], isAdded[index] else { return nil }
            isAdded[index] = false
            return index
        }
        let added = new.indices.filter { isAdded[$0] }
        func isOther(_ old: PhotoItem, _ item: PhotoItem, for key: PhotoOrder.Key) -> Bool {
            switch key {
            case .taken: old.taken != item.taken
            case .filename: false
            case .title: old.record.values.title != item.record.values.title
            case .rating: old.taken != item.taken || old.record.values.rating != item.record.values.rating
            }
        }
        let orders = PhotoOrder.Key.allCases.map { key -> (key: PhotoOrder.Key, ascending: [Int], descending: [Int]) in
            let isMoved = zip(last.items, now).map { old, index in index.map { isOther(old, new[$0], for: key) } ?? true
            }
            // Those that have moved come after all that are in order.
            func order(_ ascending: Bool) -> [Int] {
                guard let places = last.places[key]?[ascending] else { return Array(new.indices) }
                return (places.filter { !isMoved[$0] } + places.filter { isMoved[$0] }).compactMap { now[$0] } + added
            }
            let sorted = new.indices(by: key, locale: locale, after: (order(true), order(false)))
            return (key, sorted.ascending, sorted.descending)
        }
        let taken = orders.first { $0.key == .taken }?.descending ?? []
        var places = [Int](repeating: 0, count: new.count)
        for (place, index) in taken.enumerated() { places[index] = place }
        let items = taken.map { new[$0] }
        (self.list, self.items, dates) = (list, items, DateTitles(of: items, after: last.dates))
        self.places = Dictionary(
            uniqueKeysWithValues: orders.map { order in
                (order.key, [true: order.ascending.map { places[$0] }, false: order.descending.map { places[$0] }])
            })
    }

    /// Photos of which nobody asks for an order or for dates.
    init(unsorted items: [PhotoItem]) {
        (list, self.items, places, dates) = (PhotoList(items: items), items, [:], DateTitles(of: []))
    }

    private init(_ list: PhotoList, items: [PhotoItem], places: [PhotoOrder.Key: [Bool: [Int]]], dates: DateTitles) {
        (self.list, self.items, self.places, self.dates) = (list, items, places, dates)
    }

    /// The same photos, some of them with other records. This object where none differs.
    func replacing(_ changed: [PhotoPath: PhotoItem], locale: Locale) -> SortedPhotos {
        let old = items.filter { item in changed[item.photo].map { $0 != item } ?? false }
        if old.isEmpty { return self }
        func new(_ item: PhotoItem) -> PhotoItem { changed[item.photo] ?? item }
        // Neither the name nor the date is in the record.
        var (items, places) = (items.map(new), places)
        func sort(by key: PhotoOrder.Key, where isOther: (RecordValues, RecordValues) -> Bool) {
            guard old.contains(where: { isOther($0.record.values, new($0).record.values) }) else { return }
            // To sort what is almost in order takes the least time.
            let before = places[key]?[true] ?? []
            let indices = before.map { items[$0] }.indices(by: key, locale: locale)
            places[key] = [true: indices.ascending.map { before[$0] }, false: indices.descending.map { before[$0] }]
        }
        sort(by: .title) { $0.title != $1.title }
        sort(by: .rating) { $0.rating != $1.rating }
        return SortedPhotos(PhotoList(items: list.items.map(new)), items: items, places: places, dates: dates)
    }

    /// The same photos, where these of `items` have a heart now, or none. No order and no date goes by that.
    func giving(_ hearts: [Int: Bool]) -> SortedPhotos {
        var items = items
        for (place, hasOne) in hearts {
            var values = items[place].record.values
            values.isFavorite = hasOne
            items[place].record = .values(values)
        }
        return SortedPhotos(PhotoList(items: items), items: items, places: places, dates: dates)
    }

    func filter(_ isIncluded: (PhotoItem) -> Bool) -> SortedPhotos {
        var kept: [PhotoItem] = []
        let newPlaces = items.map { item -> Int? in
            guard isIncluded(item) else { return nil }
            kept.append(item)
            return kept.count - 1
        }
        return SortedPhotos(
            PhotoList(items: kept), items: kept,
            places: places.mapValues { $0.mapValues { $0.compactMap { newPlaces[$0] } } }, dates: dates)
    }

    /// The places of the photos in `items`, in an order.
    func places(in order: PhotoOrder) -> [Int] { places[order.key]?[order.ascending] ?? Array(items.indices) }

    /// Those of `items` that are included, in an order.
    func items(where isIncluded: [Bool], in order: PhotoOrder) -> [PhotoItem] {
        places(in: order).compactMap { isIncluded[$0] ? items[$0] : nil }
    }
}

/// The photos that are shown, with their numbers and every line that leads to some of them. It is the same wherever a
/// person is, and is made away from the main actor.
final class ShownPhotos: Sendable {
    let photos: SortedPhotos
    private let placeOfPhoto: [PhotoPath: Int]
    /// Which of `items` each option of a filter finds.
    let counts: FilterCounts
    /// The places of the photos directly in each folder, by filename.
    let placesInFolder: [String: [Int]]
    /// The lines of the sidebar for the whole library.
    let library: [PlaceRow]
    let pins: [PlaceRow]
    let folders: [PlaceRow]
    let allTags: [PlaceRow]
    /// The tags alone, and the categories of the tag list, in the same order and with nothing inside them.
    let tags: [PlaceRow]
    let categories: [PlaceRow]
    /// Every category and tag, in the same order.
    let tagItems: [TagListItem]
    let sameNames: SameNames
    /// Those of `選集`.
    let cards: Cards
    /// Whether each of `items` is read, or nil where all are (BROWSE-49.1). The others count, and no place shows them.
    private let isRead: [Bool]?
    private let itemsByKey: [[String]: TagListItem]
    private let itemsByName: [String: [TagListItem]]
    private let tagPages: [[String]: TagPage]
    /// Those of `allTags`, one after another.
    let namedTags: [NamedPlace]
    /// Those of `folders`, in the same way.
    let namedFolders: [NamedPlace]
    private let rows: [RowKey: PlaceRow]
    private let locale: Locale

    /// Two places that name one category or tag are one place.
    private enum RowKey: Hashable {
        case tag([String])
        case folder(String)
    }

    /// - Parameters:
    ///   - leavingOut: The categories and tags that are named nowhere, with what is inside them.
    ///   - read: The photos that are read, or nil where all are.
    init(
        _ photos: SortedPhotos, tagList: TagList, leavingOut hidden: [TagPath], read: Set<PhotoPath>? = nil,
        locale: Locale
    ) {
        (self.photos, self.locale) = (photos, locale)
        isRead = read.map { read in photos.items.map { read.contains($0.photo) } }
        placeOfPhoto = Dictionary(
            // A list that is damaged can have a photo twice.
            photos.items.enumerated().map { ($0.element.photo, $0.offset) }, uniquingKeysWith: { first, _ in first })
        counts = FilterCounts(of: photos.items)
        placesInFolder = Dictionary(grouping: photos.places(in: .byFilename)) { photos.items[$0].photo.folder }
        let list = PhotoList(items: photos.items)

        let tags = TagRows(
            tagList: tagList, hidden: TagSet(hidden), items: photos.items, counts: counts, locale: locale)
        allTags = tags.rows
        namedTags = tags.rows.flatMap(NamedPlace.all)
        pins = tags.pins
        (self.tags, categories) = (tags.tags, tags.categories)
        (tagItems, tagPages, sameNames) = (tags.items, tags.pages, tags.sameNames)
        (itemsByKey, itemsByName) = (tags.itemsByKey, tags.itemsByName)
        /// A photo that is not read yet is no picture of a place.
        func canBeShown(_ item: PhotoItem) -> Bool { read?.contains(item.photo) != false }
        folders = FolderRows(items: read == nil ? photos.items : photos.items.filter(canBeShown), locale: locale)
            .rows(in: list.folders)
        namedFolders = folders.flatMap(NamedPlace.all)

        var library = [PlaceRow(.allPhotos, count: photos.items.count)]
        let unfiled = list.unfiled.count
        if unfiled > 0 { library.append(PlaceRow(.unfiled, count: unfiled)) }
        let untagged = counts.count(.untagged)
        if untagged > 0 { library.append(PlaceRow(.untagged, count: untagged)) }
        self.library = (library + [PlaceRow(.allTags, count: nil)]).with(favorites: counts.count(.favorite))

        var rows: [RowKey: PlaceRow] = [:]
        func add(_ row: PlaceRow) {
            Self.key(of: row.place).map { rows[$0] = row }
            row.inside.forEach(add)
        }
        allTags.forEach(add)
        folders.forEach(add)
        self.rows = rows

        /// Those at any depth.
        func numberOfTags(in row: PlaceRow) -> Int {
            row.inside.reduce(0) { count, row in
                let isTag = row.place.tag.map { tags.itemsByKey[$0.key]?.kind == .tag } ?? false
                return count + (isTag ? 1 : 0) + numberOfTags(in: row)
            }
        }
        func card(_ row: PlaceRow) -> PlaceRow {
            var card = row
            card.cover = row.cover.flatMap { canBeShown($0) ? $0 : nil }
            card.cardText = (row.count ?? 0).formatted(.number.locale(locale))
            if let tag = row.place.tag, tags.itemsByKey[tag.key]?.kind == .category {
                // The line of a pin has nothing inside it.
                card.cardText = text("\(numberOfTags(in: rows[.tag(tag.key)] ?? row)) 個標籤")
                card.hasMark = true
            }
            card.inside = []
            return card
        }
        func card(_ place: Place, photos places: [Int]) -> PlaceRow? {
            if places.isEmpty { return nil }
            var row = PlaceRow(place, count: places.count)
            (row.title, row.hasMark) = (place.title(isNarrow: true), true)
            row.cover = places.sorted().lazy.map { photos.items[$0] }.first(where: canBeShown)
            return card(row)
        }
        cards = Cards(
            favorites: Self.card(
                ofFavorites: counts.indices(of: .favorite), among: photos.items, isRead: isRead, locale),
            pins: pins.map(card), folders: folders.map(card), tags: allTags.map(card),
            organizing: [
                card(.unfiled, photos: placesInFolder[""] ?? []),
                card(.untagged, photos: counts.indices(of: .untagged)),
            ].compactMap(\.self))
    }

    /// The cards of each section (BROWSE-61.2).
    struct Cards: Sendable {
        /// Before the pins, where a photo has a heart.
        fileprivate(set) var favorites: PlaceRow?
        let pins: [PlaceRow]
        let folders: [PlaceRow]
        let tags: [PlaceRow]
        let organizing: [PlaceRow]
    }

    private static func card(ofFavorites places: [Int], among items: [PhotoItem], isRead: [Bool]?, _ locale: Locale)
        -> PlaceRow?
    {
        if places.isEmpty { return nil }
        var card = PlaceRow(favorites: places.count)
        (card.symbol, card.hasMark) = ("heart.fill", true)
        card.cardText = places.count.formatted(.number.locale(locale))
        card.cover = places.first { isRead?[$0] != false }.map { items[$0] }
        return card
    }

    /// The same photos with hearts that a person gave them, or took away. It counts nothing else anew, so that it is there at
    /// once, also with tens of thousands of photos.
    func giving(_ hearts: [PhotoPath: Bool]) -> ShownPhotos {
        var new: [Int: Bool] = [:]
        for (photo, hasOne) in hearts {
            // Of a record that is not known, nobody knows whether it hides the photo.
            guard let place = placeOfPhoto[photo], items[place].record != .unreadable else { continue }
            if items[place].record.values.isFavorite != hasOne { new[place] = hasOne }
        }
        return new.isEmpty ? self : ShownPhotos(self, giving: new)
    }

    private init(_ other: ShownPhotos, giving hearts: [Int: Bool]) {
        photos = other.photos.giving(hearts)
        counts = other.counts.giving(hearts)
        library = other.library.with(favorites: counts.count(.favorite))
        (placeOfPhoto, placesInFolder, rows) = (other.placeOfPhoto, other.placesInFolder, other.rows)
        (pins, folders, allTags) = (other.pins, other.folders, other.allTags)
        (tags, categories, tagItems) = (other.tags, other.categories, other.tagItems)
        (sameNames, tagPages, namedTags) = (other.sameNames, other.tagPages, other.namedTags)
        (itemsByKey, itemsByName) = (other.itemsByKey, other.itemsByName)
        (namedFolders, isRead, locale) = (other.namedFolders, other.isRead, other.locale)
        var cards = other.cards
        cards.favorites = Self.card(
            ofFavorites: counts.indices(of: .favorite), among: photos.items, isRead: isRead, locale)
        self.cards = cards
    }

    private static func key(of place: Place) -> RowKey? {
        switch place {
        case .tag(let tag), .category(let tag): .tag(tag.key)
        case .folder(let folder): .folder(folder)
        case .allPhotos, .unfiled, .untagged, .allTags, .favorites, .sameNames: nil
        }
    }

    // MARK: - One photo

    /// By date taken, the newest first.
    var items: [PhotoItem] { photos.items }

    /// Where a photo is in `items`.
    func index(of photo: PhotoPath) -> Int? { placeOfPhoto[photo] }

    func item(_ photo: PhotoPath) -> PhotoItem? {
        placeOfPhoto[photo].map { photos.items[$0] }
    }

    /// The titles of the sections by date.
    var dates: DateTitles { photos.dates }

    // MARK: - Places

    /// The line of a category, a tag, or a folder, or nil where it is not listed.
    func row(of place: Place) -> PlaceRow? {
        Self.key(of: place).flatMap { rows[$0] }
    }

    /// What a place is called above its photos.
    func title(of place: Place, isNarrow: Bool) -> String { row(of: place)?.title ?? place.title(isNarrow: isNarrow) }

    /// Whether a person can be at a place.
    private func has(_ place: Place) -> Bool {
        if case .category(let tag) = place { return kind(of: tag) == .category }
        return Self.key(of: place).map { rows[$0] != nil } ?? true
    }

    /// Whether a photo is directly in a folder, so that the folder can be a set (BROWSE-66.1).
    func hasPhotos(inFolder folder: String) -> Bool { placesInFolder[folder] != nil }

    /// The folders directly in another one with such a photo (BROWSE-65.1).
    func foldersWithPhotos(in folder: String) -> [String] {
        (row(of: .folder(folder))?.inside ?? []).compactMap(\.place.folder).filter(hasPhotos)
    }

    /// Where a person is who came by these places: without those that are gone, and at the end the next one above that
    /// is there (BROWSE-11.1).
    func path(from places: [Place]) -> [Place] {
        var last = places.last ?? .allPhotos
        while !has(last) { last = last.above }
        var path: [Place] = []
        for place in places.dropLast().filter(has) + [last] where place != path.last { path.append(place) }
        return path
    }

    /// Whether each of `items` is one of a place that can be shown, and one of those that are `found`. Nil finds every photo.
    func isThere(_ place: Place, withSubfolders: Bool, found isFound: [Bool]? = nil) -> [Bool] {
        var isThere = [Bool](repeating: false, count: items.count)
        for place in places(of: place, withSubfolders) {
            isThere[place] = isRead?[place] != false && isFound?[place] != false
        }
        return isThere
    }

    /// Whether a place has a photo that is not read yet (BROWSE-49.1).
    func isBeingRead(_ place: Place, withSubfolders: Bool) -> Bool {
        guard let isRead else { return false }
        return places(of: place, withSubfolders).contains { !isRead[$0] }
    }

    /// Where the photos of a place are in `items`.
    private func places(of place: Place, _ withSubfolders: Bool) -> [Int] {
        switch place {
        case .allPhotos: return Array(items.indices)
        case .allTags, .category, .sameNames: return []
        case .favorites: return counts.indices(of: .favorite)
        case .unfiled: return placesInFolder[""] ?? []
        case .untagged: return counts.indices(of: .untagged)
        case .tag(let tag): return counts.indices(of: .tag(tag))
        case .folder(let folder):
            let inside = folder + "/"
            return placesInFolder.filter { $0.key == folder || withSubfolders && $0.key.hasPrefix(inside) }
                .flatMap(\.value)
        }
    }

    /// The photos of a place that are `found`, in an order.
    func photos(at place: Place, in order: PhotoOrder, withSubfolders: Bool, found: [Bool]? = nil) -> [PhotoItem] {
        photos.items(where: isThere(place, withSubfolders: withSubfolders, found: found), in: order)
    }

    // MARK: - Categories and tags

    /// A category or a tag as All Tags has it, or nil where it is not listed.
    func listed(_ tag: TagPath) -> TagListItem? { itemsByKey[tag.key] }

    func kind(of tag: TagPath) -> TagListItem.Kind? { listed(tag)?.kind }

    /// The others with the name of a category or a tag, in the order of All Tags.
    func namesakes(of tag: TagPath) -> [TagListItem] { itemsByName.namesakes(of: tag) }

    /// How many photos have a tag, or one that is in a category.
    func count(of tag: TagPath) -> Int { counts.count(.tag(tag)) }

    /// How many photos have one of these, each photo once.
    func count(ofAny tags: [TagPath]) -> Int { Set(tags.flatMap { counts.indices(of: .tag($0)) }).count }

    /// All Tags or a category that is open there, or nil for every other place.
    func tagPage(at place: Place) -> TagPage? {
        switch place {
        case .allTags: tagPages[[]]
        case .category(let tag): tagPages[tag.key]
        case .allPhotos, .unfiled, .untagged, .favorites, .sameNames, .tag, .folder: nil
        }
    }

    // MARK: - For the settings, where all photos count

    /// How many photos these tags restrict and those do not.
    func count(restrictedBy tags: [TagPath], andNotBy others: [TagPath]) -> Int {
        let (before, after) = (PhotoFilter(hiddenTags: tags), PhotoFilter(hiddenTags: others))
        return photos.items.count { !before.matches($0) && after.matches($0) }
    }
}

extension Place {
    /// The category or the folder that it is in, or All Photos. A page of All Tags is in All Tags.
    fileprivate var above: Place {
        switch self {
        case .tag(let tag): tag.above.map(Place.tag) ?? .allPhotos
        case .category(let tag): tag.above.map(Place.category) ?? .allTags
        case .folder(let folder) where folder.contains("/"): .folder(PhotoPath(folder).folder)
        default: .allPhotos
        }
    }
}

// MARK: - Lines

/// The lines of the folders (BROWSE-7.4).
private struct FolderRows {
    private let locale: Locale
    /// The newest photo of each folder and those inside it.
    private var covers: [String: PhotoItem] = [:]

    /// - Parameter items: The newest first.
    init(items: [PhotoItem], locale: Locale) {
        self.locale = locale
        for item in items {
            var folder = item.photo.folder
            // The folders above one that has a cover have one too.
            while !folder.isEmpty, covers[folder] == nil {
                covers[folder] = item
                folder = PhotoPath(folder).folder
            }
        }
    }

    func rows(in folder: FolderCount) -> [PlaceRow] {
        let folders = folder.folders.inFinderOrder(locale) { PhotoPath($0.path).filename }
        // Folders of a year or a date: the last one is the one that a person looks for.
        func beginsWithADigit(_ folder: FolderCount) -> Bool {
            let first = PhotoPath(folder.path).filename.unicodeScalars.first
            return first?.properties.generalCategory == .decimalNumber
        }
        return (folders.filter(beginsWithADigit).reversed() + folders.filter { !beginsWithADigit($0) }).map { folder in
            let name = PhotoPath(folder.path).filename
            return PlaceRow(
                place: .folder(folder.path), title: name, count: folder.total, symbol: "folder",
                help: text("顯示資料夾「\(name)」的照片"), cover: covers[folder.path], inside: rows(in: folder))
        }
    }
}

extension PlaceRow {
    /// That of every other folder is `folder`.
    public static let symbolOfSet = "square.stack"

    /// The lines of a library of which nobody knows the photos yet.
    static var ofEveryLibrary: [PlaceRow] {
        [.allPhotos, .unfiled, .untagged, .allTags].map { PlaceRow($0, count: nil) }
    }

    /// That of the photos with a heart, which only a library with one has (BROWSE-57.1).
    fileprivate init(favorites count: Int) {
        self.init(
            place: .favorites, title: Place.favorites.title, count: count, symbol: "heart",
            help: text("顯示你加入喜好項目的照片"))
    }

    /// The line of a place that every library has.
    fileprivate init(_ place: Place, count: Int?) {
        let (symbol, command): (String, Command) =
            switch place {
            case .unfiled: ("tray", .showUnfiled)
            case .untagged: ("tag.slash", .showUntagged)
            case .allTags: ("tag", .showAllTags)
            default: ("photo.on.rectangle", .showAllPhotos)
            }
        self.init(place: place, title: place.title, count: count, symbol: symbol, help: command.help(isViewing: false))
    }
}

extension [PlaceRow] {
    private func isMarked(_ sets: Set<String>) -> Bool {
        allSatisfy { row in
            row.place.folder.map { sets.contains($0) == (row.symbol == PlaceRow.symbolOfSet) } != false
                && row.inside.isMarked(sets)
        }
    }

    /// Has each line of a folder say whether that is one of these sets (BROWSE-66.1). Gives whether one says something else now.
    mutating func mark(_ sets: Set<String>) -> Bool {
        // The same list as before is quick to compare, and one that was only looked through to be changed is another one.
        if isMarked(sets) { return false }
        var isChanged = false
        for index in indices {
            if self[index].inside.mark(sets) { isChanged = true }
            guard let folder = self[index].place.folder else { continue }
            let (isSet, name) = (sets.contains(folder), self[index].title)
            guard isSet != (self[index].symbol == PlaceRow.symbolOfSet) else { continue }
            self[index].symbol = isSet ? PlaceRow.symbolOfSet : "folder"
            self[index].hasMark = isSet
            self[index].help = isSet ? text("顯示套圖「\(name)」的照片") : text("顯示資料夾「\(name)」的照片")
            isChanged = true
        }
        return isChanged
    }

    /// The lines of the whole library with that of the photos with a heart, or without it where there is none.
    fileprivate func with(favorites count: Int) -> [PlaceRow] {
        let others = filter { $0.place != .favorites }
        return others.prefix(1) + (count > 0 ? [PlaceRow(favorites: count)] : []) + others.dropFirst()
    }
}

extension Place {
    var folder: String? {
        if case .folder(let folder) = self { folder } else { nil }
    }

    var tag: TagPath? {
        if case .tag(let tag) = self { tag } else { nil }
    }

    /// The place that a photo is filed in.
    init(folderOf photo: PhotoPath) {
        self = photo.folder.isEmpty ? .unfiled : .folder(photo.folder)
    }

    var title: String {
        switch self {
        case .allPhotos: text("全部照片")
        case .unfiled: text("未歸檔")
        case .untagged: text("未標籤")
        case .allTags: text("所有標籤")
        case .sameNames: text("同名的分類和標籤")
        case .favorites: text("喜好項目")
        case .tag(let tag), .category(let tag): tag.shownName
        case .folder(let folder): PhotoPath(folder).filename
        }
    }

    /// As Apple Photos calls them where the window is narrow (BROWSE-62.1).
    func title(isNarrow: Bool) -> String {
        switch self {
        case .allPhotos where isNarrow: AppTab.library.title
        case .untagged where isNarrow: text("沒有標籤")
        default: title
        }
    }

    /// Those of the folders or the categories that it is in, and at the end its own. Empty for every other place.
    var names: [String] {
        switch self {
        case .tag(let tag), .category(let tag): tag.names
        case .folder(let folder): folder.split(separator: "/").map(String.init)
        case .allPhotos, .unfiled, .untagged, .allTags, .favorites, .sameNames: []
        }
    }

    /// The path with its own name, for `搜尋`. Nil for All Photos.
    var wholePath: String? {
        if self == .allPhotos { return nil }
        return names.isEmpty ? title(isNarrow: true) : TagPath(names: names).title
    }

    /// The path of the folder or the category that it is in, or nil at the top.
    var pathAbove: String? { names.count > 1 ? TagPath(names: names.dropLast()).title : nil }
}

extension TagPath {
    /// The path as a person reads it, such as `地點 › 關西`.
    public var title: String { names.map(\.shownName).joined(separator: " › ") }

    /// As the library's files have it.
    var name: String { names.last ?? "" }

    /// The same as a person reads it.
    var shownName: String { name.shownName }

    /// The category that it is in, or nil at the top.
    var above: TagPath? { names.count > 1 ? TagPath(names: names.dropLast()) : nil }

    func isOrIsIn(_ other: TagPath) -> Bool { key.starts(with: other.key) }
}

extension String {
    /// The name of a category or a tag as a person reads it (TAGMANAGER-21.1): without line breaks, other control characters,
    /// and what turns the direction of the text beside it. `inOneLine` also takes out marks that real names have.
    fileprivate var shownName: String {
        func isLeftOut(_ scalar: Unicode.Scalar) -> Bool {
            switch scalar.value {
            case 0..<0x20, 0x7F..<0xA0, 0x2028...0x202E, 0x2066...0x2069: true
            default: false
            }
        }
        guard unicodeScalars.contains(where: isLeftOut) else { return self }
        return unicodeScalars.split(whereSeparator: isLeftOut).map { String($0) }.joined(separator: " ")
    }
}
