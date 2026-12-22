import Foundation

// What an agent is shown of a library before it organizes it (`docs/specs/organize/spec.md`).

extension Library {
    /// Refreshes the library and lists a part of it, in the order of the paths.
    /// - Parameters:
    ///   - places: Gives the names of places. Without it, no item has one.
    ///   - cache: Where previews and names of places are kept: a folder of this device, outside every library.
    ///   - patience: How long to wait for the next file that the cloud drive was asked for.
    public mutating func list(
        _ part: LibraryPart, previews: PreviewChoice = .unrestricted, places: (any PlaceNames)? = nil,
        cache: URL, patience: Duration = .seconds(60)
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

/// Which items get a preview.
public enum PreviewChoice: Equatable, Sendable {
    case none
    /// Those that are not restricted.
    case unrestricted
    case all
}

/// An item of a library as an agent is shown it.
public struct ListedItem: Equatable, Sendable {
    public var item: PhotoItem
    /// The name of the place where the photo was taken, or nil.
    public var placeName: String?
    public var isRestricted: Bool
    /// Whether the main file is on this device.
    public var isDownloaded: Bool
    public var preview: Preview

    public init(item: PhotoItem, placeName: String? = nil, isRestricted: Bool, isDownloaded: Bool, preview: Preview) {
        self.item = item
        self.placeName = placeName
        self.isRestricted = isRestricted
        self.isDownloaded = isDownloaded
        self.preview = preview
    }
}

/// A small JPEG of a photo, or why there is none.
public enum Preview: Equatable, Sendable {
    case file(URL)
    /// Previews were not asked for.
    case notAskedFor
    /// The photo is restricted, and previews of such photos were not asked for.
    case restricted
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
