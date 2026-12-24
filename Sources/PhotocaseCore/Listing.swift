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
        []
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
