import CoreGraphics
import Foundation

/// A number that comes to rest at its target, slower and slower. It goes past it only where it was thrown there.
struct Spring {
    var value: CGFloat = 0
    var target: CGFloat = 0
    var velocity: CGFloat = 0
    /// How quick it is: after 6.6 divided by this, in seconds, one hundredth of the way is left.
    var pace: CGFloat

    /// - Parameter nearly: How far from its target it may stop.
    func isAtRest(nearly: CGFloat = 0.3) -> Bool { abs(value - target) < nearly && abs(velocity) < nearly * 30 }

    mutating func step(_ time: CGFloat) {
        let away = value - target
        let push = velocity + pace * away
        let rest = exp(-pace * time)
        value = target + (away + push * time) * rest
        velocity = (velocity - pace * push * time) * rest
    }
}

/// How a zoomed photo goes on after the finger was lifted: as the system's scroll views do, and back where it is past
/// its edge.
struct Coast {
    var value: CGFloat
    var velocity: CGFloat
    /// How far the photo can go to each side.
    var limit: CGFloat

    private var target: CGFloat { min(max(value, -limit), limit) }
    var isAtRest: Bool { abs(value - target) < 0.3 && abs(velocity) < 9 }

    mutating func step(_ time: CGFloat) {
        guard value == target else {
            var back = Spring(value: value, target: target, velocity: velocity, pace: 14)
            back.step(time)
            (value, velocity) = (back.value, back.velocity)
            return
        }
        // What the system calls the normal rate: 0.998 for each millisecond.
        let friction = -1000 * log(0.998)
        let rest = exp(-friction * time)
        value += velocity / friction * (1 - rest)
        velocity *= rest
    }
}

/// What the fingers move less and less, past an end.
enum Rubber {
    /// - Parameter size: Of the window.
    static func length(_ length: CGFloat, limit: CGFloat, size: CGFloat) -> CGFloat {
        let past = abs(length) - limit
        guard past > 0, size > 0 else { return length }
        return (limit + size * (1 - 1 / (0.55 * past / size + 1))) * (length < 0 ? -1 : 1)
    }

    static func scale(_ scale: CGFloat, from first: CGFloat, to last: CGFloat) -> CGFloat {
        if scale < first { return first / (1 + 0.95 * (1 - scale / first)) }
        if scale > last { return last * (1 + 0.95 * (1 - last / scale)) }
        return scale
    }
}

extension CGRect {
    var middle: CGPoint { CGPoint(x: midX, y: midY) }

    init(middle: CGPoint, size: CGSize) {
        self.init(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
    }

    /// Between this one, at 0, and another one, at 1.
    func on(theWayTo other: CGRect, _ part: CGFloat) -> CGRect {
        func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * part }
        return CGRect(
            x: between(minX, other.minX), y: between(minY, other.minY), width: between(width, other.width),
            height: between(height, other.height))
    }

    /// As small as it can be to cover this one, in the shape of `size`.
    func filled(by size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return self }
        let scale = max(width / size.width, height / size.height)
        return CGRect(middle: middle, size: CGSize(width: size.width * scale, height: size.height * scale))
    }
}
