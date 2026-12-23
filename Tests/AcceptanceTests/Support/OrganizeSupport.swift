import Foundation
import PhotocaseCore
import Testing

// MARK: - Plans, runs, and undos

/// A plan as an agent writes it.
func plan(_ items: [[String: Any]]) -> Data {
    Data(jsonText(["items": items]).utf8)
}

extension TestFolder {
    /// Opens the folder as a library and does what a plan says, as the tool does.
    @discardableResult
    func organize(
        _ items: [[String: Any]], at time: Date = at("10:00"), as device: Device? = macBook,
        in drive: TestCloudDrive? = nil, restricted: RestrictedPhotos = .placesOnly,
        onStep: (@Sendable (OrganizingStep) -> Void)? = nil
    ) async throws -> OrganizingReport {
        try await organize(by: plan(items), at: time, as: device, in: drive, restricted: restricted, onStep: onStep)
    }

    /// The same with the text of a plan.
    @discardableResult
    func organize(
        by plan: Data, at time: Date = at("10:00"), as device: Device? = macBook, in drive: TestCloudDrive? = nil,
        restricted: RestrictedPhotos = .placesOnly, onStep: (@Sendable (OrganizingStep) -> Void)? = nil
    ) async throws -> OrganizingReport {
        var library = try library(as: device, in: drive)
        return try await library.organize(by: plan, at: time, restricted: restricted, onStep: onStep)
    }

    /// Opens the folder as a library and asks what a run of a plan would do.
    func dryRun(
        _ items: [[String: Any]], in drive: TestCloudDrive? = nil, restricted: RestrictedPhotos = .placesOnly
    ) async throws -> OrganizingPreview {
        try await library(in: drive).dryRun(of: plan(items), restricted: restricted)
    }

    /// Opens the folder as a library and undoes a change, as the tool does.
    @discardableResult
    func undo(
        _ id: String, at time: Date = at("11:00"), as device: Device? = macBook, in drive: TestCloudDrive? = nil,
        onStep: (@Sendable (OrganizingStep) -> Void)? = nil
    ) throws -> UndoReport {
        var library = try library(as: device, in: drive)
        return try library.undo(id, at: time, onStep: onStep)
    }

    /// Brings the library up to date on a device.
    @discardableResult
    func bringUpToDate(as device: Device? = macBook, in drive: TestCloudDrive? = nil) throws -> UpToDateReport {
        var library = try library(as: device, in: drive)
        return try library.bringUpToDate()
    }

    /// Changes the library's organizing rules.
    func setRules(_ edit: (inout OrganizingRules) -> Void) throws {
        var library = try library(as: nil)
        var rules = library.rules
        edit(&rules)
        try library.save(rules)
    }

    /// Turns renaming on, with a filename rule.
    func nameBy(_ rule: String) throws {
        try setRules {
            $0.renaming = true
            $0.filenameRule = rule
        }
    }

    /// Gives a new library its tag list.
    func setTags(_ tags: [TagPath], categories: [TagPath] = []) throws {
        var library = try library(as: nil)
        try library.save(makeTagList(tags: tags, categories: categories))
    }
}

// MARK: - The files of a library, and its records

/// What a file is: its bytes, which file it is on its volume, and when it was last modified, in seconds and
/// nanoseconds.
struct FileFacts: Equatable {
    var bytes: Data
    var number: Int
    var modified: [Int]
}

/// Everything in a library but its cache.
struct LibraryState: Equatable {
    var files: [String: FileFacts]
    /// The folders. Each path ends with `/`.
    var folders: Set<String>
}

extension TestFolder {
    /// Writes a photo file of this many bytes, which was last modified at this time.
    func photo(_ path: String, bytes: Int, modified: Date) throws {
        try photo(path, bytes: bytes)
        try setModified(path, modified)
    }

    /// The library as it is at this moment, but for its cache.
    var state: LibraryState {
        let own = contents.filter { !$0.hasPrefix(cacheFolder) }
        var files: [String: FileFacts] = [:]
        for path in own where !path.hasSuffix("/") {
            var status = stat()
            guard let bytes = data(path), stat(url.appendingPathComponent(path).path, &status) == 0 else { continue }
            files[path] = FileFacts(
                bytes: bytes, number: Int(status.st_ino),
                modified: [status.st_mtimespec.tv_sec, status.st_mtimespec.tv_nsec])
        }
        return LibraryState(files: files, folders: own.filter { $0.hasSuffix("/") })
    }

    /// Every file that is not one of the library's own.
    var photoFiles: [String: FileFacts] {
        state.files.filter { path, _ in !path.hasPrefix("_photocase") && !path.hasSuffix("/_photocase.json") }
    }

    /// Every folder that is not one of the library's own. Each path ends with `/`.
    var photoFolders: Set<String> {
        contents.filter { $0.hasSuffix("/") && !$0.hasPrefix("_photocase/") }
    }

    /// Every record that the tag files hold, by the path of its photo.
    func allRecords() throws -> [String: Record] {
        let library = try library(as: nil)
        var result: [String: Record] = [:]
        for file in tagFiles {
            let folder = PhotoPath(file).folder
            for record in try library.records(in: folder) {
                result[PhotoPath(folder: folder, filename: record.filename).path] = record
            }
        }
        return result
    }

    /// What is recorded for each photo, by its path. A record without a value is none.
    func allValues() throws -> [String: RecordValues] {
        try allRecords().mapValues(\.values).filter { $0.value != RecordValues() }
    }

    /// The name that a photo's record keeps from before the first run that renamed it, or nil.
    func originalFilename(_ photo: PhotoPath) -> String? {
        writtenRecord(photo)?["originalFilename"] as? String
    }

    /// A copy of the whole library as it is at this moment. Its files have the modification times of these.
    func copyOfLibrary() throws -> TestFolder {
        let copy = try TestFolder()
        for name in try FileManager.default.contentsOfDirectory(atPath: url.path) {
            try FileManager.default.copyItem(
                at: url.appendingPathComponent(name), to: copy.url.appendingPathComponent(name))
        }
        return copy
    }

    /// Brings what a device did in another copy of the library, as a cloud drive does: its log, and its version of the tag
    /// files of these folders, also where it has none.
    func take(_ device: Device, from other: TestFolder, tagFilesIn folders: [String] = []) throws {
        try write(try #require(other.text(other.logFile(device))), to: logFile(device))
        for folder in folders {
            if let text = other.text(other.tagFile(in: folder)) {
                try write(text, to: tagFile(in: folder))
            } else {
                try? FileManager.default.removeItem(at: url.appendingPathComponent(tagFile(in: folder)))
            }
        }
    }

    /// Locks a file, as Finder does, or unlocks it. Nothing can move, change, or delete a locked file.
    func setLocked(_ path: String, _ locked: Bool) throws {
        try FileManager.default.setAttributes(
            [.immutable: locked], ofItemAtPath: url.appendingPathComponent(path).path)
    }

    /// Sets the rights to a file or a folder, such as 0o555 for a folder in which nothing can be written.
    func setRights(_ rights: Int, of path: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: rights], ofItemAtPath: url.appendingPathComponent(path).path)
    }
}

/// A small disk image with another file system, such as `ExFAT`, mounted for one test.
final class TestVolume {
    /// The folder in which it is mounted.
    let url: URL
    private let home: TestFolder

    init(_ fileSystem: String) throws {
        home = try TestFolder()
        url = home.url.appendingPathComponent("volume", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let image = home.url.appendingPathComponent("image.dmg").path
        // On a busy Mac hdiutil sometimes finds its own device in use. Then it is asked again.
        try Self.hdiutil("create", "-ov", "-size", "8m", "-fs", fileSystem, "-volname", "photocase", image, tries: 3)
        try Self.hdiutil("attach", "-nobrowse", "-mountpoint", url.path, image, tries: 3)
    }

    deinit {
        try? Self.hdiutil("detach", "-force", url.path)
    }

    private static func hdiutil(_ command: String, _ arguments: String..., tries: Int = 1) throws {
        var status: Int32 = 1
        for attempt in 1...tries where status != 0 {
            if attempt > 1 { Thread.sleep(forTimeInterval: 2) }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            process.arguments = [command, "-quiet"] + arguments
            try process.run()
            process.waitUntilExit()
            status = process.terminationStatus
        }
        try #require(status == 0, "hdiutil \(command) failed")
    }
}

// MARK: - Following a run step by step

/// Keeps what a run or an undo tells before each of its changes, and a copy of the library from that moment: what a
/// crash there would leave.
final class StepLog: @unchecked Sendable {
    struct Moment {
        /// The change that comes next.
        var step: OrganizingStep
        var state: LibraryState
        var copy: TestFolder
    }

    private let folder: TestFolder
    private let lock = NSLock()
    private var kept: [Moment] = []

    init(_ folder: TestFolder) {
        self.folder = folder
    }

    var moments: [Moment] {
        lock.withLock { kept }
    }

    var steps: [OrganizingStep] {
        moments.map(\.step)
    }

    func add(_ step: OrganizingStep) {
        do {
            let moment = Moment(step: step, state: folder.state, copy: try folder.copyOfLibrary())
            lock.withLock { kept.append(moment) }
        } catch {
            Issue.record(error, "the library cannot be copied")
        }
    }
}

/// Does something to a library once, as another program would, just before a run or an undo makes a change.
final class Meanwhile: @unchecked Sendable {
    private let lock = NSLock()
    private let isAwaited: @Sendable (OrganizingStep) -> Bool
    private let body: @Sendable () throws -> Void
    private var isDone = false

    init(before isAwaited: @escaping @Sendable (OrganizingStep) -> Bool, _ body: @escaping @Sendable () throws -> Void)
    {
        self.isAwaited = isAwaited
        self.body = body
    }

    /// Whether the run came to the change, so that a test does not pass because nothing happened.
    var happened: Bool {
        lock.withLock { isDone }
    }

    func add(_ step: OrganizingStep) {
        let isFirst = lock.withLock {
            guard !isDone, isAwaited(step) else { return false }
            isDone = true
            return true
        }
        guard isFirst else { return }
        do {
            try body()
        } catch {
            Issue.record(error, "the other program failed")
        }
    }
}

extension OrganizingStep {
    /// Whether this is the move of a file, given by the path where it is.
    func moves(_ photo: PhotoPath) -> Bool {
        if case .move(photo, _) = self { true } else { false }
    }
}

/// Expects that between two moments a run made exactly the change that it told.
func expectOnly(
    _ step: OrganizingStep, from before: LibraryState, to after: LibraryState,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    var expected = before
    switch step {
    case .log:
        // The line itself is checked elsewhere. Nothing else may change with it.
        let logs = after.files.filter { $0.key.hasPrefix("_photocase/logs/") }
        #expect(logs != before.files.filter { $0.key.hasPrefix("_photocase/logs/") }, sourceLocation: sourceLocation)
        expected.files.merge(logs) { $1 }
        expected.folders.formUnion(after.folders.filter { $0.hasPrefix("_photocase/") })
    case .writeSettings:
        #expect(after.files[settingsFile] != before.files[settingsFile], sourceLocation: sourceLocation)
        expected.files[settingsFile] = after.files[settingsFile]
    case .makeFolder(let path):
        var folder = path
        while !folder.isEmpty {
            expected.folders.insert(folder + "/")
            folder = PhotoPath(folder).folder
        }
    case .move(let from, let to):
        expected.files[to.path] = expected.files.removeValue(forKey: from.path)
    case .writeTagFile(let folder):
        let file = PhotoPath(folder: folder, filename: "_photocase.json").path
        #expect(after.files[file] != nil, sourceLocation: sourceLocation)
        expected.files[file] = after.files[file]
    case .removeFolder(let path):
        let inside = before.files.keys.filter { $0.hasPrefix(path + "/") }
        #expect(
            Set(inside).isSubset(of: [path + "/.DS_Store", path + "/_photocase.json"]), sourceLocation: sourceLocation)
        expected.files = expected.files.filter { !$0.key.hasPrefix(path + "/") }
        expected.folders.remove(path + "/")
    }
    #expect(after.folders == expected.folders, "after \(step)", sourceLocation: sourceLocation)
    #expect(Set(after.files.keys) == Set(expected.files.keys), "after \(step)", sourceLocation: sourceLocation)
    let changed = after.files.filter { expected.files[$0.key] != $0.value }.keys.sorted()
    #expect(changed == [], "after \(step)", sourceLocation: sourceLocation)
}

// MARK: - Runs written by hand

/// One entry of the `moves` in a log line, written by hand. `record` is the photo's record from before.
func loggedMove(
    _ from: PhotoPath, to: PhotoPath, size: Int, modified: Date, record: [String: Any]? = nil,
    photo identifier: String? = nil, hasCopy: Bool = false
) -> [String: Any] {
    var entry: [String: Any] = [
        "folder": from.folder, "filename": from.filename, "size": size, "modified": stamp(modified),
        "toFolder": to.folder, "toFilename": to.filename,
    ]
    entry["record"] = record
    entry["photo"] = identifier
    if hasCopy {
        entry["hasCopy"] = true
    }
    return entry
}

/// One line of a log, written by hand: a run, or the undo of one.
func runLine(
    id: String, time: Date, undoes: String? = nil, moves: [[String: Any]], _ records: [[String: Any]] = []
) -> String {
    var line: [String: Any] = ["id": id, "time": stamp(time), "moves": moves, "records": records]
    line["undoes"] = undoes
    return jsonText(line)
}

/// The moves that a line of a log states.
func moves(_ line: [String: Any]?) -> [[String: Any]] {
    line?["moves"] as? [[String: Any]] ?? []
}

/// The entries of a line of a log.
func entries(_ line: [String: Any]?) -> [[String: Any]] {
    line?["records"] as? [[String: Any]] ?? []
}
