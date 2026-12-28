import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What opening a photo or a video told. The file itself is only ever read.
struct FileReading: Sendable {
    /// Nil when the file is damaged.
    var facts: FileFacts?
    /// The date that the file states.
    var taken: LocalTime?
    /// Whether that is only a date of TIFF.
    var takenIsOfTIFF = false
    var thumbnail = ThumbnailReading.notMade

    static let damaged = FileReading()
}

enum ThumbnailReading: Sendable {
    /// Not asked for, or not possible at the moment, or not on this device.
    case notMade
    /// The bytes of a JPEG file.
    case jpeg(Data)
    /// None can be made of this file, though this device has what it takes.
    case impossible
}

/// A file cannot be read at the moment, as when a cloud drive just took it away. What was not read is not recorded.
struct CannotReadNow: Error {}

/// A photo or a video that is opened for what it holds. A cloud drive can take it away at any time, and whoever opens
/// it then fetches it. So ask again before each time that it is opened, also after a wait.
struct OpenableFile: Sendable {
    let url: URL
    let cloudDrive: any CloudDrive

    func checkIsDownloaded() throws {
        guard cloudDrive.isDownloaded(url) else { throw CannotReadNow() }
    }

    /// Throws unless both ends of the file can be read, so that none counts as damaged for want of access to it.
    func checkCanBeRead() throws {
        try checkIsDownloaded()
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            _ = try handle.read(upToCount: 4096)
            let end = try handle.seekToEnd()
            try handle.seek(toOffset: end - min(end, 4096))
            _ = try handle.read(upToCount: 4096)
        } catch {
            throw CannotReadNow()
        }
    }

    /// The file's thumbnail by `attempt`, which gives nil where the file seems to have no picture.
    func thumbnail(_ attempt: () async throws -> Data?) async throws -> ThumbnailReading {
        do {
            let jpeg = try await patiently {
                try checkIsDownloaded()
                return try await attempt()
            }
            if let jpeg { return .jpeg(jpeg) }
            try checkCanBeRead()
            return .impossible
        } catch is CannotReadNow {
            // What was read of the file before is good all the same.
            return .notMade
        }
    }
}

/// Tries again for a while before it takes no for an answer. The system can refuse a decoder for a moment, as when many
/// pictures are decoded at once, with the same error as for a file that it can never decode. What is recorded then
/// holds for every device, until the file changes.
func patiently<Value>(_ attempt: () async throws -> Value?) async throws -> Value? {
    for pause in [0, 150, 350, 700, 1000] {
        try await Task.sleep(for: .milliseconds(pause))
        if let value = try await attempt() { return value }
    }
    return nil
}

// MARK: - Photos

enum PhotoFile {
    /// Throws `CannotReadNow` where the file is not downloaded or cannot be read at the moment.
    static func read(_ file: OpenableFile, as format: PhotoFormat, withThumbnail: Bool) async throws -> FileReading {
        try file.checkIsDownloaded()
        guard var reading = facts(of: file.url, as: format) else {
            try file.checkCanBeRead()
            return .damaged
        }
        if withThumbnail { reading.thumbnail = try await picture(of: file, length: thumbnailLength) }
        return reading
    }

    /// A JPEG of a photo, upright and whole, with so many pixels on the longer side, or in its own size where that is
    /// smaller.
    static func picture(of file: OpenableFile, length: Int) async throws -> ThumbnailReading {
        try await file.thumbnail { picture(of: file.url, length: length) }
    }

    private static func source(_ file: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    private static func facts(of file: URL, as format: PhotoFormat) -> FileReading? {
        autoreleasepool {
            guard let source = source(file),
                let properties = CGImageSourceCopyPropertiesAtIndex(
                    source, CGImageSourceGetPrimaryImageIndex(source), nil)
                    as? [CFString: Any],
                let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
                let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0
            else { return nil }
            // The orientations from 5 on lie on their side.
            let isTurned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
            var facts = FileFacts(width: isTurned ? height : width, height: isTurned ? width : height)
            if format.canBeAnimated, CGImageSourceGetCount(source) > 1 { facts.isAnimated = true }

            let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            facts.camera = cameraName(
                maker: tiff[kCGImagePropertyTIFFMake] as? String, model: tiff[kCGImagePropertyTIFFModel] as? String)
            let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
            if let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
                let longitude = gps[kCGImagePropertyGPSLongitude] as? Double
            {
                facts.setPlace(
                    latitude: gps[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -abs(latitude) : latitude,
                    longitude: gps[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -abs(longitude) : longitude)
            }

            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            func date(_ value: Any?) -> LocalTime? { (value as? String).flatMap(LocalTime.init) }
            let original = date(exif[kCGImagePropertyExifDateTimeOriginal])
            return FileReading(
                facts: facts, taken: original ?? date(tiff[kCGImagePropertyTIFFDateTime]),
                takenIsOfTIFF: original == nil)
        }
    }

    private static func picture(of file: URL, length: Int) -> Data? {
        autoreleasepool {
            guard let source = source(file) else { return nil }
            let options: [CFString: Any] = [
                // Never the one that the photo carries, which can be smaller, or older than the photo.
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: length,
            ]
            return CGImageSourceCreateThumbnailAtIndex(
                source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary
            ).flatMap(jpeg)
        }
    }
}

/// The longer side of a thumbnail in pixels, where the photo is not smaller.
let thumbnailLength = 400

/// A JPEG file with an upright picture, in the colours of a common screen, and with white where the picture is
/// transparent.
func jpeg(_ picture: CGImage) -> Data? {
    let data = NSMutableData()
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    let bounds = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.fill(bounds)
    context.draw(picture, in: bounds)
    guard let flat = context.makeImage(),
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(
        destination, flat, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
}

// MARK: - What photos and videos have in common

extension FileFacts {
    /// Leaves out a place that is not on the earth.
    mutating func setPlace(latitude: Double, longitude: Double) {
        guard abs(latitude) <= 90, abs(longitude) <= 180 else { return }
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// The maker and the model, or the model alone where it starts with the maker's name.
func cameraName(maker: String?, model: String?) -> String? {
    let ends = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\0"))
    let maker = maker?.trimmingCharacters(in: ends) ?? ""
    let model = model?.trimmingCharacters(in: ends) ?? ""
    let name = model.lowercased().hasPrefix(maker.lowercased()) ? model : "\(maker) \(model)"
    let trimmed = name.trimmingCharacters(in: ends)
    return trimmed.isEmpty ? nil : trimmed
}
