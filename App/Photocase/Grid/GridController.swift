import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// Which section of a grid is at its top. Nothing but the text under the title is drawn again when it is another one.
@MainActor @Observable final class SectionAtTop {
    /// In a narrow window the first photo at the top itself. Nil where the top has no photo.
    fileprivate(set) var firstPhoto: PhotoPath?
    fileprivate(set) var isScrolled = false
    /// Whether the title of a narrow window has something of the grid behind it. Nil until the grid is there.
    fileprivate(set) var isUnderTitle: Bool?
    /// Whether the grid has scrolled its own name away, so that the bar has it now.
    fileprivate(set) var isNameGone = false
}

/// Draws one grid of the model in the system's collection view, brings photos on the screen, and lets the size change.
/// What only one of the systems has is in `GridView`.
@MainActor final class GridController: NSObject {
    let model: AppModel
    let placing = GridPlacing()
    private(set) lazy var view = GridView(self)

    /// How the cells stand.
    private var arrangement = GridArrangement() { didSet { placing.plan = arrangement.plan } }
    private var typeSize = DynamicTypeSize.large
    /// How far the camera and the corners of an iPhone that is held sideways reach into the grid.
    private var inset: CGFloat = 0
    var parts: [GridPart] { arrangement.parts }
    /// Nil before the first grid.
    private var place: Place?
    private var library: LibraryEntry.ID?
    /// Whether the name of the place is above everything else in the grid.
    var hasName = false
    /// Whether it begins again where a person stopped: not in a place over another one, and not in `搜尋`, whose result can
    /// be of the same place as `圖庫` or a card.
    private var hasStops = false
    /// Whether it is All Photos from the oldest one to the newest.
    private var isNewestLast = false
    /// The order of the folders that was drawn last.
    private var folderOrder: FolderOrder?
    /// When a person folded what stands above the photos, or showed it again: the arrow turns then.
    private var folding: ContinuousClock.Instant?
    /// What `update` was asked for before the view had a size.
    private var waiting: (index: Int, typeSize: DynamicTypeSize, inset: CGFloat)?
    /// The number of the last photo that the model asked for (`PhotoInView`).
    private var request: Int?

    private(set) lazy var zoom = GridZoom(self)
    /// Whether the size is reached, and the cells are made for it, under what the zoom draws.
    private var isSettling = false
    /// While two fingers are on the grid.
    private(set) var isPinching = false
    /// Where the fingers were in the last moment, for their speed when they are lifted.
    private var movements: [(time: CFTimeInterval, scale: CGFloat)] = []
    /// New texts get it when they come.
    private var strengthOfTexts = 1.0 {
        didSet { if strengthOfTexts != oldValue { view.showTexts(strengthOfTexts) } }
    }
    /// How strong everything that is no photo has to be now: all of it where a size changes and no photo is seen.
    var wantedStrength: Double { model.isChangingSize && !zoom.isOn ? 1 : model.strengthOfTexts }
    /// Calls for each picture while something changes with time, or thumbnails are made ready.
    private var link: CADisplayLink?
    /// When the last picture was due.
    private var shownAt: CFTimeInterval?
    /// From where on the view showed the grid when `watch` last looked.
    private var seenTop: CGFloat?

    /// The finger that selects, or the pointer that draws a frame.
    var stroke: GridStroke? {
        didSet { oldValue?.stop() }
    }

    private let behind: GridBehind
    private let sectionAtTop: SectionAtTop
    private var telling: Task<Void, Never>?
    /// The photo whose cell is empty, since it is open or on its way there.
    private var emptied: PhotoPath?
    private var watching: Task<Void, Never>?
    private var isTop = false

    init(model: AppModel, behind: GridBehind, sectionAtTop: SectionAtTop) {
        (self.model, self.behind, self.sectionAtTop) = (model, behind, sectionAtTop)
        super.init()
    }

    // MARK: What the model has

    /// Draws what is new since the last time. SwiftUI calls it whenever something changes that it read.
    /// - Parameters:
    ///   - index: Nil in a tab that a person is not in.
    ///   - inset: How far the photos reach under the camera, on each side.
    func update(_ index: Int?, _ typeSize: DynamicTypeSize, _ inset: CGFloat) {
        // A place that a person just left stays as it was while it slides away, but for what is hidden now.
        guard let index, index < model.grids.count, index < model.places.count else {
            isTop = false
            // What the zoom draws would stay, also of a photo that is hidden now.
            endZoom()
            zoom.forget()
            if let left = self.place, !model.isThere(left) { clear() }
            return showCells()
        }
        let (new, inView) = (model.grids[index], model.inView)
        isTop = index == model.grids.count - 1
        let size = model.layout.size
        let (place, library) = (model.places[index], model.libraries.first(where: \.isOpen)?.id)
        // Asked even while no photo is drawn, or SwiftUI would not call again once there are thumbnails.
        _ = (model.selection, new.sections.first?.items.first.map { model.cell(of: $0.photo) })
        waiting = nil
        guard model.layout.width > 0, view.viewport.height > 0 else {
            waiting = (index, typeSize, inset)
            return
        }

        let isElsewhere = self.place == nil || place != self.place || library != self.library
        let hasOtherPhotos = isElsewhere || new != arrangement.grid || hasName != arrangement.hasName
        let isOtherSize = size != (zoom.goal?.size ?? arrangement.layout.size)
        let asked = isTop && inView?.request != request ? inView?.photo : nil
        if isTop {
            (request, behind.grid) = (inView?.request, self)
            model.photoInMiddle = { [weak self] in self.flatMap { $0.photo(nearestTo: $0.middle) } }
            model.isGridMoving = { [weak self] in self?.isMoving == true }
        }

        // The person folded what stands above the photos, or sorted it. The grid stays where it is then, with the title that
        // was pressed (BROWSE-72.2): the first card or photo of before can be a thousand rows away now. While the size
        // changes, the photo that is held stays instead.
        let isFolding = !isElsewhere && new.insideTitle != nil && new.isInsideFolded != arrangement.grid.isInsideFolded
        let isArranged = isFolding || !isElsewhere && hasOtherPhotos && folderOrder != model.folderSortMenu.order
        folderOrder = model.folderSortMenu.order
        if isFolding { folding = .now }

        // A photo that is asked for, as by an arrow key, does not wait for a glide.
        let isAsked = asked != nil && !isOtherSize && !isPinching
        let isSameView = (typeSize, inset) == (self.typeSize, self.inset)
        zoom.change()
        let canZoom = isTop && !isElsewhere && !isAsked && isSameView && view.isOnScreen
        if canZoom, model.isChangingSize, startZoom() {
            let old = arrangement
            let size = old.layout.size
            arrangement = arrange(model.grid(at: size), model.restingLayer(at: size), from: old)
            // The name above the grid is a part of it, too, and goes when the row of capsules comes.
            if arrangement.grid != old.grid || arrangement.hasName != old.hasName {
                view.reloadData()
                layOutPlan()
            }
            drawZoom()
            return showCells()
        }
        if canZoom, isSettling, arrange(new, model.restingLayer(at: size), from: arrangement).hasPlaces(of: arrangement)
        {
            return showCells()
        }
        endZoom()
        if isElsewhere { keepStop() }
        if isElsewhere || !isTop { zoom.forget() }
        if isTop, !isPinching { model.finishZoom() }
        var layer = model.restingLayer(at: size)
        // Nothing is held in a place below the last one.
        if !isTop { (layer.held, layer.earlier) = (nil, nil) }
        // Not that of the menu, which is about the last place: a set can lie over this one.
        let order = model.order
        let isNewestLast = index == 0 && place == .allPhotos && order.key == .taken && order.ascending
        let staysAtNewest =
            !isElsewhere && hasOtherPhotos && self.isNewestLast && isNewestLast && isAtBeginning
        (hasStops, self.isNewestLast) = (index == 0 && model.tab != .search, isNewestLast)
        let kept =
            isElsewhere || staysAtNewest
            ? nil : hasOtherPhotos && isAtTop ? [] : unchanged(itemsToKeep(), in: new)
        let top = view.top

        let old = arrangement
        (self.place, self.library, self.typeSize, self.inset) = (place, library, typeSize, inset)
        arrangement = arrange(new, layer, from: old)
        let isMoved = isElsewhere || !arrangement.hasPlaces(of: old)
        #if os(iOS)
            view.makeRoom()
        #endif
        if isMoved, kept == nil { rest = nil }
        // The texts begin elsewhere where the photos do.
        if hasOtherPhotos || inset != old.inset || layer.layout.edge != old.layout.edge { view.reloadData() }

        if isElsewhere {
            goToStop()
        } else if staysAtNewest {
            goToBeginning()
        } else if isMoved, isArranged {
            layOutPlan()
            scroll(to: top)
            rest(on: nil)
        } else if isMoved {
            stay(at: kept)
        }
        if let asked {
            arrival = nil
            bring(asked, toMiddle: isElsewhere)
        }
        if isMoved { view.layOutNow() }
        strengthOfTexts = wantedStrength
        showCells()
    }

    /// Everything of a grid in the columns of a size.
    /// - Parameter old: How it stood before.
    func arrange(_ grid: Grid, _ layer: GridLayer, from old: GridArrangement) -> GridArrangement {
        GridArrangement(grid, layer, model, hasName: hasName, typeSize, inset, from: old)
    }

    /// Leaves nothing of a place, neither its folders and their names nor its dates.
    private func clear() {
        zoom.forget()
        (isSettling, placing.made) = (false, nil)
        (place, arrangement) = (nil, GridArrangement())
        view.reloadData()
        view.layOutNow()
    }

    /// Perhaps for good. A link keeps this object, and a Mac calls none whose view is in no window, so that it would not end.
    func viewLeavesWindow() {
        endPinch(isCancelled: true)
        if zoom.isOn {
            endZoom()
            keepStop()
        }
        zoom.forget()
        stopPlaying()
        stopLink()
    }

    func stopPlaying() {
        for (_, face) in view.faces { face.stopPlaying() }
    }

    /// The view is in a window again, or that can be seen. The model may have nothing new to say, so nobody else would call.
    func goOnPlaying() {
        if model.state(of: .playsAnimated).isOn == true { showCells() }
    }

    /// Whether a finger or a glide moves the grid, or it goes to another size, so that no photo comes in at this moment
    /// (BROWSE-51.2).
    private var isMoving: Bool { view.isMoving || zoom.isOn || stroke != nil }

    func viewHasSize() {
        if let waiting, view.viewport.height > 0 { update(waiting.index, waiting.typeSize, waiting.inset) }
        if let arrival, place != nil, !zoom.isOn, arrival != (view.insets.top, view.insets.bottom) { goToStop() }
    }

    /// Shows what the model has for each photo on the screen: also a thumbnail that was made meanwhile.
    private func showCells() {
        // Nobody sees the cells while the zoom draws the photos.
        if !zoom.isOn { for (place, face) in view.faces { show(place, in: face) } }
        watch()
        #if os(iOS)
            if let photo = view.photoOfMenu, isGone(photo, view.stackOfMenu) { view.closeMenu() }
        #endif
    }

    /// What is drawn of a photo, or of the stack of which it is the cover.
    func cell(of photo: PhotoPath) -> Cell? { cell(of: photo, in: arrangement) }

    private func cell(of photo: PhotoPath, in arrangement: GridArrangement) -> Cell? {
        model.cell(of: photo, in: arrangement.grid, size: arrangement.layout.size)
    }

    /// Whether a photo is hidden now, or a stack told of other pages than it does now.
    private func isGone(_ photo: PhotoPath, _ nameOfStack: String?) -> Bool {
        let cell = cell(of: photo)
        return cell == nil || nameOfStack != nil && cell?.name != nameOfStack
    }

    /// All photos for which one of the grid stands: itself, or the pages of its stack.
    func pages(of photo: PhotoPath) -> [PhotoPath] { arrangement.grid.stacks[photo]?.pages ?? [photo] }

    func rest(_ face: PhotoFace) {
        if case .animated = face.cell?.badge, let photo = face.photo, isTop, behind.grid === self {
            model.noLongerSees(photo)
        }
        face.rest()
    }

    func show(_ place: IndexPath, in face: PhotoFace) {
        show(arrangement.photo(at: place), in: face, of: arrangement, plays: isTop && !zoom.isOn)
        // The zoom draws the photos itself.
        if zoom.isOn { face.layer.isHidden = true }
    }

    func show(_ photo: PhotoPath?, in face: PhotoFace, of arrangement: GridArrangement, plays: Bool = false) {
        // Without a cell the photo is gone or hidden, also where the list is still the old one.
        var cell = photo.flatMap { self.cell(of: $0, in: arrangement) }
        // The sheets of the zoom are made even before the fingers come down.
        if cell?.moving != nil, !plays || behind.grid !== self || !view.isOnScreen { cell?.moving = nil }
        face.show(
            photo, cell,
            isSelected: photo.map(model.selection.contains) == true, radius: arrangement.radius,
            width: CGFloat(arrangement.layout.width), scale: view.pixels)
        // A photo does not come out of a stack, which stays whole.
        face.layer.isHidden = photo != nil && photo == emptied && face.cell?.cards == nil
    }

    /// Nil while the size changes: the photos are drawn elsewhere than where their cells are.
    func photo(at place: IndexPath) -> PhotoPath? { zoom.isOn ? nil : arrangement.photo(at: place) }

    // MARK: Texts

    /// What stands above a part.
    @ViewBuilder func head(of index: Int) -> some View {
        if parts.indices.contains(index) {
            switch parts[index] {
            case .places(let title, _):
                let isPressed = folding.map { ContinuousClock.now - $0 < .milliseconds(200) } == true
                GridInsideTitle(model: model, title: title, margin: arrangement.margin, isPressed: isPressed)
                    .id(title.isFolded)
            case .title(let title): GridTitle(text: title, margin: arrangement.margin)
            case .note(let text): GridNote(text: text, margin: arrangement.margin)
            case .name(let name, let detail): GridName(name: name, detail: detail, margin: arrangement.margin)
            case .photos(let section):
                if let label = section.label { GridLabel(label: label, margin: arrangement.margin) }
            }
        }
    }

    /// Whether what stands above a part can be pressed. Every other text lies over photos, which are pressed through it.
    func isHeadPressed(of index: Int) -> Bool {
        if parts.indices.contains(index), case .places = parts[index] { true } else { false }
    }

    /// A folder, a category, or a tag above the photos.
    @ViewBuilder func tile(at place: IndexPath) -> some View {
        if case .places(_, let rows) = parts[place.section] { PlaceTile(model: model, row: rows[place.item]) }
    }

    func isPhoto(_ place: IndexPath) -> Bool {
        if case .photos = parts[place.section] { true } else { false }
    }

    // MARK: Behind an open photo, and what is on the screen

    /// Leaves the cell of a photo empty that is open, or on its way.
    func empty(_ photo: PhotoPath?) {
        guard photo != emptied else { return }
        emptied = photo
        zoom.change()
        showCells()
    }

    /// Where a photo is drawn on the stage that lies over the grid. Nil where it is not on the screen.
    func place(of photo: PhotoPath, on stage: StageView) -> (frame: CGRect, radius: CGFloat)? {
        endZoom()
        // A symbol is not the photo, and no stack is, so it fades in and out over them.
        guard let face = view.faces.first(where: { $0.1.photo == photo })?.1, face.thumbnail != nil,
            face.cell?.cards == nil
        else { return nil }
        #if os(iOS)
            return face.place(in: stage.layer)
        #else
            return stage.layer.map(face.place)
        #endif
    }

    /// Keeps a little later where the grid stands, and tells the model which photos are on the screen, the one nearest the
    /// middle first. Once nobody scrolls any more, the thumbnails of the sizes beside this one are made ready.
    func watch() {
        guard !zoom.isOn else { return }
        tellSection()
        guard watching == nil else { return }
        watching = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self else { return }
            watching = nil
            guard behind.grid === self, view.isOnScreen, !zoom.isOn else { return }
            arrival = nil
            keepStop()
            let middle = middle
            let photos = visiblePhotos().map { ($0, distance(from: middle, to: $0)) }.sorted { $0.1 < $1.1 }
            model.see(photos.compactMap { arrangement.photo(at: $0.0) })
            if view.top == seenTop { return runLink() }
            seenTop = view.top
            watch()
        }
    }

    /// Tells which section is at the top (BROWSE-17.3), at most ten times a second: at the largest size of the photos
    /// each picture of a fast scroll can have another one.
    private func tellSection() {
        guard telling == nil, place != nil, !zoom.isOn,
            (firstPhotoAtTop, !isAtTop, isUnderTitle, isNameGone)
                != (
                    sectionAtTop.firstPhoto, sectionAtTop.isScrolled, sectionAtTop.isUnderTitle,
                    sectionAtTop.isNameGone
                )
        else { return }
        // SwiftUI can be at work on the grid just now.
        telling = Task { [weak self] in
            if let self, !zoom.isOn {
                let new = (firstPhotoAtTop, !isAtTop, isUnderTitle, isNameGone)
                if new.0 != sectionAtTop.firstPhoto { sectionAtTop.firstPhoto = new.0 }
                if new.1 != sectionAtTop.isScrolled { sectionAtTop.isScrolled = new.1 }
                if new.2 != sectionAtTop.isUnderTitle { sectionAtTop.isUnderTitle = new.2 }
                if new.3 != sectionAtTop.isNameGone { sectionAtTop.isNameGone = new.3 }
            }
            try? await Task.sleep(for: .milliseconds(100))
            self?.telling = nil
            self?.tellSection()
        }
    }

    /// Below the name of the place.
    private var firstItems: CGFloat { hasName ? placing.plan.parts.first?.bottom ?? 0 : 0 }
    /// Nothing is there where the grid is empty, or pulled down.
    private var isUnderTitle: Bool {
        placing.plan.height > firstItems && firstItems - view.top < view.covered * 0.7
    }
    private var isNameGone: Bool { hasName && firstItems / 2 - view.top < view.covered }

    /// Of the section in whose photos the first row is of which at least half can be seen, or at the very top the first
    /// row of all, and in a narrow window of that row. Nil where it is one of folders, categories, or tags.
    private var firstPhotoAtTop: PhotoPath? {
        let (first, last) = (clearTop, view.top + view.viewport.height)
        for index in placing.plan.parts(from: first, to: last) {
            let part = placing.plan.parts[index]
            guard let item = part.items(from: first, to: last).first(where: { part.frame(of: $0).midY >= first }) else {
                continue
            }
            return arrangement.photo(at: IndexPath(item: model.tab == nil ? 0 : item, section: index))
        }
        return nil
    }

    // MARK: Where the photos are

    /// How far the view can be scrolled.
    private var range: ClosedRange<CGFloat> { range(of: placing.plan) }

    private func range(of plan: GridPlan) -> ClosedRange<CGFloat> {
        let first = -view.insetAtTop(of: plan)
        return first...max(first, plan.height + view.insets.bottom - view.viewport.height)
    }

    /// From where on the view can show a plan, as near as possible to a height, and in whole pixels.
    func nearestTop(to top: CGFloat, in plan: GridPlan) -> CGFloat {
        let range = range(of: plan)
        return min(max((top * view.pixels).rounded() / view.pixels, range.lowerBound), range.upperBound)
    }

    #if os(iOS)
        func scrollToTop() {
            endZoom()
            view.setContentOffset(CGPoint(x: 0, y: range.lowerBound), animated: true)
        }

        /// Whether what covers the grid may move it now: not while the zoom draws it, but again once the size is reached.
        var canMakeRoom: Bool { !zoom.isOn || isSettling }
    #endif

    func scroll(to top: CGFloat) {
        view.scroll(to: min(max(top, range.lowerBound), range.upperBound))
    }

    private func place(of photo: PhotoPath) -> IndexPath? {
        // The model counts the photos of its last grid, which can be a newer one.
        if let place = model.number(of: photo).flatMap(arrangement.place),
            arrangement.photo(at: place).map({ pages(of: $0).contains(photo) }) == true
        {
            return place
        }
        for (index, part) in parts.enumerated() {
            guard case .photos(let section) = part else { continue }
            if let item = section.items.firstIndex(where: { $0.photo == photo }) {
                return IndexPath(item: item, section: index)
            }
        }
        // It is in a stack by now.
        return arrangement.grid.covers(of: [photo])[photo].flatMap { $0 == photo ? nil : place(of: $0) }
    }

    /// The middle of what nothing covers, from the top left corner of the view.
    private var middle: CGPoint {
        CGPoint(x: view.viewport.width / 2, y: (view.viewport.height + view.covered - view.insets.bottom) / 2)
    }

    private func visiblePhotos() -> [IndexPath] {
        let (first, last) = (view.top, view.top + view.viewport.height)
        return placing.plan.parts(from: first, to: last).filter { isPhoto(IndexPath(item: 0, section: $0)) }
            .flatMap { part in
                placing.plan.parts[part].items(from: first, to: last).map { IndexPath(item: $0, section: part) }
            }
    }

    /// - Parameter point: From the top left corner of the view.
    private func distance(from point: CGPoint, to place: IndexPath) -> CGFloat {
        let (frame, x, y) = (arrangement.frame(of: place), point.x, point.y + view.top)
        return hypot(max(frame.minX - x, 0, x - frame.maxX), max(frame.minY - y, 0, y - frame.maxY))
    }

    /// Where only folders are on the screen, the first photo below them.
    /// - Parameter point: From the top left corner of the view.
    private func photo(nearestTo point: CGPoint) -> PhotoPath? {
        let places = visiblePhotos().map { ($0, distance(from: point, to: $0)) }
        guard let nearest = places.min(by: { $0.1 < $1.1 }) else {
            return arrangement.grid.sections.first?.items.first?.photo
        }
        return arrangement.photo(at: nearest.0)
    }

    /// What a person sees in the grid: a photo, or the line of a folder, a category, or a tag above the photos.
    enum Item: Hashable {
        case photo(PhotoPath)
        case place(Place)
    }

    /// Something in the grid, how far below the bar at the top it begins, and how high it is.
    typealias KeptItem = (item: Item, top: CGFloat, height: CGFloat)

    private func item(at place: IndexPath) -> Item? {
        if case .places(_, let rows) = parts[place.section] { return .place(rows[place.item].place) }
        return arrangement.photo(at: place).map(Item.photo)
    }

    private func place(of item: Item) -> IndexPath? {
        switch item {
        case .photo(let photo): return place(of: photo)
        case .place(let place):
            for (index, part) in parts.enumerated() {
                guard case .places(_, let rows) = part else { continue }
                return rows.firstIndex { $0.place == place }.map { IndexPath(item: $0, section: index) }
            }
            return nil
        }
    }

    /// Where the grid stands, for as long as nobody scrolls it. While a phone turns, the view, what covers it, and the
    /// photos get other sizes one after another, and what is at the top must be the same through all of them
    /// (BROWSE-43.2).
    private struct Rest {
        /// The first is what is kept. The others take its place once it is gone.
        var items: [KeptItem]
        var top: CGFloat
        var bar: CGFloat
        var viewport: CGSize
        var window: CGSize
        /// Whether the window was turned since a person scrolled.
        var isTurned = false
    }

    private var rest: Rest?

    private func rest(on item: KeptItem?, isTurned: Bool = false) {
        rest = Rest(
            items: (item.map { [$0] } ?? []) + visibleItems(), top: clearTop, bar: view.insets.top,
            viewport: view.viewport, window: view.windowSize, isTurned: isTurned)
    }

    /// Whether the window is on its way to another size, or was since a person scrolled.
    private var isTurned: Bool { rest.map { $0.isTurned || $0.window != view.windowSize } ?? false }

    /// Whether the system moved the grid, or will, since the view or what covers it has another size. A Mac does not tell
    /// when a person scrolls, so that there `rest` can be a place that was left long ago.
    private var isMovedBySystem: Bool {
        #if os(iOS)
            rest.map { $0.viewport != view.viewport || isTurned && $0.bar != view.insets.top } ?? false
        #else
            false
        #endif
    }

    /// Where the bar at the top ends. It stays the same when the bar gets another height.
    private var clearTop: CGFloat { view.top + view.insets.top }

    private var isAtTop: Bool { view.top <= range.lowerBound + 1 }

    private func itemsToKeep() -> [KeptItem] {
        if let rest, isMovedBySystem || abs(rest.top - clearTop) < 1 { rest.items } else { visibleItems() }
    }

    /// Without the cards that say something else in a new list where others do not: one that goes up with its new photos
    /// must not take the grid along (BROWSE-72.2).
    private func unchanged(_ items: [KeptItem], in new: Grid) -> [KeptItem] {
        let grid = arrangement.grid
        guard grid.inside != new.inside else { return items }
        let places = Set(items.compactMap { if case .place(let place) = $0.item { place } else { nil } })
        if places.isEmpty { return items }
        func cards(_ grid: Grid) -> [Place: PlaceRow] {
            let rows = grid.inside.filter { places.contains($0.place) }
            return Dictionary(rows.map { ($0.place, $0) }, uniquingKeysWith: { first, _ in first })
        }
        let (old, now) = (cards(grid), cards(new))
        let same = items.filter { item in
            guard case .place(let place) = item.item else { return true }
            guard let before = old[place], let after = now[place] else { return false }
            return before.says(theSameAs: after)
        }
        return same.isEmpty ? items : same
    }

    /// What is on the screen from the top down, without a first row of which less than half is seen. Empty at the very
    /// top, where the grid stays when newer photos come.
    private func visibleItems() -> [KeptItem] {
        guard !isAtTop else { return [] }
        let (first, last) = (clearTop, view.top + view.viewport.height)
        return placing.plan.parts(from: first, to: last).flatMap { index in
            let part = placing.plan.parts[index]
            return part.items(from: first, to: last).compactMap { place -> KeptItem? in
                let frame = part.frame(of: place)
                guard frame.midY >= first, let item = item(at: IndexPath(item: place, section: index)) else {
                    return nil
                }
                return (item, frame.minY - first, frame.height)
            }
        }
    }

    /// The system keeps the middle of the view where it was when the view gets another height, and this the top.
    func viewWasLaidOut() {
        guard place != nil, !zoom.isOn else { return }
        guard let rest else { return self.rest(on: nil) }
        if isMovedBySystem {
            placing.invalidateLayout()
            return scroll(toKeep: rest.items)
        }
        if rest.bar != view.insets.top {
            // The grid stays at its very top.
            self.rest?.bar = view.insets.top
            if abs(rest.top) < 1 { scroll(to: range.lowerBound) }
        }
        if abs(rest.top - clearTop) >= 1 { self.rest(on: nil) }
    }

    /// Lays the grid out anew, before it scrolls to where it is to stand.
    private func layOutPlan() {
        // The system moves a grid back that reaches past its new end, and does it as far again after it stands elsewhere.
        if view.top > range.upperBound { scroll(to: range.upperBound) }
        view.layOutNow()
    }

    /// Scrolls so that the first of these that is still there stands where it did.
    private func stay(at kept: [KeptItem]?) {
        layOutPlan()
        if let kept { scroll(toKeep: kept) } else { scroll(to: range.lowerBound) }
    }

    // MARK: Where a person stopped

    /// A place of the sidebar, a card, or `圖庫`, in a library.
    struct Stop: Hashable {
        var library: LibraryEntry.ID?
        var place: Place
    }

    /// What covered the grid when it came to a place. A new grid hears of the bars only once it is laid out, and then goes
    /// there again. Nil once it has stood there for a moment.
    private var arrival: (top: CGFloat, bottom: CGFloat)?

    private func keepStop() {
        guard hasStops, !zoom.isOn, let place else { return }
        behind.stops[Stop(library: library, place: place)] = isAtBeginning ? nil : itemsToKeep()
    }

    /// Begins where a person stopped, or else where the place begins (BROWSE-54.2).
    private func goToStop() {
        arrival = (view.insets.top, view.insets.bottom)
        guard hasStops, let place, let left = behind.stops[Stop(library: library, place: place)] else {
            return goToBeginning()
        }
        layOutPlan()
        // A page can be in a stack by now.
        let photos = left.compactMap { if case .photo(let photo) = $0.item { photo } else { nil } }
        let covers = arrangement.grid.covers(of: photos)
        let stop = left.map { kept -> KeptItem in
            guard case .photo(let photo) = kept.item, let cover = covers[photo] else { return kept }
            return (.photo(cover), kept.top, kept.height)
        }
        // One look through all photos, however many of these are gone.
        let seen = Set(stop.map(\.item))
        var there: Set<Item> = []
        for (section, part) in parts.enumerated() {
            for item in 0..<part.count {
                if let item = self.item(at: IndexPath(item: item, section: section)), seen.contains(item) {
                    there.insert(item)
                }
            }
        }
        if there.isEmpty, !stop.isEmpty { return goToBeginning() }
        scroll(toKeep: stop.filter { there.contains($0.item) })
    }

    private func goToBeginning() {
        layOutPlan()
        scroll(to: beginning)
        rest(on: nil)
    }

    /// The top, or where the newest photo is the last one on the screen. Those without a date come after it.
    private var beginning: CGFloat {
        let newest = parts.lastIndex {
            if case .photos(let section) = $0 { section.items.first?.taken != nil } else { false }
        }
        guard isNewestLast, let newest else { return range.lowerBound }
        let top = placing.plan.parts[newest].bottom + view.insets.bottom - view.viewport.height
        return min(max(top, range.lowerBound), range.upperBound)
    }

    private var isAtBeginning: Bool {
        abs(min(max(view.top, range.lowerBound), range.upperBound) - beginning) <= 1
    }

    private func scroll(toKeep items: [KeptItem]) {
        let isTurned = isTurned
        for item in items {
            guard let place = place(of: item.item) else { continue }
            let frame = arrangement.frame(of: place)
            var top = item.top
            if abs(frame.height - item.height) > 0.5 {
                // As much of it is seen as before, and of what is above it only the text, or the row there would be the
                // first one.
                let part = placing.plan.parts[place.section]
                top = min(top * frame.height / item.height, place.item < part.columns ? part.headHeight : 0)
            }
            scroll(to: frame.minY - top - view.insets.top)
            return rest(on: item, isTurned: isTurned)
        }
        scroll(to: items.isEmpty ? range.lowerBound : view.top)
        rest(on: nil, isTurned: isTurned)
    }

    /// Scrolls as little as it takes to see all of a photo, or to the middle where it is far away.
    private func bring(_ photo: PhotoPath, toMiddle: Bool) {
        guard let place = place(of: photo) else { return }
        view.layOutNow()
        let frame = arrangement.frame(of: place).insetBy(dx: 0, dy: -8)
        let (first, last) = (view.top + view.covered, view.top + view.viewport.height - view.insets.bottom)
        #if os(macOS)
            // One that is opened grows out of its cell where a person pressed that, and all of it is brought on the screen
            // when it is closed, behind what covers the grid then.
            if model.viewer != nil, emptied == nil, frame.maxY - 8 > first, frame.minY + 8 < last { return }
        #endif
        let room = last - first
        if toMiddle || frame.maxY < first - room || frame.minY > last + room {
            scroll(to: view.top + frame.midY - (first + last) / 2)
        } else if frame.minY < first {
            scroll(to: view.top + frame.minY - first)
        } else if frame.maxY > last {
            scroll(to: view.top + min(frame.maxY - last, frame.minY - first))
        }
    }

    // MARK: The size

    /// Two fingers have come down at a point of the view, or moved.
    func pinch(to scale: CGFloat, at point: CGPoint) {
        let isNew = !isPinching
        if isNew { (isPinching, movements) = (true, []) }
        movements.append((CACurrentMediaTime(), scale))
        model.pinch(to: scale, around: model.isChangingSize ? nil : photo(nearestTo: point))
        // It asks for the photo nearest to them, which can be a thousand folders further down and stays there, also where
        // the fingers are gone before `update` hears of it.
        if isNew { request = model.inView?.request }
        drawZoom()
    }

    /// - Parameter isCancelled: Whether the system took the fingers away, and nobody lifted them.
    func endPinch(isCancelled: Bool) {
        guard isPinching else { return }
        isPinching = false
        model.endPinch(speed: isCancelled ? 0 : speed)
        drawZoom()
    }

    /// How much the scale grew in a second, over the last 0.05 seconds, or since the fingers came down (BROWSE-13.2).
    private var speed: CGFloat {
        guard let first = movements.first, let last = movements.last else { return 0 }
        let now = CACurrentMediaTime()
        let start = max(now - 0.05, first.time)
        guard now > start, let next = movements.first(where: { $0.time > start }) else { return 0 }
        let before = movements.last { $0.time <= start } ?? first
        // A trackpad sends nothing while the fingers rest, so they may have begun to move only just before the next one.
        let began = max(before.time, next.time - 0.05)
        let way = max(0, start - began) / (next.time - began)
        return (last.scale - before.scale - (next.scale - before.scale) * way) / (now - start)
    }

    /// Draws the photos apart from their cells from now on.
    /// - Returns: False where none is held, or it is not seen, as where folders fill the screen. They stay as they are then,
    ///   and the photos have the other size at once (BROWSE-56.1).
    private func startZoom() -> Bool {
        if zoom.isOn, !isSettling { return true }
        guard let place = model.heldPhoto.flatMap(place) else { return false }
        let frame = arrangement.frame(of: place)
        // One behind the bar counts: next to a label it can be the nearest to the fingers, with photos all over the screen.
        guard frame.maxY > view.top, frame.minY < view.top + view.viewport.height else { return false }
        view.stopScrolling()
        arrival = nil
        zoom.begin(at: frame.midY - view.top)
        if !isSettling {
            for (_, face) in view.faces {
                face.stopPlaying()
                face.layer.isHidden = true
            }
        }
        isSettling = false
        return true
    }

    /// Draws the size as the model has it now, by the fingers or by the time.
    private func drawZoom() {
        if !model.isChangingSize, zoom.isOn {
            settle()
        } else if !model.isChangingSize || !view.isOnScreen || !startZoom() || !zoom.draw() {
            endZoom()
            if !isPinching { model.finishZoom() }
        }
        strengthOfTexts = wantedStrength
        if isPinching || zoom.isOn || model.isZooming { runLink() }
    }

    /// Makes the cells of the size that is reached, a few rows for each picture: for all that a large window shows, the
    /// system takes up to half a second.
    private func settle() {
        if !isSettling { startSettling() }
        let end = view.top + view.viewport.height
        guard let made = placing.made else { return }
        let rows = max(1, 40 / arrangement.layout.columns)
        placing.made = made + CGFloat(rows) * CGFloat(arrangement.layout.column)
        if made >= end { showCellsAgain() } else { view.layOutNow() }
    }

    private func startSettling() {
        isSettling = true
        guard let goal = zoom.goal else { return showCellsAgain() }
        let isMoved = !goal.arrangement.hasPlaces(of: arrangement)
        let hasCells = !isMoved && placing.made == nil
        arrangement = goal.arrangement
        // None while the grid is still scrolled as before.
        placing.made = hasCells ? .infinity : 0
        if isMoved { view.reloadData() }
        layOutPlan()
        scroll(to: goal.top)
        zoom.stayOnScreen()
        if !hasCells { placing.made = goal.top }
        rest(on: nil)
    }

    private func showCellsAgain() {
        (isSettling, placing.made) = (false, nil)
        zoom.end()
        view.layOutNow()
        // The next picture may come late, of which the texts that fade in must not know.
        shownAt = nil
        strengthOfTexts = wantedStrength
        showCells()
    }

    /// Goes to the size at once, and shows the cells there.
    func endZoom() {
        guard zoom.isOn else { return }
        if model.isChangingSize {
            _ = zoom.draw()
            model.finishZoom()
        }
        if !isSettling { startSettling() }
        if isSettling { showCellsAgain() }
    }

    // MARK: Time

    private func runLink() {
        guard link == nil else { return }
        link = view.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    private func stopLink() {
        link?.invalidate()
        (link, shownAt) = (nil, nil)
    }

    @objc private func tick(_ link: CADisplayLink) {
        // The time of the model is that of the place that is shown.
        guard behind.grid === self else {
            endZoom()
            return stopLink()
        }
        let seconds = link.targetTimestamp - (shownAt ?? link.timestamp)
        shownAt = link.targetTimestamp
        // Where no photo is seen nothing fades, or the texts would be gone for a moment once the fingers are lifted.
        if model.isZooming, zoom.isOn || !model.isChangingSize { model.advanceZoom(by: seconds) }
        if zoom.isOn || model.isZooming { return drawZoom() }
        // The step that ended the fade.
        strengthOfTexts = wantedStrength
        if isPinching || !isReady() { return }
        stopLink()
    }

    /// Makes a few thumbnails of the sizes beside this one ready, while nobody scrolls.
    /// - Returns: Whether all are.
    private func isReady() -> Bool {
        guard view.top == seenTop, view.isOnScreen, let photo = photo(nearestTo: middle), let place = place(of: photo)
        else { return true }
        return zoom.makeReady(around: photo, at: arrangement.frame(of: place).midY - view.top)
    }
}
