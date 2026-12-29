import Foundation
import ImageIO
import Synchronization

/// Reads and decodes thumbnails away from the main actor, on threads of their own: a file that a drive still fetches
/// holds up only the thumbnails behind it. One that nobody wants any more is not read.
final class Thumbnails: Sendable {
    static let shared = Thumbnails()

    private struct Cache: @unchecked Sendable {
        // The system says that it can be used from any thread.
        let images = NSCache<NSURL, CGImage>()
    }

    private let cache = Cache()
    private let queue = OperationQueue()

    init() {
        #if os(macOS)
            // A large window shows close to 500 photos at once, each of up to 0.6 MB.
            cache.images.totalCostLimit = 480 << 20
        #else
            cache.images.totalCostLimit = 160 << 20
        #endif
        queue.maxConcurrentOperationCount = 6
        queue.qualityOfService = .userInitiated
    }

    /// One that was read not long ago.
    func known(_ file: URL) -> CGImage? {
        cache.images.object(forKey: file as NSURL)
    }

    /// Nil where the file cannot be read, or where the task was cancelled.
    func image(_ file: URL) async -> CGImage? {
        if let known = known(file) { return known }
        let isCancelled = Mutex(false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.addOperation { [cache] in
                    let image = isCancelled.withLock { $0 } ? nil : Self.read(file)
                    if let image {
                        cache.images.setObject(image, forKey: file as NSURL, cost: image.bytesPerRow * image.height)
                    }
                    continuation.resume(returning: image)
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }

    private static func read(_ file: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        // Decoded here, and not when it is drawn.
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

/// An animated image that moves.
enum MovingImage {
    /// Shows one frame after another until the task is cancelled, or the first one alone.
    /// - Returns: False where the system cannot read a frame.
    @concurrent static func play(
        _ file: URL, longerSide: Int, isStill: Bool, _ show: @MainActor @Sendable (CGImage) -> Void
    ) async -> Bool {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return false }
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
                await show(image)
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
