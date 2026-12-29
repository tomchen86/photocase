import CoreGraphics
import Foundation
import ImageIO
import PhotocaseAppModel
import Synchronization

/// What a stack looks like (BROWSE-68.1): the cards of its first pages, drawn once into one picture, away from the main actor.
/// The grid has that in the place of a thumbnail, so nothing of a stack is turned, cut, or shaded for each frame.
struct StackPicture: Hashable, Sendable {
    /// The cover first.
    let cards: [Cell.Card]
    /// The width of the picture in pixels.
    let side: Int

    private struct Cache: @unchecked Sendable {
        // The system says that it can be used from any thread.
        let pictures = NSCache<NSString, CGImage>()
    }

    private static let cache = {
        let cache = Cache()
        #if os(macOS)
            cache.pictures.totalCostLimit = 240 << 20
        #else
            cache.pictures.totalCostLimit = 100 << 20
        #endif
        return cache
    }()
    /// Threads of its own, as `Thumbnails` has them: a drive can still fetch a file.
    private static let queue = {
        let queue = OperationQueue()
        (queue.maxConcurrentOperationCount, queue.qualityOfService) = (4, .userInitiated)
        return queue
    }()
    /// A few are enough for all cells of any size on the screens that there are.
    private static let sides = [256, 448, 768]

    /// - Parameter pixels: How wide the cell is.
    init(_ cards: [Cell.Card], pixels: CGFloat) {
        self.cards = cards
        side = Self.sides.first { CGFloat($0) >= pixels } ?? Self.sides[2]
    }

    private func key(_ side: Int) -> NSString {
        cards.reduce(into: "\(side)") { $0 += "\n" + ($1.thumbnail?.path ?? "/" + $1.placeholder) } as NSString
    }

    /// The picture, where it was drawn not long ago.
    var known: CGImage? { Self.cache.pictures.object(forKey: key(side)) }

    /// The same cards as they were drawn for smaller or larger cells.
    var knownInAnotherSize: CGImage? {
        Self.sides.reversed().lazy.compactMap { Self.cache.pictures.object(forKey: key($0)) }.first
    }

    /// Whether another one shows no page, and no card, that this one lacks.
    func hasAll(of other: StackPicture) -> Bool {
        other.cards.count <= cards.count
            && other.cards.allSatisfy { card in
                card.thumbnail == nil || cards.contains { $0.thumbnail == card.thumbnail }
            }
    }

    /// Draws the picture. Nil where the task was cancelled.
    /// - Parameter symbols: Those of the cards, by their names, for each without a picture.
    func image(symbols: [String: CGImage]) async -> CGImage? {
        let isCancelled = Mutex(false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                Self.queue.addOperation {
                    continuation.resume(returning: make(symbols) { isCancelled.withLock { $0 } })
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }

    private func make(_ symbols: [String: CGImage], _ isCancelled: () -> Bool) -> CGImage? {
        var pictures: [(image: CGImage?, symbol: CGImage?)] = []
        for card in cards {
            if isCancelled() { return nil }
            pictures.append((card.thumbnail.flatMap(read), symbols[card.placeholder]))
        }
        if let known { return known }
        let picture = Self.draw(pictures, side: CGFloat(side))
        // A file that could not be read is tried again the next time.
        if let picture, zip(cards, pictures).allSatisfy({ $0.thumbnail == nil || $1.image != nil }) {
            Self.cache.pictures.setObject(picture, forKey: key(side), cost: picture.bytesPerRow * picture.height)
        }
        return picture
    }

    /// A page as large as its card needs it. It is not kept: with three for each stack, the pages of one screen would take
    /// more room than all photos of another.
    private func read(_ file: URL) -> CGImage? {
        if let known = Thumbnails.shared.known(file) { return known }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double, width > 0, height > 0
        else { return nil }
        let scale = max(Double(side) * Self.card.width / width, Double(side) * Self.card.height / height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int((max(width, height) * min(scale, 1)).rounded(.up)),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: Drawing

    /// How a card lies: by how many degrees it is turned to the right around the middle of its lower edge, and by how much
    /// it is moved to the right and up, in widths of the cell.
    private static let places: [(turned: CGFloat, right: CGFloat, up: CGFloat)] = [
        (-3, 0, 0), (3, 0.02, 0.01), (8, 0.03, 0.02),
    ]
    private static let card = CGSize(width: 0.56, height: 0.75)
    /// How far the cards are below the upper edge of the cell.
    private static let top: CGFloat = 0.14

    /// Where the cover is in a cell, before it is turned.
    static func cover(in width: CGFloat) -> CGRect {
        CGRect(x: (1 - card.width) / 2 * width, y: top * width, width: card.width * width, height: card.height * width)
    }

    private static func draw(_ cards: [(image: CGImage?, symbol: CGImage?)], side: CGFloat) -> CGImage? {
        let space = cards.lazy.compactMap { $0.image?.colorSpace }.first { $0.model == .rgb && $0.supportsOutput }
        guard
            let context = CGContext(
                data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                space: space ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                // As the screen takes it.
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        // In a small cell the edge would be too thin to be seen.
        let edge = side * (side <= CGFloat(sides[0]) ? 0.026 : 0.018)
        for (card, place) in zip(cards, places).reversed() {
            context.saveGState()
            // The context counts from the lower edge up.
            context.translateBy(
                x: side * (0.5 + place.right), y: side * (1 - top - Self.card.height + place.up))
            context.rotate(by: -place.turned * .pi / 180)
            let frame = CGRect(
                x: -side * Self.card.width / 2, y: 0, width: side * Self.card.width, height: side * Self.card.height)
            draw(card.image, card.symbol, in: frame, edge: edge, context)
            context.restoreGState()
        }
        return context.makeImage()
    }

    private static func draw(
        _ image: CGImage?, _ symbol: CGImage?, in frame: CGRect, edge: CGFloat, _ context: CGContext
    ) {
        let width = frame.width / card.width
        func outline(_ frame: CGRect, _ radius: CGFloat) -> CGPath {
            CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        let (radius, line) = (width * 0.03, width * 0.006)
        // A thin dark line around it, so that a white page is seen on white, and the shadow.
        context.setFillColor(CGColor(gray: 0, alpha: 0.2))
        context.addPath(outline(frame.insetBy(dx: -line, dy: -line), radius + line))
        context.fillPath()
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -width * 0.012), blur: width * 0.041, color: CGColor(gray: 0, alpha: 0.4))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.addPath(outline(frame, radius))
        context.fillPath()
        context.restoreGState()

        let picture = frame.insetBy(dx: edge, dy: edge)
        context.addPath(outline(picture, max(radius - edge, 0)))
        context.clip()
        if let image {
            // As much of it as fills the card.
            let scale = max(picture.width / CGFloat(image.width), picture.height / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context.draw(
                image,
                in: CGRect(
                    x: picture.midX - size.width / 2, y: picture.midY - size.height / 2, width: size.width,
                    height: size.height))
        } else {
            context.setFillColor(CGColor(gray: 0.9, alpha: 1))
            context.fill(picture)
            guard let symbol else { return }
            let size = CGSize(
                width: picture.width * 0.4, height: picture.width * 0.4 * CGFloat(symbol.height) / CGFloat(symbol.width)
            )
            context.draw(
                symbol,
                in: CGRect(
                    x: picture.midX - size.width / 2, y: picture.midY - size.height / 2, width: size.width,
                    height: size.height))
        }
    }
}
