import SwiftUI

#if os(macOS)
    typealias PlatformView = NSView
#else
    typealias PlatformView = UIView
#endif

/// A picture as sharp as the screen shows it: at first one as large as the window, and while it is zoomed the pixels of
/// the file, in tiles, for the part that is seen.
@MainActor final class PictureView: PlatformView {
    private static let tile = 1024

    private var file: PictureFile?
    /// How many of the screen's pixels the picture that is there has for one of the file.
    private var sharpness: CGFloat = 0
    private var detail: (halved: Int, image: CGImage)?
    private let tiles = StillLayer()
    private var shown: [SIMD2<Int>: Tile] = [:]
    private var reading: Task<Void, Never>?
    private var readingDetail: (halved: Int, task: Task<Void, Never>)?

    /// A part of the detail. The picture is seen through it until it is there.
    private struct Tile {
        let layer = StillLayer()
        let drawing: Task<Void, Never>

        @MainActor init(_ frame: CGRect, of image: CGImage) {
            layer.frame = frame
            // Without it the ends of two tiles let what is behind them through.
            layer.edgeAntialiasingMask = []
            drawing = Task { [layer] in
                let part = await PictureFile.part(frame, of: image)
                if !Task.isCancelled { layer.contents = part }
            }
        }

        @MainActor func remove() {
            drawing.cancel()
            layer.removeFromSuperlayer()
        }
    }

    init() {
        super.init(frame: .zero)
        #if os(macOS)
            wantsLayer = true
            layerContentsRedrawPolicy = .never
        #else
            isUserInteractionEnabled = false
        #endif
        picture.contentsGravity = .resize
        tiles.anchorPoint = .zero
        picture.addSublayer(tiles)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    #if os(macOS)
        override var isFlipped: Bool { true }
        private var picture: CALayer { layer ?? CALayer() }
    #else
        private var picture: CALayer { layer }
    #endif

    /// A thumbnail, or a frame of an animated image.
    func show(_ image: CGImage?) { picture.contents = image }

    /// Reads a file and shows it.
    /// - Parameters:
    ///   - longerSide: Of the window, in pixels.
    ///   - done: Gets the size in pixels, or nil where the system cannot read the file.
    func open(_ file: URL, longerSide: CGFloat, done: @escaping (CGSize?) -> Void) {
        clear()
        reading = Task { [weak self] in
            let file = await PictureFile.open(file)
            let image = await file?.picture(longerSide: Int(longerSide))
            guard !Task.isCancelled, let self else { return }
            guard let file, let image else { return done(nil) }
            (self.file, sharpness) = (file, CGFloat(image.width) / file.size.width)
            show(image)
            done(file.size)
        }
    }

    /// Leaves nothing of the file but the picture that is there.
    func clear() {
        reading?.cancel()
        dropDetail()
        (file, sharpness) = (nil, 0)
    }

    private func dropDetail() {
        readingDetail?.task.cancel()
        (readingDetail, detail) = (nil, nil)
        for tile in shown.values { tile.remove() }
        shown = [:]
    }

    /// Fetches what the screen can show at the present size, once the photo rests.
    /// - Parameter pixels: How many the screen has for a point.
    func sharpen(_ visible: CGRect, pixels: CGFloat) {
        self.pixels = pixels
        guard let file, bounds.width > 0 else { return }
        let needed = bounds.width * pixels / file.size.width
        guard needed > sharpness * 1.05, sharpness < 0.99 else { return dropDetail() }
        let halved = max(0, Int((-log2(needed)).rounded(.down)))
        guard detail?.halved != halved else { return showTiles(visible) }
        guard readingDetail?.halved != halved else { return }
        readingDetail?.task.cancel()
        let task = Task { [weak self] in
            let image = await file.detail(halved: halved)
            guard !Task.isCancelled, let self, let image else { return }
            dropDetail()
            detail = (halved, image)
            showTiles(self.visible)
        }
        (readingDetail, self.visible) = ((halved, task), visible)
    }

    private var visible = CGRect.zero
    /// How many the screen has for a point.
    private var pixels: CGFloat = 1

    /// Brings the tiles for a part of the picture, which is in this view's points.
    func showTiles(_ visible: CGRect) {
        self.visible = visible
        guard let detail, bounds.width > 0 else { return }
        let (width, height) = (CGFloat(detail.image.width), CGFloat(detail.image.height))
        let (across, down) = (bounds.width / width, bounds.height / height)
        tiles.setAffineTransform(CGAffineTransform(scaleX: across, y: down))
        // On its way back to the size of the window it needs no more of them, and all would come into sight at once.
        guard across * pixels > 0.4 else { return }
        let part = CGRect(
            x: visible.minX / across, y: visible.minY / down, width: visible.width / across,
            height: visible.height / down
        ).intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !part.isEmpty else { return }
        let side = CGFloat(Self.tile)
        let columns = Int(part.minX / side)...Int((part.maxX - 1) / side)
        let rows = Int(part.minY / side)...Int((part.maxY - 1) / side)
        for (place, tile) in shown where !columns.contains(place.x) || !rows.contains(place.y) {
            tile.remove()
            shown[place] = nil
        }
        for row in rows {
            for column in columns where shown[SIMD2(column, row)] == nil {
                let frame = CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side)
                    .intersection(CGRect(x: 0, y: 0, width: width, height: height))
                let tile = Tile(frame, of: detail.image)
                tiles.addSublayer(tile.layer)
                shown[SIMD2(column, row)] = tile
            }
        }
    }
}
