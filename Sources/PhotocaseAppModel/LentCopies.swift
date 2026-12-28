import Foundation

/// The copies of photos whose addresses other apps got (SELECTION-9.2), in the app's own folder. Each is in a folder of its
/// own, since two photos can have one name. That folder is named after what the copy was then, so that the next start can
/// tell whether another app changed it, also where the app ended just after the drag (SELECTION-14.1).
struct LentCopies: Sendable {
    private let folder: URL
    /// Those of this start. Whoever got their addresses may still read them.
    private let ofThisStart: URL
    /// Marks a folder of which the person has seen the files.
    private static let mark = "photocase.seen"

    init(in ownFolder: URL) {
        folder = ownFolder.appendingPathComponent("dragged", isDirectory: true)
        ofThisStart = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    /// Nil where it is on another disk, or where there is no room.
    func add(_ file: URL) -> URL? {
        let id = UUID().uuidString
        let new = ofThisStart.appendingPathComponent(id, isDirectory: true)
        let copy = new.appendingPathComponent(file.lastPathComponent, isDirectory: false)
        // It takes no time and no room, however large the file is.
        guard (try? FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)) != nil,
            clonefile(file.path, copy.path, 0) == 0, let state = Self.state(of: copy)
        else { return nil }
        let named = ofThisStart.appendingPathComponent(state + id, isDirectory: true)
        guard rename(new.path, named.path) == 0 else { return nil }
        return named.appendingPathComponent(file.lastPathComponent, isDirectory: false)
    }

    func remove(_ copies: [URL]) {
        for copy in copies { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
    }

    /// Deletes the copies of the starts before, but not one that was changed, or beside which another file was saved. Gives
    /// these files, as far as the person has not seen them.
    @concurrent func removeUnchanged() async -> [URL] {
        var changed: [URL] = []
        for start in Self.files(in: folder) ?? [] where start.lastPathComponent != ofThisStart.lastPathComponent {
            for own in Self.files(in: start) ?? [] {
                // Where nobody can tell what is in there, or the app did not make it, it stays.
                let name = own.lastPathComponent
                let id = name.suffix(UUID().uuidString.count)
                guard let files = Self.files(in: own), UUID(uuidString: String(id)) != nil else { continue }
                let state = name.dropLast(id.count)
                let others = files.filter { Self.state(of: $0).map { $0 != state } ?? true }
                if state.isEmpty || others.isEmpty && files.count < 2 {
                    try? FileManager.default.removeItem(at: own)
                } else if getxattr(own.path, Self.mark, nil, 0, 0, 0) < 0 {
                    changed += others.isEmpty ? files : others
                }
            }
            if Self.files(in: start)?.isEmpty == true { try? FileManager.default.removeItem(at: start) }
        }
        return changed
    }

    /// The person has seen these files, which `removeUnchanged` gives no more.
    func noteSeen(_ files: [URL]) {
        for file in files { setxattr(file.deletingLastPathComponent().path, Self.mark, "1", 1, 0, 0) }
    }

    /// Nil where the system does not tell. Without the `.DS_Store` of the Finder, but with a photo that is hidden there: the
    /// library shows it, and its copy is hidden too.
    private static func files(in folder: URL) -> [URL]? {
        try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter {
            !$0.lastPathComponent.hasPrefix(".")
        }
    }

    /// How long a file is, and when its content was changed last. Opening it, and a tag of the Finder, change neither.
    private static func state(of file: URL) -> String? {
        var info = stat()
        guard lstat(file.path, &info) == 0 else { return nil }
        return "\(info.st_size)-\(info.st_mtimespec.tv_sec)-\(info.st_mtimespec.tv_nsec)-"
    }
}
