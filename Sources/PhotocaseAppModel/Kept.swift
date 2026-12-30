import Foundation
import PhotocaseCore

/// What the app keeps on the device (BROWSE-3.10), beside the identifier and the copies of the libraries' small files that
/// the core keeps there. Nothing of what a library holds is in it.
struct Kept: Codable, Equatable, Sendable {
    /// The one that was opened last comes first.
    var libraries: [KeptLibrary] = []
    /// That of a Mac and an iPad at first.
    var size = 2
    var isSquare = true
    var withSubfolders = true
    var hidesRestricted = false
    /// `SidebarSection.Kind`, and the words of `Look.Folded`.
    var folded: Set<String> = []
    /// Nil in what a version of the app kept that had no row of capsules yet: a file that lacks one of the others cannot be
    /// read.
    var hidesFilterBar: Bool?
    /// Off also where an earlier version wrote the file.
    var playsAnimated: Bool?
    /// Whether videos stop at their end, and how many seconds a person goes back and on in them (VIEWER-42.1). Nil in what an
    /// earlier version wrote.
    var stopsVideos: Bool?
    var skip: Int?
    /// How many photos had a change that was not saved (EDITING-12.1). Nil for none, and in such a file too.
    var unsaved: Int?

    /// Where the libraries are, or were when their folders were found last.
    var paths: Set<String> { Set(libraries.compactMap(\.path)) }

    private static func file(in folder: URL) -> URL {
        folder.appendingPathComponent("app.json", isDirectory: false)
    }

    static func read(in folder: URL, on device: Surroundings.Device = .mac) -> Kept {
        let file = file(in: folder)
        var first = Kept()
        // Three columns while it is held upright, as in Apple Photos.
        if device == .iPhone { first.size = 3 }
        guard FileManager.default.fileExists(atPath: file.path) else { return first }
        do {
            var kept = try JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))
            kept.size = min(max(kept.size, 0), GridSizes.largest)
            if let skip = kept.skip, !AppModel.skipChoices.contains(skip) { kept.skip = nil }
            return kept
        } catch {
            // The next change writes over the file, so what it held stays beside it.
            try? Data(contentsOf: file).write(to: folder.appendingPathComponent("app-unreadable.json"))
            // Nobody knows whether the person hid the restricted photos, so they are hidden.
            first.hidesRestricted = true
            return first
        }
    }

    func write(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.file(in: folder), options: .atomic)
    }
}

struct KeptLibrary: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    /// What finds the folder again (`FolderAccess`).
    var access: Data
    /// The name of the folder.
    var name: String
    /// That of the one above it.
    var above = ""
    var isMissing = false
    /// Where the folder was found last: only to delete what the core keeps of the library there (BROWSE-42.1). Nil where it
    /// was not found yet, also in what an earlier version wrote, which kept nothing.
    var path: String?
    private var sortedBy = PhotoOrder.Key.taken.rawValue
    private var isAscending = false
    /// Nil until a person has turned `疊起套圖` off once, also in what an earlier version wrote, which had no stacks.
    var stacksSets: Bool?
    /// Nil until a person has sorted the folders once, also in what an earlier version wrote, which had one order for them.
    private var foldersSortedBy: String?
    private var areFoldersAscending: Bool?

    init(access: Data, name: String) {
        (self.access, self.name) = (access, name)
    }

    var order: PhotoOrder {
        get { PhotoOrder(PhotoOrder.Key(rawValue: sortedBy) ?? .taken, ascending: isAscending) }
        set { (sortedBy, isAscending) = (newValue.key.rawValue, newValue.ascending) }
    }

    var folderOrder: FolderOrder {
        get {
            // Of an order that only a later version knows, its direction says nothing here.
            guard let key = foldersSortedBy.flatMap(FolderOrder.Key.init), let areFoldersAscending else {
                return .first
            }
            return FolderOrder(key, ascending: areFoldersAscending)
        }
        set { (foldersSortedBy, areFoldersAscending) = (newValue.key.rawValue, newValue.ascending) }
    }

    mutating func isFound(at folder: URL) {
        (name, above) = (folder.lastPathComponent, folder.deletingLastPathComponent().lastPathComponent)
    }
}
