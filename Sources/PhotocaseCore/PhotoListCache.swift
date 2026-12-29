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

/// What the last refreshes gave (Purpose of `docs/specs/photo-list/spec.md`).
struct LastPhotoLists {
    /// What the list in the cache holds. Nil where there is none that may be read, and where that is not known.
    fileprivate(set) var inCache: Data?
    /// Whether the cache has a list that this device does not know, and that the drive cannot fetch, so that the core goes by
    /// its own (PHOTOLIST-32.3).
    fileprivate(set) var lacksListOfCache = false
    /// The list that the core goes by, and what holds it. Nil when there is none, or a damaged one.
    fileprivate(set) var last: StoredPhotoList?
    fileprivate(set) var data: Data?
    fileprivate var ownData: Data?
    /// The tags that the library restricts.
    fileprivate var restricted: [TagPath] = []
    /// The one that the last refresh on this device gave, where that is another one.
    var own: StoredPhotoList? {
        ownData.flatMap { try? StoredPhotoList(data: $0) }.map { $0.withoutPrototype(restricted) ?? $0 }
    }

    /// Goes by the list in `data`, but for what that has of the prototype's folder. Returns whether it is one.
    @discardableResult fileprivate mutating func take(_ data: Data?) -> Bool {
        (self.data, last) = (data, data.flatMap { try? StoredPhotoList(data: $0) })
        if let shorter = last?.withoutPrototype(restricted) { (self.data, last) = (try? shorter.data(), shorter) }
        return last != nil
    }
}

extension StoredPhotoList {
    /// This list without the photos in the folder of the prototype, which a version of the app from before listed, or nil
    /// where it has none (LIBRARY-43.1). What looks like a private one of them goes on doing so.
    fileprivate func withoutPrototype(_ restricted: [TagPath]) -> StoredPhotoList? {
        let left = allFolders.filter { Library.isOfPrototype($0.path) }
        if left.isEmpty { return nil }
        let restricted = TagSet(restricted + (self.restricted ?? []).map { TagPath($0) })
        var list = self
        list.folders.removeAll { Library.isOfPrototype($0.path) }
        list.unlisted?.removeAll { Library.isOfPrototype($0.path) }
        if list.unlisted?.isEmpty == true { list.unlisted = nil }
        let looks = left.flatMap { folder in
            let mains = Dictionary(uniqueKeysWithValues: folder.items.map { ($0.main, $0.record?.tags) })
            return folder.files.compactMap { file -> Look? in
                let tags = (mains[file.name] ?? file.tags)?.filter { restricted.covers(TagPath($0)) } ?? []
                let place = PhotoPath(folder: folder.path, filename: file.name)
                return tags.isEmpty ? nil : Look(photo: place.path, tags: tags, stamps: [file.stamp])
            }
        }
        if !looks.isEmpty { list.looks = (list.looks ?? []) + looks }
        return list
    }

    /// The looks of private photos in the folder of the prototype that only the list before this one tells of.
    func looksOfPrototype(besides looks: [Look]) -> [Look] {
        let known = Set(looks.map(\.photo))
        return (self.looks ?? []).filter { Library.isOfPrototype($0.photo) && !known.contains($0.photo) }
    }
}

extension Library {
    /// Whether some device has given the cache a photo list, also where that is not downloaded or cannot be read.
    package var hasPhotoList: Bool { isThere(folder.appendingPathComponent(PhotoListCache.list)) != false }

    /// The last photo list is that of the cache, or, as long as this is the one that the last refresh on this device could not
    /// replace (PHOTOLIST-32.3), the one that this refresh gave. That one also stands in for a list that cannot be fetched and
    /// is not known, but not with `needsListOfCache`, which throws `notDownloaded` then, as this does where there is no such one.
    func lastPhotoLists(needsListOfCache: Bool = false) throws -> LastPhotoLists {
        var lists = LastPhotoLists(restricted: rules.restrictedTags)
        do {
            lists.inCache = try photoListData()
        } catch LibraryError.notDownloaded(let file, let error) {
            guard !needsListOfCache, let own = listOfLastRefresh(besides: nil)?.list,
                lists.take(own)
            else { throw LibraryError.notDownloaded(file: file, error: error) }
            lists.lacksListOfCache = true
            return lists
        }
        let own = listOfLastRefresh(besides: lists.inCache)
        if let own, own.isLater, lists.take(own.list) { return lists }
        lists.take(lists.inCache)
        lists.ownData = own?.list
        return lists
    }

    /// The list in the cache as the file holds it, or nil when there is none that may be read. Fetches a list that is not
    /// downloaded, unless this device remembers it, and throws `notDownloaded` when that fails: taken as missing, a poorer
    /// one would replace it on every device.
    private func photoListData() throws -> Data? {
        let file = PhotoListCache.list
        let url = try metadataURL(file)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let wasDownloaded = cloudDrive.isDownloaded(url)
        do {
            return try readMetadata(file, at: url)
        } catch {
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            guard wasDownloaded, cloudDrive.isDownloaded(url) else { throw LibraryError.notDownloaded(file: file) }
            // It is here, and nobody may read it: no better than a damaged one.
            if case LibraryError.unreadable = error { return nil }
            throw error
        }
    }

    /// The list that the last refresh on this device gave, or nil where that is the one that the cache holds, or where the
    /// cache is gone, and with it all that was known (PHOTOLIST-37.3).
    private func listOfLastRefresh(besides inCache: Data?) -> (list: Data, isLater: Bool)? {
        guard isThere(folder.appendingPathComponent(PhotoListCache.folder)) == true,
            let own = remembered?.listOfLastRefresh(besides: inCache), own.list != inCache
        else { return nil }
        return own
    }

    /// Replaces the list in the cache, but not one that only this device remembers, and that the drive cannot fetch
    /// (PHOTOLIST-32.3). Returns whether it did.
    func write(photoList data: Data) throws -> Bool {
        do {
            try fetch([PhotoListCache.list])
        } catch LibraryError.notDownloaded {
            return false
        }
        try write(to: PhotoListCache.list) { try data.write(to: $0, options: .atomic) }
        return true
    }
}

/// The thumbnails that the cache held when a refresh began.
///
/// A thumbnail's name states which file it was made from: the file's path, its size, and its modification time. So a
/// thumbnail is right or wrong by itself, whatever the photo list says. The name is the same for every format of the
/// list; another one would make two versions of the app remove each other's thumbnails.
struct Thumbnails: Sendable {
    private let library: Library
    private let folder: URL
    private let names: Set<String>
    private let isSharedWithAnotherFormat: Bool

    init(in library: Library) throws {
        self.library = library
        folder = try library.metadataURL(PhotoListCache.thumbnails)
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

    static func name(of photo: PhotoPath, _ stamp: FileStamp) -> String {
        "\(photo.path.digest)_\(stamp.size)_\(stamp.modified).jpg"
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
        guard files.allSatisfy(library.cloudDrive.isDownloaded), let first = try? Data(contentsOf: files[0]) else {
            return false
        }
        return files.dropFirst().allSatisfy { first == (try? Data(contentsOf: $0)) }
    }

    func write(_ jpeg: Data, of photo: PhotoPath, _ stamp: FileStamp) throws {
        try write(photo, stamp) { try jpeg.write(to: $0, options: .atomic) }
    }

    private func write(_ photo: PhotoPath, _ stamp: FileStamp, _ write: (URL) throws -> Void) throws {
        let file = "\(PhotoListCache.thumbnails)/\(Self.name(of: photo, stamp))"
        try library.write(to: file, isCoordinated: false, write)
    }

    /// Gives a file the thumbnail it had where it was before. Returns whether it has one now. Renaming needs no
    /// download; a copy is made only of a thumbnail that is here.
    func bring(to photo: PhotoPath, _ stamp: FileStamp, from origin: KnownFiles.Origin?) -> Bool {
        guard let origin, has(origin.photo, stamp) else { return false }
        let source = file(Self.name(of: origin.photo, stamp))
        // Another version of the app, or the tool, can be doing the same: then this fails, and the file is there.
        if origin.isGone, !origin.isShared || !library.cloudDrive.isDownloaded(source) {
            try? write(photo, stamp) { try FileManager.default.moveItem(at: source, to: $0) }
        } else if library.cloudDrive.isDownloaded(source) {
            try? write(photo, stamp) { try FileManager.default.copyItem(at: source, to: $0) }
        }
        return FileManager.default.fileExists(atPath: file(Self.name(of: photo, stamp)).path)
    }

    /// Removes what no list can need. `mains` are the thumbnails of this list's main files, and `all` those of every
    /// file the library has, which a list of another format can still name. What cannot be removed now, a later
    /// refresh removes.
    func clean(keeping mains: Set<String>, all: () -> Set<String>) {
        var unneeded = names.subtracting(mains)
        if isSharedWithAnotherFormat {
            // What does not look like a thumbnail of this core can be one of the other's.
            unneeded = unneeded.filter { $0.wholeMatch(of: /[0-9a-f]{32}_[0-9]+_-?[0-9]+\.jpg/) != nil }
            if !unneeded.isEmpty { unneeded.subtract(all()) }
        }
        for name in unneeded { try? FileManager.default.removeItem(at: file(name)) }
    }
}

extension CloudDrive {
    /// Removes the other versions of the photo list. Nothing in them is worth taking, and what cannot be removed
    /// now, a later refresh removes.
    func removeOtherVersions(of file: URL) {
        guard let versions = try? otherVersions(of: file), !versions.isEmpty else { return }
        try? remove(versions, of: file)
    }
}
