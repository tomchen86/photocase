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

    /// Those of `items` that are included, in an order.
    func items(where isIncluded: [Bool], in order: PhotoOrder) -> [PhotoItem] {
        (places[order.key]?[order.ascending] ?? []).compactMap { isIncluded[$0] ? items[$0] : nil }
    }
}

/// The photos that are shown, with their numbers and every line that leads to some of them. It is the same wherever a
/// person is, and is made away from the main actor.
final class ShownPhotos: Sendable {
    private let photos: SortedPhotos
    private let placeOfPhoto: [PhotoPath: Int]
    /// Which of `items` each option of a filter finds.
    let counts: FilterCounts
    /// The places of the photos directly in each folder.
    private let placesInFolder: [String: [Int]]
    /// The lines of the sidebar for the whole library.
    let library: [PlaceRow]
    let pins: [PlaceRow]
    let folders: [PlaceRow]
    let allTags: [PlaceRow]
    /// The tags alone, and the categories of the tag list, in the same order and with nothing inside them.
    let tags: [PlaceRow]
    let categories: [PlaceRow]
    /// Those of `allTags`, one after another.
    let namedTags: [NamedTag]
    private let rows: [RowKey: PlaceRow]

    /// Two places that name one category or tag are one place.
    private enum RowKey: Hashable {
        case tag([String])
        case folder(String)
    }

    /// - Parameter leavingOut: The categories and tags that are named nowhere, with what is inside them.
    init(_ photos: SortedPhotos, tagList: TagList, leavingOut hidden: [TagPath], locale: Locale) {
        self.photos = photos
        placeOfPhoto = Dictionary(
            // A list that is damaged can have a photo twice.
            photos.items.enumerated().map { ($0.element.photo, $0.offset) }, uniquingKeysWith: { first, _ in first })
        counts = FilterCounts(of: photos.items)
        placesInFolder = Dictionary(grouping: photos.items.indices) { photos.items[$0].photo.folder }
        let list = PhotoList(items: photos.items)

        let tags = TagRows(
            tagList: tagList, hidden: TagSet(hidden), items: photos.items, counts: counts, locale: locale)
        allTags = tags.rows
        namedTags = tags.rows.flatMap(NamedTag.all)
        pins = tags.pins
        (self.tags, categories) = (tags.tags, tags.categories)
        folders = FolderRows(items: photos.items, locale: locale).rows(in: list.folders)

        var library = [PlaceRow(.allPhotos, count: photos.items.count)]
        let unfiled = list.unfiled.count
        if unfiled > 0 { library.append(PlaceRow(.unfiled, count: unfiled)) }
        let untagged = counts.count(.untagged)
        if untagged > 0 { library.append(PlaceRow(.untagged, count: untagged)) }
        self.library = library + [PlaceRow(.allTags, count: nil)]

        var rows: [RowKey: PlaceRow] = [:]
        func add(_ row: PlaceRow) {
            Self.key(of: row.place).map { rows[$0] = row }
            row.inside.forEach(add)
        }
        allTags.forEach(add)
        folders.forEach(add)
        self.rows = rows
    }

    private static func key(of place: Place) -> RowKey? {
        switch place {
        case .tag(let tag): .tag(tag.key)
        case .folder(let folder): .folder(folder)
        case .allPhotos, .unfiled, .untagged, .allTags: nil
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

    /// Whether a person can be at a place.
    private func has(_ place: Place) -> Bool {
        Self.key(of: place).map { rows[$0] != nil } ?? true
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

    /// Whether each of `items` is one of a place, and one of those that are `found`. Nil finds every photo.
    func isThere(_ place: Place, withSubfolders: Bool, found isFound: [Bool]? = nil) -> [Bool] {
        let places: [Int]
        switch place {
        case .allPhotos: return isFound ?? [Bool](repeating: true, count: items.count)
        case .allTags: places = []
        case .unfiled: places = placesInFolder[""] ?? []
        case .untagged: places = counts.indices(of: .untagged)
        case .tag(let tag): places = counts.indices(of: .tag(tag))
        case .folder(let folder):
            let inside = folder + "/"
            places = placesInFolder.filter { $0.key == folder || withSubfolders && $0.key.hasPrefix(inside) }
                .flatMap(\.value)
        }
        var isThere = [Bool](repeating: false, count: items.count)
        for place in places { isThere[place] = isFound?[place] ?? true }
        return isThere
    }

    /// The photos of a place that are `found`, in an order.
    func photos(at place: Place, in order: PhotoOrder, withSubfolders: Bool, found: [Bool]? = nil) -> [PhotoItem] {
        photos.items(where: isThere(place, withSubfolders: withSubfolders, found: found), in: order)
    }

    // MARK: - For the settings, where all photos count

    /// How many photos these tags restrict and those do not.
    func count(restrictedBy tags: [TagPath], andNotBy others: [TagPath]) -> Int {
        let (before, after) = (PhotoFilter(hiddenTags: tags), PhotoFilter(hiddenTags: others))
        return photos.items.count { !before.matches($0) && after.matches($0) }
    }
}

extension Place {
    /// The category or the folder that it is in, or All Photos.
    fileprivate var above: Place {
        switch self {
        case .tag(let tag) where tag.names.count > 1: .tag(TagPath(names: Array(tag.names.dropLast())))
        case .folder(let folder) where folder.contains("/"): .folder(PhotoPath(folder).folder)
        default: .allPhotos
        }
    }
}

// MARK: - Lines

/// The lines of the categories and the tags (BROWSE-8.1).
private struct TagRows {
    /// All of them, as a tree.
    private(set) var rows: [PlaceRow] = []
    private(set) var pins: [PlaceRow] = []
    private(set) var tags: [PlaceRow] = []
    private(set) var categories: [PlaceRow] = []

    init(tagList: TagList, hidden: TagSet, items: [PhotoItem], counts: FilterCounts, locale: Locale) {
        // Those of the tag list, categories first, and then those that only photos have.
        var known = Set<[String]>()
        var inside: [[String]: [TagPath]] = [:]
        func add(_ tag: TagPath) {
            guard !hidden.covers(tag), known.insert(tag.key).inserted else { return }
            inside[tag.key.dropLast(), default: []].append(tag)
        }
        let categories = TagSet(tagList.categories)
        (tagList.categories + tagList.tags).forEach(add)
        // In the order of the photos, so that of two spellings always the same one is taken.
        var seen = Set<TagPath>()
        let ofPhotos = items.flatMap(\.record.values.tags).filter { seen.insert($0).inserted }
        let withAbove = ofPhotos.flatMap { tag in tag.names.indices.map { TagPath(names: Array(tag.names[...$0])) } }
        let others = withAbove.distinct.filter { !known.contains($0.key) }
        others.inFinderOrder(locale) { $0.names.last ?? "" }.forEach(add)

        func row(_ tag: TagPath, detail: String? = nil, withInside: Bool = true) -> PlaceRow {
            let top = tagList.style(of: TagPath(names: Array(tag.names.prefix(1))))
            let icon = tag.names.count == 1 ? top.icon : nil
            let count = counts.count(.tag(tag))
            return PlaceRow(
                place: .tag(tag), title: tag.names.last ?? "", detail: detail, count: count,
                symbol: icon ?? (categories.contains(tag) ? "square.stack" : "tag"), color: top.color,
                help: text("顯示有「\(tag.title)」的照片"), cover: counts.indices(of: .tag(tag)).first.map { items[$0] },
                inside: withInside ? (inside[tag.key] ?? []).map { row($0) } : [])
        }
        rows = (inside[[]] ?? []).map { row($0) }
        func flat(_ rows: [PlaceRow]) -> [PlaceRow] { rows.flatMap { [$0.alone] + flat($0.inside) } }
        let isTag = TagSet(tagList.tags + ofPhotos)
        for row in flat(rows) {
            guard let tag = row.place.tag else { continue }
            if categories.contains(tag) { self.categories.append(row) } else if isTag.contains(tag) { tags.append(row) }
        }
        let pinned = tagList.pins.filter { !hidden.covers($0) }
        pins = pinned.map { pin in
            let hasNamesake = pinned.count { TagList.isSameName($0.names.last ?? "", pin.names.last ?? "") } > 1
            let above = TagPath(names: Array(pin.names.dropLast()))
            return row(pin, detail: hasNamesake && !above.names.isEmpty ? above.title : nil, withInside: false)
        }
    }
}

/// The lines of the folders (BROWSE-7.2).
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

extension PlaceRow {
    /// The line without what is inside it, for a place where the tree is not.
    var alone: PlaceRow {
        var row = self
        (row.detail, row.cover, row.inside) = (place.pathAbove, nil, [])
        return row
    }
}

extension Place {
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
        case .tag(let tag): tag.names.last ?? ""
        case .folder(let folder): PhotoPath(folder).filename
        }
    }

    /// The path of the folder or the category that it is in, or nil at the top.
    var pathAbove: String? {
        let names: [String] =
            switch self {
            case .tag(let tag): tag.names
            case .folder(let folder): folder.split(separator: "/").map(String.init)
            case .allPhotos, .unfiled, .untagged, .allTags: []
            }
        return names.count > 1 ? TagPath(names: names.dropLast()).title : nil
    }
}

extension TagPath {
    /// The path as a person reads it, such as `地點 › 關西`.
    public var title: String { names.joined(separator: " › ") }
}
