import Foundation
import PhotocaseCore

// Sets that stand in the grid as one stack (BROWSE-67.1). Which photos these are is decided in `ShownPhotos.inGrid` alone.

/// What stands in the grid of a place, one after another: photos, and stacks by their covers.
struct GridPhotos {
    /// Of a stack, its cover alone.
    fileprivate(set) var items: [PhotoItem] = []
    /// By their covers.
    fileprivate(set) var stacks: [PhotoPath: PhotoStack] = [:]
    /// Where the stacks are in `items`, one after another.
    fileprivate(set) var placesOfStacks: [Int] = []
    /// How many photos these are, with all pages of the stacks.
    fileprivate(set) var count = 0

    var isEmpty: Bool { items.isEmpty }

    /// All that a photo of `items` stands for.
    func pages(of photo: PhotoPath) -> [PhotoPath] { stacks[photo]?.pages ?? [photo] }
}

extension ShownPhotos {
    /// The photos of a place that are `found`, as they stand in its grid.
    func inGrid(of place: Place, _ look: Look, found: [Bool]?) -> GridPhotos {
        let look = look.at(place)
        return inGrid(isThere(place, withSubfolders: look.withSubfolders, found: found), look)
    }

    /// Those of a grid that are still shown, as they stand now.
    func left(of photos: GridPhotos, at place: Place, _ look: Look) -> GridPhotos {
        var isThere = [Bool](repeating: false, count: items.count)
        for photo in photos.items.flatMap({ photos.pages(of: $0.photo) }) {
            if let index = index(of: photo) { isThere[index] = true }
        }
        return inGrid(isThere, look.at(place))
    }

    private func inGrid(_ isThere: [Bool], _ look: Look) -> GridPhotos {
        let items = items
        // How many photos stand where each of `items` would: none, itself alone, or all of its stack.
        var numbers = isThere.map { $0 ? 1 : 0 }
        var new = GridPhotos()
        for folder in look.stacksSets ? look.sets : [] {
            let shown = placesInFolder[folder] ?? []
            let pages = shown.filter { isThere[$0] }
            guard pages.count > 1 else { continue }
            for page in pages { numbers[page] = 0 }
            numbers[pages[0]] = pages.count
            new.stacks[items[pages[0]].photo] = PhotoStack(
                place: .folder(folder), pages: pages.map { items[$0].photo }, total: shown.count)
        }
        for index in photos.places(in: look.order) where numbers[index] > 0 {
            if numbers[index] > 1 { new.placesOfStacks.append(new.items.count) }
            new.items.append(items[index])
            new.count += numbers[index]
        }
        return new
    }

    /// Whether nothing of a grid is gone or hidden, and no stack tells of more pages than are shown now.
    func hasAll(of photos: GridPhotos) -> Bool {
        photos.items.allSatisfy { index(of: $0.photo) != nil } && photos.stacks.values.allSatisfy { now($0) == $0 }
    }

    /// The same for the lines above the photos: each of them is still there, and none has the picture of a photo that is gone
    /// or hidden, or counts one.
    func hasAll(of rows: [PlaceRow]) -> Bool {
        rows.allSatisfy { row in
            (row.count ?? 0) <= (self.row(of: row.place)?.count ?? 0)
                && row.cover.map { index(of: $0.photo) != nil } != false
        }
    }

    /// A stack of a grid that was made before, without what is hidden since. Nil where that leaves none.
    fileprivate func now(_ stack: PhotoStack) -> PhotoStack? {
        let pages = stack.pages.filter { index(of: $0) != nil }
        let shown = stack.place.folder.flatMap { placesInFolder[$0] }?.count ?? 0
        guard pages.count > 1 else { return nil }
        return PhotoStack(place: stack.place, pages: pages, total: min(stack.total, shown))
    }
}

extension Grid {
    /// For each of some photos that is in a stack, the cover of that, which stands in the grid for it.
    public func covers(of photos: [PhotoPath]) -> [PhotoPath: PhotoPath] {
        let stacks = Dictionary(stacks.values.map { ($0.place, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(
            photos.compactMap { photo in
                let stack = stacks[.folder(photo.folder)]
                return stack?.pages.contains(photo) == true ? stack?.pages.first.map { (photo, $0) } : nil
            }, uniquingKeysWith: { first, _ in first })
    }
}

extension AppModel {
    /// How a photo of a grid is drawn, or the stack of which it is the cover, at a size of the thumbnails.
    public func cell(of photo: PhotoPath, in grid: Grid, size: Int) -> Cell? {
        guard let shown, let drawn = grid.stacks[photo], var cell = cell(ofStack: drawn, by: photo, in: shown) else {
            return cell(of: photo)
        }
        // At the two smallest sizes the number would cover the cards (BROWSE-68.1).
        if size < 2 { cell.badge = nil }
        return cell
    }

    /// Nil where only a photo is left of the stack, or nothing.
    private func cell(ofStack drawn: PhotoStack, by cover: PhotoPath, in shown: ShownPhotos) -> Cell? {
        // Asked each time, so that a view hears when it is another.
        _ = thumbnails
        if let known = cellsOfStacks[cover], known.stack == drawn { return known.cell }
        // A view can still have a grid of before.
        let isNow = photos.contains { $0.stacks[cover] == drawn }
        guard let photo = cell(of: cover), let stack = isNow ? drawn : shown.now(drawn) else { return nil }
        let cards = stack.pages.prefix(3).map { page in
            let page = cell(of: page)
            return Cell.Card(thumbnail: page?.thumbnail, placeholder: page?.placeholder ?? photo.placeholder)
        }
        let cell = Cell(
            thumbnail: nil, placeholder: photo.placeholder, isSquare: true, badge: .pages(stack.count),
            name: stack.name, cards: cards, isFavorite: areFavorite(stack.pages))
        cellsOfStacks[cover] = (drawn, cell)
        return cell
    }

    /// Whether a place is a folder that the screen has as a set.
    func isSet(_ place: Place?) -> Bool { place?.folder.map(sets.contains) == true }

    /// Whether the sets of the open library are stacked (BROWSE-81.1).
    var stacksSets: Bool { open == nil || kept.libraries[0].stacksSets != false }
}
