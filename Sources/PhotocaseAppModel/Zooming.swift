import Foundation
import PhotocaseCore

// What is drawn while the size of the thumbnails changes (BROWSE-13.2, BROWSE-55.1, BROWSE-56.1). The view draws `layers`,
// and says how much time goes by.

/// The photo that keeps its place while the size changes, and its column where the change began, of so many. The column at
/// another size always comes from that one, so that a way back gives the same ones (BROWSE-55.1).
struct Holding: Equatable {
    var photo: PhotoPath
    var column: Int
    var columns: Int

    func column(of columns: Int) -> Int { (2 * column + 1) * columns / (2 * self.columns) }
}

extension AppModel {
    // MARK: What to draw

    /// How large the thumbnails are. While two fingers are on the grid, `size` is the one that it would go to if they
    /// rested and were lifted, and `scale` how much wider than that the columns are drawn.
    public var layout: GridLayout {
        var layout = restingLayout
        if let sizeChange, sizeChange.hasFingers { layout.scale = sizeChange.width / layout.column }
        return layout
    }

    /// The photos as they are drawn now, those beneath first.
    public var layers: [GridLayer] {
        guard let sizeChange else { return [restingLayer(at: restingLayout.size)] }
        let middle = middle(in: sizeChange)
        return sizeChange.drawn.map { size, strength in
            var layer = restingLayer(at: size)
            layer.strength = strength
            if sizeChange.fade != .inPlace {
                layer.layout.scale = sizeChange.width / layer.layout.column
                if let middle { layer.held?.middle = middle }
            }
            return layer
        }
    }

    /// On a straight line between its places at the two sizes.
    private func middle(in change: SizeChange) -> Double? {
        let (one, other, way) = change.between
        guard let start = restingLayer(at: one).held, let end = restingLayer(at: other).held else { return nil }
        return start.middle + (end.middle - start.middle) * way
    }

    /// The photos in the columns of a size as they are at rest.
    /// - Parameter size: -1 for the columns past the smallest one, at which the grid never stays.
    public func restingLayer(at size: Int) -> GridLayer {
        let layout = sizes.layout(size)
        guard let holding, let empty = emptyPlaces(for: holding, at: size) else {
            return GridLayer(layout: layout, strength: 1, held: nil)
        }
        let column = holding.column(of: layout.columns)
        let middle = layout.edge + (Double(column) + 0.5) * layout.column - layout.spacing / 2
        var layer = GridLayer(
            layout: layout, strength: 1, held: .init(column: column, emptyPlaces: empty, middle: middle))
        if let heldBefore, size == sizeChange?.start,
            section(of: heldBefore.photo, at: size) != section(of: holding.photo, at: size),
            let empty = emptyPlaces(for: heldBefore, at: size), empty > 0
        {
            layer.earlier = .init(photo: heldBefore.photo, emptyPlaces: empty)
        }
        return layer
    }

    /// The two sizes between which the grid is drawn, the one with more columns first, and how much of the way from there
    /// to the other one it has gone. Where it is at one size, or past the ends, both are that one.
    public var sizesAround: (one: Int, other: Int, way: Double) {
        guard let (one, other, way) = sizeChange?.between else { return (restingLayout.size, restingLayout.size, 0) }
        return one < 0 ? (0, 0, 0) : (one, other, way)
    }

    /// The photo that keeps its place while the size changes, and its column after that.
    public var heldPhoto: PhotoPath? { holding?.photo }
    /// How strong everything in the grid is drawn that is no photo, from 0 to 1.
    public var strengthOfTexts: Double { textsShown }
    /// Whether the size has not been reached yet.
    public var isChangingSize: Bool { sizeChange != nil }

    // MARK: Time

    /// Whether what is drawn changes with time, so that `advanceZoom` has to be called before each picture.
    public var isZooming: Bool {
        sizeChange?.isTimed == true || textsShown != (showsTexts ? 1 : 0)
    }

    private var showsTexts: Bool { sizeChange?.hasMoved != true }

    /// So much time has gone by since the last picture.
    public func advanceZoom(by seconds: Double) {
        textsShown.move(by: seconds / (showsTexts ? 0.2 : 0.15), up: showsTexts)
        sizeChange?.advance(by: seconds)
        endChangeIfOver()
    }

    // MARK: What a person does

    /// These photos are on the screen in the grid, the one nearest the middle first.
    public func see(_ photos: [PhotoPath]) {
        let changed = kept.playsAnimated == true && seen != photos
        seen = photos
        if changed { playInGrid() }
        guard sizeChange == nil, let holding, let section = section(of: holding.photo, at: restingLayout.size),
            !photos.contains(where: { gridOrder.places[$0].map(section.contains) == true })
        else { return }
        self.holding = nil
    }

    /// The photo that a menu or a key holds.
    var photoInTheMiddle: PhotoPath? {
        photoInMiddle?() ?? seen.first { gridOrder.places[$0] != nil }
    }

    /// Two fingers are now `scale` times as far apart as when they came down, around a photo.
    public func pinch(to scale: Double, around photo: PhotoPath?) {
        // A Mac adds up what the fingers did, which can come to nothing.
        let scale = max(scale, 0.01)
        if fingers == nil, let photo, place(of: photo) != nil { bringInView(photo) }
        guard sizes.width > 0 else { return }
        if sizeChange?.hasFingers != true {
            beginChange(around: photo)
            // The way goes on from here where the width of the window changed under the fingers.
            sizeChange?.fingersCameDown(at: fingers ?? 1)
        }
        fingers = scale
        sizeChange?.fingersMoved(to: scale)
        guard let goal = sizeChange?.goal, goal != restingLayout.size else { return }
        restingLayout = sizes.layout(goal)
        showSize()
    }

    /// The fingers were lifted.
    /// - Parameter speed: How much `scale` grew in a second just before, or 0 for fingers that rested (BROWSE-13.2).
    public func endPinch(speed: Double = 0) {
        fingers = nil
        setSize(sizeChange?.goal(atSpeed: speed) ?? restingLayout.size, around: nil)
    }

    /// - Parameter photo: The one to hold, unless the size is changing already.
    func setSize(_ size: Int, around photo: PhotoPath?) {
        if size != restingLayout.size, sizes.width > 0 { beginChange(around: photo) }
        restingLayout = sizes.layout(size)
        sizeChange?.go(to: size)
        endChangeIfOver()
        change { $0.size = size }
        showSize()
        playInGrid()
    }

    /// The size is reached at once. Fingers that are still there go on from it.
    public func finishZoom() {
        guard let goal = sizeChange?.goal else { return }
        sizeChange?.go(to: goal)
        sizeChange?.advance(by: 10)
        endChangeIfOver()
        textsShown = 1
    }

    // MARK: The photo that is held

    private func beginChange(around photo: PhotoPath?) {
        guard sizeChange == nil else { return }
        let size = restingLayout.size
        let fade: SizeChange.Fade = reducesMotion ? .inPlace : surroundings.device == .mac ? .byWidth : .byClock
        sizeChange = SizeChange(sizes, from: size, fade)
        playInGrid()
        heldBefore = holding
        guard let photo, let place = gridOrder.places[photo], let section = section(of: photo, at: size) else { return }
        // Its column as it is now, which can come from the change before.
        let isSameSection = holding.map { self.section(of: $0.photo, at: size) == section } ?? false
        let empty = isSameSection ? holding.flatMap { emptyPlaces(for: $0, at: size) } ?? 0 : 0
        let columns = restingLayout.columns
        holding = Holding(photo: photo, column: (place - section.lowerBound + empty) % columns, columns: columns)
    }

    private func endChangeIfOver() {
        guard let sizeChange, sizeChange.isOver else { return }
        self.sizeChange = nil
        playInGrid()
        // Back at the size where it began, the grid is as it was.
        holding = sizeChange.goal == sizeChange.start ? heldBefore : holding
        heldBefore = nil
    }

    /// Every section begins in its first column again, and the size is reached at once.
    func letGo() {
        (sizeChange, heldBefore, textsShown) = (nil, nil, 1)
        if holding != nil { holding = nil }
        playInGrid()
    }

    /// The photos of the grid are others now. Where the held one is gone, the next one of its section takes its place, or,
    /// where it was the last, the one before it is held where it is. A stack is held for as long as a page of it is there.
    func holdOn(from old: GridOrder) {
        sections = [:]
        guard holding != nil || heldBefore != nil else { return }
        func follow(_ holding: Holding) -> Holding? {
            guard gridOrder.places[holding.photo] == nil else { return holding }
            guard let place = old.places[holding.photo] else { return nil }
            let section = old.section(of: place, by: sectionPeriod(at: restingLayout.size))
            func left(at place: Int) -> PhotoPath? { old.photos(in: [place]).first { gridOrder.places[$0] != nil } }
            var holding = holding
            if let next = (place..<section.upperBound).lazy.compactMap(left).first {
                holding.photo = next
            } else if let before = (section.lowerBound..<place).last(where: { left(at: $0) != nil }),
                let photo = left(at: before)
            {
                // In the grid as it is at rest, or was when the change began, nothing moves.
                let columns = sizes.layout(sizeChange?.start ?? restingLayout.size).columns
                let column = (holding.column(of: columns) - place + before).modulo(columns)
                holding = Holding(photo: photo, column: column, columns: columns)
            } else {
                return nil
            }
            return holding
        }
        let held = holding.flatMap(follow)
        heldBefore = heldBefore.flatMap(follow)
        if held == nil { letGo() } else if held != holding { holding = held }
    }

    // MARK: Sections

    /// How many places stay empty before the first photo of its section.
    private func emptyPlaces(for holding: Holding, at size: Int) -> Int? {
        guard let place = gridOrder.places[holding.photo], let section = section(of: holding.photo, at: size) else {
            return nil
        }
        let columns = sizes.layout(size).columns
        return (holding.column(of: columns) - place + section.lowerBound).modulo(columns)
    }

    /// The same for each section of the grid that has some, at the size that it has.
    var emptyPlaces: [Int: Int] {
        let layer = restingLayer(at: restingLayout.size)
        let photos = [
            holding.map { ($0.photo, layer.held?.emptyPlaces ?? 0) }, layer.earlier.map { ($0.photo, $0.emptyPlaces) },
        ]
        return photos.compactMap(\.self).reduce(into: [:]) { empty, held in
            if let section = place(of: held.0)?.section { empty[section] = held.1 }
        }
    }

    /// The places in the grid of the section that a photo is in at a size.
    private func section(of photo: PhotoPath, at size: Int) -> Range<Int>? {
        guard let place = gridOrder.places[photo] else { return nil }
        let period = sectionPeriod(at: size)
        if let known = sections[period]?.first(where: { $0.contains(place) }) { return known }
        let section = gridOrder.section(of: place, by: period)
        sections[period, default: []].append(section)
        return section
    }

    /// Where a photo is in the grid on the screen, counted from the first one.
    public func number(of photo: PhotoPath) -> Int? { gridOrder.places[photo] }
}

extension GridOrder {
    /// The photos around one that were taken in the same year, month, or day, or all of them.
    func section(of place: Int, by period: DatePeriod?) -> Range<Int> {
        guard let period else { return items.indices }
        func date(_ place: Int) -> Int? {
            items[place].taken.map { taken in
                let time = taken.time
                return switch period {
                case .year: time.year
                case .month: time.year * 100 + time.month
                case .day: (time.year * 100 + time.month) * 100 + time.day
                }
            }
        }
        let wanted = date(place)
        var (first, end) = (place, place + 1)
        while first > 0, date(first - 1) == wanted { first -= 1 }
        while end < items.count, date(end) == wanted { end += 1 }
        return first..<end
    }
}

extension Int {
    /// From 0 on, also for a number below 0.
    fileprivate func modulo(_ other: Int) -> Int { ((self % other) + other) % other }
}
