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
    /// What the line says of each file that goes to another place, by its old one.
    private let moves: [PhotoPath: LoggedMove]
    /// The folders as they were when the run or the undo began.
    private let folders: PhotoFolders
    let onStep: (OrganizingStep) -> Void
    private(set) var left: [(item: MovedItem, reason: LeftItem.Reason)] = []
    /// Where the files were that are at their new places now.
    private(set) var moved: Set<PhotoPath> = []
    private(set) var madeFolders: Set<String> = []
    /// The records that files have got at their new places, by their old ones.
    private var given: [PhotoPath: StoredRecord] = [:]
    /// What the line says of folders, and what one more line says after it of those of which that is not so.
    private var marks: [String: SetMark] = [:]
    private var takenBack: [String] = []
    /// The tag files as they were last read or written here, what told that state of the file from another, and whether the file
    /// itself was read, and not only what this device remembers of it.
    private var tagFiles: [String: (tags: TagFile, state: FileState?, isFetched: Bool)] = [:]

    init(
        _ line: LoggedChange?, in library: Library, _ folders: PhotoFolders, onStep: @escaping (OrganizingStep) -> Void
    ) {
        self.library = library
        self.line = line
        moves = Dictionary((line?.moves ?? []).map { ($0.from, $0) }, uniquingKeysWith: { first, _ in first })
        for set in line?.sets ?? [] { marks[set.folder] = set.mark }
        self.folders = folders
        self.onStep = onStep
    }

    /// Does all items, once the log has the line on the disk (RECORDS-38.1), and takes back in the log what the line says of
    /// those that it leaves (RECORDS-42.1).
    func move(_ items: [MovedItem]) throws {
        nameRecords(of: items)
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
        // The record that goes along has to be the one that is there.
        for folder in Set(item.files.filter { $0.before != nil }.map(\.from.folder)) { try fetchTags(in: folder) }
        for file in item.files {
            let record = try tags(in: file.from.folder)[file.from.filename]
            guard isAsChecked(file, record) else { throw Refusal(reason: .changed) }
            try checkName(of: file, in: tags(in: file.to.folder))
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
    /// place since the file was moved, […] with this file […] at the new one" (ORGANIZE-9.1). The records come after all
    /// items.
    private func putBack(_ item: MovedItem) {
        let files = item.files.filter { moved.contains($0.from) }
        guard let folder = files.first?.to.folder else { return }
        // The tag file of the old folder can be the one that cannot be written. The log holds all of this record.
        try? changeTags(in: folder) { tags in
            for file in files {
                if let record = given[file.from], tags[file.to.filename] == record { tags[file.to.filename] = nil }
            }
        }
        for file in files.reversed() {
            // Somebody can have removed a folder in which no photo was left.
            try? makeFolder(file.from.folder)
            onStep(.move(file.to, to: file.from))
            // One that somebody has taken elsewhere does not stay there, and the log says so.
            if isThere(file.to.path), hasOtherRecord(file) { continue }
            if (try? rename(file.to, to: file.from)) != nil || !isThere(file.to.path) { moved.remove(file.from) }
        }
    }

    /// Whether the record of another photo has come to the old name of a file that has gone from there. Back at that place, the
    /// file would get this record, or the next update would drop it (RECORDS-23.5). Where nobody can tell, the file stays at its
    /// new place, unless such a record has come there.
    private func hasOtherRecord(_ file: MovedItem.File) -> Bool {
        hasOtherRecord(file, at: file.from) ?? (hasOtherRecord(file, at: file.to) != true)
    }

    /// Nil where the tag file cannot be read.
    private func hasOtherRecord(_ file: MovedItem.File, at place: PhotoPath) -> Bool? {
        guard (try? fetchTags(in: place.folder)) != nil, let tags = try? tags(in: place.folder) else { return nil }
        guard let there = tags[place.filename] else { return false }
        return there.statesPhoto ? isOfAnotherPhoto(there, than: file) : !isAsChecked(file, there)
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
        try library.url(ofFolder: folder)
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
        // The tag file does not have a record that was withheld from it (RECORDS-43.2).
        let withheld = folders.folders[file.from.folder]?.withheld[file.from.filename].map { [$0] } ?? []
        let own = [file.before, file.after] + withheld
        if own.contains(record) { return true }
        if let record, isOfAnotherPhoto(record, than: file) { return false }
        return own.contains {
            ($0?.record.values ?? RecordValues()) == (record?.record.values ?? RecordValues())
                && $0?.record.changed == record?.record.changed
        }
    }

    /// Whether a record says that it is about another photo than this file, since a drive can bring it before its photo. The
    /// values and the time do not tell apart the records of photos that were tagged together.
    private func isOfAnotherPhoto(_ record: StoredRecord, than file: MovedItem.File) -> Bool {
        // The app can list a photo at both places while it moves. What it takes for a copy gets an identifier of its own.
        if record.stamp?.isSame(as: file.stamp) == true { return false }
        guard let photo = record.stated.photo.flatMap(PhotoIdentifier.init) else {
            return record.record.size.map { $0 != file.stamp.size } ?? false
        }
        return ![moves[file.from]?.stated.photo, file.before?.stated.photo, file.after?.stated.photo]
            .contains { $0.flatMap(PhotoIdentifier.init)?.isSame(photo) == true }
    }

    /// Throws where the record of another photo has the name that a file gets, since a drive can bring that before its photo.
    /// Once the file is there, the next update would give it this record, or drop it (RECORDS-23.5).
    private func checkName(of file: MovedItem.File, in tags: TagFile) throws {
        guard file.isMoved, let there = tags[file.to.filename] else { return }
        guard there.stated.photo == moves[file.from]?.stated.photo else { throw Refusal(reason: .nameTaken) }
    }

    /// Lets each record that states no identifier, or a text that is none, say which photo it is about, and how many files are
    /// like that one. The log states the time of the photo from here on. Without this number one of those files would be taken
    /// for the photo, and get its record, as soon as another program changes the photo: before its turn, or after the run left
    /// it or was cut off.
    private func nameRecords(of items: [MovedItem]) {
        let files = items.flatMap(\.files).filter { $0.before?.statesPhoto == false }
        for (folder, files) in Dictionary(grouping: files, by: \.from.folder).sorted(by: { $0.key < $1.key }) {
            // Where the tag file cannot be written, the turn of each item says so.
            try? changeTags(in: folder) { tags in
                for file in files {
                    guard var record = tags[file.from.filename], !record.statesPhoto, isAsChecked(file, record),
                        let after = file.after
                    else { continue }
                    record.record.size = after.record.size
                    (record.modified, record.stated) = (after.modified, after.stated)
                    tags[file.from.filename] = record
                }
            }
        }
    }

    /// Puts the records of an item into the tag file of the folder where it is now, and then takes them out of the old one.
    /// The app can have brought the library up to date meanwhile, and have done a part of this.
    private func moveRecords(of item: MovedItem) throws {
        let files = item.files
        let folder = files[0].to.folder
        try changeTags(in: folder) { tags in
            for file in files {
                let isHere = file.from.folder == folder
                // The drive can have thrown it out again since the turn began.
                if !isHere, file.before != nil { try fetchTags(in: file.from.folder) }
                let old = isHere ? tags[file.from.filename] : try self.tags(in: file.from.folder)[file.from.filename]
                guard old == nil || isAsChecked(file, old) else { throw Refusal(reason: .changed) }
                given[file.from] = record(of: file, from: old)
                if isHere, file.isMoved, old != nil { tags[file.from.filename] = nil }
            }
            for file in files {
                try checkName(of: file, in: tags)
                guard let record = given[file.from] else { continue }
                // The app has put it there, and somebody can have changed it since.
                if file.isMoved, let there = tags[file.to.filename],
                    !record.record.changed.isLater(than: there.record.changed)
                {
                    continue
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

    /// The record that a file gets. Where its old one has changed since the check, that can only be in the fields that the
    /// core does not recognize, and these go along as they are now.
    private func record(of file: MovedItem.File, from old: StoredRecord?) -> StoredRecord? {
        guard var record = old, record != file.before else { return file.after }
        if let after = file.after {
            (record.record, record.modified) = (after.record, after.modified)
            (record.stated, record.originalFilename) = (after.stated, after.originalFilename)
            record.saysNone = after.saysNone
        } else {
            record.record.filename = file.to.filename
        }
        return record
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

    /// The records of a folder, as its tag file holds them now, or as this device remembers them. Read again only where the file
    /// has changed.
    func tags(in folder: String) throws -> TagFile {
        let state = FileState(try library.metadataURL(TagFile.path(in: folder)))
        if let known = tagFiles[folder], known.state == state { return known.tags }
        return try readTags(in: folder, state, isFetched: false)
    }

    /// Has the drive bring a tag file that is about to change or to go, and reads the file itself, so that nothing goes by what
    /// this device remembers of it (LIBRARY-36.1). The drive can bring the file or throw it out at any moment, so nobody can
    /// tell which of the two `tags` has read.
    func fetchTags(in folder: String) throws {
        let path = TagFile.path(in: folder)
        let isOther = try library.fetch([path])
        let state = FileState(try library.metadataURL(path))
        if !isOther, let known = tagFiles[folder], known.isFetched, known.state == state { return }
        _ = try readTags(in: folder, state, isFetched: true)
    }

    private func readTags(in folder: String, _ state: FileState?, isFetched: Bool) throws -> TagFile {
        let path = TagFile.path(in: folder)
        let json = try library.readObject(path, isFetched: isFetched)
        let tags = try json.map { json in try Library.parse(path) { try TagFile(json: json) } } ?? TagFile()
        tagFiles[folder] = (tags, state, isFetched)
        return tags
    }

    /// Changes the records of a folder, as its tag file holds them while nobody else can write it.
    private func changeTags(in folder: String, _ change: (inout TagFile) throws -> Void) throws {
        var expected = try tags(in: folder)
        try change(&expected)
        guard expected.isChanged else { return }
        onStep(.writeTagFile(in: folder))
        try library.write(to: TagFile.path(in: folder)) { url in
            try fetchTags(in: folder)
            var tags = try self.tags(in: folder)
            try change(&tags)
            guard tags.isChanged else { return }
            try tags.write(to: url)
            tagFiles[folder] = (tags, FileState(url), true)
        }
    }

    // MARK: - Sets

    /// Has the folders of the line that are there say in their tag files what it says of them, once it is known which of them
    /// have a photo. What fails, the next update does, from the log. Returns those of which the line was taken back.
    func writeMarks() throws -> [String] {
        for (folder, mark) in marks.sorted(by: { $0.key < $1.key }) where isThere(folder) {
            do {
                try changeTags(in: folder) { tags in
                    // One that got no photo has nothing to say.
                    if tags.mark != nil || mark.isSet, mark.isNewer(than: tags.mark) { tags.mark = mark }
                }
            } catch {
                try library.checkIsThere()
            }
        }
        return takenBack
    }

    // MARK: - What is left

    /// Says in one more line what is not so of what the first one says, and gives the photos that are left their records:
    /// "the values that the first line gives it as `before`, and as `after` those that the photo's record would have then
    /// without that first line" (RECORDS-42.1).
    private func takeBack(from line: LoggedChange) throws {
        // The line states what records hold. Where the drive cannot bring one of them, what this device remembers has to do:
        // without the line, the log would go on saying what is not so.
        let folders = Set(left.flatMap(\.item.files).flatMap { [$0.from.folder, $0.to.folder] })
        _ = try? library.fetch(folders.map(TagFile.path(in:)))
        let now = try PhotoFolders(in: library)
        let lines = try DeviceLogs(in: library).lines
        // Another device can have written about the photo meanwhile, under another name of it, or in its log alone. Somebody can
        // have taken it elsewhere, or have removed the folder with its record.
        let held = UpToDateRecords(now, lines, restricted: [])
        // Nil where a drive has put an older log in the place of this one.
        let number = lines.firstIndex { $0.id == line.id }
        let stated = held.which.stated
        let photosOfMoves = Dictionary(
            (number.map(stated.photos(ofMovesIn:)) ?? [:]).map { (line.moves[$0.key].from, $0.value) },
            uniquingKeysWith: { first, _ in first })
        let photosOfEntries = Dictionary(
            zip(line.records.map(\.photo), number.map(stated.photos(ofEntriesIn:)) ?? []),
            uniquingKeysWith: { first, _ in first })
        func record(of photo: Int?, _ file: MovedItem.File) -> StoredRecord? {
            guard let photo, let number else { return file.before }
            var record = held.record(of: photo, without: number, file.before)
            // It can be from another place, and one that only a log states has no name.
            record?.record.filename = file.from.filename
            return record
        }
        var (back, entries): ([LoggedMove], [LoggedRecord]) = ([], [])
        for (item, _) in left {
            for file in item.files where file.isMoved && !moved.contains(file.from) {
                guard var move = moves[file.from] else { continue }
                (move.from, move.to) = (move.to, move.from)
                move.stored = record(of: photosOfMoves[file.from], file)
                back.append(move)
            }
            if var entry = item.entry {
                let main = item.files[0]
                let record = record(of: photosOfEntries[entry.photo], main)
                entry.photo = moved.contains(main.from) ? main.to : main.from
                (entry.before, entry.after) = (entry.after, record?.record.values ?? RecordValues())
                entry.state = LoggedState(
                    since: entry.changed, hadNone: entry.state.hasNone, hasNone: record?.isNone ?? true)
                entry.changed = entry.changed.following(entry.changed)
                entries.append(entry)
            }
        }
        // A set that still has a photo is one, and a folder that got none is no set (ORGANIZE-38.1).
        let sets = line.sets.filter { now.hasPhoto($0.folder) != $0.isSet }
            .map { LoggedSet(!$0.isSet, of: $0.folder, after: $0.mark, at: line.time) }
        for set in sets { marks[set.folder] = set.mark }
        takenBack = sets.map(\.folder)
        if let line = try library.line(entries, moves: back, sets: sets, undoing: line.id, at: line.time) {
            onStep(.log)
            try library.log(line)
        }
        let logs = try DeviceLogs(in: library)
        let restricted = library.restrictedTags(after: logs)
        var upToDate = UpToDateRecords(now, logs.lines, restricted: restricted)
        var changes = RecordChanges()
        for file in left.flatMap(\.item.files) {
            let place = moved.contains(file.from) ? file.to : file.from
            changes.add(upToDate.changes(at: place), ofPhotoAt: place)
        }
        upToDate.complete(&changes)
        upToDate.followPhotos(restricted, changedBy: entries, in: &changes)
        do {
            // Another device's log can have come meanwhile, and what hides a photo is written first (LIBRARY-26.2).
            try library.restrict(before: changes.tags, after: logs) { onStep(.writeSettings) }
            // All at once: a second write of a folder would not see what others changed before the first (RECORDS-37.1).
            try upToDate.write(changes, in: library) { onStep(.writeTagFile(in: $0)) }
        } catch {
            // The next update does it, from the log.
            try library.checkIsThere()
        }
    }
}
