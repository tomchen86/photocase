import CoreVideo
import Foundation
import IOSurface
import ImageIO
import Synchronization

/// The picture of a thumbnail as the screen takes it. A layer that gets an image makes a copy of it on the main thread, for
/// which hundreds of new ones at once would keep the grid still for a second.
final class Thumbnail: @unchecked Sendable {
    /// Nobody writes to it once it is made.
    let surface: IOSurface
    /// The same memory, for all that take no surface.
    let image: CGImage

    convenience init?(_ picture: CGImage) {
        let space = picture.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        self.init(width: picture.width, height: picture.height, space) {
            let whole = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
            // A frame that is transparent has the ground of its thumbnail, which the core makes white.
            $0.setFillColor(CGColor(gray: 1, alpha: 1))
            $0.fill(whole)
            $0.draw(picture, in: whole)
        }
    }

    /// - Parameter draw: Gets an empty picture.
    init?(width: Int, height: Int, _ space: CGColorSpace, _ draw: (CGContext) -> Void) {
        guard
            let surface = IOSurface(properties: [
                .width: width, .height: height, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA,
            ])
        else { return nil }
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        let (bytesPerRow, size) = (surface.bytesPerRow, surface.allocationSize)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard
            let context = CGContext(
                data: surface.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: space, bitmapInfo: info),
            // The image keeps the surface for as long as it is there.
            let provider = CGDataProvider(
                dataInfo: Unmanaged.passRetained(surface).toOpaque(), data: surface.baseAddress, size: size,
                releaseData: { surface, _, _ in surface.map { Unmanaged<IOSurface>.fromOpaque($0).release() } }),
            let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        draw(context)
        if let colors = space.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, colors)
        }
        (self.surface, self.image) = (surface, image)
    }
}

/// Reads and decodes thumbnails away from the main actor, on threads of their own: a file that a drive still fetches
/// holds up only the thumbnails behind it. One that nobody wants any more is not read.
final class Thumbnails: Sendable {
    static let shared = Thumbnails()

    private struct Cache: @unchecked Sendable {
        // The system says that it can be used from any thread.
        let thumbnails = NSCache<NSURL, Thumbnail>()
    }

    private let cache = Cache()
    private let queue = OperationQueue()

    init() {
        #if os(macOS)
            // A large window shows close to 500 photos at once, each of up to 0.6 MB.
            cache.thumbnails.totalCostLimit = 480 << 20
        #else
            cache.thumbnails.totalCostLimit = 160 << 20
        #endif
        queue.maxConcurrentOperationCount = 6
        queue.qualityOfService = .userInitiated
    }

    /// The picture of one that was read not long ago.
    func known(_ file: URL) -> CGImage? { knownThumbnail(file)?.image }

    func knownThumbnail(_ file: URL) -> Thumbnail? { cache.thumbnails.object(forKey: file as NSURL) }

    func image(_ file: URL) async -> CGImage? { await thumbnail(file)?.image }

    /// Nil where the file cannot be read, or where the task was cancelled.
    func thumbnail(_ file: URL) async -> Thumbnail? {
        if let known = knownThumbnail(file) { return known }
        let isCancelled = Mutex(false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.addOperation { [cache] in
                    let thumbnail = isCancelled.withLock { $0 } ? nil : Self.read(file)
                    if let thumbnail {
                        let cost = thumbnail.surface.allocationSize
                        cache.thumbnails.setObject(thumbnail, forKey: file as NSURL, cost: cost)
                    }
                    continuation.resume(returning: thumbnail)
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }

    /// Decoded here, and not when it is drawn.
    private static func read(_ file: URL) -> Thumbnail? {
        CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            .flatMap(Thumbnail.init)
    }
}

/// An animated image that moves.
enum MovingImage {
    /// Shows one frame after another until the task is cancelled, or the first one alone.
    /// - Returns: False where the system cannot read a frame.
    @concurrent static func play<Frame: Sendable>(
        _ file: URL, longerSide: Int, isStill: Bool, prepare: @Sendable (CGImage) -> Frame = { $0 },
        _ show: @MainActor @Sendable (Frame) -> Void
    ) async -> Bool {
        guard !Task.isCancelled, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return false }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return false }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longerSide, kCGImageSourceShouldCacheImmediately: true,
        ]
        let delays = (0..<count).map { delay(of: $0, in: source) }
        var next = ContinuousClock.now
        while !Task.isCancelled {
            for frame in 0..<count {
                guard let image = CGImageSourceCreateThumbnailAtIndex(source, frame, options as CFDictionary) else {
                    return false
                }
                let prepared = prepare(image)
                await show(prepared)
                if count == 1 || isStill { return true }
                // Where a frame came late, the ones after it do not hurry.
                next = max(next + delays[frame], .now)
                guard (try? await Task.sleep(until: next)) != nil else { return true }
            }
        }
        return true
    }

    private static func delay(of frame: Int, in source: CGImageSource) -> Duration {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, frame, nil) as? [CFString: Any] ?? [:]
        let formats: [(CFString, CFString, CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime),
        ]
        for (format, exact, usual) in formats {
            guard let times = properties[format] as? [CFString: Any] else { continue }
            let seconds = [exact, usual].compactMap { times[$0] as? Double }.first { $0 > 0 } ?? 0
            // As browsers do: files that ask for less than that mean "at the usual pace".
            return .seconds(seconds < 0.011 ? 0.1 : seconds)
        }
        return .seconds(0.1)
    }
}
