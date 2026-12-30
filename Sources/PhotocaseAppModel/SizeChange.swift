import Foundation

/// How the sizes of the thumbnails are drawn over each other until the one that a person wants is reached (BROWSE-13.2,
/// BROWSE-56.1). Nothing here knows of photos.
struct SizeChange {
    enum Fade {
        /// On a Mac.
        case byWidth
        /// On an iPhone and an iPad.
        case byClock
        /// With less motion: each size only as it is at rest.
        case inPlace
    }

    /// A size, or -1 for the columns past the smallest one.
    typealias Drawn = (size: Int, strength: Double)

    private let sizes: GridSizes
    private let steps: [GridSizes.Step]
    let fade: Fade
    /// The size at which it began.
    let start: Int
    /// The size to go to if the fingers rested and were lifted.
    private(set) var goal: Int
    /// How wide a column is drawn, with the space beside it.
    private(set) var width: Double
    /// Whether anything is, or was, drawn in another way than at rest.
    private(set) var hasMoved = false

    /// How wide the columns were when the fingers came down, as fingers ask for it, how far apart they were, and are now.
    private var fingers: (width: Double, start: Double, now: Double)?
    private var glide: (from: Double, seconds: Double)?

    /// By the clock: how strong the size of each step is, over those with more columns, and whether it comes or goes.
    private var strengths: [Double]
    private var comes: [Bool]
    /// Which way the fingers go, and the farthest place that they have reached on it.
    private var isApart: Bool?
    private var farthest: Double

    /// In place: the sizes that are drawn, each over the one before.
    private var pile: [(size: Int, strength: Double, comes: Bool)]

    init(_ sizes: GridSizes, from start: Int, _ fade: Fade) {
        (self.sizes, steps, self.fade, self.start, goal) = (sizes, sizes.steps, fade, start, start)
        width = sizes.layout(start).column
        let step = steps.firstIndex { $0.sizes.contains(start) } ?? 0
        comes = steps.indices.map { $0 <= step }
        strengths = comes.map { $0 ? 1 : 0 }
        farthest = Double(step)
        pile = [(start, 1, true)]
    }

    // MARK: Fingers, and the size to go to

    var hasFingers: Bool { fingers != nil }

    mutating func fingersCameDown(at scale: Double) {
        fingers = (sizes.asked(for: width), scale, scale)
        (glide, isApart, farthest) = (nil, nil, place)
    }

    mutating func fingersMoved(to scale: Double) {
        guard fingers != nil, scale != fingers?.now else { return }
        fingers?.now = scale
        (width, hasMoved) = (width(after: 0, at: 0), true)
        goal = sizes.nearest(to: width, from: start)
        turn()
        pileUp()
    }

    /// The size to go to where the fingers are lifted while they move so much in a second (BROWSE-13.2).
    func goal(atSpeed speed: Double) -> Int {
        sizes.nearest(to: width(after: 0.1, at: speed), from: start)
    }

    private func width(after seconds: Double, at speed: Double) -> Double {
        guard let fingers else { return width }
        return sizes.drawn(max(0, fingers.width * (fingers.now + seconds * speed) / fingers.start))
    }

    mutating func go(to size: Int) {
        (goal, fingers, glide) = (size, nil, nil)
        let end = sizes.layout(size).column
        if size != start { hasMoved = true }
        if fade == .inPlace || abs(width / end - 1) < 1e-9 { width = end } else { glide = (width, 0) }
        pileUp()
    }

    // MARK: Time

    /// Whether what is drawn is the size at rest.
    var isOver: Bool { !hasFingers && !isTimed }

    /// Whether anything changes with time.
    var isTimed: Bool {
        if glide != nil { return true }
        switch fade {
        case .byWidth: return false
        case .byClock: return zip(strengths, wanted).contains { $0 != ($1 ? 1 : 0) }
        case .inPlace: return pile.count > 1
        }
    }

    mutating func advance(by seconds: Double) {
        if let (from, before) = glide {
            let (time, end) = (before + seconds, sizes.layout(goal).column)
            // Half as long again as in Apple Photos, for the owner of the app, to whom that was too quick.
            let isOver = time > 0.9 - 1e-9
            width = isOver ? end : end + (from - end) * exp(-time / 0.15)
            glide = isOver ? nil : (from, time)
        }
        comes = wanted
        for step in steps.indices { strengths[step].move(by: seconds / 0.7, up: comes[step]) }
        for place in pile.indices.dropFirst() { pile[place].strength.move(by: seconds / 0.25, up: pile[place].comes) }
        pile.removeAll { $0.strength == 0 }
        if let whole = pile.lastIndex(where: { $0.strength == 1 }) { pile.removeFirst(whole) }
    }

    /// While nobody holds the grid, the sizes that it has passed on the way come and go without waiting for a tenth of it.
    private var wanted: [Bool] {
        guard !hasFingers else { return comes }
        let (place, end) = (place, steps.firstIndex { $0.sizes.contains(goal) } ?? 0)
        return steps.indices.map { step in
            if step <= end { return comes[step] || place > Double(step) - 1 }
            return comes[step] && place >= Double(step)
        }
    }

    /// The fingers turn round once they have gone back a tenth of the way between two sizes.
    private mutating func turn() {
        let (place, tenth) = (place, 0.1 - 1e-9)
        if place - farthest >= tenth {
            (isApart, farthest) = (true, place)
        } else if farthest - place >= tenth {
            (isApart, farthest) = (false, place)
        } else if let isApart {
            farthest = isApart ? max(farthest, place) : min(farthest, place)
        }
        // The smallest size stays over the columns past it, to which the grid never goes.
        for step in steps.indices.dropFirst() {
            if isApart == true, place >= Double(step) - 1 + tenth { comes[step] = true }
            if isApart == false, place <= Double(step) - tenth { comes[step] = false }
        }
    }

    /// In place, the size to go to comes over the others, or those over it go.
    private mutating func pileUp() {
        guard pile.last?.size != goal || pile.last?.comes == false else { return }
        if let place = pile.lastIndex(where: { $0.size == goal }) {
            pile[place].comes = true
            for above in pile.indices.dropFirst(place + 1) { pile[above].comes = false }
        } else {
            pile.removeAll { $0.strength == 0 }
            pile.append((goal, 0, true))
        }
    }

    // MARK: What is drawn

    /// Where the width is among those of the sizes: a whole number at each step, and -1 at the columns past the smallest.
    private var place: Double {
        let columns = [sizes.layout(-1).column] + steps.map(\.column)
        guard let next = columns.firstIndex(where: { width < $0 * (1 - 1e-9) }) else { return Double(steps.count - 1) }
        guard next > 0 else { return -1 }
        let way = (width - columns[next - 1]) / (columns[next] - columns[next - 1])
        return Double(next - 2) + (way < 1e-9 ? 0 : way)
    }

    /// Of several sizes that are as wide, the one to go to, or the one nearest to where it began.
    private func size(at step: Int) -> Int {
        guard step >= 0 else { return -1 }
        let sizes = steps[step].sizes
        return sizes.contains(goal) ? goal : sizes.min { abs($0 - start) < abs($1 - start) } ?? goal
    }

    /// The two sizes between whose widths the grid is drawn, the one with more columns first, and how much of the way from
    /// there to the other one it has gone. Twice the same one at the width of a size, and past the largest.
    var between: (Int, Int, way: Double) {
        let step = Int(place.rounded(.down))
        let way = place - Double(step)
        return (size(at: step), size(at: way > 0 ? step + 1 : step), way)
    }

    /// Those beneath first.
    var drawn: [Drawn] {
        let step = Int(place.rounded(.down))
        let way = 1 - (place - Double(step))
        switch fade {
        case .inPlace: return pile.map { ($0.size, $0.strength) }
        case .byWidth:
            if way == 1 { return [(size(at: step), 1)] }
            let part = min(way / 0.87, 1)
            return [(size(at: step), part * part * (3 - 2 * part)), (size(at: step + 1), 1 - way * way)]
        case .byClock:
            // The lowest one is whole, and reaches both sides.
            var lowest = step
            while lowest > 0, strengths[lowest] < 1 { lowest -= 1 }
            return [(size(at: lowest), 1)]
                + steps.indices.filter { $0 > lowest && strengths[$0] > 0 }.map { (size(at: $0), strengths[$0]) }
        }
    }
}

extension Double {
    /// Goes evenly towards 1 or 0, and stops there.
    mutating func move(by way: Double, up isUp: Bool) {
        self = isUp ? self + way : self - way
        // The last digit of many small steps.
        if self > 1 - 1e-9 { self = 1 } else if self < 1e-9 { self = 0 }
    }
}
