import Foundation
import PhotocaseCore

/// How a person looks at the photos of any place.
struct Look: Equatable {
    var order: PhotoOrder
    /// The size of the thumbnails.
    var size: Int
    var withSubfolders: Bool
    var hidesRestricted: Bool
    /// The folders that the screen has as sets, and whether these are stacked.
    var sets: Set<String>
    var stacksSets: Bool
    var folderOrder = FolderOrder.first
    var folded = Folded([])
    /// Nil in a wide window.
    var tab: AppTab?

    /// What a person folded above the photos (BROWSE-70.1).
    struct Folded: Equatable {
        /// The words for these in `Kept.folded`. `folders` is there the section of the sidebar.
        static let (folders, tags) = ("foldersInside", "tagsInside")

        var folders: Bool
        var tags: Bool

        init(_ kept: Set<String>) {
            (folders, tags) = (kept.contains(Self.folders), kept.contains(Self.tags))
        }
    }

    /// How they look at one place: a set shows its own pages alone, by filename (BROWSE-80.1).
    func at(_ place: Place) -> Look {
        guard let folder = place.folder, sets.contains(folder) else { return self }
        var look = self
        (look.order, look.withSubfolders, look.stacksSets) = (.byFilename, false, false)
        return look
    }

    /// How long a section is (BROWSE-17.3), or nil where the photos are not by date taken.
    var period: DatePeriod? {
        order.key != .taken ? nil : size < 2 ? .year : size < 4 ? .month : .day
    }

    /// The same, or nil where the grid is one run (BROWSE-62.1).
    var sectionPeriod: DatePeriod? { tab == nil ? period : nil }
}

extension PhotoOrder {
    static let byFilename = PhotoOrder(.filename, ascending: true)
}

extension Grid {
    /// - Parameters:
    ///   - photos: Those of the place, in order.
    ///   - wanted: `Narrowed.wanted`.
    ///   - isSearched: Whether it is what `搜尋` finds in the place.
    init(
        _ place: Place, photos: GridPhotos, in shown: ShownPhotos, _ look: Look, wanted: String?,
        isSearched: Bool = false
    ) {
        let look = look.at(place)
        let row = shown.row(of: place)
        // Only what is directly inside: that has a grid of its own.
        var inside = (row?.inside ?? []).filter { ($0.count ?? 0) > 0 }.map { row in
            var row = row
            row.inside = []
            return row
        }
        var emptyText: String?
        if photos.isEmpty, wanted != "" {
            let hasPhotos = wanted != nil && shown.isThere(place, withSubfolders: look.withSubfolders).contains(true)
            emptyText = hasPhotos ? nil : Self.emptyText(place, hasInside: !inside.isEmpty, look)
            if hasPhotos, let wanted { emptyText = text("沒有符合條件的照片") + "\n" + wanted }
            // It can be one of these that a person looks for (BROWSE-49.1).
            if shown.isBeingRead(place, withSubfolders: look.withSubfolders) { emptyText = text("還在讀取這裡的照片。") }
        }
        if wanted != nil { inside = [] }
        var (insideTitle, photosTitle, isInsideFolded) = (text("分類與標籤"), text("照片"), look.folded.tags)
        if case .folder = place {
            inside = inside.sorted(in: look.folderOrder)
            (insideTitle, isInsideFolded) = (text("資料夾"), look.folded.folders)
            if look.withSubfolders { photosTitle = text("照片（含子資料夾）") }
        }
        let isNarrow = look.tab != nil
        self.init(
            title: isSearched ? AppTab.search.title : shown.title(of: place, isNarrow: isNarrow),
            path: isSearched ? place.wholePath : place.pathAbove, inside: inside,
            insideTitle: inside.isEmpty ? nil : insideTitle,
            insideCount: inside.isEmpty ? nil : text("\(inside.count) 個"), isInsideFolded: isInsideFolded,
            photosTitle: inside.isEmpty || photos.isEmpty ? nil : photosTitle,
            sections: Self.sections(photos, look.sectionPeriod, shown.dates),
            stacks: photos.stacks,
            emptyText: emptyText)
        // The page of All Tags has no photos to count.
        if isNarrow, !place.isOfAllTags {
            run = Run(count: wanted == "" ? nil : numberOfPhotos(photos.count), period: look.period)
        }
    }

    private static func sections(_ photos: GridPhotos, _ period: DatePeriod?, _ dates: DateTitles) -> [GridSection] {
        guard !photos.isEmpty else { return [] }
        guard let period else { return [GridSection(label: nil, items: photos.items)] }
        // Of thousands of days, most have one of a few numbers of photos.
        var numbers: [Int: String] = [:]
        var (end, stacks) = (0, photos.placesOfStacks[...])
        return photos.items.divided(by: period).map { group in
            end += group.items.count
            let here = stacks.prefix { $0 < end }
            stacks = stacks.dropFirst(here.count)
            // All pages of a stack count, and not the stack (BROWSE-67.1).
            let number = here.reduce(group.items.count) { $0 + photos.pages(of: photos.items[$1].photo).count - 1 }
            let count = numbers[number] ?? numberOfPhotos(number)
            numbers[number] = count
            return GridSection(label: GridSection.Label(date: dates.title(of: group), count: count), items: group.items)
        }
    }

    /// Why there is no photo, and what helps (BROWSE-21.1).
    private static func emptyText(_ place: Place, hasInside: Bool, _ look: Look) -> String? {
        let reason: String
        switch place {
        case .allTags, .category, .sameNames: return nil
        case .favorites: reason = text("還沒有喜好項目。在照片的選單裡選「加入喜好項目」，那張照片就會出現在這裡。")
        case .allPhotos: reason = text("這裡還沒有照片。把照片放進這個照片庫的資料夾，就會出現在這裡。")
        case .unfiled: reason = text("沒有未歸檔的照片，每一張都在資料夾裡。")
        case .untagged: reason = text("每一張都有標籤了。")
        case .tag: reason = text("現在沒有照片有這個標籤。加上這個標籤的照片會出現在這裡。")
        case .folder where hasInside && !look.withSubfolders:
            reason = text("照片都在子資料夾裡。打開「顯示子資料夾中的照片」，就會出現在這裡。")
        case .folder: reason = text("這個資料夾裡沒有照片。")
        }
        // Whether or not there are any.
        return look.hidesRestricted ? reason + text("「隱藏私密照片」打開時，私密照片不會出現。") : reason
    }
}

extension Grid.Run {
    /// The date of the section that a photo of it has in a wide window.
    func date(of photo: PhotoPath, in photos: [PhotoItem]) -> String? {
        guard let period, let item = photos.first(where: { $0.photo == photo }) else { return nil }
        return [item].divided(by: period).first?.title
    }
}

/// Such as `12 張`.
func numberOfPhotos(_ count: Int) -> String {
    text("\(count) 張")
}

/// The title of each year, month, and day of some photos. Thousands of texts take longer to make than one frame lasts.
struct DateTitles: Sendable {
    private var titles: [[Int?]: String] = [:]

    /// - Parameters:
    ///   - photos: By date taken.
    ///   - last: Titles that were made before.
    init(of photos: [PhotoItem], after last: DateTitles? = nil) {
        titles = last?.titles ?? [:]
        for group in DatePeriod.allCases.flatMap(photos.divided) where titles[Self.key(of: group)] == nil {
            titles[Self.key(of: group)] = group.title
        }
    }

    func title(of group: DateGroup) -> String {
        titles[Self.key(of: group)] ?? group.title
    }

    private static func key(of group: DateGroup) -> [Int?] { [group.year, group.month, group.day] }
}

extension DateGroup {
    /// Such as `2026年8月`.
    fileprivate var title: String {
        // As texts: a year has no comma.
        guard let year = year.map(String.init) else { return text("沒有拍攝時間") }
        guard let month = month.map(String.init) else { return text("\(year)年") }
        guard let day = day.map(String.init) else { return text("\(year)年\(month)月") }
        return text("\(year)年\(month)月\(day)日")
    }
}

extension Cell {
    init(_ item: PhotoItem, files: CellFiles, isSquare: Bool) {
        let badge: Badge? =
            switch item.kind {
            case .video: .video
            case .animated: .animated(item.format == "gif" ? "GIF" : text("動圖"))
            case .photo, .raw: nil
            }
        self.init(
            thumbnail: files.thumbnail, placeholder: item.kind == .video ? "video" : "photo", isSquare: isSquare,
            badge: badge, moving: files.animation, name: item.name,
            isFavorite: item.record.values.isFavorite)
    }
}

extension PhotoItem {
    /// The title, or the filename of a photo without one (BROWSE-18.4).
    var name: String {
        if case .values(let values) = record, !values.title.isEmpty { values.title } else { photo.filename }
    }
}

extension PhotoOrder.Key {
    var title: String {
        switch self {
        case .taken: text("拍攝日期")
        case .filename: text("檔名")
        case .title: text("標題")
        case .rating: text("星等")
        }
    }

    /// The first one is that with which a person begins (BROWSE-16.1).
    var directions: [SortMenu.Choice<Bool>] {
        switch self {
        case .taken: [SortMenu.Choice(false, title: text("新的在前")), SortMenu.Choice(true, title: text("舊的在前"))]
        case .filename, .title:
            [SortMenu.Choice(true, title: text("A 到 Z")), SortMenu.Choice(false, title: text("Z 到 A"))]
        case .rating:
            [SortMenu.Choice(false, title: text("高的在前")), SortMenu.Choice(true, title: text("低的在前"))]
        }
    }
}

/// The thumbnail of every photo of a library, as its last refresh found them. The app asks this table while a person scrolls,
/// and never the disk.
final class ThumbnailTable: Sendable {
    private let thumbnails: [PhotoPath: URL]

    init() { thumbnails = [:] }

    /// Looks for the files.
    init(for photos: [PhotoItem], in library: Library) { thumbnails = library.thumbnails(of: photos) }

    /// Those of `last`, and those of some photos that were read since.
    init(_ last: ThumbnailTable, adding photos: [PhotoItem], in library: Library) {
        let new = photos.compactMap { photo in library.thumbnail(of: photo).map { (photo.photo, $0) } }
        thumbnails = last.thumbnails.merging(new) { $1 }
    }

    /// Those of a newer table, and those of `last` that it lacks.
    init(_ new: ThumbnailTable, after last: ThumbnailTable) {
        thumbnails = last.thumbnails.merging(new.thumbnails) { $1 }
    }

    subscript(photo: PhotoPath) -> URL? { thumbnails[photo] }
}

/// The files that a photo of the grid is drawn from.
struct CellFiles: Sendable {
    var thumbnail: URL?
    var animation: URL?
}

/// The thumbnails of a list, and those of its animated images that are downloaded, once somebody has looked.
final class CellFileTable: Sendable {
    let thumbnails: ThumbnailTable
    private let animations: [PhotoPath: URL]?

    init(_ thumbnails: ThumbnailTable = ThumbnailTable(), animations: [PhotoPath: URL]? = nil) {
        self.thumbnails = thumbnails
        self.animations = animations
    }

    /// - Parameter last: What is there until somebody has looked at the files of this list.
    convenience init(_ thumbnails: ThumbnailTable, after last: CellFileTable?) {
        self.init(thumbnails, animations: last?.animations)
    }

    var hasLooked: Bool { animations != nil }

    @concurrent static func looking(
        _ thumbnails: ThumbnailTable, for photos: [PhotoItem], in library: Library, _ cloudDrive: any CloudDrive
    ) async -> CellFileTable {
        var animations: [PhotoPath: URL] = [:]
        for item in photos where item.kind == .animated {
            if Task.isCancelled { return CellFileTable(thumbnails) }
            let file = library.folder.appendingPathComponent(item.photo.path, isDirectory: false)
            if cloudDrive.isDownloaded(file) { animations[item.photo] = file }
        }
        return CellFileTable(thumbnails, animations: animations)
    }

    func animation(of photo: PhotoPath) -> URL? { animations?[photo] }

    func files(of photo: PhotoPath, moves: Bool) -> CellFiles {
        CellFiles(thumbnail: thumbnails[photo], animation: moves ? animation(of: photo) : nil)
    }
}
