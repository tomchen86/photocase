import Foundation
import PhotocaseCore

/// What the app keeps on the device (BROWSE-3.2), beside the identifier that the core keeps there. Nothing of what a
/// library holds is in it.
struct Kept: Codable, Equatable, Sendable {
    /// The one that was opened last comes first.
    var libraries: [KeptLibrary] = []
    var size = 2
    var isSquare = true
    var withSubfolders = true
    var hidesRestricted = false
    var folded: Set<String> = []
    /// How many photos had a change that was not saved (EDITING-12.1). Nil for none, and in a file from before there was
    /// this.
    var unsaved: Int?

    private static func file(in folder: URL) -> URL {
        folder.appendingPathComponent("app.json", isDirectory: false)
    }

    static func read(in folder: URL) -> Kept {
        let file = file(in: folder)
        guard FileManager.default.fileExists(atPath: file.path) else { return Kept() }
        do {
            var kept = try JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))
            kept.size = min(max(kept.size, 0), GridSizes.largest)
            return kept
        } catch {
            // The next change writes over the file, so what it held stays beside it.
            try? Data(contentsOf: file).write(to: folder.appendingPathComponent("app-unreadable.json"))
            // Nobody knows whether the person hid the restricted photos, so they are hidden.
            return Kept(hidesRestricted: true)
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
    private var sortedBy = PhotoOrder.Key.taken.rawValue
    private var isAscending = false

    init(access: Data, name: String) {
        (self.access, self.name) = (access, name)
    }

    var order: PhotoOrder {
        get { PhotoOrder(PhotoOrder.Key(rawValue: sortedBy) ?? .taken, ascending: isAscending) }
        set { (sortedBy, isAscending) = (newValue.key.rawValue, newValue.ascending) }
    }

    mutating func isFound(at folder: URL) {
        (name, above) = (folder.lastPathComponent, folder.deletingLastPathComponent().lastPathComponent)
    }
}
