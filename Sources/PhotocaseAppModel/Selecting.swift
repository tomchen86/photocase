import PhotocaseCore

// Selecting photos (`docs/specs/selection/spec.md`). A view tells which photo was pressed with which keys, which photos
// its frame touches, and on which one the finger is, and decides nothing (ADR-0013).

/// The keys that are held during a press or a frame.
public struct SelectionKeys: OptionSet, Sendable {
    public var rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = SelectionKeys(rawValue: 1)
    public static let shift = SelectionKeys(rawValue: 2)
}

/// The photos of the grid on the screen, across its sections. A stack stands there as its cover, and every page of it has the
/// place of that (SELECTION-20.1).
@MainActor final class GridOrder {
    private let photos: GridPhotos
    var items: [PhotoItem] { photos.items }
    var stacks: some Collection<PhotoStack> { photos.stacks.values }
    /// Made once somebody asks: with 30,000 photos it takes some milliseconds.
    private(set) lazy var places = {
        var places = Dictionary(
            // A list that is damaged can have a photo twice.
            items.enumerated().map { ($0.element.photo, $0.offset) }, uniquingKeysWith: { first, _ in first })
        for place in photos.placesOfStacks {
            for page in photos.pages(of: items[place].photo) { places[page] = place }
        }
        return places
    }()

    init(_ photos: GridPhotos) { self.photos = photos }

    /// The photo that stands in the grid for this one: itself, or the cover of its stack.
    func cell(of photo: PhotoPath) -> PhotoPath? { places[photo].map { items[$0].photo } }

    /// The stack that a photo is in.
    func stack(with photo: PhotoPath) -> PhotoStack? { cell(of: photo).flatMap { photos.stacks[$0] } }

    /// All that is pressed with a photo: itself, or its stack.
    func pages(with photo: PhotoPath) -> [PhotoPath] { stack(with: photo)?.pages ?? [photo] }

    /// Every photo from one place to another.
    func photos(in places: some Sequence<Int>) -> [PhotoPath] {
        places.flatMap { photos.pages(of: items[$0].photo) }
    }

    /// A photo of the grid, where it is `included`, or else the next one after it that is, or the last one before.
    func nearest(to photo: PhotoPath, where isIncluded: (PhotoPath) -> Bool) -> PhotoPath? {
        guard let place = places[photo] else { return nil }
        if isIncluded(photo) { return photo }
        for place in Array(items.indices[place...]) + items.indices[..<place].reversed() {
            if let photo = photos.pages(of: items[place].photo).first(where: isIncluded) { return photo }
        }
        return nil
    }

    /// All from one photo to another, whichever comes first.
    func photos(from first: PhotoPath, to last: PhotoPath) -> [PhotoPath] {
        guard let first = places[first], let last = places[last] else { return [] }
        return photos(in: min(first, last)...max(first, last))
    }
}

/// Which photos of the grid are selected, and from which one the next press or key goes on. Of a stack, all pages are, or none.
@MainActor struct PhotoSelection {
    private(set) var photos: Set<PhotoPath> = []
    /// The starting photo, from which ⇧ counts, or the cover of a stack. It is one of `photos`, or nil where there is none.
    private var start: PhotoPath?
    /// What was selected when `start` became that.
    private var before: Set<PhotoPath> = []
    /// The one that was pressed or reached last. It can be taken out since.
    private var last: PhotoPath?
    private var stroke: Stroke?
    private var order = GridOrder(GridPhotos())

    /// A frame or a finger, until the button is let go or the finger is lifted.
    private struct Stroke {
        /// What was selected when it began.
        var before: Set<PhotoPath>
        /// Where the finger came down.
        var first: PhotoPath?
        /// Whether the finger takes photos out, since that one was selected.
        var takesOut = false
    }

    /// The one from which the arrow keys go on.
    var current: PhotoPath? {
        // The one that was pressed can be in a stack since.
        if let last, photos.contains(last) { order.cell(of: last) } else { start }
    }

    /// Whether these are more than one photo and more than one stack.
    var areSeveral: Bool { photos.count > (current.map { order.pages(with: $0).count } ?? 1) }

    mutating func press(_ photo: PhotoPath, with keys: SelectionKeys = []) {
        last = order.cell(of: photo)
        if keys.contains(.shift), let start {
            photos = before.union(order.photos(from: start, to: photo))
            return
        }
        let pages = order.pages(with: photo)
        if !keys.contains(.command) {
            photos = Set(pages)
        } else if photos.contains(photo) {
            photos.subtract(pages)
        } else {
            photos.formUnion(pages)
        }
        begin(at: photo)
    }

    /// Also one that the grid gets only in a moment.
    mutating func select(only photo: PhotoPath?) {
        photos = Set(photo.map(order.pages) ?? [])
        let cell = photo.map { order.cell(of: $0) ?? $0 }
        (start, before, last) = (cell, photos, cell)
    }

    mutating func selectAll() {
        photos = Set(order.photos(in: order.items.indices))
        begin(at: order.items.first?.photo)
    }

    mutating func selectNone() {
        (photos, start, before) = ([], nil, [])
    }

    mutating func frame(touches touched: [PhotoPath], keepsOthers: Bool) {
        let stroke = stroke ?? Stroke(before: photos)
        self.stroke = stroke
        photos = (keepsOthers ? stroke.before : []).union(order.photos(in: touched.compactMap { order.places[$0] }))
        begin(at: order.items.first?.photo)
    }

    mutating func slide(to photo: PhotoPath) {
        guard order.places[photo] != nil else { return }
        let stroke = stroke ?? Stroke(before: photos, first: photo, takesOut: photos.contains(photo))
        self.stroke = stroke
        guard let first = stroke.first else { return }
        let run = order.photos(from: first, to: photo)
        photos = stroke.takesOut ? stroke.before.subtracting(run) : stroke.before.union(run)
        last = order.cell(of: first)
        begin(at: first)
    }

    mutating func endStroke() {
        stroke = nil
    }

    /// Has the photo as the starting one, or else the next one after it that is selected, or the last one before it.
    private mutating func begin(at photo: PhotoPath?) {
        start = photo.flatMap { order.nearest(to: $0, where: photos.contains) }.flatMap(order.cell)
        before = photos
    }

    /// The grid has other photos now, or another order. What it does not have any more goes out of everything here, so that
    /// nothing brings it back (SELECTION-5.1, SELECTION-10.1), and so do the pages of a stack that is not selected as a whole
    /// (SELECTION-20.1).
    mutating func follow(_ new: GridOrder) {
        let old = order
        order = new
        if photos.isEmpty && stroke == nil { return }
        func isThere(_ photo: PhotoPath) -> Bool { new.places[photo] != nil }
        func left(of photos: Set<PhotoPath>) -> Set<PhotoPath> {
            var left = photos.filter(isThere)
            for stack in new.stacks where !stack.pages.allSatisfy(left.contains) { left.subtract(stack.pages) }
            return left
        }
        photos = left(of: photos)
        before = left(of: before)
        last = last.flatMap(new.cell)
        if var stroke {
            stroke.before = left(of: stroke.before)
            if let first = stroke.first, !isThere(first) { stroke.first = old.nearest(to: first, where: isThere) }
            self.stroke = stroke
        }
        if let start, !photos.contains(start) {
            self.start = old.nearest(to: start, where: photos.contains)
            before = photos
        }
        start = start.flatMap(new.cell)
    }
}

extension AppModel {
    /// The frame that a person draws touches these photos now, also those that were scrolled away since it began. A click
    /// on an empty spot is a frame that touches none.
    public func frame(touches photos: [PhotoPath], with keys: SelectionKeys = []) {
        select { $0.frame(touches: photos, keepsOthers: !keys.isEmpty) }
    }

    /// The button was let go.
    public func endFrame() {
        chosen.endStroke()
    }

    /// The finger that selects is on this photo now. The first one after `endSlide` is where it came down.
    public func slide(to photo: PhotoPath) {
        // The selecting can have ended under the finger.
        if isSelecting { select { $0.slide(to: photo) } }
    }

    /// The finger was lifted.
    public func endSlide() {
        chosen.endStroke()
    }

    /// Changes what is selected as a person asks.
    func select(_ change: (inout PhotoSelection) -> Void) {
        let before = chosen.photos
        change(&chosen)
        // What the app says of photos that were left out is over then (SELECTION-8.1).
        if leftOut != nil, chosen.photos != before {
            leftOut = nil
            showTexts()
        }
        showSelection()
    }

    /// Begins the selecting on an iPhone or an iPad. A Mac has none.
    func beginSelecting() {
        guard surroundings.device != .mac, !isSelecting else { return }
        isSelecting = true
        showSelection()
    }

    /// Ends the selecting, with nothing selected: with `完成`, or since another place or library is shown.
    func endSelecting() {
        if isSelecting { isSelecting = false }
        select {
            $0.selectNone()
            $0.endStroke()
        }
    }

    /// Brings what is on the screen up to date with `chosen`. Whoever only asks whether some are selected hears nothing of
    /// each photo that a finger passes.
    func showSelection() {
        if selection != chosen.photos { selection = chosen.photos }
        if selected != chosen.current { selected = chosen.current }
        let count = selection.count
        if areSeveralSelected != chosen.areSeveral { areSeveralSelected = chosen.areSeveral }
        let new = isSelecting || count > 1 ? text("已選取 \(count) 張") : nil
        if selectionText != new { selectionText = new }
        showArePrivate()
    }

    /// The selected photos in the order of the grid.
    var selectedPhotos: [PhotoPath] {
        gridOrder.photos(in: gridOrder.items.indices).filter(selection.contains)
    }
}
