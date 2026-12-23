import Foundation
import PhotocaseAppModel

/// The system's saved access to the folders that a person chose: bookmarks, which find a folder again after a restart and
/// after it was moved.
///
/// On an iPhone and an iPad a bookmark also carries the right to use the folder, which `open` takes and `close` gives
/// back. On a Mac the app has no sandbox, so there the person's own rights hold and a bookmark only finds the folder.
/// Neither connects to another computer nor asks the person for a password: the app also looks for libraries that are
/// not open.
struct FolderRights: FolderAccess {
    /// Throws where the folder is gone, so that the access before it stays, which can find where it was moved.
    func save(_ folder: URL) throws -> Data {
        // The picker's folder can be used only from here on.
        let isIn = folder.startAccessingSecurityScopedResource()
        defer { if isIn { folder.stopAccessingSecurityScopedResource() } }
        return try folder.bookmarkData()
    }

    func open(_ saved: Data) throws -> URL {
        var isStale = false
        let folder = try URL(
            resolvingBookmarkData: saved, options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
            bookmarkDataIsStale: &isStale)
        let isIn = folder.startAccessingSecurityScopedResource()
        #if os(iOS)
            guard isIn else { throw CocoaError(.fileReadNoPermission, userInfo: [NSURLErrorKey: folder]) }
        #else
            _ = isIn
        #endif
        return folder
    }

    func close(_ folder: URL) {
        folder.stopAccessingSecurityScopedResource()
    }

    func isOnNetworkShare(_ folder: URL) -> Bool {
        (try? folder.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == false
    }
}
