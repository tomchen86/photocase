import Foundation

extension Library {
    /// Brings the library up to date, builds the photo list and the thumbnails, and keeps both in the cache.
    /// `progress` is called when the items are found, before the library is brought up to date, and after each item, one
    /// call at a time. Afterwards the list has the records as bringing the library up to date once more would leave them,
    /// and this library has the rules and the tag list that the files hold at the end; any other change meanwhile needs
    /// another refresh. Where files that belong together did not all change yet, a restricted tag stays restricted until
    /// then.
    /// Before that, `found` is told how many files there are so far, one call at a time (PHOTOLIST-29.2).
    /// Where a record changes just as the refresh writes it, the refresh starts over once, and tells both so.
    /// Throws `LibraryError.notDownloaded` when one of the library's own files is in the cloud and cannot be fetched, also
    /// where that is so only at the end. Where that is the photo list, it goes by the one that the last refresh on this device
    /// gave, if there is one, and then the record of a photo that has none, or an undated one, is not known.
    /// `early` is given the photos of a library that has no list yet while they are read, one call at a time (PHOTOLIST-42.1).
    /// `time` is when it begins (PHOTOLIST-41.1).
    @discardableResult
    public mutating func refresh(
        at time: Date = Date(), progress: (@Sendable (RefreshProgress) -> Void)? = nil,
        found: (@Sendable (Int) -> Void)? = nil, early: (@Sendable (EarlyPhotos) -> Void)? = nil
    ) async throws -> RefreshReport {
        try await refreshed(at: time, progress: progress, found: found, early: early).report
    }

    /// Does the same, and gives the records that the list was made of too, and whether it went by the list of the last refresh
    /// here for want of the one in the cache.
    mutating func refreshed(
        at time: Date = Date(), progress: (@Sendable (RefreshProgress) -> Void)? = nil,
        found: (@Sendable (Int) -> Void)? = nil, early: (@Sendable (EarlyPhotos) -> Void)? = nil
    ) async throws -> (report: RefreshReport, records: RecordsNow, lacksListOfCache: Bool) {
        try checkIsThere()
        do {
            // The lists come first: without one, nothing may be written. They are read once: one that comes while the refresh
            // starts over can know of a lost record that `records` does not have.
            let lists = try lastPhotoLists()
            var records: StoredPhotoList?
            do {
                return try await refreshOnce(
                    at: time, after: lists, records: &records, progress: progress, found: found, early: early)
            } catch LibraryError.concurrentChange {
                // As when the app gives a photo a tag before its first record is written. Nobody did anything wrong, and
                // the watching does not hear of what this program writes. The next look finds the record.
                return try await refreshOnce(
                    at: time, after: lists, records: &records, progress: progress, found: found, early: early)
            }
        } catch {
            try checkIsThere()
            throw error
        }
    }

    /// `records` is a list of the records that a refresh found which did not come to its end, and gets those that this one
    /// found where it does not either.
    private mutating func refreshOnce(
        at time: Date, after lists: LastPhotoLists, records: inout StoredPhotoList?,
        progress: (@Sendable (RefreshProgress) -> Void)?, found: (@Sendable (Int) -> Void)?,
        early: (@Sendable (EarlyPhotos) -> Void)?
    ) async throws -> (report: RefreshReport, records: RecordsNow, lacksListOfCache: Bool) {
        // The folders are listed once, and what is read later is kept under the size and the time that a file has here,
        // where it still has them after it was read.
        let (last, own) = (lists.last, lists.own)
        let thumbnails = try Thumbnails(in: self)
        try checkFiles()
        let logs = try DeviceLogs(in: self)
        var folders = try PhotoFolders(in: self, found: found)
        var files = KnownFiles(folders.files, last: last, thumbnails: thumbnails, isUnlisted: folders.isUnlisted)
        var items = folders.files.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        if items.isEmpty, last?.folders.contains(where: { !$0.items.isEmpty }) == true {
            throw LibraryError.foundNoPhotos
        }
        progress?(RefreshProgress(done: 0, total: items.count))

        let comings = Comings(
            after: last, and: own, files: folders.files, isUnlisted: folders.isUnlisted, at: time)

        // Of a library that no device has refreshed, the newest photos come before the update, which opens every file for the
        // tags that it carries, and the others after it (PHOTOLIST-42.1).
        var (mains, earlyItems): ([MainFile], EarlyItems?) = ([], nil)
        let isGivenEarly = try early != nil && last == nil && !hasPhotoList && restrictsNothing(logs)
        if isGivenEarly {
            items.sortNewestFirst(files)
            let records = UpToDateRecords(folders, logs.lines, restricted: [], lists: (comings, files))
            let begun = EarlyItems(
                listWithoutReading(
                    files, (records.withoutFile, records), logs, in: folders, after: nil, and: nil, comings,
                    isUpToDate: false))
            early?(.begun(WatchedRefresh(library: self, report: RefreshReport(list: begun.list, upToDate: .init()))))
            earlyItems = begun
            try await read(
                items, upTo: min(100, items.count), into: &mains, files: &files, thumbnails: thumbnails,
                progress: progress, given: &earlyItems, early: early)
        }
        for item in itemsToReadFirst(items, files, folders, logs, comings) {
            _ = try await read(item, withDate: true, files: &files, thumbnails: thumbnails)
        }
        var upToDate = try bringUpToDate(
            logs: logs, folders: folders, files: &files, after: last, and: own, comings, records: &records)
        earlyItems = nil
        if isGivenEarly, rules.restrictedTags.isEmpty {
            let found = EarlyItems(
                listWithoutReading(
                    files, (upToDate.report.notMoved, upToDate.records), upToDate.logs, in: folders, after: records,
                    and: nil, comings, read: mains))
            var report = upToDate.report
            report.takeTags(from: folders.listedTags)
            early?(.found(WatchedRefresh(library: self, report: RefreshReport(list: found.list, upToDate: report))))
            earlyItems = found
        }
        try await read(
            items, upTo: items.count, into: &mains, files: &files, thumbnails: thumbnails, progress: progress,
            given: &earlyItems, early: early)

        // As if the library were brought up to date once more now (PHOTOLIST-6.4). The next refresh writes it.
        let before = folders.folders.mapValues(\.tags)
        let isOther = try folders.takeTagFilesNow(in: self)
        let hasVersions = try mergeTagFiles(of: folders, report: &upToDate.report)
        let atPlaces = folders.folders.mapValues(\.tags)
        let logsNow = try readRulesAgain(after: folders, since: logs, upToDate.settings)
        let isNew = isOther || hasVersions || !logsNow.since(logs).lines.isEmpty
        if isNew {
            // A record whose tag file cannot be read by now still waits.
            let unread = upToDate.report.notMoved.filter { folders.folders[$0.record.folder] == nil }
            (upToDate.report.notMoved, upToDate.records) = workOutRecords(in: folders, logsNow, comings, files: &files)
            upToDate.report.notMoved += unread
        }
        // A record that stays in a folder that listed nothing does not say where its photo is.
        let tags = folders.listedTags
        upToDate.report.takeTags(from: tags)
        var now = RecordsNow(
            tags: tags, reported: upToDate.report.notMoved, restricted: rules.restrictedTags, moves: logsNow.moves,
            looks: upToDate.records.looks(rules.restrictedTags),
            edited: upToDate.records.edited(mains, files, rules.restrictedTags, comings))
        if isNew { now.takeRestrictedOnesOfOthers(atPlaces, before, in: files) }
        let list = list(of: mains, files: files, records: now, in: folders, logsNow, after: records ?? last, and: own)
        // Where a drive lists no photo yet, the cache may be all that there is of them (PHOTOLIST-36.1).
        var isInCache = false
        if !items.isEmpty, let data = try list == last ? lists.data : list.data() {
            // One that this refresh does not know stays, also where the drive has brought it by now.
            isInCache = try data == lists.inCache || !lists.lacksListOfCache && write(photoList: data)
            remembered?.keep(listOfLastRefresh: data, inPlaceOf: isInCache ? nil : lists.inCache)
        }
        try checkIsThere()
        // Another list there still has its thumbnails (PHOTOLIST-32.3).
        if isInCache {
            cloudDrive.removeOtherVersions(of: try metadataURL(PhotoListCache.list))
            let needed = list.thumbnails(ofMainFiles: true)
            thumbnails.clean(keeping: needed) { list.thumbnails(ofMainFiles: false) }
        }
        let given = PhotoList(list, lacksListOfCache: lists.lacksListOfCache)
        return (RefreshReport(list: given, upToDate: upToDate.report), now, lists.lacksListOfCache)
    }

    /// Whether neither the settings, with their other versions, nor the logs restrict a tag.
    private func restrictsNothing(_ logs: DeviceLogs) throws -> Bool {
        var report = UpToDateReport()
        return try rules.restrictedTags.isEmpty
            && mergeSettings(logs, report: &report).merged.restrictedTags.isEmpty
    }

    /// The items that nobody has read, and whose main file has the filename of a photo that is missing: when it was taken can
    /// say that it is this one (step 9 in the Purpose of `docs/specs/records/spec.md`).
    private func itemsToReadFirst(
        _ items: [ItemFiles], _ files: KnownFiles, _ folders: PhotoFolders, _ logs: DeviceLogs, _ comings: Comings
    ) -> [ItemFiles] {
        let new = items.filter { item in
            let main = item.photo(item.candidates[0])
            return files.isToBeRead(main) && comings.isNew(main)
        }
        if new.isEmpty { return [] }
        let names = Set(new.map { $0.candidates[0] })
        var missing: Set<String> = []
        func note(_ name: String, in folder: String) {
            if names.contains(name), folders.files[folder]?[name] == nil { missing.insert(name) }
        }
        for folder in folders.ordered {
            for (name, _) in folder.tags.records { note(name, in: folder.path) }
        }
        for place in logs.lines.lazy.flatMap({ $0.records.map(\.photo) + $0.moves.map(\.to) }) {
            note(place.filename, in: place.folder)
        }
        return new.filter { missing.contains($0.candidates[0]) }
    }

    /// Brings the library up to date for a list after `last`. Where a record changes meanwhile, `records` gets a list of the
    /// records that were found, for whoever starts over: the next look can find less.
    mutating func bringUpToDate(
        logs: DeviceLogs, folders: PhotoFolders, files: inout KnownFiles, after last: StoredPhotoList?,
        and own: StoredPhotoList?, _ comings: Comings, records: inout StoredPhotoList?
    ) throws -> (report: UpToDateReport, settings: Settings, logs: DeviceLogs, records: UpToDateRecords) {
        do {
            return try bringUpToDate(logs: logs, folders: folders, files: &files, comings)
        } catch LibraryError.concurrentChange(let file) {
            let found = workOutRecords(in: folders, logs, comings, files: &files)
            records = listWithoutReading(files, found, logs, in: folders, after: last, and: own, comings).list
            throw LibraryError.concurrentChange(file: file)
        }
    }

    /// Has `folders` give each photo the record that it has once the library is up to date, and writes nothing. This library
    /// has the rules and the tag list by then. Returns the records that wait for a person, and all of them.
    func workOutRecords(in folders: PhotoFolders, _ logs: DeviceLogs, _ comings: Comings, files: inout KnownFiles)
        -> (reported: [RecordWithoutFile], records: UpToDateRecords)
    {
        var records = UpToDateRecords(
            folders, logs.lines, restricted: rules.restrictedTags, lists: (comings, files))
        let reported = records.withoutFile
        var changes = records.changesOfAll()
        records.readFirstRecords(in: self, ended: [], tagList: tagList, files: &files, into: &changes)
        records.followPhotos(rules.restrictedTags, in: &changes)
        folders.withhold(changes)
        return (reported, records)
    }

    /// A list with the records as `folders` have them, once these are up to date, and those records.
    /// - Parameters:
    ///   - read: The items of which the main file is known.
    ///   - isUpToDate: Whether what the photos and the `.xmp` files carry is in the records.
    func listWithoutReading(
        _ files: KnownFiles, _ found: (reported: [RecordWithoutFile], records: UpToDateRecords), _ logs: DeviceLogs,
        in folders: PhotoFolders, after last: StoredPhotoList?, and own: StoredPhotoList?, _ comings: Comings,
        read: [MainFile] = [], isUpToDate: Bool = true
    ) -> (list: StoredPhotoList, records: RecordsNow) {
        let items = folders.files.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        let read = Dictionary(
            uniqueKeysWithValues: read.map { (PhotoPath(folder: $0.photo.folder, filename: $0.files[0]), $0) })
        let mains = items.map {
            read[$0.photo($0.files[0])] ?? MainFile(photo: $0.photo($0.candidates[0]), files: $0.files)
        }
        let now = RecordsNow(
            tags: folders.folders.mapValues(\.tags), reported: found.reported, restricted: rules.restrictedTags,
            moves: logs.moves, looks: found.records.looks(rules.restrictedTags),
            edited: found.records.edited(mains, files, rules.restrictedTags, comings))
        let list = list(
            of: mains, files: files, records: now, in: folders, logs, after: last, and: own, isUpToDate: isUpToDate)
        return (list, now)
    }

    func list(
        of items: [MainFile], files: KnownFiles, records: RecordsNow, in folders: PhotoFolders, _ logs: DeviceLogs,
        after last: StoredPhotoList?, and own: StoredPhotoList?, isUpToDate: Bool = true
    ) -> StoredPhotoList {
        let restricted = Self.restrictedFiles(of: items, records)
        var list = StoredPhotoList(
            items: items, files: files, records: records, after: last, and: own, isUnlisted: folders.isUnlisted,
            apart: records.filesLeftApart(in: files, of: folder)
        ) {
            isUpToDate && records[$0] == nil && hasSidecarToRead($0, files, in: folders)
                || wasMoved($0, files, restricted)
                || records.edited?.unreadWithoutRecord.contains($0) == true
        }
        let sets = SetMarks(folders, logs.lines).sets
        list.sets = sets.isEmpty ? nil : sets
        return list
    }

    /// The photos and videos of the items with a restricted tag, by their names, and by the places where runs and undos have
    /// moved them.
    private static func restrictedFiles(of items: [MainFile], _ records: RecordsNow)
        -> (named: [String: [PhotoPath]], movedTo: [PhotoPath: [PhotoPath]])
    {
        guard !records.restricted.isEmpty else { return ([:], [:]) }
        let restricted = TagSet(records.restricted)
        let files = items.flatMap { item in
            let files = item.files.map { PhotoPath(folder: item.photo.folder, filename: $0) }.filter(\.isNamedAsPhoto)
            return files.contains { records[$0]?.record.values.tags.contains(where: restricted.covers) == true }
                ? files : []
        }
        let places = Set(files)
        let moves = records.moves.filter { places.contains($0.from) }
        return (
            Dictionary(grouping: files, by: \.filename),
            Dictionary(grouping: moves, by: \.to).mapValues { $0.map(\.from) }
        )
    }

    /// Whether a photo without a record, or with only a first one, can be a restricted one that the folders list at another
    /// place too. A person moved it while they were listed, and it kept its name, or a run or an undo did, and the log says so.
    /// Its record comes after it. Where both are there, this one is a copy.
    private func wasMoved(
        _ photo: PhotoPath, _ files: KnownFiles,
        _ restricted: (named: [String: [PhotoPath]], movedTo: [PhotoPath: [PhotoPath]])
    ) -> Bool {
        guard let stamp = files[photo]?.stamp else { return false }
        let others = (restricted.named[photo.filename] ?? []) + (restricted.movedTo[photo] ?? [])
        return others.contains { other in
            other != photo && files[other]?.stamp.isSame(as: stamp) == true
                && [photo, other].contains {
                    FileStamp(of: folder.appendingPathComponent($0.path)) != files[$0]?.stamp
                }
        }
    }

    /// Whether an `.xmp` file that a photo's first record would come from can carry something: all but those that are known
    /// to carry nothing, and that nobody has changed since they were listed.
    private func hasSidecarToRead(_ photo: PhotoPath, _ files: KnownFiles, in folders: PhotoFolders) -> Bool {
        let folder = folders.folders[photo.folder]
        return folder?.sidecars(of: photo.filename).contains { name in
            let path = PhotoPath(folder: photo.folder, filename: name)
            guard let file = files[path], file.known.carriesNothing == true else { return true }
            return FileStamp(of: self.folder.appendingPathComponent(path.path)) != file.stamp
        } ?? false
    }

    /// Takes the rules and the tag list as the files hold them now, so that they are not older than the tag files in
    /// `folders`, which were just read. What is damaged stays as it was. A file that is gone, or that the drive cannot fetch,
    /// ends the refresh, as at its start: it may be the only one that says that a tag in these is restricted. Returns the
    /// logs as they are now.
    ///
    /// A tag that was restricted in `last`, the settings as the update left them, stays so unless a log says that it no
    /// longer is: the drive can have put older settings here.
    private mutating func readRulesAgain(
        after folders: PhotoFolders, since before: DeviceLogs, _ last: Settings
    ) throws -> DeviceLogs {
        if let now = try valueNow(in: Self.tagListFile, TagList.init) { tagList = now }
        var now = try valueNow(in: Self.settingsFile, Settings.init) ?? last
        let logs = try before.current(in: self)
        var last = last
        last.apply(logs, afterRecordsOf: logs)
        now.merge(last)
        now.apply(logs)
        rules = now.rules
        restrictOlderNames(in: folders, of: logs.since(before))
        return logs
    }

    /// Restricts each tag that a record in a tag file still has, and that `lines`, which came since the update read the
    /// logs, gave another name, while that name is restricted: the tag file of another device can come after its log.
    mutating func restrictOlderNames(in folders: PhotoFolders, of lines: DeviceLogs) {
        let (names, restricted) = (TagNames(lines), TagSet(rules.restrictedTags))
        let older = lines.lines.flatMap(\.tagChanges).map(\.from).distinct.filter { tag in
            !restricted.covers(tag) && names.replacements(of: tag).contains(where: restricted.covers)
        }
        guard !older.isEmpty else { return }
        let left = TagSet(folders.folders.values.flatMap { $0.tags.records.flatMap(\.stored.record.values.tags) })
        rules.restrictedTags += older.filter(left.contains)
    }

    /// What a library file holds now, or nil where it is damaged, or the library never had it.
    private func valueNow<Value>(in file: String, _ value: (JSONObject) throws -> Value) throws -> Value? {
        do {
            return try readObject(file).map { object in try Self.parse(file) { try value(object) } }
        } catch LibraryError.unreadable {
            return nil
        }
    }

    /// Finds the main file of each item after those in `mains`, and reads what is not known yet, a few files at a time.
    /// - Parameter given: The list that `early` was given, or nil where it gets no item.
    private func read(
        _ items: [ItemFiles], upTo end: Int, into mains: inout [MainFile], files: inout KnownFiles,
        thumbnails: Thumbnails, progress: (@Sendable (RefreshProgress) -> Void)?, given: inout EarlyItems?,
        early: (@Sendable (EarlyPhotos) -> Void)?
    ) async throws {
        try await withThrowingTaskGroup(of: ItemReader.self) { group in
            var waiting = items[mains.count..<end].makeIterator()
            func start(_ item: ItemFiles) {
                let reader = ItemReader(item, files: files, library: self, thumbnails: thumbnails)
                group.addTask {
                    var reader = reader
                    try await reader.read()
                    return reader
                }
            }
            for _ in 0..<filesReadAtOnce { waiting.next().map(start) }
            while let reader = try await group.next() {
                for (name, file) in reader.files { files[reader.photo(name)] = file }
                let main = MainFile(photo: reader.photo(reader.main), files: reader.item.files)
                mains.append(main)
                if let item = given?.item(main, of: reader.item, in: files) { early?(.read(item)) }
                progress?(RefreshProgress(done: mains.count, total: items.count))
                try Task.checkCancellation()
                waiting.next().map(start)
            }
        }
    }

    /// Reads of one item only what a plan needs, and keeps it in `files` alone. Returns the main file.
    func read(_ item: ItemFiles, withDate: Bool, files: inout KnownFiles, thumbnails: Thumbnails) async throws
        -> String
    {
        var reader = ItemReader(item, files: files, library: self, thumbnails: thumbnails)
        try await reader.readForPlan(withDate: withDate)
        for (name, file) in reader.files { files[reader.photo(name)] = file }
        return reader.main
    }

    /// The photo list of the last refresh, as the cache holds it, or nil when the cache has none that the core can
    /// read. Reads no photo. Do not call it where an interface waits: it reads a file of some megabytes for tens of
    /// thousands of photos, asks the system about each kind of video in it, and fetches a list that is not downloaded.
    /// Where that one cannot be fetched, it is the list of the last refresh on this device, as `refresh` says, or, where
    /// there is none, this throws `LibraryError.notDownloaded`.
    public func photoList() throws -> PhotoList? {
        let lists = try lastPhotoLists()
        return lists.last.map { PhotoList($0, lacksListOfCache: lists.lacksListOfCache) }
    }

    /// The JPEG file with an item's thumbnail, which may not be downloaded, or nil when the item has none. It is that of
    /// the photo that the item tells about, also where the photo here is an older or a newer one.
    public func thumbnail(of item: PhotoItem) -> URL? {
        guard let stamp = item.state.stamp else { return nil }
        let file = folder.appendingPathComponent(PhotoListCache.thumbnails, isDirectory: true)
            .appendingPathComponent(Thumbnails.name(of: item.photo, stamp), isDirectory: false)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// What `thumbnail(of:)` gives for each of many items, with a single look into the folder of the thumbnails.
    package func thumbnails(of items: [PhotoItem]) -> [PhotoPath: URL] {
        let folder = folder.appendingPathComponent(PhotoListCache.thumbnails, isDirectory: true)
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        var files: [PhotoPath: URL] = [:]
        for item in items {
            guard let name = item.state.stamp.map({ Thumbnails.name(of: item.photo, $0) }), names.contains(name)
            else { continue }
            files[item.photo] = folder.appendingPathComponent(name, isDirectory: false)
        }
        return files
    }

    /// What is in the place of an item's main file now. It asks the disk and the drive, and opens no file. Do not call it
    /// where an interface waits.
    package func look(at item: PhotoItem) -> FileInPlace {
        let file = url(of: item.photo)
        return look(at: file, isDownloaded: cloudDrive.isDownloaded(file))
    }

    /// The same of many items, in their order.
    package func look(at items: [PhotoItem]) -> [FileInPlace] {
        let files = items.map { url(of: $0.photo) }
        return zip(files, cloudDrive.areDownloaded(files)).map { look(at: $0, isDownloaded: $1) }
    }

    private func look(at file: URL, isDownloaded: @autoclosure () -> Bool) -> FileInPlace {
        if isThere(file) == false { return .nothing }
        return isDownloaded() ? .file(FileStamp(of: file)) : .notDownloaded
    }
}

/// What a look at the place of a photo finds.
package enum FileInPlace: Hashable, Sendable {
    case nothing
    case notDownloaded
    /// With nil where the system does not tell its size and its time.
    case file(FileStamp?)
}

extension PhotoItem {
    /// Whether what is in its place is still the file that the photo list tells of, by its size and its time.
    package func isStill(_ place: FileInPlace) -> Bool {
        state.stamp != nil && place == .file(state.stamp)
    }
}

extension PhotoList {
    /// Whether two equal lists tell of the same states of the files: `==` leaves out the times at which they changed.
    package func hasFiles(of other: PhotoList) -> Bool {
        zip(items, other.items).allSatisfy { $0.state.stamp == $1.state.stamp }
    }
}

#if os(macOS)
    let filesReadAtOnce = max(2, ProcessInfo.processInfo.activeProcessorCount / 2)
#else
    /// A large photo takes hundreds of megabytes while it is decoded.
    let filesReadAtOnce = 2
#endif

/// An item once its main file is known.
struct MainFile {
    var photo: PhotoPath
    var files: [String]
}

extension StoredPhotoList {
    /// `last` is the list before this one, and `own` the one that the last refresh on this device gave, where that is
    /// another one. `mayGetRecord` tells of a photo without a record, or with one that states no time, as a first record does,
    /// whether it can turn out to have another (PHOTOLIST-6.4).
    init(
        items: [MainFile], files: KnownFiles, records: RecordsNow, after last: StoredPhotoList?,
        and own: StoredPhotoList?, isUnlisted: @escaping (String) -> Bool, apart: Set<PhotoPath> = [],
        mayGetRecord: (PhotoPath) -> Bool
    ) {
        let known = KnownRecords(
            after: last, and: own, items: items, files: files, records: records, isUnlisted: isUnlisted)
        let comings = records.edited?.comings
        let items = Dictionary(grouping: items, by: \.photo.folder)
        folders = files.folders.inOrder(of: \.key).map { path, files in
            let tags = records.tags[path]
            let items = (items[path] ?? []).inOrder(of: \.photo.filename).map { item in
                let isUnknown =
                    tags == nil || known.filesWithout.contains(item.photo)
                    || item.files.contains { name in
                        let photo = PhotoPath(folder: path, filename: name)
                        return apart.contains(photo)
                            || records[photo]?.record.changed == nil && photo.isNamedAsPhoto && mayGetRecord(photo)
                    }
                return Item(item, records: records, isUnknown: isUnknown)
            }
            let mains = Set(items.map(\.main))
            // Built only where a raw or a video has a tag.
            lazy var ofPhotos = tags?.tagsOfPhotos ?? [:]
            func fromPhoto(_ name: String, _ stored: StoredRecord?) -> [String]? {
                guard let own = stored?.record.values.tags, !own.isEmpty, PhotoPath(name).isRawOrVideo else {
                    return nil
                }
                let found = own.of(ofPhotos[PhotoPath.stem(of: name)] ?? [])
                return found.isEmpty ? nil : found.map(\.text)
            }
            return Folder(
                path: path,
                files: files.inOrder(of: \.key).map { name, file in
                    // Also one that only has the first name of its photo states which photo that is.
                    let stored = tags?[name]
                    let photo = stored?.stated.photo.flatMap(PhotoIdentifier.init)
                    let isOwn = photo?.place == PhotoPath(folder: path, filename: name) && photo?.stamp == file.stamp
                    return File(
                        name: name, size: file.stamp.size, modified: file.stamp.modified,
                        known: file.known == FileKnowledge() ? nil : file.known,
                        photo: isOwn && photo?.number == 1 ? nil : photo?.text,
                        tags: !mains.contains(name) && stored?.isNone == false
                            ? stored?.record.values.tags.map(\.text) : nil,
                        fromPhoto: fromPhoto(name, stored),
                        came: comings?.stated(comings?.came(PhotoPath(folder: path, filename: name))))
                },
                items: items)
        }
        unlisted = last?.kept(where: isUnlisted, without: files.origins.subtracting(known.keptWithFiles), comings)
        away = known.away.isEmpty ? nil : known.away
        restricted = records.restricted.isEmpty ? nil : records.restricted.map(\.text).inOrder
        let looks = records.looks + (last?.looksOfPrototype(besides: records.looks) ?? [])
        self.looks = looks.isEmpty ? nil : looks
        guard let edited = records.edited, let comings else { return }
        came = comings.came
        gone = edited.gone.isEmpty ? nil : edited.gone
        self.edited = edited.photos.isEmpty ? nil : edited.photos
    }

    /// What this list has of the folders that list nothing now, but for the files that are elsewhere (PHOTOLIST-36.1).
    fileprivate func kept(
        where isUnlisted: (String) -> Bool, without elsewhere: Set<PhotoPath>, _ comings: Comings?
    ) -> [Folder]? {
        let kept = allFolders.filter { isUnlisted($0.path) }.compactMap { folder -> Folder? in
            let files = folder.files.compactMap { file -> File? in
                let place = PhotoPath(folder: folder.path, filename: file.name)
                if elsewhere.contains(place) { return nil }
                var file = file
                file.came = comings?.stated(comings?.came(file, unlistedAt: place))
                return file
            }
            let names = Set(files.map(\.name))
            let items = folder.items.filter { names.contains($0.main) }.map { item in
                var item = item
                item.others = item.others?.filter(names.contains)
                if item.others?.isEmpty == true { item.others = nil }
                return item
            }
            return files.isEmpty ? nil : Folder(path: folder.path, files: files, items: items)
        }
        return kept.isEmpty ? nil : kept.inOrder(of: \.path)
    }

    /// The names of the thumbnails that all files of the list have, or could have, or those of the main files alone.
    fileprivate func thumbnails(ofMainFiles isMain: Bool) -> Set<String> {
        Set(
            allFolders.flatMap { folder in
                let mains = Set(folder.items.map(\.main))
                return folder.files.filter { !isMain || mains.contains($0.name) }.map { file in
                    Thumbnails.name(of: PhotoPath(folder: folder.path, filename: file.name), file.stamp)
                }
            })
    }
}

extension StoredPhotoList.Item {
    init(_ item: MainFile, records: RecordsNow, isUnknown: Bool) {
        main = item.photo.filename
        let others = item.files.filter { $0 != item.photo.filename }
        self.others = others.isEmpty ? nil : others
        recordIsUnreadable = isUnknown ? true : nil
        let own = records[item.photo]?.record
        record = (own?.values).map(StoredPhotoList.Values.init)
        let tagsOfOthers = others.flatMap { name in
            records[PhotoPath(folder: item.photo.folder, filename: name)]?.record.values.tags ?? []
        }
        let otherTags = tagsOfOthers.filter { own?.values.tags.contains($0) != true }.distinct
            .without(own?.values.tags ?? [])
        self.otherTags = otherTags.isEmpty ? nil : otherTags.map(\.text)
        // Also that of a record which says that there is none: a later one tells that somebody saw to it since.
        let stored = records.tags[item.photo.folder]?[item.photo.filename]
        changed = tagsOfOthers.isEmpty ? nil : stored?.record.changedInMilliseconds
        recordIsUndated = own.map { $0.changed == nil } == true ? true : nil
        favorite = stored?.record.values.isFavorite == true ? true : nil
    }
}

/// Reads what a refresh needs of one item and does not know.
private struct ItemReader: Sendable {
    let item: ItemFiles
    /// The files that can be the main file.
    private(set) var files: [String: KnownFiles.File]
    private(set) var main: String
    private let lastMain: String?
    private let library: Library
    private let thumbnails: Thumbnails
    /// Thumbnails that were made to find out whether a video plays, and are not kept yet.
    private var made: [String: Data] = [:]

    init(_ item: ItemFiles, files: KnownFiles, library: Library, thumbnails: Thumbnails) {
        self.item = item
        self.library = library
        self.thumbnails = thumbnails
        let folder = files.folders[item.folder] ?? [:]
        self.files = Dictionary(
            uniqueKeysWithValues: item.candidates.compactMap { name in folder[name].map { (name, $0) } })
        main = item.candidates[0]
        lastMain = item.candidates.count > 1 ? files.lastMain(of: item) : nil
    }

    func photo(_ name: String) -> PhotoPath { item.photo(name) }

    mutating func read() async throws {
        if item.candidates.count > 1 { main = try await chooseVideo() }
        try await complete()
    }

    /// Reads which file is the main one, and, where that is asked for, when it was taken. Makes no thumbnail for the cache.
    mutating func readForPlan(withDate: Bool) async throws {
        if item.candidates.count > 1 { main = try await chooseVideo() }
        if withDate, files[main]?.known.isRead == false { try await open(main, withThumbnail: false) }
    }

    // MARK: - The main file

    /// The order of 8.1 in the photo list's spec.
    private enum Rank: Int {
        case plays, isNotKnown, doesNotPlay, hasNoSupport
    }

    private func rank(_ name: String) -> Rank {
        guard let format = PhotoFormat(filename: name), let file = files[name] else { return .hasNoSupport }
        return switch Playback(file.known, format: format) {
        case .plays: .plays
        case nil: .isNotKnown
        case .unsupportedCodec, .damaged: .doesNotPlay
        case .unsupportedFormat: .hasNoSupport
        }
    }

    /// Keeps the choice of the last list, also where this device plays another of the videos: all devices share one
    /// record and one thumbnail of an item. Only a video that is read for the first time opens the choice again, and
    /// none is read for that once the main file is.
    private mutating func chooseVideo() async throws -> String {
        if let lastMain, files[lastMain]?.known.isRead == true { return lastMain }
        // The last choice comes first. Read later, it would stay the main file even if it were damaged.
        var hasRead = if let lastMain { try await open(lastMain, withThumbnail: true) } else { false }
        var best = item.candidates[0]
        for name in item.candidates {
            if rank(name) == .isNotKnown, try await open(name, withThumbnail: true) { hasRead = true }
            if rank(name).rawValue < rank(best).rawValue { best = name }
            // The first one that plays is the one, whatever the others are.
            if rank(best) == .plays { break }
        }
        return hasRead ? best : lastMain ?? best
    }

    // MARK: - Reading

    private mutating func complete() async throws {
        guard let file = files[main], let format = PhotoFormat(filename: main) else { return }
        let photo = photo(main)
        let hasThumbnail =
            thumbnails.has(photo, file.stamp) || thumbnails.bring(to: photo, file.stamp, from: file.origin)
        let canMakeOne =
            !file.known.isRead
            || file.known.facts != nil && file.known.hasNoThumbnail != true
                && file.known.facts?.coding?.hasDecoder != false
        if made[main] == nil, !file.known.isRead || !hasThumbnail && canMakeOne {
            try await open(main, withThumbnail: !hasThumbnail)
        }
        if !hasThumbnail, let jpeg = made[main] { try thumbnails.write(jpeg, of: photo, file.stamp) }
        // A file that cannot be opened has a date all the same: its own.
        if !format.isSupported, files[main]?.known.taken == nil { files[main]?.known.takeOwnTime(of: file.stamp) }
    }

    /// Opens a file and records what it tells. Returns false, and records nothing, where the file is not here, the
    /// system does not support its format, it cannot be read at the moment, or it is no longer the one that was listed.
    @discardableResult
    private mutating func open(_ name: String, withThumbnail: Bool) async throws -> Bool {
        guard var file = files[name], let format = PhotoFormat(filename: name), format.isSupported else { return false }
        let url = library.folder.appendingPathComponent(photo(name).path, isDirectory: false)
        let openable = OpenableFile(url: url, cloudDrive: library.cloudDrive)
        let reading: FileReading
        do {
            reading =
                format.family == .video
                ? try await VideoFile.read(openable, withThumbnail: withThumbnail)
                : try await PhotoFile.read(openable, as: format, withThumbnail: withThumbnail)
        } catch is CannotReadNow {
            return false
        }
        // Another file can have taken its place, and it that of another one: then all of this would go along with it.
        guard FileStamp(of: url) == file.stamp else { return false }
        // The facts that another device recorded stay: read here, a date in UTC could be another one.
        if !file.known.isRead {
            file.known.facts = reading.facts
            file.known.isDamaged = reading.facts == nil ? true : nil
            if let taken = reading.taken {
                file.known.take(taken, isStated: true, isOfTIFF: reading.takenIsOfTIFF)
            } else if file.known.taken == nil {
                file.known.takeOwnTime(of: file.stamp)
            }
        }
        switch reading.thumbnail {
        case .jpeg(let data): made[name] = data
        case .impossible: file.known.hasNoThumbnail = true
        case .notMade: break
        }
        files[name] = file
        return true
    }
}

extension FileKnowledge {
    /// Takes the file's modification time as the date.
    fileprivate mutating func takeOwnTime(of stamp: FileStamp) {
        guard let time = LocalTime(Date(timeIntervalSince1970: TimeInterval(stamp.modified))) else { return }
        take(time, isStated: false)
    }
}
