import Foundation

extension PhotoPath {
    static func isFilename(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\0")
            && name != TagFile.name && !name.lowercased().hasSuffix(".xmp")
    }

    static func isFolder(_ folder: String) -> Bool {
        if folder.isEmpty { return true }
        return folder.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains("\0") && !Library.isOwnFolder($0) }
    }

    var isValid: Bool { Self.isFolder(folder) && Self.isFilename(filename) }
}

extension Library {
    /// The record of a photo as its folder's tag file holds it now, or nil when the photo has none.
    public func record(of photo: PhotoPath) throws -> Record? {
        // A lookup sees the current file, including a record whose photo is temporarily missing.
        guard photo.isValid, try hasFolder(photo.folder) else { return nil }
        return try readTagFile(in: photo.folder)[photo.filename]?.record
    }

    /// The records in a folder's tag file, in the file's order. `folder` is a path from the library's folder, empty
    /// for the library's folder.
    public func records(in folder: String) throws -> [Record] {
        guard PhotoPath.isFolder(folder), try hasFolder(folder) else { return [] }
        let file = try readTagFile(in: folder)
        return file.names.compactMap { file[$0]?.record }
    }

    // A case-insensitive volume may otherwise find the tag file of a differently named folder.
    private func hasFolder(_ path: String) throws -> Bool {
        if path.isEmpty { return true }
        _ = try metadataURL(path)
        var parent = folder
        for component in path.split(separator: "/") {
            let names = try FileManager.default.contentsOfDirectory(atPath: parent.path)
            guard names.contains(String(component)) else { return false }
            parent.appendPathComponent(String(component), isDirectory: true)
        }
        return true
    }

    /// The tag file of a folder as it is now. `names` are what the folder holds.
    func readTagFile(in folder: String, listing names: some Sequence<String>) throws -> TagFile {
        let path = TagFile.path(in: folder)
        // An ordinary file with a case variant of the reserved name must never be replaced.
        if !names.contains(TagFile.name),
            FileManager.default.fileExists(atPath: self.folder.appendingPathComponent(path).path)
        {
            throw LibraryError.unreadable(file: path)
        }
        return try readTagFile(in: folder)
    }

    private func readTagFile(in folder: String) throws -> TagFile {
        let path = TagFile.path(in: folder)
        guard let json = try readObject(path) else { return TagFile() }
        return try Self.parse(path) { try TagFile(json: json) }
    }
}

/// The file listing and records of a single operation. Never cache either on a Library.
final class PhotoFolder {
    let path: String
    var tags: TagFile
    var sizes: [String: Int] = [:]
    /// The names of the `.xmp` files, by their names without the extension.
    var sidecars: [String: [String]] = [:]

    init(path: String, tags: TagFile) {
        self.path = path
        self.tags = tags
    }

    func photo(_ filename: String) -> PhotoPath {
        PhotoPath(folder: path, filename: filename)
    }

    var unrecorded: [String] {
        sizes.keys.filter { tags[$0] == nil }.sorted()
    }

    /// The photos that could take a record whose file is missing: those without a record, or with one that states no
    /// time.
    var open: [String] {
        sizes.keys.filter(isOpen).sorted()
    }

    func isOpen(_ name: String) -> Bool {
        sizes[name] != nil && tags[name]?.record.changed == nil
    }

    /// The record that the logs make of one here, or nil where they hold nothing newer. A present file always decides
    /// the size; only a missing one falls back to what its record states.
    func newerRecord(of name: String, in history: RecordHistory) -> Record? {
        let current = tags[name]?.record
        return history.newer(than: current, of: photo(name), size: sizes[name] ?? current?.size)
    }
}

/// What tells a state of a file from another one: its size, and its modification time in whole seconds, since cloud
/// drives and volumes keep different fractions of one.
struct FileStamp: Hashable, Sendable {
    var size: Int
    var modified: Int

    static let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]

    init(size: Int, modified: Int) {
        self.size = size
        self.modified = modified
    }

    init?(_ values: URLResourceValues) {
        guard let size = values.fileSize, let modified = values.contentModificationDate else { return nil }
        self.init(size: size, modified: Int(modified.timeIntervalSince1970.rounded(.down)))
    }

    /// The state of a file at this moment, or nil when there is none.
    init?(of file: URL) {
        // A URL keeps what it was told before.
        var file = file
        file.removeAllCachedResourceValues()
        guard let values = try? file.resourceValues(forKeys: Self.keys) else { return nil }
        self.init(values)
    }
}

struct PhotoFolders {
    private(set) var folders: [String: PhotoFolder] = [:]
    /// Every file that was looked at, by folder and name: those that can have a record and the `.xmp` files, also in
    /// a folder whose tag file cannot be read. As the folders listed them, before any of them was opened.
    private(set) var files: [String: [String: FileStamp]] = [:]
    private(set) var unreadable: [String] = []

    var ordered: [PhotoFolder] { folders.values.sorted { $0.path < $1.path } }

    /// An edit looks only in the requested folders. A library-wide pass skips an unreadable folder's records but
    /// still descends into its children.
    init(in library: Library, only photos: Set<PhotoPath>? = nil) throws {
        let wanted = photos.map { Set($0.map(\.folder)) }
        var pending = [""]
        while let path = pending.popLast() {
            let directory = library.folder.appendingPathComponent(path, isDirectory: true)
            let keys = FileStamp.keys.union([.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
            let files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: Array(keys))
            if wanted?.contains(path) != false {
                do {
                    let tags = try library.readTagFile(in: path, listing: files.lazy.map(\.lastPathComponent))
                    folders[path] = PhotoFolder(path: path, tags: tags)
                } catch LibraryError.unreadable(let file) {
                    if photos != nil { throw LibraryError.unreadable(file: file) }
                    unreadable.append(file)
                }
            }

            for file in files {
                var name = file.lastPathComponent
                // Swift orders names wrongly where the system's own strings are among them.
                name.makeContiguousUTF8()
                guard !name.hasPrefix("."), name != TagFile.name else { continue }
                let info = try file.resourceValues(forKeys: keys)
                guard info.isSymbolicLink != true else { continue }
                if info.isDirectory == true {
                    // The library's own folder, or that of a library inside it.
                    guard !Library.isOwnFolder(name) else { continue }
                    let child = PhotoPath(folder: path, filename: name).path
                    if let wanted, !wanted.contains(where: { $0 == child || $0.hasPrefix(child + "/") }) { continue }
                    pending.append(child)
                } else if info.isRegularFile == true {
                    if let stamp = FileStamp(info) { self.files[path, default: [:]][name] = stamp }
                    guard let folder = folders[path] else { continue }
                    if name.lowercased().hasSuffix(".xmp") {
                        folder.sidecars[String(name.dropLast(4)), default: []].append(name)
                    } else if let size = info.fileSize {
                        folder.sizes[name] = size
                    }
                }
            }
        }
        unreadable.sort()
    }

    func writeChanges(in library: Library) throws {
        for folder in ordered {
            try folder.tags.writeIfChanged(in: library, folder: folder.path)
        }
    }

    /// Applies the newer changes that the logs hold to every record, or to those of `photos` (RECORDS-18.2). A change
    /// to a photo without a record of its own yields to a record that the photo could take and that is not older,
    /// unless that is a copy's, or `yielding` is false (RECORDS-7.1).
    func replay(_ history: RecordHistory, only photos: Set<PhotoPath>? = nil, yielding: Bool = true) {
        var waiting: [Int: [WaitingRecord]] = [:]
        for folder in ordered where yielding {
            for name in folder.tags.names where folder.sizes[name] == nil {
                guard let record = folder.newerRecord(of: name, in: history) ?? folder.tags[name]?.record,
                    let size = record.size
                else { continue }
                waiting[size, default: []].append(WaitingRecord(path: folder.photo(name), record: record))
            }
        }
        for photo in history.photos where photos?.contains(photo) != false {
            guard let folder = folders[photo.folder],
                let record = folder.newerRecord(of: photo.filename, in: history)
            else { continue }
            if folder.isOpen(photo.filename), let size = record.size, let time = record.changed,
                waiting[size, default: []].contains(where: {
                    guard let other = $0.record.changed else { return false }
                    return other >= time && $0.fits(photo) && !history.isOfACopy($0, of: photo)
                })
            {
                continue
            }
            folder.tags.put(record)
        }
    }

    /// Compute the entire set of candidates before moving anything. Both ends of a match must be unique, and a first
    /// record keeps its file (RECORDS-25.2).
    func followFiles(in library: Library) throws -> [RecordWithoutFile] {
        var available: [Int: [PhotoPath]] = [:]
        for folder in ordered {
            for name in folder.open {
                if let size = folder.sizes[name] { available[size, default: []].append(folder.photo(name)) }
            }
        }

        var matches: [RecordWithoutFile] = []
        var claims: [PhotoPath: Int] = [:]
        for folder in ordered {
            for name in folder.tags.names where folder.sizes[name] == nil {
                guard let record = folder.tags[name]?.record, let size = record.size, let files = available[size]
                else { continue }
                let candidates = files.filter(WaitingRecord(path: folder.photo(name), record: record).fits)
                guard !candidates.isEmpty else { continue }
                matches.append(RecordWithoutFile(record: folder.photo(name), couldTake: candidates))
                for candidate in candidates { claims[candidate, default: 0] += 1 }
            }
        }

        var ambiguous: [RecordWithoutFile] = []
        var moved: [PhotoPath] = []
        var destinations = Set<String>()
        for match in matches {
            let source = match.record
            guard match.couldTake.count == 1, let target = match.couldTake.first, claims[target] == 1,
                folders[target.folder]?.tags[target.filename] == nil
            else {
                ambiguous.append(match)
                continue
            }
            guard var stored = folders[source.folder]?.tags[source.filename] else { continue }
            stored.record.filename = target.filename
            folders[target.folder]?.tags[target.filename] = stored
            if source.folder == target.folder {
                folders[source.folder]?.tags[source.filename] = nil
            } else {
                moved.append(source)
                destinations.insert(target.folder)
            }
        }
        // Even when two folders exchange records, a failed write must never delete the only copy.
        for path in destinations.sorted() {
            try folders[path]?.tags.writeIfChanged(in: library, folder: path)
        }
        for source in moved { folders[source.folder]?.tags[source.filename] = nil }
        return ambiguous
    }
}
