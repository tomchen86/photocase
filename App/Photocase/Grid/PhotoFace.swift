import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What a photo of the grid looks like: its thumbnail or a symbol, its mark, its heart, and a ring and a tick where it is
/// selected. Of a stack, its cards in one picture, and its number. Layers alone, since a screen has hundreds of them, and the
/// same for each system.
@MainActor final class PhotoFace {
    let layer = StillLayer()
    private let picture = StillLayer()
    private let symbol = StillLayer()
    private let badge = StillLayer()
    private let heart = StillLayer()
    private let tick = StillLayer()

    private(set) var photo: PhotoPath?
    private(set) var cell: Cell?
    private(set) var isSelected = false
    private(set) var thumbnail: CGImage?
    private var stack: StackPicture?
    private var radius: CGFloat = 0
    private var size = CGSize.zero
    private var isResting = true
    private var loading: Task<Void, Never>?

    init() {
        picture.masksToBounds = true
        [picture, symbol, badge, heart, tick].forEach(layer.addSublayer)
    }

    /// - Parameters:
    ///   - cell: Nil for a photo that is gone or hidden, of which nothing stays.
    ///   - width: Of the cell, before two fingers make it larger or smaller.
    func show(
        _ photo: PhotoPath?, _ cell: Cell?, isSelected: Bool, radius: CGFloat, width: CGFloat, scale: CGFloat
    ) {
        let stack = cell?.cards.map { StackPicture($0, pixels: width * scale) }
        let isSame = !isResting && photo == self.photo
        let isOther = !isSame || cell?.thumbnail != self.cell?.thumbnail || stack != self.stack
        // Until its new picture is drawn, a stack has the one before, unless that shows a page that is gone from it.
        let stays = isSame && self.stack.map { stack?.hasAll(of: $0) == true } == true
        let old = self.cell
        self.stack = stack
        (self.photo, self.cell, self.radius, isResting) = (photo, cell, radius, false)
        self.isSelected = isSelected
        if isOther { if let stack { load(stack, stays: stays) } else { load(cell?.thumbnail) } }
        if cell?.placeholder != old?.placeholder {
            symbol.show(cell.flatMap { Self.symbol($0.placeholder, scale) }, scale)
        }
        if cell?.badge != old?.badge { badge.show(cell?.badge.flatMap { Self.badge($0, scale) }, scale) }
        if cell?.isFavorite != old?.isFavorite { heart.show(cell?.isFavorite == true ? Self.heart(scale) : nil, scale) }
        picture.borderWidth = isSelected ? 3 : 0
        picture.borderColor = Self.accent
        tick.contents = isSelected ? Self.tick(scale) : nil
        layOut(in: size)
    }

    /// It is off the screen, until it is shown again. Its picture goes at once: it may be hidden by then.
    func rest() {
        stop()
        isResting = true
        show(thumbnail: nil)
    }

    private func stop() {
        loading?.cancel()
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
        picture.contentsGravity = .resizeAspectFill
        picture.cornerRadius = radius
        picture.backgroundColor = stack == nil ? CGColor(gray: 0.5, alpha: 0.2) : nil
        symbol.isHidden = cell?.thumbnail != nil || stack != nil
        symbol.position = CGPoint(x: whole.midX, y: whole.midY)
        let (side, gap) = (min(26, size.width / 2), min(4, size.width / 12))
        tick.frame = CGRect(
            x: picture.frame.maxX - gap - side, y: picture.frame.maxY - gap - side, width: side, height: side)
        // Where it would cover the picture, the picture is too small for it.
        let room = isSelected ? side : 0
        badge.isHidden = stack == nil && badge.bounds.width > size.width - 8 - room
        badge.setAffineTransform(.identity)
        badge.position = CGPoint(
            x: picture.frame.maxX - 5 - room - badge.bounds.midX, y: picture.frame.maxY - 5 - badge.bounds.midY)
        if stack != nil, badge.bounds.width > size.width - 8 - room {
            // The number of a stack is always there (BROWSE-68.1): above the tick, and as small as it must be.
            let scale = min(1, max(0, size.width - 10) / badge.bounds.width)
            badge.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            badge.position = CGPoint(
                x: size.width - 5 - badge.bounds.midX * scale,
                y: size.height - 5 - (isSelected ? side + gap : 0) - badge.bounds.midY * scale)
        }
        // On the cover of a stack: around the cards there is nothing dark.
        let ground = stack == nil ? picture.frame : StackPicture.cover(in: size.width)
        heart.position = CGPoint(x: ground.minX + 2 + heart.bounds.midX, y: ground.maxY - 2 - heart.bounds.midY)
        // A narrow picture has no room for all of them side by side.
        let marks = [badge, tick].filter { $0.contents != nil && !$0.isHidden }.map(\.frame)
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

    /// A copy of the picture as it is drawn now.
    func copy() -> CALayer {
        let copy = StillLayer()
        copy.frame = picture.frame
        copy.contents = picture.contents
        copy.contentsGravity = picture.contentsGravity
        copy.cornerRadius = picture.cornerRadius
        copy.masksToBounds = true
        copy.backgroundColor = picture.backgroundColor
        return copy
    }

    private func load(_ file: URL?) {
        stop()
        show(thumbnail: file.flatMap(Thumbnails.shared.known))
        guard let file, thumbnail == nil else { return }
        loading = Task { [weak self] in
            let image = await Thumbnails.shared.image(file)
            guard !Task.isCancelled else { return }
            self?.show(thumbnail: image)
        }
    }

    /// - Parameter stays: Whether the picture that is there stays until the new one is drawn.
    private func load(_ stack: StackPicture, stays: Bool) {
        stop()
        if let known = stack.known { return show(thumbnail: known) }
        if !stays { show(thumbnail: stack.knownInAnotherSize) }
        let symbols = Dictionary(
            // Also where there is a thumbnail, which may be one that cannot be read.
            stack.cards.map { ($0.placeholder, Self.symbol($0.placeholder, 6)) },
            uniquingKeysWith: { first, _ in first })
        loading = Task { [weak self] in
            let image = await stack.image(symbols: symbols.compactMapValues { $0 })
            guard !Task.isCancelled else { return }
            self?.show(thumbnail: image)
        }
    }

    private func show(thumbnail: CGImage?) {
        self.thumbnail = thumbnail
        picture.contents = thumbnail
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

    private static var drawings: [String: CGImage] = [:]

    private static func symbol(_ name: String, _ scale: CGFloat) -> CGImage? {
        draw("symbol \(name)", scale) { Image(systemName: name).font(.system(size: 20)).foregroundStyle(.gray) }
    }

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
        case .animated(let text):
            draw("text \(text)", scale) {
                Text(verbatim: text).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(.black.opacity(0.5), in: .rect(cornerRadius: 3))
            }
        case .pages(let text):
            draw("pages \(text)", scale) {
                Text(verbatim: text).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 1)
                    .background(.black.opacity(0.73), in: .rect(cornerRadius: 10))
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
