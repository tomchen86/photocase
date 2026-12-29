import Foundation
import UniformTypeIdentifiers

extension PhotoPath {
    /// Whether a file of this name can have a record.
    static func isFilename(_ name: String) -> Bool { canBeMoved(name) && !isSidecar(name) }

    /// Whether a run can move a file of this name: one that can have a record, or an `.xmp` file.
    static func canBeMoved(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\0") && name != TagFile.name
    }

    /// Whether a file of this name is an `.xmp` file, which is no photo.
    static func isSidecar(_ name: String) -> Bool { name.lowercased().hasSuffix(".xmp") }

    static func isFolder(_ folder: String) -> Bool {
        if folder.isEmpty { return true }
        return folder.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains("\0") && !Library.isOwnFolder($0) }
    }

    var isValid: Bool { Self.isFolder(folder) && Self.isFilename(filename) }
}

/// Folders that the system shows as one file, such as a library of Photos. What they hold is their program's own affair
/// (RECORDS-44.1).
enum Package {
    /// Those that hold photos of another program are packages also on a device whose system does not know them.
    private static let endings: Set<String> = [
        "photoslibrary", "photolibrary", "migratedphotolibrary", "aplibrary", "migratedaplibrary", "lrlibrary",
        "lrdata", "cocatalog", "imovielibrary", "fcpbundle",
    ]

    /// Whether a folder is a package.
    static func isPackage(_ folder: URL) -> Bool {
        endings.contains(folder.pathExtension.lowercased())
            || (try? folder.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }

    /// Whether a folder of this name, which is not there yet, would be a package.
    static func isPackage(named name: String) -> Bool {
        let ending = (name as NSString).pathExtension
        guard !ending.isEmpty else { return false }
        return endings.contains(ending.lowercased())
            || UTType(filenameExtension: ending, conformingTo: .directory)?.conforms(to: .package) == true
    }

    /// Whether a path from a folder is that of a package, or of something in one.
    static func holds(_ path: String, in folder: URL) -> Bool {
        let names = path.split(separator: "/")
        // The names mostly tell it. Where a program changes thousands of files in a package, asking the system about the
        // folders of each would keep a core busy.
        if names.dropLast().contains(where: { isPackage(named: String($0)) }) { return true }
        var url = folder
        return names.indices.contains { index in
            url.appendPathComponent(String(names[index]))
            // The last name can be a file's.
            let isFolder =
                index < names.count - 1
                || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            return isFolder && isPackage(url)
        }
    }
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

    /// Items with what the tag files hold now. The record of an item is not known where its tag file cannot be read, or
    /// has none any more, unless all that the list knew was a heart (RECORDS-65.1). One that the list did not know stays so
    /// unless it states a time: a first record can be there in the place of a lost one.
    package func withRecordsNow(_ items: [PhotoItem]) -> [PhotoItem] {
        let folders = Set(items.map(\.photo.folder))
        let files = Dictionary(uniqueKeysWithValues: folders.map { ($0, try? readTagFile(in: $0)) })
        return items.map { item in
            var item = item
            guard let file = files[item.photo.folder] ?? nil else {
                item.record = .unreadable
                return item
            }
            let (own, known) = (file[item.photo.filename], item.record.values)
            // A list says nothing of a heart that was taken away.
            let heart = own?.record.values.isFavorite == true ? true : nil
            if let own, !own.isNone, item.record != .unreadable || own.record.changed != nil {
                var values = own.record.values
                values.favorite = heart
                item.record = .values(values)
            } else if item.record == .none || known.isFavorite && known.isNothingButAHeart {
                item.record = heart == nil ? .none : .values(RecordValues(favorite: true))
            } else {
                item.record = .unreadable
            }
            let others = item.files.filter { $0 != item.photo.filename }
            item.tagsOfOthers = PhotoItem.tagsOfOthers(others) { file[$0]?.record.values.tags }
            item.otherTags = others.flatMap { item.tagsOfOthers[$0] ?? [] }.distinct.without(item.record.values.tags)
            return item
        }
    }

    // A case-insensitive volume may otherwise find the tag file of a differently named folder.
    func hasFolder(_ path: String) throws -> Bool {
        if path.isEmpty { return true }
        guard !Package.holds(path, in: folder) else { return false }
        _ = try metadataURL(path)
        var parent = folder
        for component in path.split(separator: "/") {
            let names = try FileManager.default.contentsOfDirectory(atPath: parent.path)
            guard names.contains(String(component)) else { return false }
            parent.appendPathComponent(String(component), isDirectory: true)
        }
        return true
    }

    /// The tag file of a folder as it is now. `names` are what the folder holds. It is `last` where that was read from the same:
    /// to make the records takes most of the time.
    func readTagFile(
        in folder: String, listing names: some Sequence<String>, after last: TagFile? = nil
    ) throws -> TagFile {
        if names.contains(TagFile.name) { return try readTagFile(in: folder, after: last) }
        // An ordinary file with a case variant of the reserved name must never be replaced.
        let path = TagFile.path(in: folder)
        guard !FileManager.default.fileExists(atPath: self.folder.appendingPathComponent(path).path) else {
            throw LibraryError.unreadable(file: path)
        }
        return TagFile()
    }

    func readTagFile(in folder: String, after last: TagFile? = nil) throws -> TagFile {
        let path = TagFile.path(in: folder)
        guard let json = try readObject(path) else { return TagFile() }
        if let last, last.isRead(from: json) { return last }
        return try Self.parse(path) { try TagFile(json: json) }
    }
}

/// The file listing and records of a single operation. Never cache either on a Library.
final class PhotoFolder {
    let path: String
    var tags: TagFile
    /// The files that can have a record, by their names.
    var photos: [String: FileStamp] = [:]
    /// The names of the `.xmp` files, by their names without the extension.
    var sidecars: [String: [String]] = [:]
    /// The other versions of the tag file that `tags` has taken in, and the tag file without what they hold.
    var versions: [FileVersion] = []
    var beforeVersions: TagFile
    /// The records of these versions, and of the tag file, that gave way to one in `tags`, by the names of the photos.
    var outdone: [String: [StoredRecord]] = [:]
    /// The records that `tags` has and the tag file does not get (RECORDS-43.2), by the names of the photos, each with
    /// the one that the tag file has.
    var withheld: [String: StoredRecord?] = [:]

    init(path: String, tags: TagFile) {
        self.path = path
        self.tags = tags
        beforeVersions = tags
    }

    func photo(_ filename: String) -> PhotoPath {
        PhotoPath(folder: path, filename: filename)
    }

    /// Adds a file that the folder lists.
    func add(_ name: String, _ stamp: FileStamp) {
        if PhotoPath.isSidecar(name) {
            sidecars[String(name.dropLast(4)), default: []].append(name)
        } else {
            photos[name] = stamp
        }
    }

    /// The `.xmp` files that a photo's first record would come from, the first of them first (RECORDS-29.1).
    func sidecars(of filename: String) -> [String] {
        (sidecars[(filename as NSString).deletingPathExtension] ?? [])
            .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }
}

/// What tells a state of a file from another one: its size, and its modification time in whole seconds, since cloud
/// drives and volumes keep different fractions of one.
package struct FileStamp: Codable, Hashable, Sendable {
    var size: Int
    var modified: Int

    static let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    /// A time outside these cannot be written with a year of four digits, or not everybody counts its days alike. A
    /// volume that shows one is taken for one that shows the first or the last of these.
    static let years = 1601...9999

    init(size: Int, modified: Int) {
        self.size = size
        self.modified = modified
    }

    init?(_ values: URLResourceValues) {
        guard let size = values.fileSize, let modified = values.contentModificationDate else { return nil }
        let time = min(max(modified.timeIntervalSince1970, -11_644_473_600), 253_402_300_799)
        self.init(size: size, modified: Date(timeIntervalSince1970: time).wholeSecond)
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
    /// What a name in a folder is.
    enum Entry {
        /// A folder in which photos can be, and one in which they cannot: the library's own, or a package.
        case folder, closedFolder
        case link
        /// Everything else, a hidden folder among it.
        case file
    }

    private(set) var folders: [String: PhotoFolder] = [:]
    /// All that each folder lists, by the names.
    private(set) var entries: [String: [String: Entry]] = [:]
    /// Every file that was looked at, by folder and name: those that can have a record and the `.xmp` files, also in
    /// a folder whose tag file cannot be read. As the folders listed them, before any of them was opened.
    private(set) var files: [String: [String: FileStamp]] = [:]
    private(set) var unreadable: [String] = []

    var ordered: [PhotoFolder] { folders.values.sorted { $0.path < $1.path } }

    /// The tag files of the folders that list something.
    var listedTags: [String: TagFile] { folders.filter { !isUnlisted($0.key) }.mapValues(\.tags) }

    /// Whether a folder lists nothing at all, not even a hidden file.
    func isEmpty(_ folder: String) -> Bool { entries[folder]?.isEmpty == true }

    /// Whether a folder lists nothing at all, or is one that such a folder does not list.
    func isUnlisted(_ folder: String) -> Bool {
        isEmpty(folder) || !folder.isEmpty && isUnlisted(PhotoPath(folder).folder)
    }
}

extension PhotoFolders {
    /// Skips an unreadable folder's records, but still descends into its children. `found` is told how many files there are
    /// so far, after each folder and after every 100 files of one (PHOTOLIST-29.2).
    init(in library: Library, found: ((Int) -> Void)? = nil) throws {
        var (count, told) = (0, 0)
        func tell() {
            told = count
            found?(count)
        }
        var pending = [""]
        while let path = pending.popLast() {
            let directory = library.folder.appendingPathComponent(path, isDirectory: true)
            let keys = FileStamp.keys.union([.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
            let files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: Array(keys))
            entries[path] = [:]
            do {
                let tags = try library.readTagFile(in: path, listing: files.lazy.map(\.lastPathComponent))
                folders[path] = PhotoFolder(path: path, tags: tags)
            } catch LibraryError.unreadable(let file) {
                unreadable.append(file)
            }

            for file in files {
                var name = file.lastPathComponent
                // Swift orders names wrongly where the system's own strings are among them.
                name.makeContiguousUTF8()
                entries[path, default: [:]][name] = .file
                guard !name.hasPrefix("."), name != TagFile.name else { continue }
                let info = try file.resourceValues(forKeys: keys)
                guard info.isSymbolicLink != true else {
                    entries[path]?[name] = .link
                    continue
                }
                if info.isDirectory == true {
                    let folder = PhotoPath(folder: path, filename: name).path
                    // The library's own folder, or that of a library inside it.
                    guard !Library.isOwnFolder(name), !Library.isOfPrototype(folder), !Package.isPackage(file) else {
                        entries[path]?[name] = .closedFolder
                        continue
                    }
                    entries[path]?[name] = .folder
                    pending.append(folder)
                } else if info.isRegularFile == true, let stamp = FileStamp(info) {
                    self.files[path, default: [:]][name] = stamp
                    folders[path]?.add(name, stamp)
                    count += 1
                    if count == told + 100 { tell() }
                }
            }
            tell()
        }
        unreadable.sort()
    }

    /// Takes the tag files as they are now, which can be minutes after the folders were listed: nobody else tells the photo
    /// list what the app changed meanwhile, or what the drive brought. The files stay those that were listed then, and "a
    /// record that has gone meanwhile counts as it was" (PHOTOLIST-6.4): without it, a photo would lose its restricted tags.
    /// Returns whether a tag file has come or changed since the update left it.
    mutating func takeTagFilesNow(in library: Library) throws -> Bool {
        var hasChanged = false
        var pending = Array(folders.keys) + unreadable.map { PhotoPath($0).folder }
        var known = Set(pending)
        while let path = pending.popLast() {
            let folder = library.folder.appendingPathComponent(path, isDirectory: true)
            let (before, listed) = (folders[path], files[path] ?? [:])
            // Where the tag file of a folder could not be read and has gone since, nobody knows its records.
            var tags = before.map { _ in TagFile() }
            do {
                let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                // A folder that came meanwhile can have the record of a photo that was listed elsewhere.
                for var name in names where listed[name] == nil && !name.hasPrefix(".") && !Library.isOwnFolder(name) {
                    name.makeContiguousUTF8()
                    let (new, url) = (PhotoPath(folder: path, filename: name).path, folder.appendingPathComponent(name))
                    guard !known.contains(new), !Library.isOfPrototype(new),
                        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                        !Package.isPackage(url)
                    else { continue }
                    known.insert(new)
                    pending.append(new)
                }
                if before != nil || names.contains(TagFile.name) {
                    tags = try library.readTagFile(in: path, listing: names, after: before?.tags)
                }
            } catch LibraryError.unreadable {
                tags = nil
            } catch {
                // The drive cannot fetch the file just now, and somebody can have hidden a photo in it meanwhile. Where it
                // is not there, the folder was just moved, or the drive took the file away.
                let file = folder.appendingPathComponent(TagFile.name).path
                if FileManager.default.fileExists(atPath: file) { throw error }
            }
            // The folder still has what the update left, also what it could not write.
            if let before, let tags, tags.isRead(like: before.tags) { continue }
            if before == nil, tags == nil { continue }
            hasChanged = true
            tags?.takeWithheld(of: before)
            for name in before?.tags.names ?? [] where tags?[name] == nil { tags?[name] = before?.tags[name] }
            folders[path] = tags.map { PhotoFolder(path: path, tags: $0) }
            for (name, stamp) in listed { folders[path]?.add(name, stamp) }
        }
        return hasChanged
    }

    /// Throws for the first of these photos that is in a folder whose tag file cannot be read (RECORDS-5.1).
    func checkTagFiles(of photos: [PhotoPath]) throws { try checkTagFiles(in: photos.map(\.folder)) }

    func checkTagFiles(in folders: [String]) throws {
        for file in folders.map(TagFile.path(in:)) where unreadable.contains(file) {
            throw LibraryError.unreadable(file: file)
        }
    }
}
