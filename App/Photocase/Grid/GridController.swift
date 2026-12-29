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

/// Draws one grid of the model in the system's collection view, brings photos on the screen, and lets the size glide.
/// What only one of the systems has is in `GridView`.
@MainActor final class GridController: NSObject {
    let model: AppModel
    let placing = GridPlacing()
    private(set) lazy var view = GridView(self)

    private(set) var parts: [GridPart] = []
    private var grid: Grid?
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
    private var layout = GridLayout(size: 0, columns: 1, width: 0, spacing: 0, edge: 0, scale: 1)
    private var texts = GridPlan.Texts()
    private var typeSize = DynamicTypeSize.large
    /// How far the camera and the corners of an iPhone that is held sideways reach into the grid.
    private var inset: CGFloat = 0
    /// What `update` was asked for before the view had a size.
    private var waiting: (index: Int, typeSize: DynamicTypeSize, inset: CGFloat)?
    /// The number of the last photo that the model asked for (`PhotoInView`).
    private var request: Int?

    /// How much larger the texts are drawn, with everything else.
    let magnification = Magnification()
    /// While two fingers are on the grid.
    private var isPinching = false
    private var glide: Glide? {
        didSet { oldValue?.stop() }
    }
    private var ghost: Ghost?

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

    init(model: AppModel, behind: GridBehind, sectionAtTop: SectionAtTop) {
        (self.model, self.behind, self.sectionAtTop) = (model, behind, sectionAtTop)
        super.init()
        placing.top = { [weak self] in self?.view.top ?? 0 }
    }

    // MARK: What the model has

    /// Draws what is new since the last time. SwiftUI calls it whenever something changes that it read.
    /// - Parameters:
    ///   - index: Nil in a tab that a person is not in.
    ///   - inset: How far the photos reach under the camera, on each side.
    func update(_ index: Int?, _ typeSize: DynamicTypeSize, _ inset: CGFloat) {
        // A place that a person just left stays as it was while it slides away, but for what is hidden now.
        guard let index, index < model.grids.count, index < model.places.count else {
            if let left = self.place, !model.isThere(left) { clear() }
            return showCells()
        }
        let (new, layout, inView) = (model.grids[index], model.layout, model.inView)
        let (place, library) = (model.places[index], model.libraries.first(where: \.isOpen)?.id)
        // Asked even while no photo is drawn, or SwiftUI would not call again once there are thumbnails.
        _ = (model.selection, new.sections.first?.items.first.map { model.cell(of: $0.photo) })
        waiting = nil
        guard layout.width > 0, view.viewport.height > 0 else {
            waiting = (index, typeSize, inset)
            return
        }

        let isElsewhere = grid == nil || place != self.place || library != self.library
        let hadName = if case .name = parts.first { true } else { false }
        let hasOtherPhotos = isElsewhere || new != grid || hasName != hadName
        let isOtherSize = layout.size != self.layout.size
        let isTop = index == model.grids.count - 1
        let asked = isTop && inView?.request != request ? inView?.photo : nil
        if isTop {
            (request, behind.grid) = (inView?.request, self)
            model.isGridMoving = { [weak self] in self?.isMoving == true }
        }

        // The person folded what stands above the photos, or sorted it. The grid stays where it is then, with the title that
        // was pressed (BROWSE-72.1): the first card or photo of before can be a thousand rows away now.
        let isFolding = !isElsewhere && new.insideTitle != nil && new.isInsideFolded != grid?.isInsideFolded
        let isArranged = isFolding || !isElsewhere && hasOtherPhotos && folderOrder != model.folderSortMenu.order
        folderOrder = model.folderSortMenu.order
        if isFolding { folding = .now }

        // A photo that is asked for, as by an arrow key, does not wait for a glide.
        let isAsked = asked != nil && !isOtherSize && !isPinching
        if isElsewhere || isAsked || isArranged || !view.isOnScreen { endZoom() }
        if isElsewhere { keepStop() }
        // Not that of the menu, which is about the last place: a set can lie over this one.
        let order = model.order
        let isNewestLast = index == 0 && place == .allPhotos && order.key == .taken && order.ascending
        let staysAtNewest =
            !isElsewhere && hasOtherPhotos && zoom == nil && self.isNewestLast && isNewestLast && isAtBeginning
        (hasStops, self.isNewestLast) = (index == 0 && model.tab != .search, isNewestLast)
        if isOtherSize, !isElsewhere, view.isOnScreen { hold(isPinching ? inView?.photo : asked) }
        let kept =
            isElsewhere || staysAtNewest || zoom != nil
            ? nil : hasOtherPhotos && isAtTop ? [] : unchanged(itemsToKeep(), in: new)
        let top = view.top

        var isMoved = false
        if hasOtherPhotos {
            (grid, self.place, self.library) = (new, place, library)
            parts = GridPart.parts(of: new, hasName: hasName)
        }
        let isOtherPlan = hasOtherPhotos || inset != self.inset || !layout.hasPlaces(of: self.layout)
        let isOtherMargin = inset != self.inset || layout.edge != self.layout.edge
        self.inset = inset
        let texts = isOtherPlan || typeSize != self.typeSize ? measure(typeSize, layout) : self.texts
        if isOtherPlan || texts != self.texts {
            (self.typeSize, self.texts) = (typeSize, texts)
            placing.plan = GridPlan(parts, layout, texts, margin: margin(layout))
            #if os(iOS)
                view.makeRoom()
            #endif
            if kept == nil { rest = nil }
            isMoved = true
        }
        let before = self.layout
        self.layout = layout
        // The texts begin elsewhere where the photos do.
        if hasOtherPhotos || isOtherMargin {
            if !isOtherSize { removeGhost() }
            view.reloadData()
        }

        if zoom != nil {
            moveZoom(from: before)
        } else if isElsewhere {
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
        if let asked, zoom == nil {
            arrival = nil
            bring(asked, toMiddle: isElsewhere)
        }
        if isMoved || zoom != nil { view.layOutNow() }
        showCells()
    }

    /// Leaves nothing of a place, neither its folders and their names nor its dates.
    private func clear() {
        endZoom()
        (grid, place, parts, placing.plan) = (nil, nil, [], GridPlan())
        view.reloadData()
        view.layOutNow()
    }

    /// Whether a finger or a glide moves the grid, so that no photo comes in at this moment (BROWSE-51.1).
    private var isMoving: Bool { view.isMoving || zoom != nil || stroke != nil }

    func viewHasSize() {
        if let waiting, view.viewport.height > 0 { update(waiting.index, waiting.typeSize, waiting.inset) }
        if let arrival, grid != nil, zoom == nil, arrival != (view.insets.top, view.insets.bottom) { goToStop() }
    }

    /// Shows what the model has for each photo on the screen: also a thumbnail that was made meanwhile.
    private func showCells() {
        for (place, face) in view.faces { show(place, in: face) }
        watch()
        if let ghost, !ghost.photos.allSatisfy({ model.cell(of: $0) != nil }) { removeGhost() }
        #if os(iOS)
            if let photo = view.photoOfMenu, isGone(photo, view.stackOfMenu) { view.closeMenu() }
        #endif
    }

    /// What is drawn of a photo, or of the stack of which it is the cover.
    func cell(of photo: PhotoPath) -> Cell? {
        grid.map { model.cell(of: photo, in: $0, size: layout.size) } ?? model.cell(of: photo)
    }

    /// Whether a photo is hidden now, or a stack told of other pages than it does now.
    private func isGone(_ photo: PhotoPath, _ nameOfStack: String?) -> Bool {
        let cell = cell(of: photo)
        return cell == nil || nameOfStack != nil && cell?.name != nameOfStack
    }

    /// All photos for which one of the grid stands: itself, or the pages of its stack.
    func pages(of photo: PhotoPath) -> [PhotoPath] { grid?.stacks[photo]?.pages ?? [photo] }

    func show(_ place: IndexPath, in face: PhotoFace) {
        let photo = photo(at: place)
        // Without a cell the photo is gone or hidden, also where the list is still the old one.
        face.show(
            photo, photo.flatMap(cell), isSelected: photo.map(model.selection.contains) == true,
            radius: layout.edge == 0 ? 0 : layout.spacing > 2 ? 6 : 2, width: CGFloat(layout.width), scale: view.pixels)
        // A photo does not come out of a stack, which stays whole.
        face.layer.isHidden = photo != nil && photo == emptied && face.cell?.cards == nil
    }

    func photo(at place: IndexPath) -> PhotoPath? {
        guard parts.indices.contains(place.section), case .photos(let section) = parts[place.section],
            section.items.indices.contains(place.item)
        else { return nil }
        return section.items[place.item].photo
    }

    // MARK: Texts

    /// What stands above a part.
    func head(of index: Int) -> some View {
        Magnified(magnification: magnification) {
            if parts.indices.contains(index) {
                switch parts[index] {
                case .places(let title, _):
                    let isPressed = folding.map { ContinuousClock.now - $0 < .milliseconds(200) } == true
                    GridInsideTitle(model: model, title: title, margin: margin(layout), isPressed: isPressed)
                        .id(title.isFolded)
                case .title(let title): GridTitle(text: title, margin: margin(layout))
                case .note(let text): GridNote(text: text, margin: margin(layout))
                case .name(let name, let detail): GridName(name: name, detail: detail, margin: margin(layout))
                case .photos(let section):
                    if let label = section.label { GridLabel(label: label, margin: margin(layout)) }
                }
            }
        }
    }

    /// Whether what stands above a part can be pressed. Every other text lies over photos, which are pressed through it.
    func isHeadPressed(of index: Int) -> Bool {
        if parts.indices.contains(index), case .places = parts[index] { true } else { false }
    }

    /// A folder, a category, or a tag above the photos.
    func tile(at place: IndexPath) -> some View {
        Magnified(magnification: magnification) {
            if case .places(_, let rows) = parts[place.section] {
                PlaceTile(model: model, row: rows[place.item])
            }
        }
    }

    func isPhoto(_ place: IndexPath) -> Bool {
        if case .photos = parts[place.section] { true } else { false }
    }

    /// Where every text and place of the grid begins: on one line with the photos. Where these fill the screen from side
    /// to side, the texts keep the distance that the system gives them, and stay clear of the camera (BROWSE-39.1).
    private func margin(_ layout: GridLayout) -> CGFloat { inset + (layout.edge > 0 ? CGFloat(layout.edge) : 16) }

    private func measure(_ typeSize: DynamicTypeSize, _ layout: GridLayout) -> GridPlan.Texts {
        let width = CGFloat(layout.columns) * CGFloat(layout.width + layout.spacing) + 2 * CGFloat(layout.edge)
        func height(_ text: some View, in width: CGFloat = width) -> CGFloat {
            HostingController(rootView: text.dynamicTypeSize(typeSize))
                .sizeThatFits(in: CGSize(width: width, height: 10_000)).height.rounded(.up)
        }
        var texts = GridPlan.Texts()
        var longest: GridSection.Label?
        for part in parts {
            switch part {
            case .places(let title, _):
                texts.inside = height(GridInsideTitle(model: model, title: title, margin: margin(layout)))
                texts.place = height(PlaceTile.Caption(title: "旅", count: 1), in: 150)
            case .title(let title): texts.title = height(GridTitle(text: title, margin: margin(layout)))
            case .note(let text): texts.note = height(GridNote(text: text, margin: margin(layout)))
            case .name(let name, let detail):
                texts.name = height(GridName(name: name, detail: detail, margin: margin(layout)))
            case .photos(let section):
                guard let label = section.label else { continue }
                if longest.map({ $0.length < label.length }) ?? true { longest = label }
            }
        }
        if let longest { texts.label = height(GridLabel(label: longest, margin: margin(layout))) }
        return texts
    }

    // MARK: Behind an open photo, and what is on the screen

    /// Leaves the cell of a photo empty that is open, or on its way.
    func empty(_ photo: PhotoPath?) {
        guard photo != emptied else { return }
        emptied = photo
        showCells()
    }

    /// Where a photo is drawn on the stage that lies over the grid. Nil where it is not on the screen.
    func place(of photo: PhotoPath, on stage: StageView) -> (frame: CGRect, radius: CGFloat)? {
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

    /// Keeps a little later where the grid stands.
    func watch() {
        tellSection()
        guard watching == nil else { return }
        watching = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self else { return }
            watching = nil
            guard behind.grid === self, view.isOnScreen else { return }
            arrival = nil
            keepStop()
        }
    }

    /// Tells which section is at the top (BROWSE-17.3), at most ten times a second: at the largest size of the photos
    /// each picture of a fast scroll can have another one.
    private func tellSection() {
        guard telling == nil, grid != nil,
            (firstPhotoAtTop, !isAtTop, isUnderTitle, isNameGone)
                != (
                    sectionAtTop.firstPhoto, sectionAtTop.isScrolled, sectionAtTop.isUnderTitle,
                    sectionAtTop.isNameGone
                )
        else { return }
        // SwiftUI can be at work on the grid just now.
        telling = Task { [weak self] in
            if let self {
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
        var (first, last) = (clearTop, view.top + view.viewport.height)
        if let zoom {
            (first, last) = (zoom.height(inPlan: first, top: view.top), zoom.height(inPlan: last, top: view.top))
        }
        for index in placing.plan.parts(from: first, to: last) {
            let part = placing.plan.parts[index]
            guard let item = part.items(from: first, to: last).first(where: { part.frame(of: $0).midY >= first }) else {
                continue
            }
            return photo(at: IndexPath(item: model.tab == nil ? 0 : item, section: index))
        }
        return nil
    }

    // MARK: Where the photos are

    /// How far the view can be scrolled, once nothing is drawn larger or smaller.
    private var range: ClosedRange<CGFloat> {
        let first = -view.insets.top
        return first...max(first, placing.plan.height + view.insets.bottom - view.viewport.height)
    }

    #if os(iOS)
        func scrollToTop() {
            endZoom()
            view.setContentOffset(CGPoint(x: 0, y: range.lowerBound), animated: true)
        }
    #endif

    func scroll(to top: CGFloat) {
        view.scroll(to: min(max(top, range.lowerBound), range.upperBound))
    }

    private func place(of photo: PhotoPath) -> IndexPath? {
        for (index, part) in parts.enumerated() {
            guard case .photos(let section) = part else { continue }
            if let item = section.items.firstIndex(where: { $0.photo == photo }) {
                return IndexPath(item: item, section: index)
            }
        }
        // It is in a stack by now.
        return grid?.covers(of: [photo])[photo].flatMap { $0 == photo ? nil : place(of: $0) }
    }

    private func planned(_ place: IndexPath) -> CGRect {
        placing.plan.parts[place.section].frame(of: place.item)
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
        return photo(at: place).map(Item.photo)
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
    /// must not take the grid along (BROWSE-72.1).
    private func unchanged(_ items: [KeptItem], in new: Grid) -> [KeptItem] {
        guard let grid, grid.inside != new.inside else { return items }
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
        guard grid != nil, zoom == nil else { return }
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
        guard hasStops, grid != nil, zoom == nil, let place else { return }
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
        let covers = grid?.covers(of: photos) ?? [:]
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
            let frame = planned(place)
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
        let frame = planned(place).insetBy(dx: 0, dy: -8)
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

    private var zoom: GridZoom? {
        get { placing.zoom }
        set {
            placing.zoom = newValue
            magnification.scale = newValue?.scale ?? 1
        }
    }

    /// Two fingers have come down at a point of the view, or moved.
    func pinch(to scale: CGFloat, at point: CGPoint) {
        guard !isPinching else { return model.pinch(to: scale, around: nil) }
        endZoom()
        view.stopScrolling()
        let place = nearestPlace(to: point)
        let photo = place.flatMap(photo)
        if let place, let photo { startZoom(around: photo, at: place) }
        isPinching = true
        model.pinch(to: scale, around: photo)
    }

    func endPinch() {
        guard isPinching else { return }
        isPinching = false
        model.endPinch()
        startGlide()
    }

    /// Holds a photo at its height before the size changes, or, without one that is on the screen, the photo in the
    /// middle. The pictures as they are now fade away over what comes.
    private func hold(_ asked: PhotoPath?) {
        glide = nil
        if zoom == nil {
            view.stopScrolling()
            let visible = view.faces.first { photo(at: $0.0) == asked && asked != nil }?.0
            let middle = CGPoint(
                x: view.viewport.width / 2, y: (view.viewport.height + view.insets.top - view.insets.bottom) / 2)
            guard let place = visible ?? nearestPlace(to: middle), let photo = photo(at: place) else { return }
            startZoom(around: photo, at: place)
        }
        guard let zoom else { return }
        ghost?.remove()
        let pictures = view.faces.map { (placing.frame(of: $0), $1) }
        // A stack shows its first three pages.
        let photos = view.faces.compactMap(\.1.photo).flatMap { pages(of: $0).prefix(3) }
        ghost = Ghost(of: pictures, showing: photos, in: view, around: zoom, width: layout.width)
    }

    private func startZoom(around photo: PhotoPath, at place: IndexPath) {
        let frame = planned(place)
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        zoom = GridZoom(photo: photo, middle: middle, height: frame.midY - view.top, scale: 1)
    }

    /// Follows the fingers, or lets the grid glide to the size that the model has.
    private func moveZoom(from before: GridLayout) {
        guard var zoom else { return }
        guard let place = place(of: zoom.photo) else {
            // It was hidden, or it is gone.
            return endZoom()
        }
        let frame = planned(place)
        let drawnWidth = CGFloat(before.width) * zoom.scale
        zoom.middle = CGPoint(x: frame.midX, y: frame.midY)
        zoom.scale = isPinching ? CGFloat(layout.scale) : drawnWidth / CGFloat(layout.width)
        self.zoom = zoom
        ghost?.follow(zoom, in: view, width: layout.width)
        if !isPinching { startGlide() }
    }

    private func startGlide() {
        guard glide == nil, let zoom else { return }
        // At the ends of the grid the photo cannot stay where it is.
        let height = zoom.middle.y - min(max(zoom.middle.y - zoom.height, range.lowerBound), range.upperBound)
        glide = Glide(view, from: zoom, to: height) { [weak self] scale, height, isOver in
            guard let self, var zoom = self.zoom else { return }
            (zoom.scale, zoom.height) = (scale, height)
            self.zoom = zoom
            ghost?.follow(zoom, in: view, width: layout.width)
            if isOver { endZoom() } else { view.layOutNow() }
        }
    }

    /// Goes to the size at once.
    func endZoom() {
        glide = nil
        removeGhost()
        guard let zoom else { return }
        self.zoom = nil
        view.layOutNow()
        scroll(to: zoom.middle.y - zoom.height)
        view.layOutNow()
    }

    private func removeGhost() {
        ghost?.remove()
        ghost = nil
    }

    /// - Parameter point: From the top left corner of the view, not of its content.
    private func nearestPlace(to point: CGPoint) -> IndexPath? {
        let (x, y) = (point.x, point.y + view.top)
        func distance(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - x, 0, x - frame.maxX), max(frame.minY - y, 0, y - frame.maxY))
        }
        return view.faces.map(\.0).min { distance(placing.frame(of: $0)) < distance(placing.frame(of: $1)) }
    }
}

extension CGPoint {
    fileprivate func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
}

extension GridLayout {
    /// Whether every photo stands in the same place, before the scale.
    fileprivate func hasPlaces(of other: GridLayout) -> Bool {
        (columns, width, spacing, edge) == (other.columns, other.width, other.spacing, other.edge)
    }
}

extension GridSection.Label {
    fileprivate var length: Int { date.count + count.count }
}
