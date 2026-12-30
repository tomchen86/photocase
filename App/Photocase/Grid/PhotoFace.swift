import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What a photo of the grid looks like: its thumbnail or a symbol, its mark, its heart, and where it is selected a ring, and
/// but on a Mac a tick, as in Apple Photos. Layers alone, since a screen has hundreds of them, and the same for each system.
@MainActor final class PhotoFace {
    let layer = StillLayer()
    private let picture = StillLayer()
    // Few photos have one of these, and hundreds of layers more take time.
    private var symbol: StillLayer?
    private var badge: StillLayer?
    private var heart: StillLayer?
    private var tick: StillLayer?

    private(set) var photo: PhotoPath?
    private(set) var cell: Cell?
    private(set) var isSelected = false
    private var shown: Thumbnail?
    var thumbnail: CGImage? { shown?.image }
    private var radius: CGFloat = 0
    private var size = CGSize.zero
    private var isResting = true
    private var loading: Task<Void, Never>?
    private var playing: Task<Void, Never>?

    deinit { playing?.cancel() }

    init() {
        picture.masksToBounds = true
        picture.contentsGravity = .resizeAspectFill
        picture.backgroundColor = Self.ground
        layer.addSublayer(picture)
    }

    /// Shows a drawing over the picture, or none.
    private func show(_ drawing: CGImage?, in mark: inout StillLayer?, _ scale: CGFloat) {
        if mark == nil, drawing != nil {
            mark = StillLayer()
            mark.map(layer.addSublayer)
        }
        mark?.show(drawing, scale)
    }

    /// - Parameter cell: Nil for a photo that is gone or hidden, of which nothing stays.
    func show(_ photo: PhotoPath?, _ cell: Cell?, isSelected: Bool, radius: CGFloat, scale: CGFloat) {
        let isOther = isResting || photo != self.photo || cell?.thumbnail != self.cell?.thumbnail
        if !isOther, cell == self.cell, radius == self.radius, !isSelected, !self.isSelected { return }
        let (old, wasSelected) = (self.cell, self.isSelected)
        (self.photo, self.cell, self.radius, isResting) = (photo, cell, radius, false)
        self.isSelected = isSelected
        if isOther { load(cell?.thumbnail) }
        if cell?.moving != old?.moving || isOther && cell?.moving != nil { play(cell?.moving) }
        if cell?.symbol != old?.symbol { show(cell?.symbol.flatMap { Self.symbol($0, scale) }, in: &symbol, scale) }
        if cell?.badge != old?.badge { show(cell?.badge.flatMap { Self.badge($0, scale) }, in: &badge, scale) }
        if cell?.isFavorite != old?.isFavorite {
            show(cell?.isFavorite == true ? Self.heart(scale) : nil, in: &heart, scale)
        }
        if isSelected || wasSelected {
            picture.borderWidth = isSelected ? 3 : 0
            picture.borderColor = Self.accent
            #if os(iOS)
                show(isSelected ? Self.tick(scale) : nil, in: &tick, scale)
            #endif
        }
        layOut(in: size)
    }

    /// It is off the screen, until it is shown again. Its picture goes at once: it may be hidden by then.
    func rest() {
        stop()
        isResting = true
        show(nil)
    }

    private func stop() {
        loading?.cancel()
        playing?.cancel()
        playing = nil
    }

    /// The zoom hides the cell but keeps it for when it ends.
    func stopPlaying() {
        guard cell?.moving != nil else { return }
        cell?.moving = nil
        play(nil)
    }

    private func play(_ file: URL?) {
        playing?.cancel()
        playing = nil
        picture.contents = shown?.surface
        guard let file else { return }
        playing = Task { [weak self] in
            _ = await MovingImage.play(file, longerSide: 400, isStill: false, prepare: Thumbnail.init) { frame in
                if !Task.isCancelled, let frame { self?.picture.contents = frame.surface }
            }
        }
    }

    func layOut(in size: CGSize) {
        self.size = size
        layer.frame.size = size
        let whole = CGRect(origin: .zero, size: size)
        let shown = thumbnail.map { CGSize(width: $0.width, height: $0.height) }
        if let shown, cell?.isSquare == false {
            let scale = min(size.width / shown.width, size.height / shown.height)
            picture.frame = whole.insetBy(
                dx: (size.width - shown.width * scale) / 2, dy: (size.height - shown.height * scale) / 2)
        } else {
            picture.frame = whole
        }
        picture.cornerRadius = radius
        symbol?.position = CGPoint(x: whole.midX, y: whole.midY)
        let (side, gap) = (min(26, size.width / 2), min(4, size.width / 12))
        tick?.frame = CGRect(
            x: picture.frame.maxX - gap - side, y: picture.frame.maxY - gap - side, width: side, height: side)
        // Where it would reach out of the cell, that is too small for it.
        let room = tick?.contents == nil ? 0 : side
        if let badge {
            let edge = picture.frame.maxX - 5 - room
            badge.isHidden = badge.bounds.width > edge - 3
            badge.position = CGPoint(
                x: edge - badge.bounds.midX, y: picture.frame.maxY - 5 - badge.bounds.midY)
        }
        guard let heart, heart.contents != nil else { return }
        heart.position = CGPoint(
            x: picture.frame.minX + 2 + heart.bounds.midX, y: picture.frame.maxY - 2 - heart.bounds.midY)
        // A narrow picture has no room for all of them side by side.
        let marks = [badge, tick].compactMap(\.self).filter { $0.contents != nil && !$0.isHidden }.map(\.frame)
        if marks.contains(where: heart.frame.intersects), let top = marks.map(\.minY).min() {
            heart.position.y = top - heart.bounds.midY
        }
    }

    /// Where the picture is in a frame that all of this has, without the room around it.
    func pictureFrame(in frame: CGRect) -> CGRect { picture.frame.offsetBy(dx: frame.minX, dy: frame.minY) }

    /// Where the picture is, without the room around it.
    func place(in stage: CALayer) -> (frame: CGRect, radius: CGFloat) {
        (stage.convert(picture.frame, from: layer), radius)
    }

    private func load(_ file: URL?) {
        stop()
        show(file.flatMap(Thumbnails.shared.knownThumbnail))
        guard let file, shown == nil else { return }
        loading = Task { [weak self] in
            let thumbnail = await Thumbnails.shared.thumbnail(file)
            guard !Task.isCancelled else { return }
            self?.show(thumbnail)
        }
    }

    private func show(_ thumbnail: Thumbnail?) {
        shown = thumbnail
        picture.contents = thumbnail?.surface
        layOut(in: size)
    }

    // MARK: Symbols and marks

    private static var accent: CGColor {
        #if os(macOS)
            NSColor.controlAccentColor.cgColor
        #else
            UIColor.tintColor.cgColor
        #endif
    }

    /// Behind a photo that does not fill its cell, or is not there yet.
    private static let ground = CGColor(gray: 0.5, alpha: 0.2)
    private static var drawings: [String: CGImage] = [:]

    private static func symbol(_ name: String, _ scale: CGFloat) -> CGImage? {
        draw("symbol \(name)", scale) { Image(systemName: name).font(.system(size: 20)).foregroundStyle(.gray) }
    }

    #if os(iOS)
        /// Seen on a white, a black, and a many-coloured photo, also without its colour.
        private static func tick(_ scale: CGFloat) -> CGImage? {
            draw("tick \(accent.components ?? [])", scale) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Color(cgColor: accent), in: .circle)
                    .padding(1.5)
                    .background(.white, in: .circle)
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .padding(1.5)
            }
        }
    #endif

    /// Seen on a white photo by its shadow.
    private static func heart(_ scale: CGFloat) -> CGImage? {
        draw("heart", scale) {
            Image(systemName: "heart.fill").font(.system(size: 12)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 2).padding(3)
        }
    }

    private static func badge(_ badge: Cell.Badge, _ scale: CGFloat) -> CGImage? {
        switch badge {
        case .video:
            draw("video", scale) {
                Image(systemName: "video.fill").font(.system(size: 12)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2).padding(2)
            }
        case .animated(let text), .pages(let text):
            draw("text \(text)", scale) {
                Text(verbatim: text).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(.black.opacity(0.5), in: .rect(cornerRadius: 3))
            }
        }
    }

    private static func draw(_ name: String, _ scale: CGFloat, @ViewBuilder _ view: () -> some View) -> CGImage? {
        let key = "\(name) \(scale)"
        if let drawing = drawings[key] { return drawing }
        let renderer = ImageRenderer(content: view())
        renderer.scale = scale
        drawings[key] = renderer.cgImage
        return drawings[key]
    }
}

extension Cell {
    /// What stands there without a thumbnail.
    fileprivate var symbol: String? { thumbnail == nil ? placeholder : nil }
}

/// A layer that never moves by itself.
final class StillLayer: CALayer {
    override func action(forKey event: String) -> (any CAAction)? { nil }

    /// Shows a drawing in its own size.
    fileprivate func show(_ drawing: CGImage?, _ scale: CGFloat) {
        contents = drawing
        contentsScale = scale
        bounds.size =
            drawing.map { CGSize(width: CGFloat($0.width) / scale, height: CGFloat($0.height) / scale) } ?? .zero
    }
}
