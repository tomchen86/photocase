import Foundation

/// An item that a run or an undo moves, or whose record it gives other values.
struct MovedItem {
    struct File {
        /// Where the file is, and where it goes, which is the same place where it stays.
        let from: PhotoPath
        let to: PhotoPath
        let stamp: FileStamp
        /// Its record when the run or the undo began, and the one that it gets.
        let before: StoredRecord?
        let after: StoredRecord?

        var isMoved: Bool { from != to }
    }

    /// The path under which a report names it.
    let name: PhotoPath
    /// The main file first.
    let files: [File]
    /// What the line in the log says about the record of the main file, or nil.
    let entry: LoggedRecord?
}

/// Does what a line in the log says about files and records, item by item (ADR-0012): first the files, then their records
/// in the tag file of the new folder, and last those in the old one. An item is done as a whole, or left as it was.
final class Mover {
    private struct Refusal: Error {
        let reason: LeftItem.Reason
    }

    let library: Library
    /// Nil where nothing is moved.
    private let line: LoggedChange?
    /// The folders as they were when the run or the undo began.
    private let folders: PhotoFolders
    let onStep: (OrganizingStep) -> Void
    private(set) var left: [(item: MovedItem, reason: LeftItem.Reason)] = []
    /// Where the files were that are at their new places now.
    private(set) var moved: Set<PhotoPath> = []
    private(set) var madeFolders: Set<String> = []
    /// Where the files were whose records `putBack` took out of the tag file of the new folder. The app can have taken the old
    /// ones out before that, and then only the log has them.
    private var withdrawn: Set<PhotoPath> = []
    /// The tag files as they were last read or written here, and what told that state of the file from another.
    private var tagFiles: [String: (tags: TagFile, state: FileState?)] = [:]

    init(
        _ line: LoggedChange?, in library: Library, _ folders: PhotoFolders, onStep: @escaping (OrganizingStep) -> Void
    ) {
        self.library = library
        self.line = line
        self.folders = folders
        self.onStep = onStep
    }

    /// Does all items, once the log has the line on the disk (RECORDS-38.1), and takes back in the log what the line says of
    /// those that it leaves (RECORDS-42.1).
    func move(_ items: [MovedItem]) throws {
        for item in items {
            do {
                try move(item)
            } catch {
                // Where the library itself is gone, nothing is put back, as where the power goes (LIBRARY-35.1).
                try library.checkIsThere()
                putBack(item)
                left.append((item, (error as? Refusal)?.reason ?? .failed))
            }
        }
        if let line, !left.isEmpty { try takeBack(from: line) }
    }

    private func move(_ item: MovedItem) throws {
        try library.checkIsThere()
        try checkFiles(of: item)
        for file in item.files where !isAsChecked(file, try tags(in: file.from.folder)[file.from.filename]) {
            throw Refusal(reason: .changed)
        }
        for file in item.files where file.isMoved {
            try makeFolder(file.to.folder)
            onStep(.move(file.from, to: file.to))
            try rename(file.from, to: file.to)
            moved.insert(file.from)
        }
        try moveRecords(of: item)
    }

    /// "SHALL leave the whole item as it is then, with every file at its old place, or, where something has come to that
    /// place since the file was moved, with this file […] at the new one" (ORGANIZE-9.1). The records come after all items.
    private func putBack(_ item: MovedItem) {
        let files = item.files.filter { moved.contains($0.from) }
        guard let folder = files.first?.to.folder else { return }
        // The tag file of the old folder can be the one that cannot be written. The log holds all of this record.
        try? changeTags(in: folder) { tags in
            for file in files where tags[file.to.filename] == file.after {
                tags[file.to.filename] = nil
                withdrawn.insert(file.from)
            }
        }
        for file in files.reversed() {
            onStep(.move(file.to, to: file.from))
            if (try? rename(file.to, to: file.from)) != nil { moved.remove(file.from) }
        }
    }

    // MARK: - Files

    /// Whether the files are what they were, and no other one has joined those that move.
    private func checkFiles(of item: MovedItem) throws {
        for (index, file) in item.files.enumerated() where index == 0 || file.isMoved {
            guard let stamp = FileStamp(of: try url(of: file.from)), stamp.isSame(as: file.stamp) else {
                throw Refusal(reason: .changed)
            }
        }
        guard let file = item.files.first(where: \.isMoved) else { return }
        let own = Set(item.files.filter(\.isMoved).map(\.from.filename))
        let entries = folders.entries[file.from.folder] ?? [:]
        let names = try FileManager.default.contentsOfDirectory(atPath: try url(of: file.from.folder).path).filter {
            guard PhotoPath.stem(of: $0) == file.from.stem else { return false }
            // A folder or a link was one before too.
            return if case .file? = entries[$0] { true } else { entries[$0] == nil }
        }
        for item in ItemFiles.items(in: file.from.folder, names: names) where !own.isDisjoint(with: item.files) {
            guard own.isSuperset(of: item.files) else { throw Refusal(reason: .changed) }
        }
    }

    /// The place of a folder of the library. Throws where a link is on the way, which leads out of it.
    func url(of folder: String) throws -> URL {
        folder.isEmpty ? library.folder.resolvingSymlinksInPath() : try library.metadataURL(folder)
    }

    private func url(of photo: PhotoPath) throws -> URL {
        try url(of: photo.folder).appendingPathComponent(photo.filename)
    }

    /// Makes a folder where it is missing, with those above it, but never the library's own.
    private func makeFolder(_ folder: String) throws {
        var missing: [String] = []
        var next = folder
        while !next.isEmpty, !isThere(next) {
            missing.append(next)
            next = PhotoPath(next).folder
        }
        guard !missing.isEmpty else { return }
        onStep(.makeFolder(folder))
        for folder in missing.reversed() {
            if mkdir(try url(of: folder).path, 0o777) == 0 {
                madeFolders.insert(folder)
            } else if errno != EEXIST {
                throw Refusal(reason: .failed)
            }
        }
    }

    func isThere(_ folder: String) -> Bool {
        var info = stat()
        return lstat(library.folder.appendingPathComponent(folder).path, &info) == 0
    }

    /// Gives a file another place. Fails where something is there already.
    private func rename(_ from: PhotoPath, to: PhotoPath) throws {
        let (old, new) = (try url(of: from).path, try url(of: to).path)
        if renamex_np(old, new, UInt32(RENAME_EXCL)) == 0 { return }
        switch errno {
        case EEXIST:
            // On most volumes a file is there under its own name in other letters too.
            var (one, other) = (stat(), stat())
            guard FileName.key(from.path) == FileName.key(to.path), lstat(old, &one) == 0, lstat(new, &other) == 0,
                one.st_ino == other.st_ino, one.st_dev == other.st_dev, Darwin.rename(old, new) == 0
            else { throw Refusal(reason: .nameTaken) }
        case ENOENT: throw Refusal(reason: .changed)
        default: throw Refusal(reason: .failed)
        }
    }

    // MARK: - Records

    /// Whether a record holds what it did when the run or the undo began, or what the line in the log gives it.
    private func isAsChecked(_ file: MovedItem.File, _ record: StoredRecord?) -> Bool {
        // The tag file does not have a record that was withheld from it (RECORDS-43.1).
        let withheld = folders.folders[file.from.folder]?.withheld[file.from.filename].map { [$0] } ?? []
        return ([file.before, file.after] + withheld).contains {
            ($0?.record.values ?? RecordValues()) == (record?.record.values ?? RecordValues())
                && $0?.record.changed == record?.record.changed
        }
    }

    /// Puts the records of an item into the tag file of the folder where it is now, and then takes them out of the old one.
    /// The app can have brought the library up to date meanwhile, and have done a part of this.
    private func moveRecords(of item: MovedItem) throws {
        let files = item.files
        let folder = files[0].to.folder
        try changeTags(in: folder) { tags in
            for file in files where file.from.folder != folder {
                guard let old = try self.tags(in: file.from.folder)[file.from.filename] else { continue }
                guard isAsChecked(file, old) else { throw Refusal(reason: .changed) }
            }
            for file in files where file.from.folder == folder {
                guard let old = tags[file.from.filename] else { continue }
                guard isAsChecked(file, old) else { throw Refusal(reason: .changed) }
                if file.isMoved { tags[file.from.filename] = nil }
            }
            for file in files {
                guard let record = file.after else { continue }
                if file.isMoved, let there = tags[file.to.filename] {
                    guard there.stated.photo == record.stated.photo else { throw Refusal(reason: .nameTaken) }
                    // The app has put it there, and somebody can have changed it since.
                    if !record.record.changed.isLater(than: there.record.changed) { continue }
                }
                if tags[file.to.filename] != record { tags[file.to.filename] = record }
            }
        }
        for folder in Set(files.map(\.from.folder)) where folder != files[0].to.folder {
            try changeTags(in: folder) { tags in
                for file in files where file.from.folder == folder {
                    // One that has changed at this moment stays, and goes to the photo when the library is next brought up
                    // to date.
                    guard let old = tags[file.from.filename], isAsChecked(file, old) else { continue }
                    tags[file.from.filename] = nil
                }
            }
        }
    }

    /// What tells a state of a tag file from every other one.
    private struct FileState: Equatable {
        private let numbers: [Int]

        init?(_ file: URL) {
            var info = stat()
            guard lstat(file.path, &info) == 0 else { return nil }
            numbers = [
                Int(info.st_ino), Int(info.st_size), info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec,
                info.st_ctimespec.tv_sec, info.st_ctimespec.tv_nsec,
            ]
        }
    }

    /// The records of a folder, as its tag file holds them now. Read again only where it has changed.
    func tags(in folder: String) throws -> TagFile {
        let path = TagFile.path(in: folder)
        let state = FileState(try library.metadataURL(path))
        if let known = tagFiles[folder], known.state == state { return known.tags }
        let tags = try library.readObject(path).map { json in try Library.parse(path) { try TagFile(json: json) } }
        tagFiles[folder] = (tags ?? TagFile(), state)
        return tags ?? TagFile()
    }

    /// Changes the records of a folder, as its tag file holds them while nobody else can write it.
    private func changeTags(in folder: String, _ change: (inout TagFile) throws -> Void) throws {
        var expected = try tags(in: folder)
        try change(&expected)
        guard expected.isChanged else { return }
        onStep(.writeTagFile(in: folder))
        try library.write(to: TagFile.path(in: folder)) { url in
            var tags = try self.tags(in: folder)
            try change(&tags)
            guard tags.isChanged else { return }
            try tags.write(to: url)
            tagFiles[folder] = (tags, FileState(url))
        }
    }

    // MARK: - What is left

    /// Says in one more line what is not so of what the first one says, and gives the photos that are left their records:
    /// "the values that the first line gives it as `before`, and as `after` those that the record has then, but those from
    /// before the run where the record has the time that the first line gives it" (RECORDS-42.1).
    private func takeBack(from line: LoggedChange) throws {
        let now = try PhotoFolders(in: library)
        let moves = Dictionary(line.moves.map { ($0.from, $0) }, uniquingKeysWith: { first, _ in first })
        func record(of file: MovedItem.File, _ photo: String?) -> StoredRecord? {
            Set([file.from, file.to]).compactMap { now.folders[$0.folder]?.tags[$0.filename] }
                .filter { [nil, photo].contains($0.stated.photo) }
                .max { $1.record.changed.isLater(than: $0.record.changed) }
                ?? (withdrawn.contains(file.from) ? file.before : nil)
        }
        var (back, entries): ([LoggedMove], [LoggedRecord]) = ([], [])
        for (item, _) in left {
            for file in item.files where file.isMoved && !moved.contains(file.from) {
                guard var move = moves[file.from], now.files[file.from.folder]?[file.from.filename] != nil else {
                    continue
                }
                (move.from, move.to, move.stored) = (move.to, move.from, record(of: file, move.stated.photo))
                back.append(move)
            }
            if var entry = item.entry {
                let main = item.files[0]
                let record = record(of: main, entry.stated.photo)
                let values =
                    record?.record.changed == entry.changed ? entry.before : record?.record.values ?? RecordValues()
                entry.photo = moved.contains(main.from) ? main.to : main.from
                (entry.before, entry.after) = (entry.after, values)
                entry.changed = entry.changed.following(entry.changed)
                entries.append(entry)
            }
        }
        if let line = try library.line(entries, moves: back, undoing: line.id, at: line.time) {
            onStep(.log)
            try library.append(line)
        }
        var records = UpToDateRecords(now, try DeviceLogs(in: library).lines)
        for (item, _) in left {
            var changes = RecordChanges()
            for file in item.files {
                let place = moved.contains(file.from) ? file.to : file.from
                changes.add(records.changes(at: place), ofPhotoAt: place)
            }
            do {
                try records.write(changes, in: library) { onStep(.writeTagFile(in: $0)) }
            } catch {
                // The next update does it, from the log.
                try library.checkIsThere()
            }
        }
    }
}
