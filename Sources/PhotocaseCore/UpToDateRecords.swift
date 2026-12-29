import Foundation

/// A change to the tag files: a place gets this record, or loses the one that it has.
struct RecordChange {
    let place: PhotoPath
    let record: StoredRecord?
    /// The photo whose record is at this place until now, by its number.
    let last: Int?
}

/// Changes to the tag files, one for each place.
struct RecordChanges {
    private(set) var at: [PhotoPath: RecordChange] = [:]
    /// What they get to say of their folders (RECORDS-69.1).
    var marks: [String: SetMark] = [:]

    /// The folders whose tag files change, and these files.
    var folders: Set<String> { Set(at.keys.map(\.folder)).union(marks.keys) }
    var files: [String] { folders.sorted().map(TagFile.path(in:)) }

    /// The tags of the records that places get.
    var tags: [TagPath] { at.values.flatMap { $0.record?.record.values.tags ?? [] }.distinct }

    /// A place that loses the record of one photo can get that of another.
    mutating func add(_ changes: some Sequence<RecordChange>) {
        for change in changes where change.record != nil || at[change.place] == nil { at[change.place] = change }
    }

    /// Adds those of the photo at a place. They can hold the records of its copies too, but another record that is here
    /// already can have been edited.
    mutating func add(_ own: RecordChanges, ofPhotoAt place: PhotoPath) {
        add(own.at.values.filter { $0.place == place || at[$0.place]?.record == nil })
    }

    mutating func remove(_ place: PhotoPath) { at[place] = nil }
}

/// The record that each photo has once the library is up to date, and what that changes in the tag files. All this is
/// about the logs and the folders as they were read, and writes nothing.
struct UpToDateRecords {
    let folders: PhotoFolders
    private(set) var which: WhichFile
    /// The records that copies of other photos get (RECORDS-41.1), by the number of the copy.
    private var copies: [Int: RecordChange] = [:]
    /// Where the record of a missing photo is kept, by its number, while other photos are at the places of all its records
    /// (RECORDS-48.1).
    private var kept: [Int: PhotoPath] = [:]
    let restricted: TagSet
    /// The photos that raws and videos can follow (RECORDS-62.1).
    private(set) var leaders = Leaders()
    /// The photos without a record that carry something, and that could be a missing one once somebody has read them (step 9).
    /// A first record would keep that one from them, so they get none, and theirs is not known.
    var unreadWithoutRecord: Set<PhotoPath> = []

    /// `restricted` are the tags that raws and videos have from their photos. `moved` says where files are taken to be that the
    /// folders have at another place. `lists` is what the photo lists know, and what is known of the files (step 9).
    init(
        _ folders: PhotoFolders, _ lines: [LoggedChange], restricted: [TagPath], moved: [PhotoPath: PhotoPath] = [:],
        lists: (comings: Comings, files: KnownFiles)? = nil
    ) {
        (self.folders, self.restricted) = (folders, TagSet(restricted))
        var records: [(place: PhotoPath, stored: StoredRecord)] = []
        var versions: [PhotoPath: [StoredRecord]] = [:]
        var files: [ListedFile] = []
        for folder in folders.ordered {
            for (name, stored) in folder.tags.records { records.append((folder.photo(name), stored)) }
            for (name, stored) in folder.outdone { versions[folder.photo(name)] = stored }
            for (name, stamp) in folder.photos {
                let place = folder.photo(name)
                files.append(ListedFile(place: moved[place] ?? place, stamp: stamp))
            }
        }
        for (path, listed) in folders.files where folders.folders[path] == nil {
            for (name, stamp) in listed where !PhotoPath.isSidecar(name) {
                let place = PhotoPath(folder: path, filename: name)
                files.append(ListedFile(place: moved[place] ?? place, stamp: stamp, isUnknown: true))
            }
        }
        which = WhichFile(StatedPhotos(lines: lines, records: records, versions: versions, files: files), lists)
        kept = placesToKeep()
        if !restricted.isEmpty { leaders = Leaders(which) }
    }

    /// What files look like photos by, where a list cannot tell it by the files of these (PHOTOLIST-39.2): the sizes and the
    /// times that the library states for a photo that is missing, or that has another file now, and that another file has.
    /// They are of the tag files as they are once these have the changes.
    func looks(_ restricted: [TagPath]) -> [StoredPhotoList.Look] {
        let restricted = TagSet(restricted)
        var ofPhotos: [String: [String: [TagPath]]] = [:]
        /// What a raw or a video that is missing has from its photo. With no value but restricted tags, it can have had them from
        /// one that is elsewhere by now.
        func fromPhoto(_ place: PhotoPath, _ values: RecordValues) -> [TagPath] {
            guard place.isRawOrVideo else { return [] }
            if values.hasNone(but: restricted) { return values.tags }
            let found = ofPhotos[place.folder] ?? folders.folders[place.folder]?.tags.tagsOfPhotos ?? [:]
            ofPhotos[place.folder] = found
            return values.tags.of(found[place.stem] ?? [])
        }
        return photos.indices.compactMap { index in
            let (photo, file) = (photos[index], which.file[index].map { stated.files[$0] })
            guard photo.stamps.contains(where: { $0 != file?.stamp }) else { return nil }
            let places = places(of: index)
            let records = places.compactMap { place in folders.folders[place.folder]?.tags[place.filename] }
            let logged = photo.mentions.map { stated.statement(stated.mentions[$0]) }
            let stamps = Set(records.flatMap(\.stamps) + logged.flatMap(\.stamps)).filter { stamp in
                let own = file.map { $0.isNamedAsPhoto && $0.stamp.isSame(as: stamp) } == true ? 1 : 0
                return stamp != file?.stamp && which.count(fitting: [stamp], isNamedAsPhoto: true) > own
            }
            guard !stamps.isEmpty, let place = lastPlace(of: index) else { return nil }
            let values = file == nil ? self.values(of: index, lastAt: place) : nil
            let fromPhoto = values.map { fromPhoto(place, $0) } ?? []
            return values?.tags.isEmpty == true
                ? nil
                : StoredPhotoList.Look(
                    photo: place.path, tags: values?.tags.map(\.text),
                    fromPhoto: fromPhoto.isEmpty ? nil : fromPhoto.map(\.text),
                    stamps: stamps.sorted { ($0.size, $0.modified) < ($1.size, $1.modified) })
        }.inOrder { "\($0.photo)\n\($0.stamps)" }
    }

    /// Where a photo has its file, and where its records are, but not at the places of others.
    private func places(of index: Int) -> [PhotoPath] {
        [which.file[index].map { stated.files[$0].place }, kept[index]].compactMap(\.self)
            + photos[index].records.map { stated.records[$0] }.filter { !isTaken($0) }.map(\.place)
    }

    /// Where a photo is, or was last.
    func lastPlace(of index: Int) -> PhotoPath? {
        places(of: index).first ?? photos[index].mentions.last.flatMap { stated.places($0).first }
    }

    /// What is recorded for a photo, which is or was last at a place. The record of a raw or a video can have followed its
    /// photo since it was read.
    func values(of index: Int, lastAt place: PhotoPath) -> RecordValues {
        let written = places(of: index).lazy.compactMap { folders.folders[$0.folder]?.tags[$0.filename] }.first
        return (place.isRawOrVideo ? written ?? newest(of: index) : newest(of: index))?.record.values ?? RecordValues()
    }

    /// The place for the record of each photo that is missing while the files of other photos are at the places of all its
    /// records, and that a file of the library fits: "in the tag file that has the first of these records, under the
    /// filename of that one with ` (2)` after it, or with the first number from 2 on for which the folder has neither a file
    /// nor a record of that name".
    private func placesToKeep() -> [Int: PhotoPath] {
        let displaced = photos.indices.filter { photo in
            which.file[photo] == nil && !photos[photo].records.isEmpty
                && photos[photo].records.allSatisfy { isTaken(stated.records[$0]) } && which.isFit(photo)
        }
        var kept: [Int: PhotoPath] = [:]
        for photo in displaced {
            let first = stated.records[photos[photo].records[0]].place
            kept[photo] = (2...).lazy.map { PhotoPath(folder: first.folder, filename: "\(first.filename) (\($0))") }
                .first {
                    folders.files[$0.folder]?[$0.filename] == nil
                        && folders.folders[$0.folder]?.tags[$0.filename] == nil
                }
        }
        return kept
    }

    /// Whether the file of a photo is at the place of a record, as that of another one is where the record's own is missing.
    private func isTaken(_ record: ListedRecord) -> Bool { record.file.flatMap { which.photo[$0] } != nil }

    private var stated: StatedPhotos { which.stated }
    private var photos: [StatedPhoto] { which.stated.photos }

    /// What bringing the library up to date changes in the tag files, without first records.
    mutating func changesOfAll() -> RecordChanges {
        var changes = RecordChanges()
        for photo in photos.indices { changes.add(self.changes(of: photo)) }
        return changes
    }

    /// The records whose photo is missing and could be one of several files, or one that has a first record (RECORDS-25.4).
    var withoutFile: [RecordWithoutFile] {
        let waiting = stated.records.enumerated().compactMap { index, record -> (place: PhotoPath, photo: Int)? in
            guard let photo = record.photo, which.file[photo] == nil, !record.stored.isOnlyAName else { return nil }
            guard isTaken(record) else { return (record.place, photo) }
            return photos[photo].records.first == index ? kept[photo].map { ($0, photo) } : nil
        }
        let files = which.filesThatCount(for: Array(Set(waiting.map(\.photo))))
        return waiting.compactMap { place, photo in
            files[photo].map { RecordWithoutFile(record: place, couldTake: $0) }
        }
    }

    // MARK: - What a photo's records become (RECORDS-23.5)

    /// What bringing a photo up to date changes in the tag files, with the records of its copies (RECORDS-41.1).
    mutating func changes(of photo: Int) -> [RecordChange] {
        if let copy = copies[photo] { return [copy] }
        guard var record = newest(of: photo) else {
            // All that is left of it is the first name, which the photo has again.
            guard which.file[photo] != nil else { return [] }
            return photos[photo].records.map {
                RecordChange(place: stated.records[$0].place, record: nil, last: photo)
            }
        }
        guard let file = which.file[photo] else { return changes(ofMissing: photo, record) }
        let (place, stamp) = (stated.files[file].place, stated.files[file].stamp)
        let own = ownRecord(of: file)
        if record.modified.map({ stamp.isChanged(since: record.record.size, $0) }) ?? true {
            record.record.size = stamp.size
            record.modified = stamp.modified
        }
        if record.record.filename != place.filename { record.record.filename = place.filename }

        let others = photos[photo].records.filter { $0 != own }
        let staying = own == nil ? [] : others.filter { isYetToCome($0, of: photo, stamp, record) }
        let leaving = staying.isEmpty ? others : others.filter { !staying.contains($0) }
        var changes = leaving.map { RecordChange(place: stated.records[$0].place, record: nil, last: photo) }
        if own.map({ hasMore(record, than: stated.records[$0]) }) ?? true {
            _ = which.identify(file)
            state(photo, at: file, in: &record, beside: staying)
            if own.map({ stated.records[$0].stored != record }) ?? true {
                changes.append(RecordChange(place: place, record: record, last: photoOfRecord(at: file)))
            }
        }
        for old in leaving {
            guard let file = stated.records[old].file else { continue }
            if which.photo[file] == nil, which.fitsItsRecord(file) {
                let copy = which.identify(file)
                copies[copy] = recordOfItsOwn(file, of: copy, old, beside: record)
            }
            if let copy = which.photo[file].flatMap({ copies[$0] }) { changes.append(copy) }
        }
        return changes
    }

    /// "SHALL leave each record of a photo that is missing at its place, unless the file of another photo is there, as the
    /// newest that the library holds for this photo", and keeps this one at another place where all of them go
    /// (RECORDS-48.1).
    private func changes(ofMissing photo: Int, _ newest: StoredRecord) -> [RecordChange] {
        let (records, kept) = (photos[photo].records.map { stated.records[$0] }, kept[photo])
        func record(at place: PhotoPath, from old: ListedRecord) -> StoredRecord? {
            var record = newest
            if record.record.filename != place.filename { record.record.filename = place.filename }
            if record.originalFilename == place.filename {
                guard !record.isOnlyAName else { return nil }
                record.originalFilename = nil
            }
            if photos[photo].isIdentified || place != old.place, let identifier = photos[photo].identifier {
                record.stated.photo = identifier.text
            }
            // The photo is not there for its copies to be counted anew.
            if record.stated.copies == nil { record.stated.copies = old.stored.stated.copies }
            return record
        }
        let changes = records.compactMap { old -> RecordChange? in
            if isTaken(old) { return RecordChange(place: old.place, record: nil, last: photo) }
            guard var record = record(at: old.place, from: old) else { return nil }
            // What comes there can be a new copy of a restricted photo (RECORDS-49.1).
            if !which.isAnswered(photo, at: old.place) { record.record.values.isNotRestricted = false }
            guard hasMore(record, than: old), record != old.stored else { return nil }
            return RecordChange(place: old.place, record: record, last: photo)
        }
        guard let kept else { return changes }
        return changes + [RecordChange(place: kept, record: record(at: kept, from: records[0]), last: nil)]
    }

    /// Whether there is something to write to a record: the core leaves one that states no identifier "as it is until it
    /// has something else to write to it, which another size of its file is too". Where it states no size or no time,
    /// nothing shows that another program has changed that since.
    private func hasMore(_ record: StoredRecord, than old: ListedRecord) -> Bool {
        let (now, before) = (record.record, old.stored.record)
        return old.statesIdentifier || now.values != before.values || now.changed != before.changed
            || record.originalFilename != old.stored.originalFilename || record.saysNone != old.stored.saysNone
            || record.unrecognized != old.stored.unrecognized
            || (before.size != nil || old.stored.modified != nil) && now.size != before.size
            || old.stored.modified != nil && record.modified != old.stored.modified
    }

    /// "SHALL leave one whose place has no file, if it states a later time for the photo's file than that has now, or if it
    /// is not older than the newest and no log states its place for the photo with the size and the time that it states,
    /// since the file can have yet to come from another device".
    private func isYetToCome(_ index: Int, of photo: Int, _ stamp: FileStamp, _ newest: StoredRecord) -> Bool {
        let record = stated.records[index]
        // None comes to a place where the core keeps the record of a photo that was missing (RECORDS-48.1).
        guard record.file == nil, record.place.isNamedAsPhoto || !photos[photo].isNamedAsPhoto else { return false }
        if let modified = record.stored.modified, modified > stamp.modified + FileStamp.sameTime { return true }
        return !newest.record.changed.isLater(than: record.stored.record.changed)
            && !photos[photo].mentions.contains { isAbout(record, $0) }
    }

    /// Whether a line states the place of a record, with the size and the time that the record states.
    private func isAbout(_ record: ListedRecord, _ mention: Int) -> Bool {
        let (logged, recorded) = (stated.statement(stated.mentions[mention]), record.statement)
        guard stated.places(mention).contains(record.place), logged.size == recorded.size else { return false }
        guard let modified = recorded.modified else { return true }
        return logged.modified.map { abs($0 - modified) <= FileStamp.sameTime } ?? false
    }

    /// The record of a file that fits the record at its place, where that is about a photo that is another file: "with an
    /// identifier of its own, the values and the time that the record at its place has, and the tags that either photo's
    /// record has" (RECORDS-41.1).
    private func recordOfItsOwn(_ file: Int, of copy: Int, _ index: Int, beside photo: StoredRecord) -> RecordChange {
        let old = stated.records[index]
        var record = old.stored
        record.record.values.tags = (record.record.values.tags + photo.record.values.tags).distinct
        record.record.size = stated.files[file].stamp.size
        record.modified = stated.files[file].stamp.modified
        state(copy, at: file, in: &record, beside: [])
        return RecordChange(place: old.place, record: record, last: old.photo)
    }

    /// Writes to a record of a photo which photo that is, and how many other files of the library fit it from then on.
    /// Beside this one, the photo keeps the records `others`.
    private func state(_ photo: Int, at file: Int, in record: inout StoredRecord, beside others: [Int]) {
        guard let identifier = photos[photo].identifier else { return }
        let old = photos[photo].records.filter { !others.contains($0) }
        var stamps = photos[photo].stamps
        if old.count != 1 || stated.records[old[0]].stored.stamp != record.stamp {
            stamps = [identifier.stamp] + (record.stamp.map { [$0] } ?? [])
            let statements =
                others.map { stated.records[$0].statement }
                + photos[photo].mentions.map { stated.statement(stated.mentions[$0]) }
            for stamp in statements.flatMap(\.stamps) where !stamps.contains(stamp) { stamps.append(stamp) }
        }
        let own = stated.files[file]
        let isNamedAsPhoto =
            own.isNamedAsPhoto || identifier.place.isNamedAsPhoto
            || others.contains { stated.records[$0].place.isNamedAsPhoto }
            || photos[photo].mentions.contains { stated.places($0).contains(where: \.isNamedAsPhoto) }
        let isFit = own.isNamedAsPhoto == isNamedAsPhoto && stamps.contains { $0.isSame(as: own.stamp) }
        let copies = which.count(fitting: stamps, isNamedAsPhoto: isNamedAsPhoto) - (isFit ? 1 : 0)
        let now = StatedIdentifier(photo: identifier.text, copies: copies > 0 ? copies : nil)
        if record.stated.photo != now.photo || record.stated.copies != now.copies { record.stated = now }
    }

    /// The record at the place of a file, where it is about the photo of this file.
    private func ownRecord(of file: Int) -> Int? {
        which.recordAt[file].flatMap { index in
            stated.records[index].photo.map { $0 == which.photo[file] } ?? true ? index : nil
        }
    }

    /// The photo that the record at the place of a file is about, or nil where that is just this file.
    private func photoOfRecord(at file: Int) -> Int? {
        which.recordAt[file].flatMap { stated.records[$0].photo }
    }

    /// Where a photo is, or nil where it is missing and its record is not kept at another place (RECORDS-48.1).
    func place(of photo: Int) -> PhotoPath? {
        which.file[photo].map { stated.files[$0].place } ?? kept[photo]
    }

    // MARK: - The newest record

    /// "the newest, by its time, of all that the library holds for this photo", or nil where it holds nothing.
    func newest(of index: Int) -> StoredRecord? {
        let own = which.file[index].flatMap(ownRecord)
        let all = stated.held(for: index, own: own)
        // One that only has the photo's first name is none here.
        let held = all.filter { !$0.isOnlyAName }
        var newest = stated.newest(among: held, stated.versions(of: photos[index], own: own), changedBy: photos[index])
        newest = newest.map { withItsOwn($0, of: index, held, own: own) }
        let name = firstName(of: index, all)
        if newest == nil, name != nil {
            newest = all.first ?? StoredRecord(Record(filename: "", size: nil, values: RecordValues(), changed: nil))
        }
        if newest?.originalFilename != name { newest?.originalFilename = name }
        if which.answersLost.contains(index) { newest?.record.values.isNotRestricted = false }
        return newest
    }

    /// When a value of a photo beside its tags was changed last, or nil where nothing says it.
    func time<Value: Hashable>(of value: KeyPath<RecordValues, Value>, in index: Int) -> Date? {
        let own = which.file[index].flatMap(ownRecord)
        return stated.time(
            of: value, among: stated.held(for: index, own: own).filter { !$0.isOnlyAName },
            stated.versions(of: photos[index], own: own), changedBy: photos[index])
    }

    /// The filename that the item of a photo had before the first run that renamed it, where the photo has another one now.
    /// `records` are those that the library holds for the photo.
    ///
    /// A move that is stated may not have been made, and can have been undone. So what the logs say of the place counts where
    /// the photo is now.
    private func firstName(of index: Int, _ records: [StoredRecord]) -> String? {
        let place = place(of: index)
        /// The first name that the photo has at a place, and whether it is the main file of its item there.
        var known: [PhotoPath: (name: String?, isMain: Bool)] = [:]
        var last: (name: String?, isMain: Bool)?
        // Whether a change gave the photo its name, which then counts before what a record states (RECORDS-54.1).
        var isGiven = false
        for mention in photos[index].mentions {
            guard let move = stated.move(mention) else {
                if let name = stated.givenName(mention) {
                    (last, isGiven) = ((name, true), true)
                    known[stated.places(mention)[0]] = last
                }
                continue
            }
            // A run moves whole items. For an undo, the main file can have been back at its old place already.
            let isUndo = stated.lines[stated.mentions[mention].line].undoes != nil
            // Somebody can have taken the photo there from where a run had put it.
            let before = known[move.from] ?? last
            let isMain = isUndo ? before?.isMain ?? stated.isOfMainFile(mention) : stated.isOfMainFile(mention)
            var name = move.stored?.originalFilename ?? before?.name
            known[move.from] = (name, isMain)
            if name == nil, isMain { name = stated.firstName(besideMainFile: mention) }
            name = name ?? move.from.filename
            if name.map(PhotoPath.stem) == move.to.stem { name = nil }
            last = (name, isMain)
            known[move.to] = last
        }
        let here = place.flatMap { known[$0] }
        if let here, !here.isMain || here.name == nil { return nil }
        let logged = (here ?? last).flatMap { $0.isMain ? $0.name : nil }
        let name = isGiven ? logged : records.lazy.compactMap(\.originalFilename).first ?? logged
        return name.map(PhotoPath.stem) == place?.stem ? nil : name
    }

    /// The record that a photo would have without a line, given by its number. It had `before` when that line was logged.
    func record(of photo: Int, without line: Int, _ before: StoredRecord?) -> StoredRecord? {
        func isOfLine(_ mention: Int) -> Bool { stated.mentions[mention].line == line }
        let given = photos[photo].mentions.filter(isOfLine).compactMap(stated.entry).map(\.changed)
        var others = photos[photo]
        others.mentions.removeAll { isOfLine($0) && stated.mentions[$0].isMove }
        others.moves.removeAll(where: isOfLine)
        func isOfOthers(_ record: StoredRecord) -> Bool { !given.contains { $0 == record.record.changed } }
        // The one from before was at the photo's place, so of one time it comes before that of a move (RECORDS-18.3).
        let own = which.file[photo].flatMap(ownRecord)
        let held = stated.records(of: photo, own: own).filter(isOfOthers) + [before].compactMap(\.self)
        let moved = others.moves.last.flatMap(stated.move)?.stored
        var record = stated.newest(
            among: held + [moved].compactMap(\.self).filter(isOfOthers), stated.versions(of: others, own: own),
            changedBy: others, without: line)
        // The answer was about another file than the one that is here now (RECORDS-49.1).
        if which.answersLost.contains(photo) { record?.record.values.isNotRestricted = false }
        return record
    }
}

// MARK: - Edits

extension UpToDateRecords {
    func hasFile(at place: PhotoPath) -> Bool { stated.fileAt[place] != nil }

    /// The photo at a place, or the one that the record there is about, or is once it is kept there, where there is no file.
    func photo(at place: PhotoPath) -> Int? {
        if let file = stated.fileAt[place] { return which.photo[file] }
        return stated.recordAt[place].flatMap { stated.records[$0].photo } ?? kept.first { $0.value == place }?.key
    }

    /// The record that a place has now, once `changes` are made, where it is about the photo there.
    func record(at place: PhotoPath, after changes: RecordChanges) -> StoredRecord? {
        if let change = changes.at[place] { return change.record }
        guard let stored = folders.folders[place.folder]?.tags[place.filename] else { return nil }
        guard let file = stated.fileAt[place] else { return stored }
        return ownRecord(of: file) == nil ? nil : stored
    }

    /// What an edit of photos changes in the tag files, once each of them is up to date, and the edit as the log states
    /// it. A photo in which it changes nothing is in neither.
    ///
    /// `names` are the filenames that some of them had before (RECORDS-54.1).
    mutating func edit(
        _ photos: [PhotoPath], at time: Date, names: [PhotoPath: String] = [:],
        _ edit: (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> (changes: RecordChanges, entries: [LoggedRecord]) {
        var changes = RecordChanges()
        var entries: [LoggedRecord] = []
        for photo in photos {
            guard hasFile(at: photo) else { throw RecordsError.notAPhoto(photo) }
            var own = self.changes(at: photo)
            let entry = try self.edit(photo, at: time, in: &own, name: names[photo]) { try edit(photo, &$0) }
            guard let entry else { continue }
            entries.append(entry)
            changes.add(own, ofPhotoAt: photo)
        }
        complete(&changes)
        return (changes, entries)
    }

    /// Adds an edit of what is recorded at a place to `changes`, and returns it as the log states it, or nil where it
    /// changes nothing. No tag file can be written until all edits pass validation and the log holds the whole change. A
    /// record whose file is missing can only be edited by following the tag list, and keeps what it states of the file.
    ///
    /// An undo can leave the photo without a record, where it has no value then (RECORDS-51.1). `name` is the filename that
    /// the photo had before. One that differs from its name now only after the last dot is not stated.
    mutating func edit(
        _ place: PhotoPath, at time: Date, in changes: inout RecordChanges, leavesNone: Bool = false,
        name: String? = nil, _ edit: (inout RecordValues) throws -> Void
    ) throws -> LoggedRecord? {
        let old = record(at: place, after: changes)
        let before = old?.record.values ?? RecordValues()
        var after = before
        try edit(&after)
        try after.validate()
        after.tags = after.tags.distinct
        let name = name.flatMap { $0 == old?.originalFilename || PhotoPath.stem(of: $0) == place.stem ? nil : $0 }
        guard before != after || name != nil else { return nil }

        let hadNone = old?.isNone ?? true
        let states = LoggedState(
            since: old?.record.changed, hadNone: hadNone,
            hasNone: after.isNothingButAHeart && (hadNone || leavesNone), originalFilename: name)
        let changed = time.following(old?.record.changed)
        var record = old ?? .empty
        (record.record.values, record.record.changed) = (after, changed)
        record.saysNone = states.hasNone
        if let name { record.originalFilename = name }
        record = put(record, at: place, in: &changes)
        var entry = LoggedRecord(
            photo: place, size: record.record.size, changed: changed, before: before, after: after)
        entry.state = states
        if hasFile(at: place) {
            entry.modified = record.modified.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            entry.stated = record.stated
        } else if let photo = record.stated.photo, PhotoIdentifier(photo) != nil {
            entry.stated.photo = photo
        }
        return entry
    }

    /// Adds to `changes` that a place gets a record, which states the file there as it is now, and which photo that is.
    /// Returns it as the place gets it.
    @discardableResult
    mutating func put(_ record: StoredRecord, at place: PhotoPath, in changes: inout RecordChanges) -> StoredRecord {
        var record = record
        record.record.filename = place.filename
        let file = stated.fileAt[place]
        let last = changes.at[place]?.last ?? file.flatMap(photoOfRecord)
        if let file {
            (record.record.size, record.modified) = (stated.files[file].stamp.size, stated.files[file].stamp.modified)
            let photo = which.identify(file)
            state(
                photo, at: file, in: &record,
                beside: photos[photo].records.filter {
                    stated.records[$0].place != place && changes.at[stated.records[$0].place] == nil
                })
        }
        changes.add([RecordChange(place: place, record: record, last: last)])
        return record
    }

    /// How the log states that a file goes to another place (RECORDS-38.1).
    mutating func move(_ file: PlannedFile, _ stamp: FileStamp) -> LoggedMove {
        var move = LoggedMove(
            from: file.from, to: file.to, size: stamp.size,
            modified: Date(timeIntervalSince1970: TimeInterval(stamp.modified)))
        // An `.xmp` file is no photo.
        guard let number = stated.fileAt[file.from] else { return move }
        var record = StoredRecord(
            Record(filename: file.from.filename, size: stamp.size, values: RecordValues(), changed: nil))
        record.modified = stamp.modified
        let photo = which.identify(number)
        state(photo, at: number, in: &record, beside: [])
        move.stated = record.stated
        move.stored = self.record(at: file.from, after: RecordChanges())
        return move
    }

    /// What bringing the photo at a place up to date changes. Where the record there is about another file, this one can
    /// get one of its own (RECORDS-41.1).
    mutating func changes(at place: PhotoPath) -> RecordChanges {
        var changes = RecordChanges()
        guard let file = stated.fileAt[place] else { return changes }
        if let photo = which.photo[file] ?? photoOfRecord(at: file) { changes.add(self.changes(of: photo)) }
        return changes
    }

    /// Adds what goes with `changes`: a photo whose record gives way to that of another one gets it at its own place.
    mutating func complete(_ changes: inout RecordChanges) {
        var waiting = changes.at.values.inOrder(of: \.place.path)
        var seen = Set<Int>()
        while let change = waiting.popLast() {
            guard change.record != nil, let photo = change.last, let place = place(of: photo), place != change.place,
                seen.insert(photo).inserted
            else { continue }
            let more = self.changes(of: photo).filter { changes.at[$0.place]?.record == nil }
            changes.add(more)
            waiting += more
        }
    }

    /// The photos and videos that have no record once `changes` are made, by folder and in the order of their names.
    func placesWithoutRecord(after changes: RecordChanges) -> [PhotoPath] {
        folders.ordered.flatMap { folder in
            folder.photos.keys.map(folder.photo).filter { place in
                let record = changes.at[place].map(\.record) ?? folder.tags[place.filename]
                return record?.isNone ?? true && place.isNamedAsPhoto
            }
            .sorted { $0.filename < $1.filename }
        }
    }

    /// The first record of a photo that has none once `changes` are made, from what its file carries (RECORDS-28.4). Where a
    /// record says that there is none, it gets the values, and stays what it is in all else (RECORDS-51.1), also in its heart.
    mutating func firstRecord(_ values: RecordValues, at place: PhotoPath, after changes: RecordChanges)
        -> RecordChange?
    {
        guard let file = stated.fileAt[place] else { return nil }
        let (stamp, none) = (stated.files[file].stamp, self.record(at: place, after: changes))
        var own = Record(filename: place.filename, size: stamp.size, values: values, changed: none?.record.changed)
        own.values.favorite = none?.record.values.favorite
        var record = none ?? StoredRecord(own)
        record.record = own
        record.modified = stamp.modified
        let photo = which.identify(file)
        state(photo, at: file, in: &record, beside: [])
        return RecordChange(place: place, record: record, last: photoOfRecord(at: file))
    }
}
