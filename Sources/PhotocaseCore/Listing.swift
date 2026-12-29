import Foundation

// What an agent is shown of a library before it organizes it (`docs/specs/organize/spec.md`).

extension Library {
    /// Refreshes the library and lists a part of it, in the order of the paths.
    /// - Parameters:
    ///   - previews: Whether to make a preview of each item, for which its main file is fetched.
    ///   - places: Gives the names of places. Without it, no item has one.
    ///   - cache: Where previews and names of places are kept: a folder of this device, outside every library.
    ///   - patience: How long to wait for the next file that the cloud drive was asked for.
    public mutating func list(
        _ part: LibraryPart, restricted: RestrictedPhotos = .placesOnly, previews: Bool = true,
        places: (any PlaceNames)? = nil, cache: URL, patience: Duration = .seconds(60)
    ) async throws -> [ListedItem] {
        try await list(
            part, first: nil, restricted: restricted, previews: previews, places: places, cache: cache,
            patience: patience
        ).items
    }

    /// Lists as `list(_:restricted:previews:places:cache:patience:)` does, but only the first `count` items, and says how
    /// many more there are.
    public mutating func list(
        _ part: LibraryPart, first count: Int?, restricted: RestrictedPhotos = .placesOnly, previews: Bool = true,
        places: (any PlaceNames)? = nil, cache: URL, patience: Duration = .seconds(60)
    ) async throws -> Listing {
        var asked = Set<PhotoPath>()
        while true {
            let (report, records, _) = try await refreshed()
            let found = try items(of: report.list, in: part)
            let shown = found.prefix(count ?? found.count)
            let filesOfPrivateRecords = records.filesOfPrivateRecords
            let hidden = Set(
                shown.filter { item in
                    item.isHidden(by: rules.restrictedTags)
                        || item.files.contains {
                            filesOfPrivateRecords.contains(PhotoPath(folder: item.photo.folder, filename: $0))
                        }
                }.map(\.photo))
            /// Those of which more is said than where they are.
            let told = shown.filter { restricted == .everything || !hidden.contains($0.photo) }

            if previews {
                let missing = told.map(\.photo).filter { !isDownloaded($0) && asked.insert($0).inserted }
                // A file that arrived can say that it is private, and what comes with it can be another photo.
                if try await fetch(missing, patience: patience) { continue }
            }
            let downloaded = Set(shown.map(\.photo).filter(isDownloaded))
            let pictures = previews ? try await makePreviews(of: told, in: cache) : [:]
            let names = try await names(of: told, by: places, in: cache)
            let details = Dictionary(
                uniqueKeysWithValues: told.map { item in
                    let preview = pictures[item.photo] ?? .notAskedFor
                    return (item.photo, ListedDetails(item: item, placeName: names[item.photo], preview: preview))
                })
            let items = shown.map { item in
                ListedItem(
                    photo: item.photo, isRestricted: hidden.contains(item.photo),
                    isDownloaded: downloaded.contains(item.photo), details: details[item.photo])
            }
            return Listing(items: items, more: found.count - shown.count, sets: report.list.sets.inOrder)
        }
    }

    /// The items of a part of the library, in the order of their paths. Throws where the library has nothing at a path.
    func items(of list: PhotoList, in part: LibraryPart) throws -> [PhotoItem] {
        func items(at path: String) throws -> [PhotoItem] {
            if path.isEmpty { return list.items }
            let found = list.items.filter { item in
                item.photo.folder == path || item.photo.folder.hasPrefix(path + "/") || item.photo.path == path
            }
            guard try !found.isEmpty || PhotoPath.isFolder(path) && hasFolder(path) else {
                throw LibraryPathError.nothingThere(path)
            }
            return found
        }
        let found =
            switch part {
            case .unfiled: list.unfiled
            case .untagged(let folder): try items(at: folder).filter(\.isUntagged)
            case .path(let path): try items(at: path)
            }
        return found.inOrder(of: \.photo.path)
    }

    private func isDownloaded(_ photo: PhotoPath) -> Bool { cloudDrive.isDownloaded(url(of: photo)) }

    func url(of photo: PhotoPath) -> URL { folder.appendingPathComponent(photo.path, isDirectory: false) }

    /// Asks the drive for files, and waits until each has arrived, or until none has for so long. Returns whether one has.
    private func fetch(_ photos: [PhotoPath], patience: Duration) async throws -> Bool {
        var waiting = photos.filter { (try? cloudDrive.download(url(of: $0))) != nil }
        var hasArrived = false
        var last = ContinuousClock.now
        while true {
            let left = waiting.filter { !isDownloaded($0) }
            if left.count < waiting.count { (hasArrived, last) = (true, .now) }
            waiting = left
            guard !waiting.isEmpty, last.duration(to: .now) < patience else { return hasArrived }
            try await Task.sleep(for: min(patience / 10, .milliseconds(250)))
        }
    }
}

/// Which items of a library to list. Paths are written from the library's folder.
public enum LibraryPart: Equatable, Sendable {
    case unfiled
    /// The items without tags in a folder, at any depth. Empty for the whole library.
    case untagged(in: String)
    /// Everything in a folder, at any depth, or the one item with this main file.
    case path(String)
}

/// How much is said of a library's restricted photos, and what a plan can do to them.
public enum RestrictedPhotos: Equatable, Sendable {
    /// Only where each one is, and where its files go. A plan can move and rename it, and give it no value.
    case placesOnly
    /// As much as of any other photo. Only the user can say so.
    case everything
}

/// The start of a part of a library, or all of it.
public struct Listing: Equatable, Sendable {
    public var items: [ListedItem]
    /// How many more items the part has.
    public var more: Int
    /// The folders of the whole library that are sets, in the order of their paths.
    public var sets: [String]

    public init(items: [ListedItem] = [], more: Int = 0, sets: [String] = []) {
        self.items = items
        self.more = more
        self.sets = sets
    }
}

/// An item of a library as an agent is shown it.
public struct ListedItem: Equatable, Sendable {
    /// The main file.
    public var photo: PhotoPath
    public var isRestricted: Bool
    /// Whether the main file is on this device.
    public var isDownloaded: Bool
    /// Everything else, or nil where the item is restricted and only its place is said.
    public var details: ListedDetails?

    public init(photo: PhotoPath, isRestricted: Bool, isDownloaded: Bool, details: ListedDetails? = nil) {
        self.photo = photo
        self.isRestricted = isRestricted
        self.isDownloaded = isDownloaded
        self.details = details
    }
}

/// What is said of an item beside its place.
public struct ListedDetails: Equatable, Sendable {
    public var item: PhotoItem
    /// The name of the place where the photo was taken, or nil.
    public var placeName: String?
    public var preview: Preview

    public init(item: PhotoItem, placeName: String? = nil, preview: Preview) {
        self.item = item
        self.placeName = placeName
        self.preview = preview
    }
}

/// A small JPEG of a photo, or why there is none.
public enum Preview: Equatable, Sendable {
    case file(URL)
    /// Previews were not asked for.
    case notAskedFor
    case notDownloaded
    /// The system cannot open the file.
    case cannotOpen
}

/// Gives names to places. The tool asks Apple's maps service, and the tests stand in for it.
public protocol PlaceNames: Sendable {
    /// The name of a place in Traditional Chinese, or nil where the service knows none. Throws where the service
    /// cannot be reached.
    func name(of place: Coordinates) async throws -> String?
}

/// Why the core could not do what it was asked with a path.
public enum LibraryPathError: Error, Equatable, Sendable {
    /// The library has no folder and no item at this path.
    case nothingThere(String)
}

extension CloudDrive {
    public func download(_ file: URL) throws {}
}
