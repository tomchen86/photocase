import CoreGraphics
import Foundation
import ImageIO
import PhotocaseCore
import Testing
import UniformTypeIdentifiers

// MARK: - Refreshing

/// A library after a refresh, with what the refresh gave.
struct Refreshed {
    var library: Library
    var report: RefreshReport

    var list: PhotoList { report.list }

    /// What the thumbnail of an item shows, or nil when the list has no such item or the item has no thumbnail.
    func thumbnail(_ path: String) -> Thumbnail? {
        list[path].flatMap { Thumbnail(library.thumbnail(of: $0)) }
    }
}

extension TestFolder {
    /// Opens the folder as a library and refreshes it, as an app that was just started does.
    @discardableResult
    func refresh(as device: Device? = macBook, in drive: TestCloudDrive? = nil) async throws -> Refreshed {
        var library = try library(as: device, in: drive)
        let report = try await library.refresh()
        return Refreshed(library: library, report: report)
    }
}

extension PhotoList {
    /// The item whose main file is at this path, or nil.
    subscript(path: String) -> PhotoItem? {
        items.first { $0.photo.path == path }
    }

    /// The paths of the main files, in order, so that an item that is listed twice shows.
    var paths: [String] {
        items.map(\.photo.path).sorted()
    }
}

/// Paths in the order that `PhotoList.paths` has them.
func sorted(_ items: [PhotoItem]) -> [String] {
    PhotoList(items: items).paths
}

/// Keeps what a refresh says about how far it is.
final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [RefreshProgress] = []

    var steps: [RefreshProgress] {
        lock.withLock { kept }
    }

    func add(_ step: RefreshProgress) {
        lock.withLock { kept.append(step) }
    }
}

// MARK: - The cache

let cacheFolder = "_photocase/cache"
let photoListFile = "_photocase/cache/photo-list.json"
let thumbnailsFolder = "_photocase/cache/thumbnails"

extension TestFolder {
    /// The files in the thumbnails' folder.
    var thumbnailFiles: Set<String> {
        contents.filter { $0.hasPrefix(thumbnailsFolder + "/") && !$0.hasSuffix("/") }
    }

    /// Every file of the cache, with its number and its modification time: a file that was written again, also with
    /// the same bytes, has another of the two.
    var cacheState: [String: [Int]] {
        var result: [String: [Int]] = [:]
        for path in contents where path.hasPrefix(cacheFolder + "/") && !path.hasSuffix("/") {
            var status = stat()
            guard stat(url.appendingPathComponent(path).path, &status) == 0 else { continue }
            result[path] = [Int(status.st_ino), status.st_mtimespec.tv_sec, status.st_mtimespec.tv_nsec]
        }
        return result
    }

    /// Every file of the library that is not in the cache, with its bytes.
    var filesOutsideCache: [String: Data] {
        allFiles.filter { !$0.key.hasPrefix(cacheFolder + "/") }
    }

    func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: url.appendingPathComponent(path))
    }
}

// MARK: - Times

/// The date and the time that a clock in the time zone of this device shows at a moment.
func onThisDevice(_ moment: Date) -> LocalTime {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone.current
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: moment)
    return LocalTime(
        year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0, hour: parts.hour ?? 0,
        minute: parts.minute ?? 0, second: parts.second ?? 0)
}

/// 2026-08-14 at a time, such as `local(23, 30, 5)`.
func local(_ hour: Int, _ minute: Int, _ second: Int) -> LocalTime {
    LocalTime(year: 2026, month: 8, day: 14, hour: hour, minute: minute, second: second)
}

extension TestFolder {
    /// Sets a file's modification time.
    func setModified(_ path: String, _ date: Date) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: date], ofItemAtPath: url.appendingPathComponent(path).path)
    }
}

// MARK: - Photos made by a test

enum TestColor: Equatable {
    case red, blue

    fileprivate var cgColor: CGColor {
        self == .red
            ? CGColor(srgbRed: 0.9, green: 0.1, blue: 0.1, alpha: 1)
            : CGColor(srgbRed: 0.1, green: 0.1, blue: 0.9, alpha: 1)
    }
}

/// What a photo file states about itself. Nil leaves a field out.
struct Stated {
    var orientation: Int?
    var original: String?
    var originalZone: String?
    var tiffDate: String?
    var maker: String?
    var model: String?
    /// The latitude and the longitude, each without a sign and with its letter.
    var place: (Double, String, Double, String)?

    fileprivate var properties: [CFString: Any] {
        var exif: [CFString: Any] = [:]
        exif[kCGImagePropertyExifDateTimeOriginal] = original
        exif[kCGImagePropertyExifOffsetTimeOriginal] = originalZone
        var tiff: [CFString: Any] = [:]
        tiff[kCGImagePropertyTIFFDateTime] = tiffDate
        tiff[kCGImagePropertyTIFFMake] = maker
        tiff[kCGImagePropertyTIFFModel] = model
        var result: [CFString: Any] = [:]
        // The system leaves a TIFF date out of a file that states nothing else of TIFF. 1 is upright, as without it.
        result[kCGImagePropertyOrientation] = orientation ?? (tiffDate == nil ? nil : 1)
        result[kCGImagePropertyExifDictionary] = exif.isEmpty ? nil : exif
        result[kCGImagePropertyTIFFDictionary] = tiff.isEmpty ? nil : tiff
        if let place {
            result[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: place.0, kCGImagePropertyGPSLatitudeRef: place.1,
                kCGImagePropertyGPSLongitude: place.2, kCGImagePropertyGPSLongitudeRef: place.3,
            ]
        }
        return result
    }
}

extension TestFolder {
    /// Writes a photo of one colour, in the format that the extension names, and returns its size in bytes.
    /// - Parameters:
    ///   - redCorner: Whether the top left quarter, as the file stores it, is red.
    ///   - frames: How many frames or pages the file has, each of the same colour.
    ///   - bytes: The size to fill the file up to, with bytes after the end of the photo that no reader looks at.
    @discardableResult
    func image(
        _ path: String, _ color: TestColor = .red, width: Int = 80, height: Int = 60, redCorner: Bool = false,
        frames: Int = 1, stating stated: Stated = Stated(), bytes: Int? = nil, modified: Date? = nil
    ) throws -> Int {
        let file = url.appendingPathComponent(path)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if redCorner {
            // The origin of a context is at the bottom left.
            context.setFillColor(TestColor.red.cgColor)
            context.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height - height / 2))
        }
        let picture = try #require(context.makeImage())

        let type = try #require(UTType(filenameExtension: file.pathExtension.lowercased()))
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, frames, nil))
        var properties = stated.properties
        if frames > 1 {
            properties[kCGImagePropertyGIFDictionary] = [kCGImagePropertyGIFDelayTime: 0.1]
            properties[kCGImagePropertyPNGDictionary] = [kCGImagePropertyAPNGDelayTime: 0.1]
        }
        for _ in 0..<frames {
            CGImageDestinationAddImage(destination, picture, properties as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        if let bytes {
            try #require(data.length <= bytes, "the photo is larger than the size to fill up to")
            data.increaseLength(by: bytes - data.length)
        }

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (data as Data).write(to: file)
        if let modified {
            try setModified(path, modified)
        }
        return data.length
    }
}

// MARK: - Thumbnails

/// What a thumbnail's file holds.
struct Thumbnail: Equatable {
    var isJPEG: Bool
    /// The size in pixels as the file stores it.
    var width: Int
    var height: Int
    /// The orientation that the file states. 1, upright, when it states none.
    var orientation: Int
    /// The colours in the middle of the four quarters, as the file stores them: top left, top right, bottom left,
    /// bottom right. Nil is a colour that is neither red nor blue.
    var quarters: [TestColor?]

    /// The colour of the whole thumbnail, or nil when it has more than one.
    var color: TestColor? {
        quarters.allSatisfy { $0 == quarters[0] } ? quarters[0] : nil
    }

    init?(_ file: URL?) {
        guard let file, let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        isJPEG = CGImageSourceGetType(source) as String? == UTType.jpeg.identifier
        width = image.width
        height = image.height
        orientation = properties?[kCGImagePropertyOrientation] as? Int ?? 1
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let (rowLength, width, height) = (context.bytesPerRow, image.width, image.height)
        // The first row in memory is the top one.
        func color(_ x: Int, _ y: Int) -> TestColor? {
            let pixel = pixels + y * rowLength + x * 4
            let (red, blue) = (Int(pixel[0]), Int(pixel[2]))
            return abs(red - blue) < 80 ? nil : red > blue ? .red : .blue
        }
        quarters = [
            color(width / 4, height / 4), color(width * 3 / 4, height / 4), color(width / 4, height * 3 / 4),
            color(width * 3 / 4, height * 3 / 4),
        ]
    }
}

// MARK: - Watching

/// Keeps what watching a library gives, for a test to wait for.
final class WatchLog: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [Result<WatchedRefresh, any Error>] = []
    private var ended = false
    private var task: Task<Void, Never>?

    init(_ library: Library, progress: (@Sendable (RefreshProgress) -> Void)? = nil) {
        let stream = library.watch(progress: progress)
        task = Task { [weak self] in
            for await result in stream {
                self?.add(result)
            }
            self?.end()
        }
    }

    deinit {
        task?.cancel()
    }

    /// Every refresh, in order.
    var results: [Result<WatchedRefresh, any Error>] {
        lock.withLock { kept }
    }

    /// The refreshes that did not fail.
    var refreshes: [WatchedRefresh] {
        results.compactMap { try? $0.get() }
    }

    /// Waits until the condition holds, and returns whether it does. The limit is far above what the core needs, so
    /// that a slow machine does not fail a test; a watch that has ended is not waited for.
    func wait(seconds: Double = 60, until condition: (WatchLog) -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline, !lock.withLock({ ended }) {
            if condition(self) { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return condition(self)
    }

    private func add(_ result: Result<WatchedRefresh, any Error>) {
        lock.withLock { kept.append(result) }
    }

    private func end() {
        lock.withLock { ended = true }
    }
}

/// Runs a shell script in a folder and waits for it. Changes to a watched library are made this way, since they have
/// to come from another program: what this program writes can be the core's own writes. `$1` and on are `arguments`.
func otherProgram(in folder: URL, _ script: String, _ arguments: [String] = []) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-ec", script, "sh"] + arguments
    process.currentDirectoryURL = folder
    try process.run()
    process.waitUntilExit()
    try #require(process.terminationStatus == 0, "the script failed: \(script)")
}
