import Foundation
import Synchronization

/// What a library value would write, for one that writes nothing: it reads its own files here once it would have written
/// them. As its cloud drive, this removes nothing from the drive and asks for no download.
final class Draft: CloudDrive {
    private struct State {
        var files: [String: JSONObject] = [:]
        /// The versions that it would have removed.
        var removed: Set<FileVersion> = []
        var hasChanges = false
    }

    private let drive: any CloudDrive
    private let state = Mutex(State())

    init(_ drive: any CloudDrive) { self.drive = drive }

    /// Whether the library value would have changed anything in the library.
    var hasChanges: Bool { state.withLock { $0.hasChanges } }

    func noteChange() { state.withLock { $0.hasChanges = true } }

    subscript(file: String) -> JSONObject? {
        get { state.withLock { $0.files[file] } }
        set {
            state.withLock {
                $0.files[file] = newValue
                $0.hasChanges = true
            }
        }
    }

    func isDownloaded(_ file: URL) -> Bool { drive.isDownloaded(file) }
    func otherVersions(of file: URL) throws -> [FileVersion] {
        let removed = state.withLock { $0.removed }
        return try drive.otherVersions(of: file).filter { !removed.contains($0) }
    }
    func remove(_ versions: [FileVersion], of file: URL) throws {
        state.withLock {
            $0.removed.formUnion(versions)
            $0.hasChanges = true
        }
    }
    func download(_ file: URL) throws {}
}

extension Library {
    /// The same library, as a value that writes nothing and has what it would have written.
    var asDraft: Library {
        let draft = Draft(cloudDrive)
        var library = self
        (library.draft, library.cloudDrive, library.changesMade) = (draft, draft, ChangesMade(changesMade))
        return library
    }
}

/// A library once it is up to date, as it was read for that: what a plan is checked against, and what a run or an undo
/// begins with. Nothing here is read a second time.
struct UpdatedLibrary {
    let logs: DeviceLogs
    let folders: PhotoFolders
    let names: ComparedNames
    /// The files, with what the last refresh knew of them and what was read since.
    private(set) var files: KnownFiles
    var records: UpToDateRecords
    /// The records that wait for their files (RECORDS-25.4).
    let waiting: [RecordWithoutFile]
    /// The files that the last photo list has and the folders do not.
    let missing: MissingFiles
    private let restricted: [TagPath]
    /// The records that the last refresh found, or a look since then that did not come to its end.
    private let lastRecords: StoredPhotoList?
    /// The list that the last refresh on this device gave, where that is another one.
    private let ownList: StoredPhotoList?
    private let comings: Comings
    private let thumbnails: Thumbnails
    private let items: [ItemFiles]
    /// The number of the item of each file.
    private let itemOf: [PhotoPath: Int]
    /// The main files of the items of which that was read here.
    private var mains: [Int: String] = [:]

    /// Brings a library up to date. Like a refresh, this opens no file that is known to carry nothing. Where a record
    /// changes meanwhile, `found` gets those that were found, for whoever starts over: the next look can find less.
    init(_ library: inout Library, records found: inout StoredPhotoList?) throws {
        // Only the list in the cache could tell whether what a plan names is restricted.
        let lists = try library.lastPhotoLists(needsListOfCache: true)
        let last = lists.last
        ownList = lists.own
        thumbnails = try Thumbnails(in: library)
        try library.checkFiles()
        logs = try DeviceLogs(in: library)
        folders = try PhotoFolders(in: library)
        names = ComparedNames(folders)
        files = KnownFiles(folders.files, last: last, thumbnails: thumbnails, isUnlisted: folders.isUnlisted)
        comings = Comings(
            after: last, and: ownList, files: folders.files, isUnlisted: folders.isUnlisted, at: Date())
        let upToDate = try library.bringUpToDate(
            logs: logs, folders: folders, files: &files, after: last, and: ownList, comings, records: &found)
        waiting = upToDate.report.notMoved
        lastRecords = found ?? last
        // The settings of another device can come meanwhile, and before its tag files.
        library.restrictOlderNames(in: folders, of: try logs.current(in: library).since(logs))
        restricted = library.rules.restrictedTags
        records = UpToDateRecords(folders, logs.lines, restricted: restricted, lists: (comings, files))
        records.unreadWithoutRecord = upToDate.records.unreadWithoutRecord
        missing = MissingFiles(last, folders)
        items = folders.files.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        itemOf = Dictionary(
            items.enumerated().flatMap { index, item in item.files.map { (item.photo($0), index) } },
            uniquingKeysWith: { first, _ in first })
    }

    /// The state of a file that the folders list.
    func stamp(of file: PhotoPath) -> FileStamp {
        folders.files[file.folder]?[file.filename] ?? FileStamp(size: 0, modified: 0)
    }

    /// The item that a file belongs to, with its main file.
    func item(of file: PhotoPath) -> (main: PhotoPath, files: [String])? {
        itemOf[file].map { (items[$0].photo(main(of: $0)), items[$0].files) }
    }

    private func main(of item: Int) -> String {
        mains[item] ?? files.lastMain(of: items[item]) ?? items[item].candidates[0]
    }

    /// Reads what is not known of the items of some files: which of several videos is the main file, and, for `dated`, when
    /// the photo was taken.
    mutating func read(_ photos: Set<PhotoPath>, dated: Set<PhotoPath>, in library: Library) async throws {
        let numbers = Set(photos.compactMap { itemOf[$0] })
        let dated = Set(dated.compactMap { itemOf[$0] })
        for number in numbers where items[number].candidates.count > 1 || dated.contains(number) {
            mains[number] = try await library.read(
                items[number], withDate: dated.contains(number), files: &files, thumbnails: thumbnails)
        }
    }

    // MARK: Sets (ORGANIZE-38.1)

    /// What was said last of each folder.
    var marks: SetMarks { SetMarks(folders, logs.lines) }

    /// Tells whether a folder has a photo of its own once files are where they go.
    func hasPhoto(after files: [PlannedFile]) -> (String) -> Bool {
        let moved = files.filter { $0.from != $0.to && $0.from.isNamedAsPhoto }
        let (gone, filled) = (Set(moved.map(\.from)), Set(moved.map(\.to.folder)))
        return { folder in
            filled.contains(folder)
                || (folders.files[folder] ?? [:]).keys.contains { name in
                    let photo = PhotoPath(folder: folder, filename: name)
                    return photo.isNamedAsPhoto && !gone.contains(photo)
                }
        }
    }

    /// What a run that gives files other places says of folders, in the order of their paths: it ends each set that it leaves
    /// "without a photo of its own", and makes one "of each folder that had no photo of its own before the run and then has only
    /// photos from such sets".
    func sets(by files: [PlannedFile], at time: Date) -> [LoggedSet] {
        let (marks, hasPhoto) = (marks, hasPhoto(after: files))
        let moved = files.filter { $0.from != $0.to && $0.from.isNamedAsPhoto }
        let ended = Set(moved.map(\.from.folder)).filter { marks.isSet($0) && !hasPhoto($0) }
        if ended.isEmpty { return [] }
        let new = Dictionary(grouping: moved, by: \.to.folder).filter { folder, files in
            !folder.isEmpty && !folders.hasPhoto(folder) && files.allSatisfy { ended.contains($0.from.folder) }
        }.keys
        return ended.union(new).inOrder.map { folder in
            LoggedSet(!ended.contains(folder), of: folder, after: marks.last(of: folder), at: time)
        }
    }

    /// The photo list that a refresh at this moment would give, and the records that it goes by.
    func list(in library: Library) -> (records: RecordsNow, list: PhotoList) {
        let mains = items.indices.map { MainFile(photo: items[$0].photo(main(of: $0)), files: items[$0].files) }
        let now = RecordsNow(
            tags: folders.folders.mapValues(\.tags), reported: waiting, restricted: restricted, moves: logs.moves,
            looks: records.looks(restricted), edited: records.edited(mains, files, restricted, comings))
        let list = library.list(
            of: mains, files: files, records: now, in: folders, logs, after: lastRecords, and: ownList)
        return (now, PhotoList(list))
    }
}

/// What becomes of an item, as a line of the log states it.
struct LoggedItem {
    /// The path under which a report names it.
    let name: PhotoPath
    /// Where its files are, and where they go, the main file first.
    let files: [PlannedFile]
    let moves: [LoggedMove]
    let entry: LoggedRecord?
}

extension UpdatedLibrary {
    /// How the log states that the files of an item go to other places, and that the record of its main file gets values, or
    /// nil where neither is so. An undo can leave the photo without a record (RECORDS-51.1).
    mutating func log(
        _ files: [PlannedFile], _ values: RecordValues?, leavesNone: Bool = false, as name: PhotoPath, at time: Date
    ) throws -> LoggedItem? {
        var entry: LoggedRecord?
        if let values {
            var changes = RecordChanges()
            entry = try records.edit(files[0].from, at: time, in: &changes, leavesNone: leavesNone) { $0 = values }
        }
        entry?.photo = files[0].to
        let moves = files.filter { $0.from != $0.to }.map { records.move($0, stamp(of: $0.from)) }
        return moves.isEmpty && entry == nil ? nil : LoggedItem(name: name, files: files, moves: moves, entry: entry)
    }

    /// The tags that the records of these items have, or get.
    func tags(of items: [LoggedItem]) -> [TagPath] {
        items.flatMap { item in
            (item.entry?.after.tags ?? [])
                + item.files.flatMap { records.record(at: $0.from, after: RecordChanges())?.record.values.tags ?? [] }
        }.distinct
    }

    /// The items of a line, with the records that their files have once all of it is done, as any update would say it from
    /// the log. Of a photo that stays where it is, also the raws and the videos whose records follow (RECORDS-56.1).
    func items(_ items: [LoggedItem], by line: LoggedChange, restricted: [TagPath]) -> [MovedItem] {
        var records = UpToDateRecords(
            folders, logs.lines + [line], restricted: restricted,
            moved: Dictionary(line.moves.map { ($0.from, $0.to) }, uniquingKeysWith: { first, _ in first }))
        var changes = RecordChanges()
        for file in items.flatMap(\.files) { changes.add(records.changes(at: file.to), ofPhotoAt: file.to) }
        let followed = records.followPhotos(restricted, changedBy: line.records, in: &changes).filter(\.isChanged)
        let parts = Dictionary(grouping: followed, by: \.photo).mapValues { $0.map(\.place) }
        return items.map { item in
            let others = (parts[item.files[0].to] ?? []).filter { !item.files.map(\.to).contains($0) }
            let files = (item.files + others.map { PlannedFile(from: $0, to: $0) }).map { file in
                MovedItem.File(
                    from: file.from, to: file.to, stamp: stamp(of: file.from),
                    before: folders.folders[file.from.folder]?.tags[file.from.filename],
                    after: records.record(at: file.to, after: changes))
            }
            return MovedItem(name: item.name, files: files, entry: item.entry)
        }
    }

    /// The tag files that change, or go, where this is done to items, and said of folders: all that a run or an undo writes but
    /// its line in the log. Of a tag file that stays as it is, it is enough what this device remembers (LIBRARY-31.2,
    /// LIBRARY-36.1).
    func tagFiles(changedBy items: [MovedItem], _ sets: [LoggedSet], in library: Library) -> [String] {
        let files = items.flatMap(\.files)
        var changed = Set(removedFolders(by: files.map { PlannedFile(from: $0.from, to: $0.to) }, in: library))
        changed.formUnion(sets.map(\.folder))
        for file in files where file.isMoved || file.before != file.after {
            if file.before != nil { changed.insert(file.from.folder) }
            if file.after != nil { changed.insert(file.to.folder) }
        }
        return changed.sorted().map(TagFile.path(in:))
    }
}
