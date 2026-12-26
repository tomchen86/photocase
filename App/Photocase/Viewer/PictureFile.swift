import CoreGraphics
import Foundation
import ImageIO

/// The picture of a file. The file is opened once, so that the detail of a photo that is zoomed is that of the photo
/// that was opened, also where another program has put another file in its place.
final class PictureFile: Sendable {
    /// In pixels, as the photo is shown.
    let size: CGSize
    // The system says that it can be used from any thread.
    nonisolated(unsafe) private let source: CGImageSource
    private let index: Int
    private let orientation: CGImagePropertyOrientation

    /// Nil where the system cannot read it.
    @concurrent static func open(_ file: URL) async -> PictureFile? { PictureFile(file) }

    private init?(_ file: URL) {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe),
            let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        index = CGImageSourceGetPrimaryImageIndex(source)
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double, width > 0, height > 0
        else { return nil }
        let number = properties[kCGImagePropertyOrientation] as? UInt32
        orientation = number.flatMap(CGImagePropertyOrientation.init) ?? .up
        size = orientation.isSideways ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        self.source = source
    }

    /// The whole picture, so small that its longer side has at most so many pixels.
    @concurrent func picture(longerSide: Int) async -> CGImage? { small(longerSide) }

    private func small(_ longerSide: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longerSide, kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    /// The picture with all of its pixels, or with every second, fourth, … one. One at a time in the whole app: one of
    /// 100 megapixels takes hundreds of MB while it is read.
    func detail(halved times: Int) async -> CGImage? { await Reader.shared.read(self, halved: times) }

    /// A part of a picture, copied so that the screen can take it as it is. The system would do that on the main thread.
    @concurrent static func part(_ frame: CGRect, of image: CGImage) async -> CGImage? {
        guard !Task.isCancelled, let part = image.cropping(to: frame),
            let context = CGContext(
                data: nil, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space(for: image), bitmapInfo: format)
        else { return nil }
        context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        return context.makeImage()
    }

    private static let format = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    private static func space(for image: CGImage) -> CGColorSpace {
        image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
    }

    private actor Reader {
        static let shared = Reader()
        func read(_ file: PictureFile, halved times: Int) -> CGImage? {
            if Task.isCancelled { return nil }
            return times == 0 ? file.whole() : file.small(Int(max(file.size.width, file.size.height)) >> times)
        }
    }

    private func whole() -> CGImage? {
        guard
            let image = CGImageSourceCreateImageAtIndex(
                source, index, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let (width, height) = (Int(size.width), Int(size.height))
        let (space, format) = (Self.space(for: image), Self.format)
        guard let memory = Memory(width * height * 4),
            let context = CGContext(
                data: memory.start, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: format)
        else { return nil }
        context.concatenate(orientation.upright(in: size))
        // In bands of 27 megapixels: the system takes twice as much memory as the picture that it draws at once.
        let band = max(16, 27_000_000 / image.width / 16 * 16)
        for top in stride(from: 0, to: image.height, by: band) {
            let part = CGRect(x: 0, y: top, width: image.width, height: min(band, image.height - top))
            guard let part = image.cropping(to: part) else { return nil }
            autoreleasepool {
                context.draw(
                    part, in: CGRect(x: 0, y: image.height - top - part.height, width: part.width, height: part.height))
            }
        }
        let provider = CGDataProvider(
            dataInfo: Unmanaged.passRetained(memory).toOpaque(), data: memory.start, size: memory.count
        ) { memory, _, _ in
            if let memory { Unmanaged<Memory>.fromOpaque(memory).release() }
        }
        guard let provider else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: format), provider: provider, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent)
    }
}

/// Room for a picture. A very large one gets it in a file without a name, which the system writes out where the memory
/// is short, instead of ending the app, and which is gone with the app.
private final class Memory {
    let start: UnsafeMutableRawPointer
    let count: Int

    init?(_ count: Int) {
        var file: Int32 = -1
        if count > 200 << 20 {
            var name = Array((NSTemporaryDirectory() + "picture-XXXXXX").utf8CString)
            file = mkstemp(&name)
            guard file >= 0 else { return nil }
            unlink(name)
            guard ftruncate(file, off_t(count)) == 0 else {
                close(file)
                return nil
            }
        }
        defer { if file >= 0 { close(file) } }
        let kind = file >= 0 ? MAP_SHARED : MAP_PRIVATE | MAP_ANON
        guard let start = mmap(nil, count, PROT_READ | PROT_WRITE, kind, file, 0), start != MAP_FAILED else {
            return nil
        }
        (self.start, self.count) = (start, count)
    }

    deinit { munmap(start, count) }
}

extension CGImagePropertyOrientation {
    fileprivate var isSideways: Bool { rawValue > 4 }

    /// Turns a picture that is drawn as its file has it.
    /// - Parameter size: As it is shown.
    fileprivate func upright(in size: CGSize) -> CGAffineTransform {
        let (width, height) = (size.width, size.height)
        var turn: CGAffineTransform =
            switch self {
            case .up, .upMirrored: .identity
            case .down, .downMirrored: CGAffineTransform(translationX: width, y: height).rotated(by: .pi)
            case .left, .leftMirrored: CGAffineTransform(translationX: width, y: 0).rotated(by: .pi / 2)
            case .right, .rightMirrored: CGAffineTransform(translationX: 0, y: height).rotated(by: -.pi / 2)
            }
        if [.upMirrored, .downMirrored, .leftMirrored, .rightMirrored].contains(self) {
            turn = turn.translatedBy(x: isSideways ? height : width, y: 0).scaledBy(x: -1, y: 1)
        }
        return turn
    }
}
