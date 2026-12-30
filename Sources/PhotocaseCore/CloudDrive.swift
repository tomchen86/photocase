import Foundation
import Synchronization

/// The system's answers: iCloud Drive's unresolved conflict versions, and whether a file is downloaded.
public struct SystemCloudDrive: CloudDrive {
    /// Whom it asks for conflict versions. A test gives another one, since only iCloud Drive makes any.
    var conflicts: @Sendable (URL) -> [NSFileVersion]? = { NSFileVersion.unresolvedConflictVersionsOfItem(at: $0) }

    public init() {}

    public func isDownloaded(_ file: URL) -> Bool {
        // iCloud reports its download status. File Provider placeholders, including Google Drive's, can instead
        // be regular files with a logical size and the dataless flag. Neither check opens the file.
        guard hasContents(file) else { return false }
        // The system takes longer to answer for one of their files than it takes to open it.
        if isOnOtherDrive(file) { return true }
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

    /// iCloud takes up to a tenth of a second for each file on an iPhone. It has none of those in a folder outside it.
    public func areDownloaded(_ files: [URL]) -> [Bool] {
        var foldersOutside: [URL: Bool] = [:]
        return files.map { file in
            let folder = file.deletingLastPathComponent()
            let isOutside = foldersOutside[folder] ?? isOutsideICloud(folder)
            foldersOutside[folder] = isOutside
            return isOutside ? hasContents(file) : isDownloaded(file)
        }
    }

    /// Here a Mac has the drives that are not iCloud. A person can keep a copy of such a folder in iCloud Drive.
    private func isOnOtherDrive(_ file: URL) -> Bool {
        file.path.contains("/Library/CloudStorage/") && !file.path.contains("/Mobile Documents/")
    }

    private func isOutsideICloud(_ folder: URL) -> Bool {
        var folder = folder
        folder.removeAllCachedResourceValues()
        guard !folder.path.contains("/Mobile Documents/"),
            let values = try? folder.resourceValues(forKeys: [.isUbiquitousItemKey])
        else { return false }
        return values.isUbiquitousItem != true
    }

    /// Whether a file is there, and more than a placeholder of a drive.
    private func hasContents(_ file: URL) -> Bool {
        var info = stat()
        return lstat(file.path, &info) == 0 && info.st_flags & UInt32(SF_DATALESS) == 0
    }

    public func download(_ file: URL) throws {
        // To read a file in turn with others is what makes any drive fetch it, not only iCloud Drive. Nobody waits here.
        NSFileCoordinator().coordinate(with: [.readingIntent(with: file, options: .withoutChanges)], queue: Self.queue)
        {
            _ in
        }
    }

    private static let queue = OperationQueue()

    /// Google Drive keeps none (ADR-0009), and the File Provider framework, by which every drive in that place works, has the
    /// drive settle a conflict and gives it no way to tell of a version. To ask for one of their files takes some
    /// milliseconds, and a refresh asks for the tag file of every folder, twice.
    public func otherVersions(of file: URL) throws -> [FileVersion] {
        if isOnOtherDrive(file) { return [] }
        return try (conflicts(file) ?? []).map { version in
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

/// What is read and written during a coordinated access has its purpose. With another one it would wait for whoever
/// waits to move the folder around both files, and that one waits for the first access to end.
///
/// A third one can still come between: it asks for the second file before us, but after the one who moves the folder. It
/// waits for the move, and we wait for it, so nobody would ever go on. During a coordinated access nothing is therefore
/// waited for longer than `limit`.
enum Coordination {
    @TaskLocal fileprivate static var purpose: String?
    /// In seconds. A drive fetches a small file in less.
    @TaskLocal static var limit: TimeInterval = 30
    /// The shared queues get no thread while each of Swift's threads waits for a file.
    private static let giveUps = DispatchQueue(label: "photocase.give-up")

    /// Runs `body` when it is this program's turn to write the file, or to read it, with `options`. Throws
    /// `CocoaError.fileLocking` where somebody else kept the file too long, or the system suspended the app meanwhile.
    static func access<Value>(
        _ file: URL, reading options: NSFileCoordinator.ReadingOptions? = nil, _ body: (URL) throws -> Value
    ) throws -> Value {
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let giveUp = DispatchWorkItem { coordinator.cancel() }
        if let purpose {
            coordinator.purposeIdentifier = purpose
            giveUps.asyncAfter(deadline: .now() + limit, execute: giveUp)
        }
        var result: Result<Value, any Error>?
        func run(_ url: URL) {
            giveUp.cancel()
            result = Result { try $purpose.withValue(coordinator.purposeIdentifier) { try body(url) } }
        }
        var refusal: NSError?
        if let options {
            coordinator.coordinate(readingItemAt: file, options: options, error: &refusal, byAccessor: run)
        } else {
            coordinator.coordinate(writingItemAt: file, options: .forMerging, error: &refusal, byAccessor: run)
        }
        if let result { return try result.get() }
        // An app does not show the error that says that a person cancelled something.
        if (refusal as? CocoaError)?.code == .userCancelled {
            throw CocoaError(.fileLocking, userInfo: [NSFilePathErrorKey: file.path])
        }
        throw refusal ?? CocoaError(options == nil ? .fileWriteUnknown : .fileReadUnknown)
    }
}

/// Coordinate metadata writes with other file presenters. Never coordinate a photo for reading, which can
/// cause a provider to materialize it even before the accessor runs.
func coordinatedWrite(to file: URL, _ write: (URL) throws -> Void) throws {
    try Coordination.access(file, write)
}

/// Which of its settings and its tag list a library had, when it was opened or since. All copies of the library value share
/// this.
final class FilesHad: Sendable {
    static let all = [Library.settingsFile, Library.tagListFile]
    private let had = Mutex<Set<String>>([])

    func add(_ file: String) {
        if Self.all.contains(file) { _ = had.withLock { $0.insert(file) } }
    }

    func has(_ file: String) -> Bool { had.withLock { $0.contains(file) } }
    var isEmpty: Bool { had.withLock { $0.isEmpty } }
}

/// Whether there is something at a path, or nil where the system does not let the core look.
func isThere(_ url: URL) -> Bool? {
    var info = stat()
    if lstat(url.path, &info) == 0 { return true }
    return errno == ENOENT || errno == ENOTDIR ? false : nil
}

// MARK: - A library whose own files are gone (LIBRARY-35.1)

extension Library {
    /// The settings and the tag list, as far as the folder had none when it was opened. A drive can bring a library's own
    /// files after its photos, and what these files restrict is not known until then.
    public var missingFiles: [String] { FilesHad.all.filter { !filesHad.has($0) } }

    /// Throws where the library's folder is gone, or settings or a tag list that this library had: read as empty ones, they
    /// would be made anew, beside the library that somebody only moved away.
    func checkIsThere() throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue
        else {
            throw CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: folder.path])
        }
        for file in FilesHad.all {
            switch isThere(folder.appendingPathComponent(file)) {
            case true: filesHad.add(file)
            case false where filesHad.has(file):
                // A drive that replaces a file can take it away for a moment, but not while somebody else reads it.
                let url = folder.resolvingSymlinksInPath().appendingPathComponent(file)
                let isGone = try Coordination.access(url, reading: []) { _ in isThere(url) == false }
                if isGone { throw LibraryError.missing(file: file) }
            default: break
            }
        }
    }

    /// Runs what reads or writes many files of the library, or changes one, where the library is still there. Where that
    /// fails since it was moved away meanwhile, the error names what is gone: the system names what it looked for.
    func whereItIsThere<Value>(_ body: () throws -> Value) throws -> Value {
        try checkIsThere()
        do {
            return try body()
        } catch {
            try checkIsThere()
            throw error
        }
    }

    /// The one way in which the core writes a file of a library: `write` is given its place, and `_photocase` has the
    /// folders that it needs. Coordinated, unless the file is one that a refresh writes by the thousand.
    func write(to file: String, isCoordinated: Bool = true, _ write: (URL) throws -> Void) throws {
        if let draft { return draft.noteChange() }
        let url = try metadataURL(file)
        func run(_ url: URL) throws {
            try whereItIsThere {
                try makeFolders(for: file)
                try write(url)
            }
        }
        guard isCoordinated else { return try run(url) }
        try coordinatedWrite(to: url) { url in
            try run(url)
            if remembered != nil { _ = try? contents(of: file, at: url) }
        }
    }

    /// Makes the folders in `_photocase` that a file needs. Never the library's folder, nor `_photocase` in a library that
    /// had one of the two files: it was moved away just now.
    private func makeFolders(for file: String) throws {
        let names = file.split(separator: "/").dropLast()
        guard names.first.map(Self.isOwnFolder) == true else { return }
        var url = folder.resolvingSymlinksInPath()
        for (index, name) in names.enumerated() {
            url.appendPathComponent(String(name), isDirectory: true)
            guard isThere(url) == false, index > 0 || filesHad.isEmpty else { continue }
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            } catch CocoaError.fileWriteFileExists {
                // Another thumbnail is written at the same time.
            }
        }
    }
}

// MARK: - The library's files

extension Library {
    /// Only real directories and files under the library can hold its metadata. Do not follow a symlink
    /// into a photo, another install's log, or a directory outside the library. A link to the library itself, such as
    /// a drive makes in the home folder, is followed: whoever holds a file is known by its path.
    func metadataURL(_ file: String) throws -> URL {
        var url = folder.resolvingSymlinksInPath()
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

    /// The place of a folder of the library. Throws where a link is on the way, which leads out of it.
    func url(ofFolder path: String) throws -> URL {
        path.isEmpty ? folder.resolvingSymlinksInPath() : try metadataURL(path)
    }

    /// What a file of the library holds. One that is not downloaded holds what this device remembers of it, unless it has
    /// changed since (LIBRARY-36.1).
    func readMetadata(_ file: String, at url: URL) throws -> Data {
        try remembered(file, at: url) ?? fetchMetadata(file, at: url)
    }

    private func remembered(_ file: String, at url: URL) -> Data? {
        guard let remembered, !cloudDrive.isDownloaded(url) else { return nil }
        return remembered.data(of: file, at: url)
    }

    /// Has the drive fetch those of these files that are not downloaded, since the core is about to change them. Returns
    /// whether one of them holds something else than this device remembers: what was worked out from it is wrong then.
    /// A value that writes nothing goes by what this device remembers.
    @discardableResult
    func fetch(_ files: [String]) throws -> Bool {
        guard draft == nil else { return false }
        var (isOther, failure): (Bool, (any Error)?) = (false, nil)
        for file in files {
            let url = try metadataURL(file)
            // One that came just now is not known. Whoever writes it reads it again, and the drive has to bring it first.
            guard remembered != nil, !cloudDrive.isDownloaded(url), isThere(url) == true else { continue }
            let known = remembered(file, at: url)
            do {
                let data = try fetchMetadata(file, at: url)
                if let known, data != known { isOther = true }
            } catch {
                failure = failure ?? error
            }
        }
        if let failure, !isOther { throw failure }
        return isOther
    }

    /// Works out a change, and which files it is to write, from what the library's files hold: once more where one of those
    /// holds something else than this device remembers. Throws before anything is written where the drive cannot fetch one
    /// of them (LIBRARY-31.2).
    func workingOut<Change>(_ workOut: () throws -> (change: Change, files: [String])) throws -> Change {
        while true {
            let (change, files) = try workOut()
            if try !fetch(files) { return change }
        }
    }

    /// Reads a file where it is this program's turn, and remembers what it holds, but for a template.
    private func contents(of file: String, at url: URL) throws -> Data {
        let stamp = remembered.flatMap { _ in FileStamp(of: url) }
        let data = try Data(contentsOf: url)
        if !file.hasPrefix(Self.templatesFolder) { remembered?.keep(data, of: file, stamp) }
        return data
    }

    // A coordinated read requests the provider's copy of metadata. Never use this for a photo.
    private func fetchMetadata(_ file: String, at url: URL) throws -> Data {
        var wasOpened = false
        do {
            return try Coordination.access(url, reading: []) { source in
                wasOpened = true
                return try contents(of: file, at: source)
            }
        } catch {
            // The error alone does not tell a file that the drive could not fetch from one that cannot be read.
            guard cloudDrive.isDownloaded(url) else {
                throw LibraryError.notDownloaded(file: file, error: error as NSError)
            }
            // Nothing is wrong with a file that somebody else has. Taken as unreadable, it would lose its records.
            guard wasOpened else { throw error }
            throw LibraryError.unreadable(file: file)
        }
    }

    /// Lets nobody else read or write a library file until `body` ends, so that what `body` reads in it is still there
    /// when it writes (LIBRARY-27.2). Whoever needs more than one file holds the tag list first and then the settings,
    /// and writes to the log and to the tag files inside: no two then wait for each other. `Coordination` says what a
    /// third one can do. A drive fetches a file for whoever holds it, so nobody holds one that he does not change: with
    /// `isChanging` false, others can still look at it, and the drive is not asked for it.
    func holding<Value>(_ file: String, isChanging: Bool = true, _ body: () throws -> Value) throws -> Value {
        // Whoever writes nothing keeps nobody waiting.
        if draft != nil { return try whereItIsThere(body) }
        let url = try metadataURL(file)
        var result: Result<Value, any Error>?
        do {
            // Whoever wants to write the file waits for both alike.
            try Coordination.access(url, reading: isChanging ? nil : .immediatelyAvailableMetadataOnly) { _ in
                result = Result {
                    try whereItIsThere {
                        if isChanging { try fetch([file]) }
                        return try body()
                    }
                }
            }
        } catch {
            // The drive fetches a file before it lets anybody change it.
            guard isThere(url) == true, !cloudDrive.isDownloaded(url) else { throw error }
            throw LibraryError.notDownloaded(file: file, error: error as NSError)
        }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        return try result.get()
    }

    /// Works out what a file is to hold, and whether that is something else than it does, and then has `write` write it.
    /// Nobody else changes the file meanwhile. Where it stays as this device remembers it, the drive is not asked for it.
    func changing<Work, Value>(
        _ file: String, _ workOut: () throws -> (work: Work, isChange: Bool), write: (Work) throws -> Value
    ) throws -> Value {
        if try remembered(file, at: metadataURL(file)) != nil {
            let value = try holding(file, isChanging: false) { () -> Value? in
                let (work, isChange) = try workOut()
                return isChange ? nil : try write(work)
            }
            if let value { return value }
        }
        return try holding(file) { try write(workOut().work) }
    }

    /// Nil where there is no such file. Settings and a tag list are looked for by reading them, and are missing where this
    /// library had them. With `isFetched`, what this device remembers of the file does not do.
    func readObject(
        _ file: String, isFetched: Bool = false, nestingLimit: Int = JSONValue.nestingLimit
    ) throws -> JSONObject? {
        if let object = draft?[file] { return object }
        let url = try metadataURL(file)
        let canBeMissing = FilesHad.all.contains(file)
        guard canBeMissing || isThere(url) != false else { return nil }
        let data: Data
        do {
            data = try isFetched ? fetchMetadata(file, at: url) : readMetadata(file, at: url)
        } catch {
            guard canBeMissing else { throw error }
            try checkIsThere()
            guard filesHad.has(file) else { return nil }
            throw error
        }
        filesHad.add(file)
        return try Self.parse(file) { try JSONObject(data: data, nestingLimit: nestingLimit) }
    }

    func write(_ value: JSONValue, to file: String) throws {
        if let draft {
            draft[file] = try value.objectValue()
            return
        }
        try write(to: file) { try Data(value.text.utf8).write(to: $0, options: .atomic) }
        filesHad.add(file)
    }
}
