import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What the stage tells the views around it.
@MainActor @Observable final class StageState {
    /// The video that is open.
    var playback: Playback?
    /// While the photo is on its way back into its cell, or is dragged there, only the photo is over the grid.
    var isLeaving = false
    /// Whether a photo is open or on its way back. Only then a Mac has the stage.
    var isThere = false
}

/// The grid behind an open photo: it grows out of its cell there, which stays empty until it is back.
@MainActor final class GridBehind {
    /// The grid before it stays under this one, and the person may come back to it.
    weak var grid: GridController? { didSet { if grid !== oldValue { oldValue?.empty(nil) } } }
    /// Where a person stopped in each place of the sidebar, for as long as the app runs (BROWSE-54.1).
    var stops: [GridController.Stop: [GridController.KeptItem]] = [:]
}

/// Draws the open photo and those beside it where the fingers and the model have them. The scale is the model's
/// (VIEWER-6.1), and the place is the stage's own. The system's scroll views are not used here: they keep a photo that
/// does not fill the window in its middle, and not under the fingers, and know nothing of the way to a cell.
@MainActor final class Stage: NSObject {
    /// Between two photos.
    private static let gap: CGFloat = 40

    let model: AppModel
    let state: StageState
    private let behind: GridBehind
    private(set) lazy var view = StageView(self)
    var reducesMotion = false
    /// How far the photo goes up for the details below it.
    var room: CGFloat = 0 { didSet { if room != oldValue { move() } } }

    private(set) var open: PhotoPath?
    /// The one that goes back into its cell.
    private var closing: Page?
    private var pages: [PhotoPath: Page] = [:]
    /// Which side of the open photo each is on: -1, 0, or 1.
    private var sides: [PhotoPath: CGFloat] = [:]

    /// How large the open photo is drawn. While fingers are on it that can be past the ends that the model has.
    private var scale: CGFloat?
    /// Where its middle is, from the middle of the window.
    private var middle = CGPoint.zero
    private var side = Spring(pace: 13)
    private var up = Spring(pace: 16)
    /// How much of the grid the background covers.
    private var cover = Spring(pace: 24)
    private var coast: (x: Coast, y: Coast)?
    private var flight: Flight?
    private var hand: Hand?
    /// For what the model was asked last.
    private var fitted: (photo: PhotoPath, size: CGSize, window: CGSize)?
    private(set) var isOpening = false
    /// Where the photo was on its way back when it was opened again.
    private var back: CGRect?
    /// Whether a person was in a field of the details at the last `update`.
    private var isTyping = false
    /// The photo comes by fading in, since no cell of it is on the screen, or the person wants less motion.
    private var isFading = false
    private var ticks = 0
    private var link: CADisplayLink?
    private var time: CFTimeInterval?
    #if os(iOS)
        private let sound = DeviceSound()
    #endif

    /// The open photo on its way from where it was drawn to where it belongs.
    private struct Flight {
        var from: CGRect
        var radius: CGFloat = 0
        /// What is left of the way.
        var left = Spring(value: 1, pace: 30)
    }

    /// What the fingers do.
    private enum Hand {
        case pinch(from: CGFloat, last: CGPoint)
        case move(CGPoint)
        case page(from: CGFloat, by: CGFloat)
        case pull(CGPoint, lowest: CGFloat)
        case details
    }

    init(_ model: AppModel, _ state: StageState, _ behind: GridBehind) {
        (self.model, self.state, self.behind) = (model, state, behind)
    }

    // MARK: What the model has

    /// Draws what is new since the last time. SwiftUI calls it whenever something changes that it read.
    func update() {
        // Asked in any case, so that SwiftUI calls again.
        let (viewer, isAway, zoom) = (model.viewer, model.isAway, model.zoom)
        guard let viewer else {
            leave()
            // Nothing moves any more while the app is away, and the sound is given back at the end. One that is hidden on
            // its way goes at once, also where no frame is drawn.
            if let closing, isAway || model.drawing(of: closing.photo) == nil { finishClosing() }
            return
        }
        if open != viewer.photo {
            if open == nil {
                var covered: CGFloat = 0
                #if os(macOS)
                    // Opened again on its way back, it grows from where it is.
                    (covered, back) = (cover.value, closing?.photo == viewer.photo ? closing?.view.frame : nil)
                #endif
                finishClosing()
                (isOpening, cover.value, cover.target) = (true, covered, 1)
                Task { state.isThere = open != nil }
            }
            // A key, the row, or a refresh brought it: it is there at once.
            standStill()
            open = viewer.photo
            view.takeKeys()
            view.hideGrid(true)
        }
        // The keys are the photo's again once nobody is in a field, which SwiftUI gives up after this.
        if isTyping, viewer.typing == nil { DispatchQueue.main.async { [view] in view.takeKeys() } }
        isTyping = viewer.typing != nil
        sides = [viewer.photo: 0]
        if let previous = viewer.previous { sides[previous] = -1 }
        if let next = viewer.next { sides[next] = 1 }
        for (photo, page) in pages where sides[photo] == nil {
            page.close()
            pages[photo] = nil
        }
        for photo in sides.keys { show(photo) }
        if isAway { pages[viewer.photo]?.leaveScreen() }
        play()
        up.target = viewer.details == nil ? 0 : room
        view.show(isAlone: viewer.isAlone)
        // Not before the photo is there: a stage that has just been made is not in the window yet.
        if !isOpening { behind.grid?.empty(viewer.photo) }
        if hand == nil, let zoom, let scale, scale != CGFloat(zoom.scale) { settle(around: nil) }
        view.arrangeSoon()
        move()
    }

    /// Lets the open video play as the model has it, but not before the sound of the device is as it has that
    /// (`AppModel.hasSound`).
    /// - Parameter isReady: Whether the app has just taken the sound for it.
    private func play(isReady: Bool = false) {
        let playback = open.flatMap { pages[$0]?.playback }
        var isPlaying = model.viewer?.isPlaying == true && !model.isAway
        var isMuted = model.viewer?.isMuted != false
        #if os(iOS)
            if model.hasSound, !isReady, isPlaying, let playback, !playback.isHeard {
                // Each time, since the system can have taken it since. Until then one that plays goes on without it.
                (isPlaying, isMuted) = (playback.isPlaying, true)
                sound.take { [weak self] in self?.play(isReady: true) }
            } else if !model.hasSound, sound.isTaken {
                (isPlaying, isMuted) = (false, true)
                sound.giveBack(after: playback) { [weak self] in self?.play() }
            }
        #endif
        playback?.play(isPlaying, isMuted: isMuted)
    }

    private func show(_ photo: PhotoPath) {
        guard let drawing = model.drawing(of: photo) else {
            pages.removeValue(forKey: photo)?.close()
            return
        }
        // A picture is read for the size of the window, which has none yet when a Mac opens a photo.
        guard window.width > 0 else { return }
        let page = pages[photo] ?? Page(photo, model)
        if pages[photo] == nil {
            pages[photo] = page
            page.hasChanged = { [weak self] in self?.view.arrangeSoon() }
            view.addPage(page.view)
        }
        page.show(drawing, isOpen: photo == open, longerSide: max(window.width, window.height) * view.pixels)
    }

    /// The view has its size, and SwiftUI is done, so that the model may be told something.
    func arrange() {
        if pages.isEmpty { for photo in sides.keys { show(photo) } }
        guard let open, let page = pages[open], window.width > 0 else { return }
        if state.playback !== page.playback { state.playback = page.playback }
        if let size = page.size,
            model.zoom == nil || fitted?.photo != open || fitted?.size != size || fitted?.window != window
        {
            fitted = (open, size, window)
            model.fit(open, picture: size, window: window, screenScale: view.pixels)
            if hand == nil, let zoom = model.zoom {
                scale = zoom.scale
                middle = limited(middle, page)
            }
        }
        if isOpening {
            startOpening(page)
            behind.grid?.empty(open)
        }
        draw()
        move()
    }

    private var window: CGSize { view.bounds.size }

    // MARK: Opening and closing

    private func startOpening(_ page: Page) {
        isOpening = false
        if page.shape != nil, !reducesMotion, let cell = behind.grid?.place(of: page.photo, on: view) {
            flight = Flight(from: back ?? cell.frame, radius: cell.radius, left: Spring(value: 1, pace: 24))
        } else {
            isFading = true
        }
    }

    /// No photo is open any more.
    private func leave() {
        guard let photo = open else { return }
        let page = pages.removeValue(forKey: photo)
        let from = page?.view.frame ?? .zero
        for page in pages.values { page.close() }
        (open, pages, sides, isOpening, isFading) = (nil, [:], [:], false, false)
        standStill()
        view.hideGrid(false)
        (scale, fitted, up) = (nil, nil, Spring(pace: up.pace))
        // Nothing of a photo that is hidden now stays, not even on its way out.
        guard let page, model.drawing(of: photo) != nil, !model.isCovered, page.shape != nil else {
            page?.close()
            #if os(macOS)
                behind.grid?.view.takeKeys()
            #endif
            return finishClosing()
        }
        page.playback?.play(false, isMuted: true)
        #if os(macOS)
            // The system's controls would shrink with it.
            (page.playback?.view as? PlayerView)?.controlsStyle = .none
        #endif
        view.show(name: nil, on: page.view)
        (closing, ticks) = (page, 0)
        behind.grid?.view.takeKeys()
        flight = Flight(from: from, left: Spring(value: 1, pace: 30))
        (cover.target, cover.pace) = (0, 30)
        move()
    }

    #if os(macOS)
        /// The system's view of the open video.
        var video: PlayerView? { open.flatMap { pages[$0] }?.playback?.view as? PlayerView }

        /// The stage stands elsewhere in the window: a photo on its way goes on from where a person saw it.
        func shift(by way: CGPoint) {
            guard let flight else { return }
            self.flight?.from = flight.from.offsetBy(dx: way.x, dy: way.y)
            draw()
        }

        /// The stage itself goes. Mostly the photo is back in its cell by then, and the keys can be somebody else's.
        func closeAll() {
            link?.invalidate()
            link = nil
            guard open != nil || closing != nil else { return }
            for page in pages.values { page.close() }
            (open, pages, sides) = (nil, [:], [:])
            finishClosing()
            // Where the place alone is another one, the photo is open on the stage of that by now.
            if model.viewer == nil { behind.grid?.view.takeKeys() }
        }
    #endif

    private func finishClosing() {
        closing?.close()
        (closing, flight, isFading) = (nil, nil, false)
        play()
        cover = Spring(pace: 24)
        behind.grid?.empty(nil)
        view.fade(to: 1)
        view.show(cover: 0)
        // SwiftUI may be drawing now.
        Task {
            if open == nil { (state.playback, state.isThere) = (nil, false) }
            if !isPulling { state.isLeaving = false }
        }
    }

    /// Lets the photo shrink into its cell, or fade where there is none.
    private func drawClosing(_ page: Page) {
        // It was hidden on its way.
        guard model.drawing(of: page.photo) != nil else { return finishClosing() }
        // The grid needs a moment to have the cell on the screen. One that comes later is too late: the photo fades.
        let cell = reducesMotion || isFading ? nil : behind.grid?.place(of: page.photo, on: view)
        if ticks < 4, cell == nil { flight?.left = Spring(value: 1, pace: 30) }
        guard let flight else { return }
        view.show(cover: cover.value)
        if let cell {
            view.fade(to: 1)
            let part = 1 - flight.left.value
            page.place(
                flight.from.on(theWayTo: cell.frame, part), radius: cell.radius * part, window: view.bounds)
        } else if ticks >= 4 {
            isFading = true
            view.fade(to: flight.left.value)
        }
        ticks += 1
    }

    // MARK: Drawing

    /// - Returns: How a page is drawn at the scale that fits.
    private func fitting(_ page: Page) -> CGSize {
        guard let shape = page.shape, shape.width > 0, shape.height > 0 else { return .zero }
        let scale = min(window.width / shape.width, window.height / shape.height)
        // A thumbnail alone does not say how large the photo is.
        return shape.scaled(by: page.size == nil ? scale : min(scale, 1))
    }

    /// Where the open photo belongs.
    private func place(of page: Page) -> CGRect {
        var place = CGRect(middle: center, size: fitting(page))
        if let scale, let size = page.size { place.size = size.scaled(by: scale) }
        place = CGRect(middle: CGPoint(x: center.x + middle.x, y: center.y + middle.y), size: place.size)
        if case .pull(let way, _) = hand {
            let smaller = 1 - min(max(0, way.y - 43) * 0.00088, 0.5)
            let to = CGPoint(x: place.midX + way.x * 0.7, y: place.midY + way.y)
            place = CGRect(middle: to, size: place.size.scaled(by: smaller))
        }
        return place
    }

    /// Of the window, with the photos moved to the side and up.
    private var center: CGPoint { CGPoint(x: window.width / 2 + side.value, y: window.height / 2 - up.value) }

    private func draw() {
        if let closing { return drawClosing(closing) }
        guard let open else { return }
        view.show(cover: isFading ? 1 : cover.value)
        view.fade(to: isFading ? cover.value : 1)
        for (photo, page) in pages {
            let beside = sides[photo] ?? 0
            if photo == open {
                var (place, radius) = (place(of: page), CGFloat(0))
                if let flight {
                    place = flight.from.on(theWayTo: place, 1 - flight.left.value)
                    radius = flight.radius * flight.left.value
                }
                page.place(place, radius: radius, window: view.bounds)
            } else {
                let place = page.left ?? CGRect(middle: .zero, size: fitting(page))
                let to = CGPoint(x: center.x + beside * (window.width + Self.gap), y: center.y)
                page.place(place.offsetBy(dx: to.x, dy: to.y), radius: 0, window: view.bounds)
            }
        }
    }

    // MARK: Moving by itself

    /// Lets everything that is on its way go on.
    private func move() {
        guard link == nil else { return }
        time = nil
        link = view.makeLink(self, #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let past = CGFloat(link.targetTimestamp - (time ?? link.timestamp))
        time = link.targetTimestamp
        guard !isOpening else { return }
        // Where a frame came late, the way goes on from where it was.
        let step = min(past, 1 / 20)
        if !isPaging { side.step(step) }
        up.step(step)
        if !isPulling { cover.step(step) }
        flight?.left.step(step)
        if var coast {
            coast.x.step(step)
            coast.y.step(step)
            middle = CGPoint(x: coast.x.value, y: coast.y.value)
            self.coast = coast.x.isAtRest && coast.y.isAtRest ? nil : coast
        }
        if flight?.left.isAtRest(nearly: 0.002) == true { flight?.left = Spring(pace: 1) }
        draw()
        let isAtRest = side.isAtRest() && up.isAtRest() && cover.isAtRest(nearly: 0.01) && coast == nil
        guard isAtRest, flight.map({ $0.left.value == 0 }) ?? true, !isOpening else { return }
        self.link?.invalidate()
        self.link = nil
        rest()
    }

    private func rest() {
        if closing != nil { return finishClosing() }
        (flight, isFading) = (nil, false)
        if !isPaging { side.value = 0 }
        up.value = up.target
        if !isPulling { cover.value = cover.target }
        for page in pages.values { page.left = nil }
        draw()
        guard let open, let page = pages[open] else { return }
        if hand == nil { page.sharpen(pixels: view.pixels, window: view.bounds) }
        if !model.isAway { startPlayback(page) }
    }

    private func startPlayback(_ page: Page) {
        page.startPlayback { [weak self] in
            self?.play()
            self?.view.arrangeSoon()
        }
    }

    /// Ends every movement where it belongs.
    private func standStill() {
        (flight, coast, hand, scale, middle) = (nil, nil, nil, nil, .zero)
        (side.value, side.velocity) = (0, 0)
        for page in pages.values { page.left = nil }
    }

    private var isPaging: Bool { if case .page = hand { true } else { false } }
    private var isPulling: Bool { if case .pull = hand { true } else { false } }

    // MARK: Zooming

    /// How far the photo can be moved to each side.
    private func limits(_ page: Page) -> CGPoint {
        guard let scale, let size = page.size?.scaled(by: scale), page.playback?.zoomsItself != true else {
            return .zero
        }
        return CGPoint(x: max(0, (size.width - window.width) / 2), y: max(0, (size.height - window.height) / 2))
    }

    private func limited(_ point: CGPoint, _ page: Page) -> CGPoint {
        let limits = limits(page)
        return CGPoint(x: min(max(point.x, -limits.x), limits.x), y: min(max(point.y, -limits.y), limits.y))
    }

    /// Lets the photo glide to the scale that the model has, around a point of the stage, or its middle.
    private func settle(around point: CGPoint?) {
        guard let open, let page = pages[open], let size = page.size, let zoom = model.zoom else { return }
        let before = flight == nil ? place(of: page) : page.view.frame
        let point = point ?? center
        let growth = size.width * zoom.scale / max(before.width, 1)
        middle = CGPoint(
            x: point.x + (before.midX - point.x) * growth - center.x,
            y: point.y + (before.midY - point.y) * growth - center.y)
        (scale, coast) = (zoom.scale, nil)
        page.playback?.anchor = point
        middle = limited(middle, page)
        let after = place(of: page)
        let ways = [before.minX - after.minX, before.minY - after.minY, before.width - after.width]
        let isThere = ways.allSatisfy { abs($0) < 0.5 }
        flight = isThere || reducesMotion ? nil : Flight(from: before)
        move()
    }

    /// Takes the open photo where it is drawn now.
    private func catchPhoto() {
        guard let open, let page = pages[open], let size = page.size else { return }
        if flight != nil || isPulling {
            let frame = page.view.frame
            scale = frame.width / size.width
            middle = CGPoint(x: frame.midX - center.x, y: frame.midY - center.y)
        }
        (flight, coast) = (nil, nil)
    }

    func doubleTap(at point: CGPoint) {
        guard hand == nil else { return }
        model.doubleTap()
        settle(around: point)
    }

    func beginPinch(at point: CGPoint) {
        guard let zoom = model.zoom, abs(side.value) < Self.gap else { return }
        side.value = 0
        catchPhoto()
        // The photo may have been on its way out under the first finger.
        state.isLeaving = false
        hand = .pinch(from: zoom.scale, last: point)
        move()
    }

    /// - Parameter growth: How much further apart the fingers are than at the beginning.
    func pinch(by growth: CGFloat, at point: CGPoint) {
        guard case .pinch(let from, let last) = hand, let open, let page = pages[open], let scale else { return }
        model.zoom(to: from * growth)
        let new = Rubber.scale(from * growth, from: model.zoom?.fitting ?? scale, to: AppModel.largestScale)
        page.playback?.anchor = point
        middle = CGPoint(
            x: point.x + (middle.x + center.x - last.x) * new / scale - center.x,
            y: point.y + (middle.y + center.y - last.y) * new / scale - center.y)
        if page.playback?.zoomsItself == true { middle = .zero }
        self.scale = new
        hand = .pinch(from: from, last: point)
        draw()
    }

    func endPinch() {
        guard case .pinch(_, let last) = hand else { return }
        hand = nil
        model.endZoom()
        settle(around: last)
    }

    // MARK: Moving, going on, and closing

    /// A finger, or two on a trackpad, begin to move.
    func beginDrag(towards way: CGPoint) {
        guard hand == nil, let open, let page = pages[open] else { return }
        let isZoomed = model.zoom?.isZoomed == true
        let isSideways = abs(way.x) > abs(way.y)
        if isZoomed { catchPhoto() }
        let limit = limits(page).x
        // It rests at its left or right edge, and the finger wants to go past it.
        let isAtEdge = way.x > 0 ? middle.x >= limit - 1 : middle.x <= -limit + 1
        if isSideways, !isZoomed || isAtEdge || !side.isAtRest() {
            hand = .page(from: side.value, by: 0)
        } else if isZoomed {
            hand = .move(middle)
        } else if model.viewer?.details != nil, room > 0 || view.opensDetails {
            hand = .details
            if way.y > 0 { model.perform(.details) }
        } else if way.y > 0 {
            if view.canPull {
                state.isLeaving = true
                hand = .pull(.zero, lowest: 0)
            }
        } else if room > 0 || view.opensDetails {
            hand = .details
            model.perform(.details)
        }
        move()
    }

    func drag(by step: CGPoint) {
        guard let open, let page = pages[open] else { return }
        switch hand {
        case .move(let place):
            let place = CGPoint(x: place.x + step.x, y: place.y + step.y)
            let limits = limits(page)
            hand = .move(place)
            middle = CGPoint(
                x: Rubber.length(place.x, limit: limits.x, size: window.width),
                y: Rubber.length(place.y, limit: limits.y, size: window.height))
        case .page(let from, let by):
            hand = .page(from: from, by: by + step.x)
            let place = from + by + step.x
            let hasMore = place > 0 ? model.viewer?.previous != nil : model.viewer?.next != nil
            side.value = hasMore ? place : Rubber.length(place, limit: 0, size: window.width)
        case .pull(let way, let lowest):
            let way = CGPoint(x: way.x + step.x, y: way.y + step.y)
            hand = .pull(way, lowest: max(lowest, way.y))
            cover.value = 1 - min(max(way.y, 0) / 250, 1)
        case .pinch, .details, nil: return
        }
        draw()
    }

    /// The system took the finger for itself: nobody let the photo go, so that it stays.
    func cancelDrag() {
        if case .page = hand { hand = nil }
        if case .pull = hand { hand = .pull(.zero, lowest: 6) }
        endDrag(.zero)
    }

    /// - Parameter velocity: In points a second.
    func endDrag(_ velocity: CGPoint) {
        // The pinch that came after it ends by itself.
        if case .pinch = hand { return }
        let hand = hand
        guard let open, let page = pages[open] else {
            self.hand = nil
            return
        }
        // Before the hand is gone, with which it is drawn elsewhere.
        let before = page.view.frame
        self.hand = nil
        switch hand {
        case .move:
            let limits = limits(page)
            coast = (
                Coast(value: middle.x, velocity: velocity.x, limit: limits.x),
                Coast(value: middle.y, velocity: velocity.y, limit: limits.y)
            )
        case .page(_, let by):
            let isFlick = abs(velocity.x) > 330 && velocity.x * by > 0
            let way = isFlick ? velocity.x : abs(side.value) > window.width / 2 ? side.value : 0
            if way < 0, let next = model.viewer?.next { go(to: next, 1) }
            if way > 0, let previous = model.viewer?.previous { go(to: previous, -1) }
            side.velocity = velocity.x
        case .pull(let way, let lowest):
            if lowest - way.y >= 6 {
                flight = Flight(from: before)
                state.isLeaving = false
            } else {
                model.perform(.back)
                update()
            }
        // Another photo came under the finger that pulled.
        case nil: state.isLeaving = false
        case .pinch, .details: break
        }
        move()
    }

    /// Goes on to the photo beside the open one, which a finger has brought half of the way.
    private func go(to photo: PhotoPath, _ way: CGFloat) {
        guard let open, let page = pages[open] else { return }
        page.left = page.view.frame.offsetBy(dx: -center.x, dy: -center.y)
        side.value += way * (window.width + Self.gap)
        (flight, coast, scale, middle, self.open) = (nil, nil, nil, .zero, photo)
        pages[photo]?.left = nil
        model.jump(to: photo)
        update()
        arrange()
    }

    // MARK: Taps and keys

    func tap() { model.tap() }

    /// - Returns: Whether it did something.
    func press(_ key: AppModel.Key) -> Bool { model.press(key) }

    var showsDetails: Bool { model.viewer?.details != nil }
}

extension Spring {
    init(value: CGFloat = 0, pace: CGFloat) { self.init(value: value, target: 0, velocity: 0, pace: pace) }
}

extension CGSize {
    func scaled(by scale: CGFloat) -> CGSize { CGSize(width: width * scale, height: height * scale) }
}
