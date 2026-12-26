import CryptoKit
import Foundation
import Synchronization

/// What this device remembers of a library's own small files (ADR-0017): what the settings, the tag list, the photo list,
/// each tag file, and each log held when it last read or wrote them, in the install's own folder. What cannot be kept there
/// is not remembered, and stops nothing. All copies of the library value share this.
final class RememberedFiles: Sendable {
    private static let folderName = "library-files"
    /// Before the name of a file that says under which path the library was opened.
    private static let opened = "opened-"
    /// Before the name of a folder that is being deleted.
    private static let gone = "gone-"

    private let folder: URL
    /// The files of which something else is remembered than they last held, since that could not be kept.
    private let outdated = Mutex<Set<String>>([])

    /// Makes the folder for a library that is there, where it can be made. Nothing else makes it: what a person has the app
    /// forget is not kept anew by a library that is still open.
    init(of library: URL, keptIn install: URL) {
        var all = install.appendingPathComponent(Self.folderName, isDirectory: true)
        let names = Self.names(of: library)
        folder = all.appendingPathComponent(names[0], isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? all.setResourceValues(values)
        for name in names { try? Data().write(to: folder.appendingPathComponent(Self.opened + name)) }
    }

    /// Deletes all that an install keeps of a library, whether its folder is still there or not.
    static func forget(_ library: URL, keptIn install: URL) throws {
        let all = install.appendingPathComponent(folderName, isDirectory: true)
        let manager = FileManager.default
        guard manager.fileExists(atPath: all.path) else { return }
        let names = names(of: library)
        // Also what is left of a deletion that was cut off.
        for folder in try manager.contentsOfDirectory(at: all, includingPropertiesForKeys: nil)
        where folder.lastPathComponent.hasPrefix(gone)
            || names.contains(where: { manager.fileExists(atPath: folder.appendingPathComponent(opened + $0).path) })
        {
            // A library that is still read goes on writing under the old name, where nothing is any more. Otherwise the
            // deletion would fail half way, after what says whose copies these are.
            let away = all.appendingPathComponent(gone + UUID().uuidString, isDirectory: true)
            guard rename(folder.path, away.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            try manager.removeItem(at: away)
        }
        // Only where it is empty.
        rmdir(all.path)
    }

    /// A name for the path of a library's folder, whichever links lead there, and one for the path under which it is opened:
    /// once the folder is gone, only the latter can be told.
    private static func names(of library: URL) -> [String] {
        let folder = library.resolvingSymlinksInPath()
        let path = try? folder.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
        return [path, library.path].compactMap { $0?.digest }
    }

    private func copy(of file: String) -> URL { folder.appendingPathComponent(file.digest) }

    /// What a file held when this device last read or wrote it, or nil where that is not known, or where the file has another
    /// size or another time since.
    func data(of file: String, at url: URL) -> Data? {
        let copy = copy(of: file)
        guard !outdated.withLock({ $0.contains(file) }), let known = FileStamp(of: copy), let now = FileStamp(of: url),
            known.isSame(as: now)
        else { return nil }
        return try? Data(contentsOf: copy, options: .mappedIfSafe)
    }

    /// Keeps what a file held, and the size and the time that it had just before that was read. Another program can have
    /// changed the file and left it both, so the bytes are compared.
    func keep(_ data: Data, of file: String, _ stamp: FileStamp?) {
        let copy = copy(of: file)
        if let stamp, FileStamp(of: copy) == stamp,
            (try? Data(contentsOf: copy, options: .mappedIfSafe)) == data
        {
            return
        }
        let manager = FileManager.default
        let new = folder.appendingPathComponent(UUID().uuidString)
        do {
            guard let stamp, stamp.size == data.count else { throw CocoaError(.fileReadUnknown) }
            let time = Date(timeIntervalSince1970: TimeInterval(stamp.modified))
            // Whoever reads the copy meanwhile has the old one, or the new one with its time.
            try data.write(to: new)
            try manager.setAttributes([.modificationDate: time], ofItemAtPath: new.path)
            guard rename(new.path, copy.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            outdated.withLock { _ = $0.remove(file) }
        } catch {
            for file in [new, copy] { try? manager.removeItem(at: file) }
            outdated.withLock { _ = $0.insert(file) }
        }
    }

    /// The photo list that the last refresh on this device gave, after the digits of the one in the cache that it could not
    /// replace, or of none. It goes with the folder of the cache, and is kept under the name of that.
    private var listOfLastRefresh: Data? {
        try? Data(contentsOf: copy(of: PhotoListCache.folder), options: .mappedIfSafe)
    }

    /// The same, and whether it is still to replace the one that the cache holds.
    func listOfLastRefresh(besides inCache: Data?) -> (list: Data, isLater: Bool)? {
        let none = Data().digest
        guard let kept = listOfLastRefresh, kept.count > none.count else { return nil }
        let replaced = String(decoding: kept.prefix(none.count), as: UTF8.self)
        return (Data(kept.dropFirst(none.count)), replaced != none && replaced == inCache?.digest)
    }

    func keep(listOfLastRefresh list: Data, inPlaceOf inCache: Data?) {
        let list = Data((inCache ?? Data()).digest.utf8) + list
        if list != listOfLastRefresh { try? list.write(to: copy(of: PhotoListCache.folder), options: .atomic) }
    }

    /// Deletes what is kept of every other file than these.
    func forget(allBut files: [String]) {
        let kept = Set(files.map(\.digest))
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        where !kept.contains(name) && !name.hasPrefix(Self.opened) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}

extension String {
    /// Digits that tell this text from every other one, for the name of a file. An accent that is written apart from its letter
    /// makes no other text, as for the system.
    var digest: String { Data(precomposedStringWithCanonicalMapping.utf8).digest }
}

extension Data {
    var digest: String {
        SHA256.hash(data: self).prefix(16).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }
}
