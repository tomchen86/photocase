import CryptoKit
import Foundation

/// Where the library keeps the photo list and the thumbnails (ADR-0010). Everything in the folder can be built again.
enum PhotoListCache {
    static let folder = "\(Library.ownFolder)/cache"
    static let list = listFile(format: String(StoredPhotoList.format))
    static let thumbnails = "\(folder)/thumbnails"

    private static func listFile(format: String) -> String {
        "\(folder)/photo-list-\(format).json"
    }

    /// Whether a file in the cache's folder is a photo list that another version of the core keeps.
    static func isListOfAnotherFormat(_ name: String) -> Bool {
        guard let number = name.wholeMatch(of: /photo-list-([0-9]+)\.json/)?.output.1 else { return false }
        return listFile(format: String(number)) != list
    }
}

extension Library {
    /// The list in the cache, or nil when there is none, or a damaged one. Fetches a list that is not downloaded, and
    /// throws `notDownloaded` when that fails: taken as missing, a poorer one would replace it on every device.
    func storedPhotoList() throws -> StoredPhotoList? {
        let file = PhotoListCache.list
        let url = try metadataURL(file)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let wasDownloaded = cloudDrive.isDownloaded(url)
        let data: Data
        do {
            data = try readMetadata(file, at: url)
        } catch {
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            guard wasDownloaded, cloudDrive.isDownloaded(url) else { throw LibraryError.notDownloaded(file: file) }
            // It is here, and nobody may read it: no better than a damaged one.
            if case LibraryError.unreadable = error { return nil }
            throw error
        }
        return try? StoredPhotoList(data: data)
    }

    func write(_ list: StoredPhotoList) throws {
        let data = try list.data()
        let url = try metadataURL(PhotoListCache.list)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(to: url) { try data.write(to: $0, options: .atomic) }
    }
}

/// The thumbnails that the cache held when a refresh began.
///
/// A thumbnail's name states which file it was made from: the file's path, its size, and its modification time. So a
/// thumbnail is right or wrong by itself, whatever the photo list says. The name is the same for every format of the
/// list; another one would make two versions of the app remove each other's thumbnails.
struct Thumbnails: Sendable {
    private let folder: URL
    private let cloudDrive: any CloudDrive
    private let names: Set<String>
    private let isSharedWithAnotherFormat: Bool

    init(in library: Library) throws {
        folder = try library.metadataURL(PhotoListCache.thumbnails)
        cloudDrive = library.cloudDrive
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) {
            let files = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
            names = Set(
                files.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
                    .map(\.lastPathComponent).filter { !$0.hasPrefix(".") })
        } else {
            names = []
        }
        let cache = try library.metadataURL(PhotoListCache.folder)
        isSharedWithAnotherFormat =
            try manager.fileExists(atPath: cache.path)
            && manager.contentsOfDirectory(atPath: cache.path).contains(where: PhotoListCache.isListOfAnotherFormat)
    }

    /// Paths that differ only in how a letter with an accent is written are the same path.
    static func name(of photo: PhotoPath, _ stamp: FileStamp) -> String {
        let hash = SHA256.hash(data: Data(photo.path.precomposedStringWithCanonicalMapping.utf8))
        let digits = hash.prefix(16).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
        return "\(digits)_\(stamp.size)_\(stamp.modified).jpg"
    }

    private func file(_ name: String) -> URL {
        folder.appendingPathComponent(name, isDirectory: false)
    }

    /// Whether the cache has the thumbnail, downloaded or not.
    func has(_ photo: PhotoPath, _ stamp: FileStamp) -> Bool {
        names.contains(Self.name(of: photo, stamp))
    }

    /// Whether files with one stamp all have the same thumbnail, or none has one. False where that cannot be told
    /// without fetching one of them.
    func areSame(_ photos: [PhotoPath], _ stamp: FileStamp) -> Bool {
        guard photos.count > 1 else { return true }
        let files = photos.map { Self.name(of: $0, stamp) }.filter(names.contains).map(file)
        guard files.count == photos.count else { return files.isEmpty }
        guard files.allSatisfy(cloudDrive.isDownloaded), let first = try? Data(contentsOf: files[0]) else {
            return false
        }
        return files.dropFirst().allSatisfy { first == (try? Data(contentsOf: $0)) }
    }

    func write(_ jpeg: Data, of photo: PhotoPath, _ stamp: FileStamp) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try jpeg.write(to: file(Self.name(of: photo, stamp)), options: .atomic)
    }

    /// Gives a file the thumbnail it had where it was before. Returns whether it has one now. Renaming needs no
    /// download; a copy is made only of a thumbnail that is here.
    func bring(to photo: PhotoPath, _ stamp: FileStamp, from origin: KnownFiles.Origin?) -> Bool {
        guard let origin, has(origin.photo, stamp) else { return false }
        let source = file(Self.name(of: origin.photo, stamp))
        let target = file(Self.name(of: photo, stamp))
        // Another version of the app, or the tool, can be doing the same: then this fails, and the file is there.
        if origin.isGone, !origin.isShared || !cloudDrive.isDownloaded(source) {
            try? FileManager.default.moveItem(at: source, to: target)
        } else if cloudDrive.isDownloaded(source) {
            try? FileManager.default.copyItem(at: source, to: target)
        }
        return FileManager.default.fileExists(atPath: target.path)
    }

    /// Removes what no list can need. `mains` are the thumbnails of this list's main files, and `all` those of every
    /// file the library has, which a list of another format can still name. What cannot be removed now, a later
    /// refresh removes. What this core did not name stays: it can be a picture that a person put there, or a thumbnail
    /// of another format. A cloud drive adds something before the ending when it keeps a second copy.
    func clean(keeping mains: Set<String>, all: () -> Set<String>) {
        var unneeded = names.subtracting(mains)
            .filter { $0.wholeMatch(of: /[0-9a-f]{32}_[0-9]+_-?[0-9]+([ (].*)?\.jpg/) != nil }
        if isSharedWithAnotherFormat, !unneeded.isEmpty { unneeded.subtract(all()) }
        for name in unneeded { try? FileManager.default.removeItem(at: file(name)) }
    }

    /// Removes the other versions that a cloud drive keeps of these thumbnails. Asking is slow for tens of thousands
    /// of files one after another.
    func removeOtherVersions(of mains: Set<String>) async {
        let kept = Array(names.intersection(mains))
        await withTaskGroup(of: Void.self) { group in
            for start in stride(from: 0, to: kept.count, by: 500) {
                group.addTask {
                    for name in kept[start..<min(start + 500, kept.count)] {
                        cloudDrive.removeOtherVersions(of: file(name))
                    }
                }
            }
        }
    }
}

extension CloudDrive {
    /// Removes the other versions of a file of the cache. Nothing in them is worth taking, and what cannot be removed
    /// now, a later refresh removes.
    func removeOtherVersions(of file: URL) {
        guard let versions = try? otherVersions(of: file), !versions.isEmpty else { return }
        try? remove(versions, of: file)
    }
}
