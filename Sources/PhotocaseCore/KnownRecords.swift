import Foundation

/// The records of a library once it is up to date.
struct RecordsNow {
    /// By folder, without the tag files that cannot be read.
    var tags: [String: TagFile]
    /// Those that the update reports (RECORDS-25.4).
    var reported: [RecordWithoutFile]
    var restricted: [TagPath]
    /// What runs and their undos moved, in the order of the changes.
    var moves: [LoggedMove]
    /// What the photo list cannot tell by itself of what looks like photos.
    var looks: [StoredPhotoList.Look] = []
    var edited: EditedPhotos?

    /// Has each file that a refresh listed hidden where another photo has come to its place since, as after a run that gives
    /// the name of one photo to another, and one of the two has a restricted tag. The photo that is there now has its record
    /// in `atPlaces`, the tag files as they are now. The listed one had its own in `before`, as the update left them. That can
    /// be in no tag file any more, but "a record that has gone meanwhile counts as it was" (PHOTOLIST-6.4).
    mutating func takeRestrictedOnesOfOthers(
        _ atPlaces: [String: TagFile], _ before: [String: TagFile], in files: KnownFiles
    ) {
        let restricted = TagSet(restricted)
        func isPrivate(_ record: StoredRecord?) -> Bool {
            record?.record.values.tags.contains(where: restricted.covers) == true
        }
        for (path, files) in files.folders {
            for (name, file) in files {
                guard let now = atPlaces[path]?[name] else { continue }
                if isPrivate(now) {
                    if now.isOfAnotherPhoto(than: tags[path]?[name], file.stamp) { tags[path]?[name] = now }
                } else if let old = before[path]?[name], isPrivate(old), !isPrivate(tags[path]?[name]),
                    now.isOfAnotherPhoto(than: old, file.stamp)
                {
                    tags[path]?[name] = old
                }
            }
        }
    }

    /// The record at a place, as the list and a plan know it: one that only has the first name of its photo is none
    /// (RECORDS-40.1), nor is one that says so (RECORDS-51.1).
    subscript(place: PhotoPath) -> StoredRecord? {
        tags[place.folder]?[place.filename].flatMap { $0.isNone ? nil : $0 }
    }

    /// The files that "could be that of a record that waits for its file and has a restricted tag (RECORDS-25.4)" (Purpose of
    /// `docs/specs/organize/spec.md`).
    var filesOfPrivateRecords: Set<PhotoPath> {
        let restricted = TagSet(restricted)
        let waiting = reported.filter { report in
            self[report.record]?.record.values.tags.contains(where: restricted.covers) == true
        }
        return Set(waiting.flatMap(\.couldTake))
    }

    /// The files of private items of which a run or an undo has moved only some, since it was cut off, or could not put one
    /// back (PHOTOLIST-38.2). Without those that have a restricted tag themselves. Where the run itself gives a Live Photo the
    /// tag, its video has no record yet, so nothing else would hide it while it is apart from its photo.
    func filesLeftApart(in files: KnownFiles, of library: URL) -> Set<PhotoPath> {
        guard !self.restricted.isEmpty else { return [] }
        let restricted = TagSet(restricted)
        func isPrivate(_ place: PhotoPath) -> Bool {
            self[place]?.record.values.tags.contains(where: restricted.covers) == true
        }
        /// Whether the record at a place is about the photo of a move, or nil where one of the two does not say.
        func isOwn(_ place: PhotoPath, _ move: LoggedMove) -> Bool? {
            guard let photo = move.stated.photo, let there = tags[place.folder]?[place.filename]?.stated.photo else {
                return nil
            }
            guard photo != there else { return true }
            return PhotoIdentifier(there).flatMap { there in PhotoIdentifier(photo).map(there.isSame) }
        }
        /// Whether nothing says that a file is not that of a move, changed by another program: that one had no record but what
        /// a raw or a video has from its photo, or nobody can read the records here.
        func canBeChanged(_ place: PhotoPath, _ move: LoggedMove) -> Bool {
            guard let tags = tags[place.folder] else { return true }
            let hadNone = move.stored.map { place.isRawOrVideo && $0.record.values.hasNone(but: restricted) } ?? true
            return hadNone && tags[place.filename] == nil
        }
        /// Where the file of a move is: at the place of its record, since another program can have changed the file, or somebody
        /// can have copied it, or else where one is like it, or where the only one is. Nil where nothing says which of two it
        /// is, or that it is this one.
        func place(of move: LoggedMove) -> PhotoPath? {
            let places = [move.from, move.to].filter { files[$0] != nil }
            if let own = places.first(where: { isOwn($0, move) == true }) { return own }
            let alike = places.filter { files[$0].map { move.isFit(by: $0.stamp) } == true }
            let found = alike.isEmpty ? places.filter { canBeChanged($0, move) } : alike
            return found.count == 1 ? found[0] : nil
        }
        // The folders are listed one after the other, so one that moves meanwhile can be at neither place.
        func isMissed(_ move: LoggedMove) -> Bool {
            files[move.from] == nil && files[move.to] == nil
                && [move.from, move.to].contains { FileStamp(of: library.appendingPathComponent($0.path)) != nil }
        }
        // It can still be at the old place, where the update could not take it along, or in a folder of which nobody knows the
        // records: they cannot be read, or the photo is the first one there, and came after the folders were listed.
        func canHavePrivateRecord(_ move: LoggedMove, of item: [LoggedMove]) -> Bool {
            [move.from, move.to].contains { place in
                tags[place.folder] == nil
                    || isPrivate(place) && isOwn(place, move) != false && !isOnlyBesidePrivate(place, item)
            }
        }
        /// Whether a raw or a video has all its restricted tags from a photo that is not one of the item (RECORDS-56.1).
        func isOnlyBesidePrivate(_ place: PhotoPath, _ item: [LoggedMove]) -> Bool {
            guard place.isRawOrVideo, let records = tags[place.folder], let own = records[place.filename] else {
                return false
            }
            let photos = records.names.map { PhotoPath(folder: place.folder, filename: $0) }
                .filter { $0.stem == place.stem && $0.family == .photo }
            return own.record.values.tags.filter(restricted.covers).allSatisfy { tag in
                let having = photos.filter { TagSet(self[$0]?.record.values.tags ?? []).contains(tag) }
                return !having.isEmpty
                    && !having.contains { photo in
                        item.contains { [$0.from, $0.to].contains(photo) && isOwn(photo, $0) != false }
                    }
            }
        }
        var (result, next): (Set<PhotoPath>, Int) = ([], 0)
        while next < moves.count {
            let first = next
            repeat { next += 1 } while next < moves.count && moves[next].isOfTheItem(of: moves[next - 1])
            let photos = moves[first..<next].filter(\.from.isNamedAsPhoto)
            let places = Set(photos.compactMap(place))
            guard !places.isEmpty,
                !places.isDisjoint(with: photos.map(\.from)) && !places.isDisjoint(with: photos.map(\.to))
                    || photos.contains(where: isMissed),
                photos.contains(where: { canHavePrivateRecord($0, of: photos) })
            else { continue }
            result.formUnion(places.filter { !isPrivate($0) })
        }
        return result
    }
}

extension StoredRecord {
    /// Whether it is about another photo than `own`, the record that a file had, or than the file itself where that had none.
    fileprivate func isOfAnotherPhoto(than own: StoredRecord?, _ stamp: FileStamp) -> Bool {
        guard let own else { return self.stamp.map { !$0.isSame(as: stamp) } ?? false }
        guard stated.photo != own.stated.photo else { return false }
        if let photo = stated.photo.flatMap(PhotoIdentifier.init),
            let old = own.stated.photo.flatMap(PhotoIdentifier.init)
        {
            return !photo.isSame(old)
        }
        return record.size != own.record.size
    }
}

/// What has become of the records that the core knows, once a refresh has brought the library up to date. Each is "the
/// record that a refresh, this one included, last found for a file" (Purpose of `docs/specs/photo-list/spec.md`), and the
/// last photo list has them all, but for those of which only the last refresh on this device knew. Each is looked for once,
/// however many files can be its photo, and those that can be about the same files are looked for together. Reads no file.
struct KnownRecords {
    /// The records that are lost, that wait for a person, or whose raw or video is gone while its photo is there, as the photo
    /// list keeps them.
    private(set) var away: [StoredPhotoList.Away] = []
    /// The files that can be the photo of a lost record, and the main files of the items that have or had such a file: the
    /// record of an item with one of these as its main file is not known (PHOTOLIST-37.3).
    private(set) var filesWithout: Set<PhotoPath> = []
    /// Files of folders that list nothing for now whose records are found nowhere else. The list keeps these with the files,
    /// also where a file like one of them appeared at another path: its record says that it is another photo.
    private(set) var keptWithFiles: Set<PhotoPath> = []

    private enum State {
        case isAtItsFile, waits, isLost
    }

    private struct Known {
        /// Where the record was when a refresh last found it.
        var place: PhotoPath
        /// The identifier of its photo.
        var photo: PhotoIdentifier
        /// What its file was like then.
        var stamp: FileStamp
        var tags: [String]
        /// Those of its tags that were restricted at a refresh since it was found.
        var restricted: [String]
        /// Those of its tags that a raw or a video had from its photo when it was found.
        var fromPhoto: [String] = []
    }

    /// Known records that can be about the same files.
    private struct Group {
        /// What had become of them at the last refresh.
        var state = State.isAtItsFile
        var records: [Known] = []
        /// The files that could be their photos.
        var photos: [PhotoPath]
        /// What the photos were like at each place that they left since, or where another file can be now. The drive can bring
        /// one of them later, or its record to another file than the first that was like it.
        var gone: Set<FileStamp> = []
        /// The other items that have or had one of these files, by the main file, each with the time of the last change that
        /// the record of the main file stated when the records were lost, or `ownIsEnough`.
        var items: [PhotoPath: Int] = [:]
    }

    /// A record that a tag file has now for a file that can be the photo of a known one.
    private struct Found {
        let file: PhotoPath
        let record: StoredRecord
        /// The identifier that it states.
        let photo: PhotoIdentifier?
        /// Whether it states the identifier of another photo that the last list had.
        let isAnothers: Bool
        /// Whether its file is like the photo was.
        let isLikeIt: Bool
    }

    /// What a list says of a lost record that it keeps (PHOTOLIST-40.1).
    private struct Said {
        /// What its photo is like, and was at each place that it left: another program can have changed it since the other list
        /// was made.
        var looks: Set<FileStamp> = []
        /// The files that could be it.
        var photos: Set<PhotoPath> = []
        /// Those of the record's tags that were restricted.
        var restricted: Set<String> = []

        func subtracting(_ other: Said) -> Said {
            Said(
                looks: looks.subtracting(other.looks), photos: photos.subtracting(other.photos),
                restricted: restricted.subtracting(other.restricted))
        }
    }

    /// The files that can be the photos of known records now.
    private struct Candidates {
        var files: Set<PhotoPath>
        var withoutRecord: [PhotoPath] = []
        var withRecord: [Found] = []
        /// The records that state the identifier of a photo of the last list, by the path in it. A file with such a one is
        /// among the others only where it is at the path of a known record, or where the list had no file of this photo:
        /// that of the known record could have been it.
        var stating: [PhotoPath: [Found]] = [:]
        /// What the photos were like at each place that they left, or where another file can be now.
        var gone: Set<FileStamp>
    }

    /// What has to be known of a file of the last list that is gone, or changed, to find where its photo appeared.
    private struct Look: Hashable {
        let stamp: FileStamp
        let isGone: Bool
    }

    private let files: KnownFiles
    private let now: RecordsNow
    private let last: StoredPhotoList?
    private let restricted: TagSet
    private let isUnlisted: (String) -> Bool
    /// The records that the core reports, by their places.
    private var reported: [PhotoPath: RecordWithoutFile] = [:]
    /// The places of the records that have no file there or are reported, by the paths in the identifiers that they state.
    private var withoutFile: [PhotoPath: [PhotoPath]] = [:]
    /// The places of the records that have a file, by the paths in the identifiers that they state. Seldom asked for.
    private lazy var withFile: [PhotoPath: [PhotoPath]] = recordsWithFile()
    /// The places of the reported records that state no photo of the last list, by the size and the time that they state.
    private var unheardOf: [FileStamp: [PhotoPath]] = [:]
    private var lastFiles: [PhotoPath: StoredPhotoList.File] = [:]
    /// The photos and videos that the items of the last list had beside their main files, by these.
    private var lastOthers: [PhotoPath: [PhotoPath]] = [:]
    /// The list that goes before the last one: what it says of a file, and of a record that it keeps, is so. Nil where there
    /// is none.
    private var first: (files: [PhotoPath: FileStamp], away: Set<[String]>)?
    /// The identifiers that records of the last list stated, by the paths in them, where they are not those of the files
    /// there. Each is with its file, or with nil where the record had none any more.
    private var stated: [PhotoPath: [(photo: PhotoIdentifier, file: PhotoPath?)]] = [:]
    /// The photos and videos that the last list does not have as they are now.
    private var appeared: [FileStamp: [PhotoPath]] = [:]
    /// Those that are there again as they were, in a folder that listed nothing.
    private var returned: [FileStamp: [PhotoPath]] = [:]
    /// The files that are no photos by their names. They can have come before their photo did.
    private var others: [FileStamp: [PhotoPath]] = [:]
    /// The item of each file.
    private var items: [PhotoPath: MainFile] = [:]
    /// The logged moves by the paths where they begin, and by the identifiers of their photos, in the order of the changes.
    private var movesFrom: [PhotoPath: [Int]] = [:]
    private var movesOf: [String: [Int]] = [:]
    /// The places whose record is taken for a known one that states another identifier. One record is not two.
    private var taken: Set<PhotoPath> = []

    /// `last` is the photo list, and `own` the one that the last refresh on this device gave, where that is another one. It
    /// counts for the records of files that `last` does not name at their paths with their sizes and times. Each of the two
    /// is asked for what appeared since it was made.
    init(
        after last: StoredPhotoList?, and own: StoredPhotoList?, items: [MainFile], files: KnownFiles,
        records now: RecordsNow, isUnlisted: @escaping (String) -> Bool
    ) {
        let restricted = now.restricted + ((last?.restricted ?? []) + (own?.restricted ?? [])).map { TagPath($0) }
        self.init(files: files, records: now, after: last, restricted: restricted, isUnlisted: isUnlisted)
        guard let own else {
            find(items)
            return
        }
        var others = KnownRecords(
            files: files, records: now, after: own, restricted: restricted, isUnlisted: isUnlisted)
        let kept = Set((last?.away ?? []).flatMap(\.records).map { [$0.place, $0.photo] })
        others.first = (lastFiles.mapValues(\.stamp), kept)
        find(items, beside: others.said(of: kept).merging(said(of: kept)) { $0.subtracting($1) })
        others.taken = taken
        others.find(items)
        away += others.away
        filesWithout.formUnion(others.filesWithout)
    }

    private init(
        files: KnownFiles, records now: RecordsNow, after last: StoredPhotoList?, restricted: [TagPath],
        isUnlisted: @escaping (String) -> Bool
    ) {
        self.files = files
        self.now = now
        self.last = last
        self.restricted = TagSet(restricted)
        self.isUnlisted = isUnlisted
        for folder in last?.allFolders ?? [] {
            for file in folder.files { lastFiles[PhotoPath(folder: folder.path, filename: file.name)] = file }
        }
    }

    /// `beside` is what the device's own list says of the records that the last list keeps, and that one does not, by the
    /// place and the photo of each.
    private mutating func find(_ items: [MainFile], beside: [[String]: Said] = [:]) {
        guard let last else { return }
        for folder in last.allFolders {
            for item in folder.items {
                lastOthers[PhotoPath(folder: folder.path, filename: item.main)] = item.others?.map {
                    PhotoPath(folder: folder.path, filename: $0)
                }.filter(\.isNamedAsPhoto)
            }
        }
        let groups = groups(of: last, beside)
        guard !groups.isEmpty else { return }

        for record in now.reported { reported[record.record] = record }
        for (place, file) in lastFiles {
            guard let photo = file.photo.flatMap(PhotoIdentifier.init) else { continue }
            stated[photo.place, default: []].append((photo, place))
        }
        for known in groups.filter({ $0.state != .isAtItsFile }).flatMap(\.records) {
            stated[known.photo.place, default: []].append((known.photo, nil))
        }
        for (folder, tags) in now.tags.inOrder(of: \.key) {
            for (name, record) in tags.records where !record.isOnlyAName {
                let place = PhotoPath(folder: folder, filename: name)
                guard files[place] == nil || reported[place] != nil else { continue }
                let photo = record.stated.photo.flatMap(PhotoIdentifier.init)
                if let photo { withoutFile[photo.place, default: []].append(place) }
                guard reported[place] != nil, let stamp = record.stamp,
                    filesOfLast(photo ?? PhotoIdentifier(place: place, stamp: stamp)).isEmpty
                else { continue }
                unheardOf[stamp, default: []].append(place)
            }
        }
        for (index, move) in now.moves.enumerated() {
            movesFrom[move.from, default: []].append(index)
            if let photo = move.stated.photo { movesOf[photo, default: []].append(index) }
        }
        for item in items {
            for name in item.files { self.items[PhotoPath(folder: item.photo.folder, filename: name)] = item }
        }
        let unlisted = Set((last.unlisted ?? []).map(\.path))
        for (folder, files) in files.folders {
            let wasUnlisted = unlisted.contains(folder)
            for (name, file) in files {
                let place = PhotoPath(folder: folder, filename: name)
                if !place.isNamedAsPhoto {
                    others[file.stamp, default: []].append(place)
                } else if hasAppeared(place) {
                    appeared[file.stamp, default: []].append(place)
                } else if wasUnlisted {
                    returned[file.stamp, default: []].append(place)
                }
            }
        }
        // Those with a restricted tag choose first: files that are alike, but not equal in time, are in two groups.
        var kept = [[Group]](repeating: [], count: groups.count)
        let isFirst = groups.map { $0.records.contains { !$0.restricted.isEmpty } }
        for index in groups.indices.filter({ isFirst[$0] }) + groups.indices.filter({ !isFirst[$0] }) {
            kept[index] = look(for: groups[index])
        }
        away = kept.joined().map(stored)
    }

    /// The record at a place, also one that says that the photo has none: whoever took away what it held said so, and it is
    /// not lost.
    private func record(at place: PhotoPath) -> StoredRecord? {
        now.tags[place.folder]?[place.filename].flatMap { $0.isOnlyAName ? nil : $0 }
    }

    /// The records that the last list knows, without those that are still at their files.
    private func groups(of list: StoredPhotoList, _ beside: [[String]: Said]) -> [Group] {
        var groups: [Group] = []
        // Many files can be the same, such as a cover in each folder.
        var gone: [Look: Int] = [:]
        for folder in list.allFolders {
            func add(_ name: String, _ tags: [String]?, _ items: [PhotoPath: Int] = [:]) {
                let (place, tags) = (PhotoPath(folder: folder.path, filename: name), tags ?? [])
                if isNamedByFirst(place) { return }
                if let file = files[place], file.stamp == lastFiles[place]?.stamp, let record = record(at: place) {
                    // To compare texts takes a fraction of the time, and mostly nothing has changed.
                    let isSame = record.record.changed != nil || record.record.values.tags.map(\.text) == tags
                    if isSame || isWhole(record, restrictedTags(tags)) { return }
                }
                guard let photo = identifier(of: place), let stamp = lastFiles[place]?.stamp,
                    !isKeptByFirst(place, photo)
                else { return }
                let known = Known(
                    place: place, photo: photo, stamp: stamp, tags: tags, restricted: restrictedTags(tags),
                    fromPhoto: lastFiles[place]?.fromPhoto ?? [])
                if let look = look(of: place), look.isGone, items.isEmpty {
                    if let index = gone[look] {
                        groups[index].records.append(known)
                        groups[index].photos.append(place)
                        return
                    }
                    gone[look] = groups.count
                }
                groups.append(Group(records: [known], photos: [place], items: items))
            }
            for item in folder.items {
                if let record = item.record { add(item.main, record.tags) }
                let (main, own) = (PhotoPath(folder: folder.path, filename: item.main), item.record?.tags ?? [])
                for name in item.others ?? [] {
                    guard let tags = lastFiles[PhotoPath(folder: folder.path, filename: name)]?.tags else { continue }
                    // "The photo's own record is enough where the lost one is that of a raw or a video which had no tag but
                    // those of that photo, and so gave the item none" (Purpose of `docs/specs/photo-list/spec.md`).
                    let isOfMain = PhotoPath(name).isRawOrVideo && tags.allSatisfy(own.contains)
                    add(name, tags, [main: isOfMain ? StoredPhotoList.Away.Item.ownIsEnough : item.changed ?? 0])
                }
            }
        }
        for away in list.away ?? [] {
            let own = away.records.compactMap { beside[[$0.place, $0.photo]] }
            let photos =
                away.photos.map { PhotoPath($0) } + Set(own.flatMap(\.photos)).inOrder(of: \.path)
            let others = photos.filter { !isNamedByFirst($0) }
            let records = away.records.compactMap { record in
                PhotoIdentifier(record.photo).map {
                    let own = beside[[record.place, record.photo]]?.restricted.sorted() ?? []
                    let tags = (record.tags ?? []) + own.filter { !(record.tags ?? []).contains($0) }
                    return Known(
                        place: PhotoPath(record.place), photo: $0, stamp: record.stamp ?? $0.stamp, tags: tags,
                        restricted: restrictedTags(tags, (record.restricted ?? []) + own),
                        fromPhoto: record.fromPhoto ?? [])
                }
            }.filter { !isKeptByFirst($0.place, $0.photo) }
            if records.isEmpty || others.isEmpty && !photos.isEmpty { continue }
            let items = Dictionary((away.items ?? []).map { (PhotoPath($0.main), $0.changed) }, uniquingKeysWith: max)
            let gone = own.reduce(into: Set(away.gone ?? [])) { $0.formUnion($1.looks) }
            groups.append(
                Group(
                    state: away.waits == true ? .waits : .isLost, records: records, photos: others, gone: gone,
                    items: items))
        }
        return groups
    }

    /// Whether the list that goes before this one names a file of this one, at its path, with its size and its time.
    private func isNamedByFirst(_ place: PhotoPath) -> Bool {
        first?.files[place].map { $0 == lastFiles[place]?.stamp } ?? false
    }

    /// Whether the list that goes before this one keeps a record that is lost, or waits for a person.
    private func isKeptByFirst(_ place: PhotoPath, _ photo: PhotoIdentifier) -> Bool {
        first?.away.contains([place.path, photo.text]) ?? false
    }

    /// What the last list says of each of these records, by its place and its photo.
    private func said(of records: Set<[String]>) -> [[String]: Said] {
        var said = Dictionary(uniqueKeysWithValues: records.map { ($0, Said()) })
        for away in last?.away ?? [] {
            let photos = away.photos.map { PhotoPath($0) }
            let looks = photos.compactMap { lastFiles[$0]?.stamp } + (away.gone ?? [])
            for record in away.records {
                let key = [record.place, record.photo]
                said[key]?.looks.formUnion(looks)
                said[key]?.photos.formUnion(photos)
                said[key]?.restricted.formUnion(restrictedTags(record.tags ?? [], record.restricted ?? []))
            }
        }
        for record in records {
            let place = PhotoPath(record[0])
            guard let file = lastFiles[place], identifier(of: place)?.text == record[1] else { continue }
            said[record]?.looks.insert(file.stamp)
        }
        return said
    }

    // MARK: - Whether a record is lost

    /// Looks for known records at all files that can be their photos. Returns what the list has to keep of those that are
    /// at none.
    private mutating func look(for group: Group) -> [Group] {
        let candidates = candidates(for: group)
        var (kept, left): ([Group], [Known]) = ([], [])
        // Those whose identifier a file states without having the record, and the candidates with these files.
        var (stated, withStating): ([Known], Candidates) = ([], candidates)
        var waiting: [(files: [PhotoPath], photos: Set<PhotoPath>, last: [Known], now: [Known])] = []
        // Those with a restricted tag that are still there without their files.
        var alone: [Known] = []
        // Later, the last list has forgotten which of them were another photo's.
        var others = group.state == .isAtItsFile ? unheardOf(for: candidates.files) : []
        // Those with a restricted tag choose first.
        for known in group.records.filter({ !$0.restricted.isEmpty }) + group.records.filter(\.restricted.isEmpty) {
            let own = (candidates.stating[known.photo.place] ?? []).filter { $0.photo?.isSame(known.photo) == true }
            if own.contains(where: { isIt($0.record, known.restricted) }) { continue }
            let places = places(of: known)
            if own.isEmpty, candidates.files.isEmpty, places.isEmpty, wentAlong(known) { continue }
            if own.isEmpty, candidates.files.isEmpty, !places.isEmpty {
                let isPrivate = places.compactMap(record(at:)).contains { isWhole($0, known.restricted) }
                if isPrivate, !known.restricted.isEmpty { alone.append(known) }
                continue
            }
            let photos = candidates.files.union(own.map(\.file))
            if let (files, found) = report(of: known, among: places, at: photos, others: &others) {
                // Once for all records that wait for the same files.
                if waiting.last?.files != files {
                    waiting.append((files, candidates.files.intersection(files), [], []))
                }
                waiting[waiting.count - 1].photos.formUnion(own.map(\.file).filter(files.contains))
                waiting[waiting.count - 1].last.append(known)
                waiting[waiting.count - 1].now.append(found)
            } else if own.isEmpty {
                left.append(known)
            } else {
                stated.append(known)
                for found in own where withStating.files.insert(found.file).inserted {
                    withStating.withRecord.append(found)
                }
            }
        }
        for (_, photos, last, now) in waiting {
            let photos = photos.inOrder(of: \.path)
            kept.append(
                Group(
                    state: .waits, records: now, photos: photos, gone: candidates.gone,
                    items: items(with: photos, of: group, areLost: false)))
            // For another file, the core does not find what it only finds "while the core reports that record with the file".
            var rest = candidates
            rest.files.subtract(photos)
            rest.withoutRecord.removeAll { !rest.files.contains($0) }
            rest.withRecord.removeAll { !rest.files.contains($0.file) }
            guard !rest.files.isEmpty else { continue }
            kept += lost(last, among: rest, of: Group(state: group.state, photos: []))
        }
        // These are not lost, and hide nothing. But a drive can take the record of a raw or a video away before it brings the
        // file, so the list knows it "as long as this photo is there".
        let enough = StoredPhotoList.Away.Item.ownIsEnough
        let photos = (alone.isEmpty ? [] : group.items.filter { $0.value == enough }.keys.flatMap(places(ofMain:)))
            .filter { files[$0] != nil || isUnlisted($0.folder) }
        if !photos.isEmpty {
            let items = Dictionary(photos.map { ($0, enough) }, uniquingKeysWith: max)
            kept.append(Group(state: .isLost, records: alone, photos: [], gone: candidates.gone, items: items))
        }
        return kept + lost(left, among: candidates, of: group)
            + lost(stated, among: withStating, of: group, areStated: true)
    }

    /// What the list keeps of known records that no tag file has under their identifiers. Where a file states such an
    /// identifier all the same, it is the photo, and no other file has the record.
    private mutating func lost(
        _ known: [Known], among candidates: Candidates, of group: Group, areStated: Bool = false
    ) -> [Group] {
        func order(_ tags: [String]?) -> (Int, String) { (tags?.count ?? -1, (tags ?? []).joined(separator: "\n")) }
        var kept: [Group] = []
        // Those with the most restricted tags first: more of the records can be one of the others.
        for (tags, known) in Dictionary(grouping: known, by: { $0.tags.isEmpty ? nil : $0.restricted })
            .sorted(by: { order($0.key) > order($1.key) })
        {
            let restricted = tags ?? []
            // Another private photo at the old path does not show the one that was there.
            let found = candidates.withRecord.filter {
                !areStated && !$0.isAnothers && (restricted.isEmpty || $0.isLikeIt)
                    && !taken.contains($0.file) && isWhole($0.record, restricted)
            }.prefix(known.count)
            taken.formUnion(found.map(\.file))
            // One that a person gave to a file since says nothing of the other files.
            let others = candidates.withRecord.filter { !isIt($0.record, restricted) }.map(\.file)
            let photos = (candidates.withoutRecord + others).inOrder(of: \.path)
            guard found.count < known.count, !photos.isEmpty || candidates.files.isEmpty else { continue }

            var lost = Group(
                state: .isLost, records: Array(known.dropFirst(found.count)), photos: photos, gone: candidates.gone)
            if tags != nil { lost.items = items(with: photos, of: group, areLost: group.state == .isLost) }
            let places = photos + lost.items.keys
            // The list keeps nothing else of the files that only this device knew.
            let isNew = group.state == .isAtItsFile && first == nil
            guard isNew ? places.contains(where: { files[$0] != nil }) : !places.isEmpty else {
                keptWithFiles.formUnion(Set(photos).intersection(lost.records.map(\.place)))
                continue
            }
            filesWithout.formUnion(photos)
            // One that waits for a person can be that of another photo, so it is not "the photo's own record".
            filesWithout.formUnion(
                lost.items.filter { record(at: $0.key) == nil || lastChange(at: $0.key) <= $0.value }.keys)
            kept.append(lost)
        }
        return kept
    }

    /// Whether a record can be a known one. It may have changed, but "a record that states no time of its last change
    /// (RECORDS-2.2), and lacks a tag which the known one had and which was restricted at a refresh since, is not that
    /// record".
    private func isIt(_ record: StoredRecord, _ restricted: [String]) -> Bool {
        record.record.changed != nil || isWhole(record, restricted)
    }

    /// Whether a record has all of these tags.
    private func isWhole(_ record: StoredRecord, _ restricted: [String]) -> Bool {
        guard !restricted.isEmpty else { return true }
        let tags = TagSet(record.record.values.tags)
        return restricted.allSatisfy { tags.contains(TagPath($0)) }
    }

    private func restrictedTags(_ tags: [String], _ before: [String] = []) -> [String] {
        tags.filter { before.contains($0) || restricted.covers(TagPath($0)) }
    }

    /// The places where a known record is, though its photo may be nowhere: the one where it was, unless another photo's record
    /// is there, and each without a file where a record states its identifier, since an update can have moved it before a
    /// refresh saw that.
    private func places(of known: Known) -> [PhotoPath] {
        let isFree = files[known.place] == nil || reported[known.place] != nil
        return (isIt(at: known.place, known, unlessStated: isFree) ? [known.place] : [])
            + (withoutFile[known.photo.place] ?? []).filter {
                $0 != known.place && isIt(at: $0, known, unlessStated: false)
            }
    }

    /// Whether the record at a place can be a known one, and states its photo, or none where `unlessStated` says so.
    private func isIt(at place: PhotoPath, _ known: Known, unlessStated: Bool) -> Bool {
        guard let record = record(at: place), isIt(record, known.restricted) else { return false }
        return record.stated.photo.flatMap(PhotoIdentifier.init)?.isSame(known.photo) ?? unlessStated
    }

    /// "Where there is none of these, it is the one whose record states the identifier that the lost one had, as an edited
    /// photo that took its record along (RECORDS-63.1)."
    private mutating func wentAlong(_ known: Known) -> Bool {
        withFile[known.photo.place]?.contains { isIt(at: $0, known, unlessStated: false) } == true
    }

    private func recordsWithFile() -> [PhotoPath: [PhotoPath]] {
        var places: [PhotoPath: [PhotoPath]] = [:]
        for (folder, tags) in now.tags {
            for (name, record) in tags.records where !record.isOnlyAName {
                let place = PhotoPath(folder: folder, filename: name)
                guard files[place] != nil, let photo = record.stated.photo.flatMap(PhotoIdentifier.init) else {
                    continue
                }
                places[photo.place, default: []].append(place)
            }
        }
        return places
    }

    /// The places of reported records that can be those of photos at some of these files, and that the last list tells
    /// nothing of. A record that states no identifier gets one when an update moves it, with the path that it has then.
    private func unheardOf(for files: Set<PhotoPath>) -> [PhotoPath] {
        guard !unheardOf.isEmpty else { return [] }
        let stamps = Set(files.compactMap { self.files[$0]?.stamp })
        return Set(stamps.flatMap { self.files(like: $0, in: unheardOf) }).inOrder(of: \.path)
    }

    /// The files of a report about a known record, and this record as it is now: the core finds it "while the core reports
    /// that record with the file (RECORDS-25.4), under one that the file had". `others` are records that can be a known one
    /// though nothing says so, each of one only.
    private mutating func report(
        of known: Known, among places: [PhotoPath], at files: Set<PhotoPath>, others: inout [PhotoPath]
    ) -> (files: [PhotoPath], now: Known)? {
        func isReported(_ place: PhotoPath) -> Bool {
            reported[place]?.couldTake.contains(where: files.contains) == true
        }
        var place = places.first(where: isReported)
        if place == nil {
            place = others.first { place in
                !taken.contains(place) && isReported(place)
                    && record(at: place).map { isWhole($0, known.restricted) } == true
            }
            if let place { taken.insert(place) }
        }
        guard let place, let report = reported[place], let record = record(at: place) else { return nil }
        let photo = record.stated.photo.flatMap(PhotoIdentifier.init) ?? known.photo
        let tags = record.record.values.tags.map(\.text)
        return (report.couldTake, Known(place: place, photo: photo, stamp: known.stamp, tags: tags, restricted: []))
    }

    /// The items that have or had one of these files. `group` has those that had one beside their main file at the last
    /// refresh. Where such a file was the main file itself, what was beside it, and is no longer, had it too.
    /// `areLost` says whether the records were lost then and are still, so that the time of that counts.
    private func items(with photos: [PhotoPath], of group: Group, areLost: Bool) -> [PhotoPath: Int] {
        var result: [PhotoPath: Int] = [:]
        let left = group.photos.flatMap { photo in
            // Another file can be at its path now. Of a folder that lists nothing, the list keeps what was beside it.
            (lastOthers[photo] ?? []).map {
                ($0, places(ofMain: $0).filter { files[$0] != nil && items[$0]?.photo != photo }, 0, false)
            }
        }
        for (last, places, time, areLost) in group.items.map({ ($0, places(ofMain: $0), $1, areLost) }) + left {
            let wasBeside = (lastOthers[last] ?? []).contains(where: group.photos.contains)
            for place in places {
                // It can be in another item now, and then the time is that of another record.
                let main = items[place]?.photo ?? place
                // A change from before such a file came beside it, or came back, says nothing of the two together.
                let isNew = !wasBeside && photos.contains { $0 != main && items[$0]?.photo == main }
                let isAsItWas = time == StoredPhotoList.Away.Item.ownIsEnough || areLost && !isNew
                let time = isAsItWas && main == place ? time : max(time, lastChange(at: main))
                result[main] = max(result[main] ?? time, time)
            }
        }
        for photo in photos {
            guard let main = items[photo]?.photo, main != photo, result[main] == nil else { continue }
            result[main] = lastChange(at: main)
        }
        return result
    }

    /// In milliseconds since 1970, or 0 where no record states one.
    private func lastChange(at place: PhotoPath) -> Int { record(at: place)?.record.changedInMilliseconds ?? 0 }

    // MARK: - Which file is the photo

    /// The files that can be the photos of known records.
    ///
    /// "A file that is gone from its path, or changed there, is the same photo as a photo or a video that appeared at
    /// another path, then or at a later refresh while the record is lost, whatever the name is there, with its size and
    /// the same modification time, within two seconds […], unless that one's record states the identifier of another photo
    /// that the list had and that was not itself missing. Unless the core finds the record for such a one, the file that
    /// is at its path now is the same photo too, changed. Where the file is gone, the same photo is also one that appeared
    /// at another path beside a file that has this size and time, is no photo or video by its name, and begins with the
    /// name of that photo, […] or, where it begins with the name of none, is in its item. Changed or not, it is also the
    /// one that runs and undos have moved from its path since, as the logs say".
    private func candidates(for group: Group) -> Candidates {
        var (here, looks) = (Set<PhotoPath>(), Set<Look>())
        for photo in group.photos {
            // It can be at its path too where the folder lists nothing for now.
            if files[photo] != nil || isUnlisted(photo.folder) { here.insert(photo) }
            if let look = look(of: photo) { looks.insert(look) }
        }
        let photos = group.state == .isAtItsFile ? [] : Set(group.photos)
        let gone = group.gone.union(looks.filter(\.isGone).map(\.stamp))
        let stamps = gone.union(looks.map(\.stamp))
        // On a device that has not heard that a photo was moved out of a folder that listed nothing, it is back in there. One
        // with a record is another photo, unless the known one names that path.
        let before = gone.isEmpty ? [] : gone.union(group.records.map(\.photo.stamp))
        let back = before.flatMap { files(like: $0, in: returned) }.filter { place in
            record(at: place) == nil || group.records.contains { $0.photo.place == place }
        }
        let direct = here.union(back).union(stamps.flatMap { files(like: $0, in: appeared) })
            .union(group.photos.flatMap(files(movedFrom:)))
        let edited = gone.flatMap { files(like: $0, in: others) }.flatMap(photos(beside:))
        var result = Candidates(files: direct.union(edited), gone: stamps)
        let own = Set(group.records.map(\.stamp))
        for file in result.files.subtracting(here).inOrder(of: \.path) + here.inOrder(of: \.path) {
            guard let record = record(at: file) else {
                result.withoutRecord.append(file)
                continue
            }
            let photo = record.stated.photo.flatMap(PhotoIdentifier.init)
            var last = photo.map(filesOfLast) ?? []
            let isKnown = !last.isEmpty
            // It names the file's own path, and the photo that had it is still where it was: this file is not that one.
            if photo?.place == file { last.removeAll { $0.map { $0 != file && look(of: $0) == nil } == true } }
            // The identifier of a file that can be the photo is not another photo's.
            let isAnothers = last.contains(nil) || !last.isEmpty && photos.isDisjoint(with: last.compactMap(\.self))
            let isLikeIt = own.contains { files[file]?.stamp.isSame(as: $0) == true }
            let found = Found(file: file, record: record, photo: photo, isAnothers: isAnothers, isLikeIt: isLikeIt)
            if let photo, isKnown { result.stating[photo.place, default: []].append(found) }
            if !isAnothers || last.contains(nil) || here.contains(file) {
                result.withRecord.append(found)
            } else {
                result.files.remove(file)
            }
        }
        return result
    }

    /// Those of some files that have the size and the time that a file had.
    private func files(like stamp: FileStamp, in files: [FileStamp: [PhotoPath]]) -> [PhotoPath] {
        (stamp.modified - FileStamp.sameTime...stamp.modified + FileStamp.sameTime).flatMap {
            files[FileStamp(size: stamp.size, modified: $0)] ?? []
        }
    }

    /// The photos that runs and undos have moved from a path since the last list: at any place that these moves name, since
    /// one of them may not have been made, or else wherever somebody took them from there.
    private func files(movedFrom place: PhotoPath) -> [PhotoPath] {
        guard let last = lastFiles[place]?.stamp, look(of: place) != nil else { return [] }
        return (movesFrom[place] ?? []).flatMap { first -> [PhotoPath] in
            let photo = now.moves[first].stated.photo
            guard let stamp = now.moves[first].stamp else { return [] }
            let places = (photo.flatMap { movesOf[$0] } ?? [first]).filter { $0 >= first }.map { now.moves[$0].to }
            // The last list knew the photo of an earlier move as another one, with a path of its own.
            let known = (photo.flatMap(PhotoIdentifier.init).map(filesOfLast) ?? []).compactMap(\.self)
            let isAnother =
                !stamp.isSame(as: last)
                && (known.contains { $0 != place }
                    || places.contains { $0 != place && lastFiles[$0]?.stamp.isSame(as: stamp) == true })
            guard !isAnother else { return [] }
            let found = places.filter(hasAppeared)
            return found.isEmpty ? files(like: stamp, in: appeared) : found
        }
    }

    /// The photo that appeared beside a file that is none by its name, such as `b.png_original`, and that this is named
    /// after, or else those of the item that this file belongs to.
    private func photos(beside file: PhotoPath) -> [PhotoPath] {
        func photos(_ names: [String]) -> [PhotoPath] {
            names.map { PhotoPath(folder: file.folder, filename: $0) }.filter { $0.isNamedAsPhoto && files[$0] != nil }
        }
        let named = photos(file.filename.indices.map { String(file.filename[..<$0]) })
        return (named.isEmpty ? photos(items[file]?.files ?? []) : named).filter(hasAppeared)
    }

    private func hasAppeared(_ place: PhotoPath) -> Bool {
        files[place].map { $0.stamp != lastFiles[place]?.stamp } ?? false
    }

    /// Nil for a file that is as it was in the last list.
    private func look(of place: PhotoPath) -> Look? {
        let stamp = files[place]?.stamp
        guard let last = lastFiles[place]?.stamp, stamp != last else { return nil }
        return Look(stamp: last, isGone: stamp == nil)
    }

    /// The files of the last list that had an identifier, and nil where a record without a file did.
    private func filesOfLast(_ photo: PhotoIdentifier) -> [PhotoPath?] {
        let files = (stated[photo.place] ?? []).filter { $0.photo.isSame(photo) }.map(\.file)
        return identifier(of: photo.place)?.isSame(photo) == true ? files + [photo.place] : files
    }

    /// The identifier that a photo of the last list had, or would have got.
    private func identifier(of place: PhotoPath) -> PhotoIdentifier? {
        lastFiles[place].map { file in
            file.photo.flatMap(PhotoIdentifier.init) ?? PhotoIdentifier(place: place, stamp: file.stamp)
        }
    }

    /// Where the main file of an item of the last list can be now.
    private func places(ofMain main: PhotoPath) -> [PhotoPath] {
        guard let photo = identifier(of: main) else { return [main] }
        let candidates = candidates(for: Group(photos: [main]))
        let own = (candidates.stating[photo.place] ?? []).filter { $0.photo?.isSame(photo) == true }.map(\.file)
        return own.isEmpty ? Array(candidates.files) : own
    }

    // MARK: - As the list keeps them

    private func stored(_ group: Group) -> StoredPhotoList.Away {
        // A photo that is not listed now, and that the list before this one names as it became since, is gone as that too.
        let gone = group.gone.union(group.photos.filter { files[$0] == nil }.compactMap { first?.files[$0] })
        return StoredPhotoList.Away(
            records: group.records.inOrder(of: \.place.path).map { record in
                .init(
                    place: record.place.path, photo: record.photo.text,
                    stamp: record.stamp.isSame(as: record.photo.stamp) ? nil : record.stamp,
                    tags: record.tags.isEmpty ? nil : record.tags,
                    restricted: record.restricted.isEmpty ? nil : record.restricted,
                    fromPhoto: record.fromPhoto.isEmpty ? nil : record.fromPhoto)
            },
            photos: group.photos.map(\.path),
            gone: gone.isEmpty ? nil : gone.sorted { ($0.modified, $0.size) < ($1.modified, $1.size) },
            items: group.items.isEmpty
                ? nil : group.items.map { .init(main: $0.key.path, changed: $0.value) }.inOrder(of: \.main),
            waits: group.state == .waits ? true : nil)
    }
}

extension Record {
    /// The time of its last change, in milliseconds since 1970.
    var changedInMilliseconds: Int? { changed.map { Int(($0.timeIntervalSince1970 * 1000).rounded()) } }
}
