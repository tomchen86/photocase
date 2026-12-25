import Foundation
import PhotocaseCore

// Where a library's folder is, and what is in it. All of this can wait for a drive, so it runs away from the main actor.

/// A folder that the system let the app into. Whoever gets one closes it again.
struct FoundFolder: Sendable {
    let url: URL
    let isOnNetworkShare: Bool
    /// Why it is no library, or none that can be read now. Nil where it has one of the two files that a library has: what
    /// it is that lacks the other, only the library tells once it was opened (`OpenLibrary.open`).
    let problem: Problem?

    /// Throws `Problem.folderNotFound`.
    @concurrent static func find(_ saved: Data, _ folderAccess: any FolderAccess) async throws -> FoundFolder {
        guard let url = try? folderAccess.open(saved) else { throw Problem.folderNotFound }
        return FoundFolder(url, folderAccess)
    }

    init(_ url: URL, _ folderAccess: any FolderAccess) {
        self.url = url
        isOnNetworkShare = folderAccess.isOnNetworkShare(url)
        let listsNothing = { (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.isEmpty ?? true }
        problem = Library.isLibrary(url) ? nil : isOnNetworkShare && listsNothing() ? .listsNothing : .noLibraryFiles
    }
}

/// What a folder is that a person chose or located.
enum ChosenFolder: Sendable {
    /// One that is in the list already.
    case listed(KeptLibrary.ID)
    case library(access: Data)
    /// `isPartOfALibrary` tells that it may be a library that has not arrived yet.
    case other(access: Data, isPartOfALibrary: Bool)
    case listsNothing

    /// Writes nothing in the folder.
    @concurrent static func look(at folder: URL, listed: [KeptLibrary], _ folderAccess: any FolderAccess) async throws
        -> ChosenFolder
    {
        let access = try folderAccess.save(folder)
        let url = try folderAccess.open(access)
        defer { folderAccess.close(url) }
        for library in listed {
            guard let other = try? folderAccess.open(library.access) else { continue }
            defer { folderAccess.close(other) }
            if other.standardizedFileURL.path == url.standardizedFileURL.path { return .listed(library.id) }
        }
        switch FoundFolder(url, folderAccess).problem {
        case nil: return .library(access: access)
        case .listsNothing: return .listsNothing
        default: return .other(access: access, isPartOfALibrary: Library.hasPartOfALibrary(url))
        }
    }

    /// Makes the folder a library, once the person agreed (BROWSE-1.3).
    @concurrent static func makeLibrary(_ access: Data, _ folderAccess: any FolderAccess) async throws {
        let url = try folderAccess.open(access)
        defer { folderAccess.close(url) }
        let name = "生活照片"
        guard let template = Template.builtIn.first(where: { $0.name == name }) else {
            throw LibraryError.noTemplate(named: name)
        }
        do {
            _ = try Library.create(in: url, from: template)
        } catch LibraryError.alreadyALibrary {
            // It arrived while the app asked.
        }
    }
}
