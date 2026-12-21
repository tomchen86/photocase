import Foundation

/// iCloud reports its download status. File Provider placeholders, including Google Drive's, can instead
/// be regular files with a logical size and the dataless flag. Neither check opens the file.
public struct SystemCloudDrive: CloudDrive {
    public init() {}

    public func isDownloaded(_ file: URL) -> Bool {
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return false }
        do {
            let values = try file.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
            guard values.isUbiquitousItem == true else { return true }
            return values.ubiquitousItemDownloadingStatus == .current
                || values.ubiquitousItemDownloadingStatus == .downloaded
        } catch {
            return false
        }
    }

    public func otherVersions(of file: URL) throws -> [FileVersion] {
        let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: file) ?? []
        return try conflicts.map { version in
            // Leave unavailable versions unresolved. The same validation as for an invalid file reports them.
            let local = version.hasLocalContents && isDownloaded(version.url)
            let contents = local ? try? Data(contentsOf: version.url) : nil
            return FileVersion(id: try identifier(version), contents: contents ?? Data())
        }
    }

    public func remove(_ versions: [FileVersion], of file: URL) throws {
        guard !versions.isEmpty else { return }
        let accepted = Set(versions.map(\.id))
        try coordinatedWrite(to: file) { url in
            // A conflict arriving between the merge and removal must survive for the next pass.
            for version in NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? [] {
                guard accepted.contains(try identifier(version)) else { continue }
                version.isResolved = true
                try version.remove()
            }
        }
    }

    private func identifier(_ version: NSFileVersion) throws -> String {
        try NSKeyedArchiver.archivedData(withRootObject: version.persistentIdentifier, requiringSecureCoding: false)
            .base64EncodedString()
    }
}

/// Coordinate metadata writes with other file presenters. Never coordinate a photo for reading, which can
/// cause a provider to materialize it even before the accessor runs.
func coordinatedWrite(to file: URL, _ write: (URL) throws -> Void) throws {
    var coordinationError: NSError?
    var writeError: Error?
    NSFileCoordinator().coordinate(writingItemAt: file, options: .forMerging, error: &coordinationError) { url in
        do {
            try write(url)
        } catch {
            writeError = error
        }
    }
    if let error = writeError ?? coordinationError { throw error }
}

extension Library {
    /// Only real directories and files under the library can hold its metadata. Do not follow a symlink
    /// into a photo, another install's log, or a directory outside the library.
    func metadataURL(_ file: String) throws -> URL {
        var url = folder
        for component in file.split(separator: "/", omittingEmptySubsequences: false) {
            guard !component.isEmpty, component != ".", component != "..", !component.contains("\0") else {
                throw LibraryError.unreadable(file: file)
            }
            url.appendPathComponent(String(component))
            var info = stat()
            if lstat(url.path, &info) == 0 {
                let kind = info.st_mode & S_IFMT
                guard kind == S_IFDIR || kind == S_IFREG else { throw LibraryError.unreadable(file: file) }
            } else if errno != ENOENT {
                throw LibraryError.unreadable(file: file)
            }
        }
        return url
    }

    func readObject(_ file: String) throws -> JSONObject? {
        let url = try metadataURL(file)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard cloudDrive.isDownloaded(url) else { throw LibraryError.unreadable(file: file) }
        return try Self.parse(file) { try JSONObject(data: Data(contentsOf: url)) }
    }

    func write(_ value: JSONValue, to file: String) throws {
        let url = try metadataURL(file)
        if FileManager.default.fileExists(atPath: url.path), !cloudDrive.isDownloaded(url) {
            throw LibraryError.unreadable(file: file)
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(to: url) { target in
            try Data(value.text.utf8).write(to: target, options: .atomic)
        }
    }
}
