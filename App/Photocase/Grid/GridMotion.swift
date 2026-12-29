import PhotocaseCore
import SwiftUI

/// Lets the grid glide to its size after the fingers were lifted, slower and slower, and never past it.
@MainActor final class Glide: NSObject {
    /// How long it takes until only 1/e of the way is left, and until it is over.
    private static let pace = 0.08, length = 0.45

    private let zoom: GridZoom
    private let height: CGFloat
    private let step: (_ scale: CGFloat, _ height: CGFloat, _ isOver: Bool) -> Void
    private var link: CADisplayLink?
    private var began: CFTimeInterval?

    /// - Parameter height: Where the photo that is held ends up.
    init(
        _ view: GridView, from zoom: GridZoom, to height: CGFloat,
        step: @escaping (_ scale: CGFloat, _ height: CGFloat, _ isOver: Bool) -> Void
    ) {
        (self.zoom, self.height, self.step) = (zoom, height, step)
        super.init()
        #if os(macOS)
            link = view.displayLink(target: self, selector: #selector(tick))
        #else
            link = CADisplayLink(target: self, selector: #selector(tick))
        #endif
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let began = began ?? link.timestamp
        self.began = began
        let time = link.targetTimestamp - began
        let isOver = time >= Self.length
        let rest = isOver ? 0 : exp(-time / Self.pace)
        step(1 + (zoom.scale - 1) * rest, height + (zoom.height - height) * rest, isOver)
    }
}

/// The pictures that were on the screen before the columns changed. They grow and shrink with the grid and fade away.
@MainActor final class Ghost {
    let photos: [PhotoPath]
    private let layer = StillLayer()
    /// How wide a thumbnail of it was drawn.
    private let width: CGFloat

    /// - Parameters:
    ///   - photos: All that are seen in the pictures.
    ///   - width: Of a thumbnail before the zoom.
    init(
        of pictures: [(frame: CGRect, face: PhotoFace)], showing photos: [PhotoPath], in view: GridView,
        around zoom: GridZoom, width: Double
    ) {
        self.photos = photos
        self.width = width * zoom.scale
        let middle = CGPoint(x: zoom.middle.x, y: view.top + zoom.height)
        for (frame, face) in pictures {
            let copy = face.copy()
            copy.frame = copy.frame.offsetBy(dx: frame.minX - middle.x, dy: frame.minY - middle.y)
            layer.addSublayer(copy)
        }
        layer.anchorPoint = .zero
        layer.position = middle
        layer.zPosition = 0.5
        view.pictures.addSublayer(layer)

        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (1, 0, 0.2)
        layer.opacity = 0
        layer.add(fade, forKey: nil)
    }

    func follow(_ zoom: GridZoom, in view: GridView, width: Double) {
        let scale = width * zoom.scale / self.width
        layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        layer.position.y = view.top + zoom.height
    }

    func remove() {
        layer.removeFromSuperlayer()
    }
}

/// How much larger the grid is drawn, for the texts in it.
@MainActor @Observable final class Magnification {
    var scale: CGFloat = 1
}

/// A text or a place of the grid, drawn as much larger as everything else. It gets its place already so much larger.
struct Magnified<Content: View>: View {
    let magnification: Magnification
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { place in
            content
                .frame(
                    width: place.size.width / magnification.scale, height: place.size.height / magnification.scale,
                    alignment: .topLeading
                )
                .scaleEffect(magnification.scale, anchor: .topLeading)
        }
    }
}
