import CryptoKit
import Foundation

// What a listing keeps in a folder of this device, outside every library: previews, and the names of places.

extension Library {
    /// The previews of some items, right after a refresh, made where the cache does not have them yet.
    func makePreviews(of items: [PhotoItem], in cache: URL) async throws -> [PhotoPath: Preview] {
        let previews = try Previews(of: self, in: cache)
        var made: [PhotoPath: Preview] = [:]
        try await withThrowingTaskGroup(of: (PhotoPath, Preview).self) { group in
            var waiting = items.makeIterator()
            func start(_ item: PhotoItem) { group.addTask { (item.photo, try await previews.preview(of: item)) } }
            for _ in 0..<filesReadAtOnce { waiting.next().map(start) }
            while let (photo, preview) = try await group.next() {
                made[photo] = preview
                waiting.next().map(start)
            }
        }
        return made
    }

    /// The names of the places where some items were taken. Asks for one after another, and for none after one that it did
    /// not get.
    func names(of items: [PhotoItem], by service: (any PlaceNames)?, in cache: URL) async throws -> [PhotoPath: String]
    {
        guard let service else { return [:] }
        var known = KnownPlaces(in: cache)
        var names: [PhotoPath: String] = [:]
        for item in items {
            if let place = item.place { names[item.photo] = try await known.name(of: place, by: service) }
        }
        return names
    }
}

/// The previews of one library. A preview's name states which file it was made from, as that of a thumbnail does.
private struct Previews: Sendable {
    /// The longer side of a preview in pixels, where the photo is not smaller.
    private static let length = 768

    private let library: Library
    private let folder: URL

    init(of library: Library, in cache: URL) throws {
        self.library = library
        // Another library can come to the same path later.
        let path = library.folder.resolvingSymlinksInPath().path
        var info = stat()
        guard stat(path, &info) == 0 else {
            throw CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: library.folder.path])
        }
        let born = info.st_birthtimespec
        let id = SHA256.hash(data: Data("\(info.st_ino) \(born.tv_sec) \(born.tv_nsec) \(path)".utf8))
        folder = cache.appendingPathComponent("previews", isDirectory: true)
            .appendingPathComponent(id.prefix(16).map { String(format: "%02x", $0) }.joined(), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func preview(of item: PhotoItem) async throws -> Preview {
        let photo = library.url(of: item.photo)
        guard library.cloudDrive.isDownloaded(photo) else { return .notDownloaded }
        // The refresh has made a thumbnail of every file here of which this device can make a picture.
        guard let stamp = item.state.stamp, library.thumbnail(of: item) != nil else { return .cannotOpen }
        let file = folder.appendingPathComponent(Thumbnails.name(of: item.photo, stamp), isDirectory: false)
        if FileManager.default.fileExists(atPath: file.path) { return .file(file) }
        let openable = OpenableFile(url: photo, cloudDrive: library.cloudDrive)
        let picture =
            item.kind == .video
            ? try await VideoFile.picture(of: openable, length: Self.length)
            : try await PhotoFile.picture(of: openable, length: Self.length)
        // Another photo can have come to this path since the refresh.
        guard case .jpeg(let data) = picture, FileStamp(of: photo) == stamp else {
            return library.cloudDrive.isDownloaded(photo) ? .cannotOpen : .notDownloaded
        }
        try data.write(to: file, options: .atomic)
        return .file(file)
    }
}

/// The names that the maps service has given on this device, by the coordinates that it was asked for. One that is nil was
/// asked for too: the service knows none.
private struct KnownPlaces {
    private let file: URL
    private var names: [String: String?]
    private var hasFailed = false

    init(in cache: URL) {
        file = cache.appendingPathComponent("places.json", isDirectory: false)
        names = (try? JSONDecoder().decode([String: String?].self, from: Data(contentsOf: file))) ?? [:]
    }

    mutating func name(of place: Coordinates, by service: any PlaceNames) async throws -> String? {
        // Adding 0 makes 0 of -0.
        func rounded(_ degrees: Double) -> Double { (degrees * 1000).rounded() / 1000 + 0 }
        let near = Coordinates(latitude: rounded(place.latitude), longitude: rounded(place.longitude))
        let key = "\(near.latitude),\(near.longitude)"
        if let known = names[key] { return known }
        guard !hasFailed else { return nil }
        do {
            names[key] = .some(try await service.name(of: near))
        } catch {
            try Task.checkCancellation()
            hasFailed = true
            return nil
        }
        // At once, so that a listing that is broken off has not asked for nothing.
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(names).write(to: file, options: .atomic)
        return names[key] ?? nil
    }
}
