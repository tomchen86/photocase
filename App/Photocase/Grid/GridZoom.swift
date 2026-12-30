import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The photos in the columns of one size, drawn apart from the cells of the grid. They lie there as they do at rest, and for
/// each picture only the place, the scale, and the strength of the whole sheet change.
@MainActor private final class GridSheet {
    let layer = StillLayer()
    var arrangement = GridArrangement()
    private let show: (PhotoPath, PhotoFace, GridArrangement) -> Void
    /// The point of the plan at which the layer begins.
    private var origin = CGPoint.zero
    private var faces: [PhotoPath: PhotoFace] = [:]
    /// Between which heights of the plan every photo has its face.
    private var filled: ClosedRange<CGFloat>?
    /// Whether the photos can look another way than when they were drawn, as after one was selected.
    var isStale = false

    /// - Parameter show: Draws a photo.
    init(show: @escaping (PhotoPath, PhotoFace, GridArrangement) -> Void) {
        self.show = show
        layer.anchorPoint = .zero
    }

    /// Adds the photos between two heights of the plan that are not there yet.
    /// - Parameter most: How many at once.
    /// - Returns: Whether all are there.
    func fill(_ heights: ClosedRange<CGFloat>, most: Int = .max) -> Bool {
        if let filled, filled.contains(heights.lowerBound), filled.contains(heights.upperBound) { return true }
        if faces.isEmpty { origin = CGPoint(x: 0, y: heights.lowerBound.rounded()) }
        var left = most
        for section in arrangement.plan.parts(from: heights.lowerBound, to: heights.upperBound) {
            for item in arrangement.plan.parts[section].items(from: heights.lowerBound, to: heights.upperBound) {
                let place = IndexPath(item: item, section: section)
                guard let photo = arrangement.photo(at: place), faces[photo] == nil else { continue }
                if left == 0 { return false }
                left -= 1
                let face = PhotoFace()
                put(face, at: place)
                show(photo, face, arrangement)
                faces[photo] = face
                layer.addSublayer(face.layer)
            }
        }
        // Nothing between these and those of another place of the grid is there.
        let old = filled.flatMap { $0.overlaps(heights) ? $0 : nil } ?? heights
        filled = min(old.lowerBound, heights.lowerBound)...max(old.upperBound, heights.upperBound)
        return true
    }

    private func put(_ face: PhotoFace, at place: IndexPath) {
        let frame = arrangement.frame(of: place)
        face.layOut(in: frame.size)
        face.layer.frame.origin = CGPoint(x: frame.minX - origin.x, y: frame.minY - origin.y)
    }

    /// Every photo stands elsewhere, or some are gone, of which nothing stays.
    func rearrange(_ number: (PhotoPath) -> Int?) {
        filled = nil
        for (photo, face) in faces {
            // A page that is in a stack now has the place of that, but no face.
            if let place = number(photo).flatMap(arrangement.place), arrangement.photo(at: place) == photo {
                put(face, at: place)
            } else {
                remove(photo)
            }
        }
    }

    /// Draws every photo as it is now. What is hidden now is gone from the sheet at once.
    func refresh() {
        guard isStale else { return }
        isStale = false
        for (photo, face) in faces { show(photo, face, arrangement) }
    }

    /// Leaves only the photos between two heights of the plan.
    func keep(_ heights: ClosedRange<CGFloat>) {
        if filled?.overlaps(heights) == false { filled = nil }
        filled = filled?.clamped(to: heights)
        // And a row more: `fill` also adds one of which only the space below it is reached, and would do so without end.
        let row = CGFloat(arrangement.layout.column)
        let edges = (heights.lowerBound - origin.y - row, heights.upperBound - origin.y + row)
        for (photo, face) in faces where face.layer.frame.maxY < edges.0 || face.layer.frame.minY > edges.1 {
            remove(photo)
        }
    }

    func remove() {
        for face in faces.values { face.rest() }
        layer.removeFromSuperlayer()
    }

    private func remove(_ photo: PhotoPath) {
        guard let face = faces.removeValue(forKey: photo) else { return }
        face.rest()
        face.layer.removeFromSuperlayer()
    }

    /// Draws all of it so much larger, with a point of the plan at a point of the view.
    func draw(_ middle: CGPoint, at point: CGPoint, scale: CGFloat, strength: Double) {
        layer.isHidden = false
        layer.opacity = Float(strength)
        layer.position = CGPoint(
            x: point.x + (origin.x - middle.x) * scale, y: point.y + (origin.y - middle.y) * scale)
        layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    }
}

/// What a person sees while the size of the thumbnails changes: the photos in the columns of two sizes or more, over each
/// other (BROWSE-13.2). The cells of the grid are hidden meanwhile, and take their place once the size is reached. A sheet is
/// filled while the grid is still, unseen and few photos at a time: what is new to the screen takes long, and the first
/// picture of a pinch would come late.
@MainActor final class GridZoom {
    private unowned let controller: GridController
    private let layer = StillLayer()
    private var sheets: [Int: GridSheet] = [:]
    /// How far below the top of the view the middle of the held photo was when the change began. Nil while nothing changes.
    private var height: CGFloat?
    /// What is behind the photos.
    private lazy var ground = view.ground

    init(_ controller: GridController) {
        self.controller = controller
        (layer.anchorPoint, layer.zPosition, layer.isHidden) = (.zero, 0.5, true)
    }

    private var model: AppModel { controller.model }
    private var view: GridView { controller.view }

    var isOn: Bool { height != nil }

    /// The size that it goes to, how all stands there, and from where on the view shows it then.
    private(set) var goal: (size: Int, arrangement: GridArrangement, top: CGFloat)?

    func begin(at height: CGFloat) {
        self.height = height
        if layer.superlayer == nil { view.pictures.addSublayer(layer) }
        layer.isHidden = false
    }

    func end() {
        (height, goal, layer.isHidden) = (nil, nil, true)
        for sheet in sheets.values { sheet.layer.isHidden = true }
    }

    /// Something of the photos is new. Sheets that nobody sees are drawn again only when they are needed.
    func change() {
        ground = view.ground
        for sheet in sheets.values {
            sheet.isStale = true
            if isOn, !sheet.layer.isHidden { sheet.refresh() }
        }
    }

    // MARK: Sheets

    /// The sheet of a size, with everything where it stands now.
    private func sheet(at size: Int) -> GridSheet {
        let sheet =
            sheets[size]
            ?? GridSheet { [unowned self] photo, face, arrangement in
                controller.show(photo, in: face, of: arrangement)
                // Around its cards a stack has nothing. It hides the size beneath as a photo does, and fades as one.
                face.layer.backgroundColor = face.cell?.cards == nil ? nil : ground
            }
        if sheets[size] == nil {
            sheets[size] = sheet
            sheet.layer.isHidden = true
            layer.addSublayer(sheet.layer)
        }
        arrange(sheet, as: model.restingLayer(at: size))
        sheet.refresh()
        return sheet
    }

    private func arrange(_ sheet: GridSheet, as layer: GridLayer) {
        let old = sheet.arrangement
        sheet.arrangement = controller.arrange(model.grid(at: layer.layout.size), layer, from: old)
        if sheet.arrangement.hasPlaces(of: old) { return }
        sheet.rearrange(model.number)
        // What was a photo can be a stack now, and the other way round.
        if sheet.arrangement.grid != old.grid { sheet.isStale = true }
    }

    /// The middle of the held photo in the plan of a sheet, and from where on the view shows it once the grid has this size:
    /// so that the photo stays at its height, as far as the ends of the grid let it (BROWSE-14.2).
    private func rest(of sheet: GridSheet, around photo: PhotoPath, at height: CGFloat) -> (
        middle: CGPoint, top: CGFloat
    )? {
        guard let place = model.number(of: photo).flatMap(sheet.arrangement.place) else { return nil }
        let frame = sheet.arrangement.frame(of: place)
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        return (middle, controller.nearestTop(to: middle.y - height, in: sheet.arrangement.plan))
    }

    /// Which part of the plan is seen at a scale.
    private func heights(around middle: CGPoint, at height: CGFloat, scale: CGFloat) -> ClosedRange<CGFloat> {
        let first = middle.y - height / scale
        return first...(first + view.viewport.height / scale)
    }

    // MARK: While the size changes

    /// - Returns: False where the photo is gone that is held.
    func draw() -> Bool {
        guard let height, let photo = model.heldPhoto else { return false }
        let (one, other, way) = model.sizesAround
        guard let start = rest(of: sheet(at: one), around: photo, at: height),
            let end = one == other ? start : rest(of: sheet(at: other), around: photo, at: height)
        else { return false }
        let (from, to) = (start.middle.y - start.top, end.middle.y - end.top)
        stayOnScreen()
        let layers = model.layers
        let smallest = model.restingLayer(at: 0).layout.columns
        var drawn: Set<Int> = []
        for (index, layer) in layers.enumerated() {
            let size = layer.layout.columns > smallest ? -1 : layer.layout.size
            let sheet = sheet(at: size)
            guard let held = layer.held, let rest = rest(of: sheet, around: photo, at: height) else { return false }
            let scale = CGFloat(layer.layout.scale)
            // One that is drawn as at rest is so in its height, too.
            let now = scale == 1 && size >= 0 ? rest.middle.y - rest.top : from + (to - from) * CGFloat(way)
            _ = sheet.fill(heights(around: rest.middle, at: now, scale: scale))
            sheet.layer.zPosition = CGFloat(index)
            sheet.draw(
                rest.middle, at: CGPoint(x: held.middle, y: now), scale: scale, strength: layer.strength)
            drawn.insert(size)
        }
        for (size, sheet) in sheets where !drawn.contains(size) { sheet.layer.isHidden = true }
        let size = model.layout.size
        let last = sheet(at: size)
        goal = rest(of: last, around: photo, at: height).map { (size, last.arrangement, $0.top) }
        _ = makeReady([one - 1, one, other, other + 1].filter { !drawn.contains($0) }, around: photo, at: height)
        return true
    }

    /// All of it stands on the screen where it did, although the grid was scrolled.
    func stayOnScreen() { layer.position.y = view.top }

    // MARK: While the grid is still

    /// Adds a few photos of the size that the grid has and those beside it, around one that is on the screen.
    /// - Returns: Whether all are there.
    func makeReady(around photo: PhotoPath, at height: CGFloat) -> Bool {
        guard !isOn else { return true }
        if layer.superlayer == nil { view.pictures.addSublayer(layer) }
        let size = model.layout.size
        for other in sheets.keys where abs(other - size) > 1 { sheets.removeValue(forKey: other)?.remove() }
        return makeReady([size, size - 1, size + 1], around: photo, at: height, isStill: true)
    }

    /// Another place lies over this one.
    func forget() {
        end()
        for sheet in sheets.values { sheet.remove() }
        sheets = [:]
    }

    private func makeReady(_ sizes: [Int], around photo: PhotoPath, at height: CGFloat, isStill: Bool = false) -> Bool {
        let width = model.restingLayer(at: model.sizesAround.other).layout.column
        for size in sizes where -1...4 ~= size {
            let sheet = sheet(at: size)
            guard let rest = rest(of: sheet, around: photo, at: height) else { continue }
            // One with fewer columns is drawn smaller when it comes, and shows more rows.
            let scale = min(1, width / sheet.arrangement.layout.column)
            let heights = heights(around: rest.middle, at: rest.middle.y - rest.top, scale: scale)
            if isStill { sheet.keep(heights) }
            if !sheet.fill(heights, most: 20) { return false }
        }
        return true
    }
}
