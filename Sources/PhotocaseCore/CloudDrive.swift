import Foundation

/// The system's answers: iCloud Drive's unresolved conflict versions, and whether a file is downloaded.
public struct SystemCloudDrive: CloudDrive {
    public init() {}

    public func isDownloaded(_ file: URL) -> Bool {
        // iCloud reports its download status. File Provider placeholders, including Google Drive's, can instead
        // be regular files with a logical size and the dataless flag. Neither check opens the file.
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return false }
        do {
            // A URL keeps what it was told before.
            var file = file
            file.removeAllCachedResourceValues()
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
            let archive = try NSKeyedArchiver.archivedData(
                withRootObject: version.persistentIdentifier, requiringSecureCoding: false)
            var result = FileVersion(id: archive.base64EncodedString(), contents: contents ?? Data())
            result.systemArchive = archive
            return result
        }
    }

    public func remove(_ versions: [FileVersion], of file: URL) throws {
        guard !versions.isEmpty else { return }
        try coordinatedWrite(to: file) { url in
            for accepted in versions {
                guard let data = accepted.systemArchive, data.base64EncodedString() == accepted.id else { continue }
                let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
                decoder.requiresSecureCoding = false
                defer { decoder.finishDecoding() }
                guard let id = decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey),
                    let version = NSFileVersion.version(itemAt: url, forPersistentIdentifier: id),
                    version.isConflict, !version.isResolved
                else { continue }
                version.isResolved = true
                try version.remove()
            }
        }
    }
}

/// What is read and written during a coordinated write has its purpose. With another one it would wait for whoever
/// waits to move the folder around both files, and that one waits for the first write to end.
private enum Coordination {
    @TaskLocal static var purpose: String?

    static func coordinator() -> NSFileCoordinator {
        let coordinator = NSFileCoordinator()
        if let purpose { coordinator.purposeIdentifier = purpose }
        return coordinator
    }
}

/// Coordinate metadata writes with other file presenters. Never coordinate a photo for reading, which can
/// cause a provider to materialize it even before the accessor runs.
func coordinatedWrite(to file: URL, _ write: (URL) throws -> Void) throws {
    let coordinator = Coordination.coordinator()
    var coordinationError: NSError?
    var writeError: Error?
    coordinator.coordinate(writingItemAt: file, options: .forMerging, error: &coordinationError) { url in
        do {
            try Coordination.$purpose.withValue(coordinator.purposeIdentifier) { try write(url) }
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

    // A coordinated read requests the provider's copy of metadata. Never use this for a photo or sidecar.
    func readMetadata(_ file: String, at url: URL) throws -> Data {
        var result: Result<Data, Error>?
        var coordinationError: NSError?
        Coordination.coordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { source in
            result = Result { try Data(contentsOf: source) }
        }
        do {
            if let coordinationError { throw coordinationError }
            guard let result else { throw CocoaError(.fileReadUnknown) }
            return try result.get()
        } catch {
            // The error alone does not tell a file that the drive could not fetch from one that cannot be read.
            guard cloudDrive.isDownloaded(url) else {
                throw LibraryError.notDownloaded(file: file, error: error as NSError)
            }
            throw LibraryError.unreadable(file: file)
        }
    }

    /// Lets nobody else read or write a library file until `body` ends, so that what `body` reads in it is still there
    /// when it writes (LIBRARY-27.1). Whoever needs more than one file holds the tag list first and then the settings,
    /// and writes to the log and to the tag files inside: no two then wait for each other.
    func holding<Value>(_ file: String, _ body: () throws -> Value) throws -> Value {
        let url = try metadataURL(file)
        var result: Result<Value, any Error>?
        do {
            try coordinatedWrite(to: url) { _ in result = Result { try body() } }
        } catch {
            // The drive fetches a file before it lets anybody change it.
            guard FileManager.default.fileExists(atPath: url.path), !cloudDrive.isDownloaded(url) else { throw error }
            throw LibraryError.notDownloaded(file: file, error: error as NSError)
        }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        return try result.get()
    }

    func readObject(_ file: String) throws -> JSONObject? {
        let url = try metadataURL(file)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return nil }
        guard !isDirectory.boolValue else { throw LibraryError.unreadable(file: file) }
        let data = try readMetadata(file, at: url)
        return try Self.parse(file) { try JSONObject(data: data) }
    }

    func write(_ value: JSONValue, to file: String) throws {
        let url = try metadataURL(file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(to: url) { target in
            try Data(value.text.utf8).write(to: target, options: .atomic)
        }
    }
}
