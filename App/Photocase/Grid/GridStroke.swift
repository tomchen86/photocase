import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The finger that selects, or the pointer that draws a frame, until it is lifted. Near the upper and the lower edge the
/// grid scrolls by itself, the faster the nearer the edge.
@MainActor final class GridStroke: NSObject {
    /// How near the edge that begins, and how many points it scrolls in a second at the edge.
    private static let room: CGFloat = 60, fastest: CGFloat = 1500

    private let view: GridView
    private let scroll: (_ top: CGFloat) -> Void
    private let follow: (CGPoint) -> Void
    /// From the top left corner of the view, not of its content.
    private var point = CGPoint.zero
    private var link: CADisplayLink?
    private var time: CFTimeInterval?

    /// - Parameter follow: Gets the point of the content that is under it, also while that scrolls.
    init(in view: GridView, scroll: @escaping (_ top: CGFloat) -> Void, follow: @escaping (CGPoint) -> Void) {
        (self.view, self.scroll, self.follow) = (view, scroll, follow)
    }

    func move(to point: CGPoint) {
        self.point = point
        follow(CGPoint(x: point.x, y: point.y + view.top))
        if speed == 0 { return stop() }
        guard link == nil else { return }
        #if os(macOS)
            link = view.displayLink(target: self, selector: #selector(tick))
        #else
            link = CADisplayLink(target: self, selector: #selector(tick))
        #endif
        link?.add(to: .main, forMode: .common)
    }

    /// The link keeps this object until then.
    func stop() {
        link?.invalidate()
        (link, time) = (nil, nil)
    }

    private var speed: CGFloat {
        let (first, last) = (view.insets.top, view.viewport.height - view.insets.bottom)
        let room = max(1, min(Self.room, (last - first) / 4))
        let (above, below) = (first + room - point.y, point.y - (last - room))
        let depth = min(max(above, below, 0) / room, 1)
        return (above > below ? -1 : 1) * depth * depth * Self.fastest
    }

    @objc private func tick(_ link: CADisplayLink) {
        let past = link.timestamp - (time ?? link.timestamp)
        time = link.timestamp
        scroll(view.top + speed * past)
        view.layOutNow()
        follow(CGPoint(x: point.x, y: point.y + view.top))
    }
}

extension GridController {
    /// The photo at a point of the content, or the nearest one: in the row at that height, or else in the next row.
    func nearestPhoto(to point: CGPoint) -> PhotoPath? {
        func distance(_ place: IndexPath) -> (CGFloat, CGFloat) {
            let frame = placing.frame(of: place)
            return (
                max(frame.minY - point.y, 0, point.y - frame.maxY), max(frame.minX - point.x, 0, point.x - frame.maxX)
            )
        }
        return view.faces.map(\.0).min { distance($0) < distance($1) }.flatMap(photo)
    }

    /// The photos that a frame touches, also those that are not on the screen.
    private func photos(in frame: CGRect) -> [PhotoPath] {
        placing.plan.parts(from: frame.minY, to: frame.maxY).flatMap { index -> [PhotoPath] in
            guard case .photos(let section) = parts[index] else { return [] }
            let part = placing.plan.parts[index]
            return part.items(from: frame.minY, to: frame.maxY)
                .filter { part.frame(of: $0).minX <= frame.maxX && part.frame(of: $0).maxX >= frame.minX }
                .filter { part.frame(of: $0).minY <= frame.maxY && part.frame(of: $0).maxY >= frame.minY }
                .map { section.items[$0].photo }
        }
    }

    /// A finger has come down on a photo, and moves to the side.
    /// - Parameters:
    ///   - start: Where it came down, and `point`, where it is now, from the top left corner of the view.
    func beginSlide(from start: CGPoint, to point: CGPoint) {
        endZoom()
        var last: PhotoPath?
        func slide(to point: CGPoint) {
            guard let photo = nearestPhoto(to: point), photo != last else { return }
            last = photo
            model.slide(to: photo)
        }
        slide(to: CGPoint(x: start.x, y: start.y + view.top))
        stroke = GridStroke(in: view, scroll: scroll, follow: slide)
        stroke?.move(to: point)
    }

    func endSlide() {
        stroke = nil
        model.endSlide()
    }

    #if os(macOS)
        /// The button went down on an empty spot of the grid.
        /// - Parameter point: From the top left corner of the view.
        func beginFrame(at point: CGPoint, with keys: SelectionKeys) {
            endZoom()
            let start = CGPoint(x: point.x, y: point.y + view.top)
            var last: [PhotoPath]?
            stroke = GridStroke(in: view, scroll: scroll) { [weak self] point in
                guard let self else { return }
                let frame = CGRect(
                    x: min(start.x, point.x), y: min(start.y, point.y), width: abs(point.x - start.x),
                    height: abs(point.y - start.y))
                view.show(frame: frame)
                let touched = photos(in: frame)
                guard touched != last else { return }
                last = touched
                model.frame(touches: touched, with: keys)
            }
            stroke?.move(to: point)
        }

        func endFrame() {
            stroke = nil
            view.show(frame: nil)
            model.endFrame()
        }
    #endif
}
