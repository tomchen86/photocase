import AVFoundation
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
    func refresh(
        as device: Device? = macBook, in drive: TestCloudDrive? = nil, at time: Date = Date()
    ) async throws -> Refreshed {
        var library = try library(as: device, in: drive)
        let report = try await library.refresh(at: time)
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
    private var kept: [(step: RefreshProgress, time: ContinuousClock.Instant)] = []

    var steps: [RefreshProgress] {
        lock.withLock { kept.map(\.step) }
    }

    /// When each of the steps was told.
    var times: [ContinuousClock.Instant] {
        lock.withLock { kept.map(\.time) }
    }

    func add(_ step: RefreshProgress) {
        lock.withLock { kept.append((step, .now)) }
    }
}

/// Keeps what a refresh gives before it ends.
final class EarlyLog: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [EarlyPhotos] = []

    func add(_ photos: EarlyPhotos) {
        lock.withLock { kept.append(photos) }
    }

    var isEmpty: Bool { lock.withLock { kept.isEmpty } }

    /// The libraries that came with a list of which nothing was read yet.
    var begun: [WatchedRefresh] {
        lock.withLock { kept }.compactMap { if case .begun(let library) = $0 { library } else { nil } }
    }

    /// Those that were up to date.
    var found: [WatchedRefresh] {
        lock.withLock { kept }.compactMap { if case .found(let library) = $0 { library } else { nil } }
    }

    /// The items that were read, one after another.
    var read: [PhotoItem] {
        lock.withLock { kept }.compactMap { if case .read(let item) = $0 { item } else { nil } }
    }

    /// Whether a list came first, then the first 100 items, or all where there are fewer, then the library that was up to
    /// date, and nothing else but items after it.
    var isInOrder: Bool {
        let kept = lock.withLock { kept }
        let first = min(100, begun.first?.report.list.items.count ?? 0)
        return kept.enumerated().allSatisfy { index, photos in
            switch photos {
            case .begun: index == 0
            case .found: index == first + 1
            case .read: index > 0 && index != first + 1
            }
        }
    }
}

// MARK: - The cache

let cacheFolder = "_photocase/cache"
let thumbnailsFolder = "_photocase/cache/thumbnails"
/// The photo list of another version of the app. No core has a format of this number.
let otherFormatList = "_photocase/cache/photo-list-9999.json"

extension TestFolder {
    /// The file with the photo list of the core that is tested. The number in its name is the core's own affair.
    func photoListFile(sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let lists = contents.filter {
            $0 != otherFormatList && $0.wholeMatch(of: /_photocase\/cache\/photo-list-[0-9]+\.json/) != nil
        }
        return try #require(
            lists.count == 1 ? lists.first : nil, "not one photo list in the cache: \(lists)",
            sourceLocation: sourceLocation)
    }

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

    func remove(_ path: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try require(path, sourceLocation: sourceLocation)
        try FileManager.default.removeItem(at: url.appendingPathComponent(path))
    }

    /// Copies a file with its modification time, as Finder would.
    func copy(_ path: String, to newPath: String) throws {
        let target = url.appendingPathComponent(newPath)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url.appendingPathComponent(path), to: target)
    }

    /// Lets nobody read a file, or lets everybody read it again.
    func setReadable(_ path: String, _ readable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: readable ? 0o644 : 0], ofItemAtPath: url.appendingPathComponent(path).path)
    }

    /// Lets nothing be written into a folder, such as its tag file, or lets it be again.
    func setWritable(_ path: String, _ writable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: writable ? 0o755 : 0o555], ofItemAtPath: url.appendingPathComponent(path).path)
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
    func setModified(_ path: String, _ date: Date, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try require(path, sourceLocation: sourceLocation)
        try FileManager.default.setAttributes(
            [.modificationDate: date], ofItemAtPath: url.appendingPathComponent(path).path)
    }
}

extension TestFolder {
    /// Fills an MP4 file up to a size with a box that no reader looks at, and sets its modification time.
    func fillUpVideo(_ path: String, to bytes: Int, modified: Date) throws {
        let file = url.appendingPathComponent(path)
        var data = try Data(contentsOf: file)
        let free = bytes - data.count
        try #require(free >= 8, "the video is larger than the size to fill up to")
        data.append(contentsOf: [24, 16, 8, 0].map { UInt8(free >> $0 & 255) })
        data.append(Data("free".utf8))
        data.append(Data(count: free - 8))
        try data.write(to: file)
        try setModified(path, modified)
    }
}

extension TestFolder {
    /// Makes an MP4 file state when it was created in 64 bits, which can say a year that 32 bits cannot. `utc.mp4` and
    /// `nodate.mp4` can take it: the header (`mvhd`) grows by 12 bytes, which come off the note at the end of the
    /// movie's box (`udta`), so that the pictures stay where the file says they are.
    func stateVideoCreated(_ path: String, secondsSince1904 seconds: UInt64) throws {
        func bytes(_ value: some FixedWidthInteger) -> Data {
            withUnsafeBytes(of: value.bigEndian) { Data($0) }
        }
        let file = url.appendingPathComponent(path)
        var data = try Data(contentsOf: file)
        // A box is its size in 4 bytes, its name in 4, and what it holds.
        let header = try #require(data.range(of: Data("mvhd".utf8))).lowerBound - 4
        let note = try #require(data.range(of: Data("udta".utf8))).lowerBound - 4
        let noteEnd = note + data[note..<note + 4].reduce(0) { $0 << 8 | Int($1) }
        try #require(header < note && data[header + 8] == 0, "not a header with times in 32 bits")
        try #require(noteEnd - note >= 20)

        data.replaceSubrange(
            note..<noteEnd,
            with: bytes(UInt32(noteEnd - note - 12)) + Data("free".utf8) + Data(count: noteEnd - note - 20))
        // The version and the flags, when it was created and changed, the time scale, and the duration.
        let (scale, duration) = (data[header + 20..<header + 24], data[header + 24..<header + 28])
        let grown =
            bytes(UInt32(120)) + Data("mvhd".utf8) + bytes(UInt32(1) << 24) + bytes(seconds) + bytes(seconds) + scale
            + bytes(UInt32(0)) + duration
        data.replaceSubrange(header..<header + 28, with: grown)
        try data.write(to: file)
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
    ///   - ownThumbnail: Whether the file carries a small thumbnail of itself, as a camera's does.
    ///   - bytes: The size to fill the file up to, with bytes after the end of the photo that no reader looks at. Without it,
    ///     each path has a size of its own.
    @discardableResult
    func image(
        _ path: String, _ color: TestColor = .red, width: Int = 80, height: Int = 60, redCorner: Bool = false,
        frames: Int = 1, ownThumbnail: Bool = false, stating stated: Stated = Stated(), bytes: Int? = nil,
        modified: Date? = nil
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
        if ownThumbnail {
            properties[kCGImageDestinationEmbedThumbnail] = true
        }
        for _ in 0..<frames {
            CGImageDestinationAddImage(destination, picture, properties as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        if let bytes {
            try #require(data.length <= bytes, "the photo is larger than the size to fill up to")
            data.increaseLength(by: bytes - data.length)
        } else {
            // Two photos of one size that are written within two seconds look like each other to the core (PHOTOLIST-39.2).
            data.increaseLength(by: path.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 997 })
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
    /// Red, green, and blue in the middle of the four quarters, as the file stores them: top left, top right, bottom
    /// left, bottom right.
    var samples: [[Int]]

    /// The same four as colours. Nil is a colour that is neither red nor blue.
    var quarters: [TestColor?] {
        samples.map { abs($0[0] - $0[2]) < 80 ? nil : $0[0] > $0[2] ? .red : .blue }
    }

    /// The colour of the whole thumbnail, or nil when it has more than one.
    var color: TestColor? {
        quarters.allSatisfy { $0 == quarters[0] } ? quarters[0] : nil
    }

    init?(_ file: URL?) {
        guard let file, let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let samples = colorSamples(of: image)
        else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        isJPEG = CGImageSourceGetType(source) as String? == UTType.jpeg.identifier
        width = image.width
        height = image.height
        orientation = properties?[kCGImagePropertyOrientation] as? Int ?? 1
        self.samples = samples
    }

    /// Whether the thumbnail shows what a picture shows, but for what making a JPEG file changes.
    func shows(_ picture: [[Int]]) -> Bool {
        zip(samples.joined(), picture.joined()).allSatisfy { abs($0 - $1) < 40 }
    }
}

/// Red, green, and blue in the middle of the four quarters of a picture, in the order of `Thumbnail.samples`.
func colorSamples(of image: CGImage) -> [[Int]]? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    // The first row in memory is the top one.
    return [(1, 1), (3, 1), (1, 3), (3, 3)].map { x, y in
        let pixel = pixels + image.height * y / 4 * context.bytesPerRow + image.width * x / 4 * 4
        return (0..<3).map { Int(pixel[$0]) }
    }
}

extension TestFolder {
    /// What the first frame of a video shows when the system plays it.
    func firstFrame(_ path: String) async throws -> [[Int]] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url.appendingPathComponent(path)))
        generator.appliesPreferredTrackTransform = true
        return try #require(colorSamples(of: try await generator.image(at: .zero).image))
    }
}

// MARK: - Watching

/// Keeps what watching a library gives, for a test to wait for.
final class WatchLog: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [Result<WatchedRefresh, any Error>] = []
    private var ended = false
    private var task: Task<Void, Never>?

    init(
        _ library: Library, progress: (@Sendable (RefreshProgress) -> Void)? = nil,
        early: (@Sendable (EarlyPhotos) -> Void)? = nil
    ) {
        let stream = library.watch(progress: progress, early: early)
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

    /// Waits until the condition holds, and returns whether it does. The limit is far above what the core needs, and
    /// counts turns, not the time, so that a machine that stands still does not fail a test: all tests start at once, and
    /// a refresh gets its turn only after those that were there before it. A watch that has ended is not waited for.
    func wait(seconds: Double = 300, until condition: (WatchLog) -> Bool) async throws -> Bool {
        try await turns(seconds: seconds, until: condition) != nil
    }

    /// How many turns of 50 milliseconds went by until the condition held, or nil where it never did: 100 of them are
    /// five seconds, and longer on a machine that has too much to do, where the core waits for its turn just as long.
    func turns(seconds: Double = 300, until condition: (WatchLog) -> Bool) async throws -> Int? {
        let limit = Int(seconds * 20)
        for turn in 0..<limit where !lock.withLock({ ended }) {
            if condition(self) { return turn }
            try await Task.sleep(for: .milliseconds(50))
        }
        return condition(self) ? limit : nil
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
