/// The records of a library once it is up to date.
struct RecordsNow {
    /// By folder, without the tag files that cannot be read.
    var tags: [String: TagFile]
    /// Those that the update reports (RECORDS-25.4).
    var reported: [RecordWithoutFile]
    var restricted: [TagPath]

    subscript(place: PhotoPath) -> StoredRecord? { tags[place.folder]?[place.filename] }
}

/// What has become of the records that the core knows, once a refresh has brought the library up to date. Each is "the
/// record that a refresh, this one included, last found for a file" (Purpose of `docs/specs/photo-list/spec.md`), and the
/// last photo list has them all. Each is looked for once, however many files can be its photo. Reads no file.
struct KnownRecords {
    /// The records that are lost, or that wait for a person, as the photo list keeps them.
    private(set) var away: [StoredPhotoList.Away] = []
    /// The files that can be the photo of a lost record, and the main files of the items that have or had such a file
    /// beside them: the record of an item with one of these as its main file is not known (PHOTOLIST-37.1).
    private(set) var filesWithout: Set<PhotoPath> = []

    private enum State {
        case isAtItsFile, waits, isLost
    }

    private struct Known {
        /// Where the record was, and in which state, at the last refresh.
        var place: PhotoPath
        var state = State.isAtItsFile
        /// The identifier of its photo. Nil for that of the file at its place.
        var photo: PhotoIdentifier?
        var tags: [String]
        /// Those of its tags that were restricted at a refresh since it was found.
        var restricted: [String] = []
        /// The files that could be its photo.
        var photos: [PhotoPath]
        /// The items that have or had its file beside their main file, by the main file, each with the time of the last
        /// change that the record of the main file stated when this one was lost.
        var items: [PhotoPath: Int] = [:]
    }

    private let files: KnownFiles
    private let now: RecordsNow
    private let restricted: TagSet
    private let isUnlisted: (String) -> Bool
    /// The records that the core reports, by their places and by the identifiers that they state.
    private var reported: [String: RecordWithoutFile] = [:]
    private var lastFiles: [PhotoPath: StoredPhotoList.File] = [:]
    /// The identifiers that records of the last list stated, where they are not those of the files there, by their paths.
    private var identifiers: [PhotoPath: [PhotoIdentifier]] = [:]
    /// The files that the last list does not have as they are now, by their sizes.
    private var appeared: [Int: [PhotoPath]] = [:]
    /// The item of each file.
    private var items: [PhotoPath: MainFile] = [:]
    /// Those of the known records that were at their files, and are not there now, by their places.
    private var gone: [PhotoPath: Known] = [:]

    init(
        after last: StoredPhotoList?, items: [MainFile], files: KnownFiles, records now: RecordsNow,
        isUnlisted: @escaping (String) -> Bool
    ) {
        self.files = files
        self.now = now
        restricted = TagSet(now.restricted + (last?.restricted ?? []).map { TagPath($0) })
        self.isUnlisted = isUnlisted
        guard let last else { return }
        for folder in last.allFolders {
            for file in folder.files { lastFiles[PhotoPath(folder: folder.path, filename: file.name)] = file }
        }
        let known = records(of: last)
        guard !known.isEmpty else { return }

        for record in now.reported {
            reported[record.record.path] = record
            if let photo = now[record.record]?.stated.photo { reported[photo] = record }
        }
        let stated = lastFiles.values.compactMap(\.photo).compactMap(PhotoIdentifier.init) + known.compactMap(\.photo)
        identifiers = Dictionary(grouping: stated, by: \.place)
        for item in items {
            for name in item.files { self.items[PhotoPath(folder: item.photo.folder, filename: name)] = item }
        }
        for (folder, files) in files.folders {
            for (name, file) in files where hasAppeared(PhotoPath(folder: folder, filename: name)) {
                appeared[file.stamp.size, default: []].append(PhotoPath(folder: folder, filename: name))
            }
        }
        for record in known where record.state == .isAtItsFile { gone[record.place] = record }
        away = Self.stored(known.compactMap { look(for: $0) })
    }

    /// The records that the last list knows, without those that are still at their files.
    private func records(of list: StoredPhotoList) -> [Known] {
        var known: [Known] = []
        for folder in list.allFolders {
            func add(_ name: String, _ tags: [String]?, _ items: [PhotoPath: Int] = [:]) {
                let place = PhotoPath(folder: folder.path, filename: name)
                let record = Known(place: place, tags: tags ?? [], photos: [place], items: items)
                let isThere = files[place] != nil && !hasAppeared(place) && hasRecord(at: place, for: record)
                if !isThere { known.append(record) }
            }
            for item in folder.items {
                if let record = item.record { add(item.main, record.tags) }
                let main = PhotoPath(folder: folder.path, filename: item.main)
                for name in item.others ?? [] {
                    guard let tags = lastFiles[PhotoPath(folder: folder.path, filename: name)]?.tags else { continue }
                    add(name, tags, [main: item.changed ?? 0])
                }
            }
        }
        for away in list.away ?? [] {
            let items = Dictionary((away.items ?? []).map { (PhotoPath($0.main), $0.changed) }, uniquingKeysWith: max)
            known += away.records.map { record in
                Known(
                    place: PhotoPath(record.place), state: away.waits == true ? .waits : .isLost,
                    photo: PhotoIdentifier(record.photo), tags: record.tags ?? [], restricted: record.restricted ?? [],
                    photos: away.photos.map { PhotoPath($0) }, items: items)
            }
        }
        return known
    }

    // MARK: - Whether a record is lost

    /// Looks for a record at all files that can be its photo. Returns what the list has to keep of one that is at none.
    private mutating func look(for known: Known) -> Known? {
        let photos = Set(known.photos.flatMap { self.photos(from: $0, of: known) })
        // What the list keeps of a file that its folder does not list for now, it keeps with the file.
        if known.state == .isAtItsFile, photos == [known.place], files[known.place] == nil { return nil }
        if (photos.isEmpty ? [known.place] : photos).contains(where: { isFound(known, at: $0) }) { return nil }
        // One that a person gave to a file since says nothing of the others that can be the photo.
        let photosWithout = photos.filter { !hasRecord(at: $0, for: known) }
        if photosWithout.isEmpty, !photos.isEmpty { return nil }

        var kept = known
        kept.photo = known.photo ?? identifier(of: known.place)
        kept.photos = photosWithout.inOrder(of: \.path)
        // "or, while the core reports that record with the file (RECORDS-25.4), under one that the file had"
        let waiting = [known.place.path, kept.photo?.text].compactMap { $0.flatMap { reported[$0] } }.first { record in
            hasRecord(at: record.record, for: known) && record.couldTake.contains(where: photos.contains)
        }
        if let waiting, let record = now[waiting.record] {
            (kept.place, kept.state) = (waiting.record, .waits)
            kept.photo = record.stated.photo.flatMap(PhotoIdentifier.init) ?? kept.photo
            (kept.tags, kept.restricted) = (record.record.values.tags.map(\.text), [])
        } else {
            kept.state = .isLost
            kept.restricted = restrictedTags(of: known).map(\.text)
        }
        kept.items = kept.tags.isEmpty ? [:] : items(with: photosWithout, of: known)
        if kept.state == .isLost {
            filesWithout.formUnion(photosWithout)
            filesWithout.formUnion(kept.items.filter { lastChange(at: $0.key) <= $0.value }.map(\.key))
        }
        return kept.photos.isEmpty && kept.items.isEmpty ? nil : kept
    }

    /// Whether a tag file has a record at a place that can be the known one. It may have changed, but "a record that states
    /// no time of its last change (RECORDS-2.2), and lacks a tag which the known one had and which was restricted at a
    /// refresh since, is not that record".
    private func hasRecord(at place: PhotoPath, for known: Known) -> Bool {
        now[place].map { $0.record.changed != nil || isWhole($0, for: known) } ?? false
    }

    /// Whether the record at a place is the known one, whichever file is the photo: one that lacks such a tag, and states
    /// the identifier of another photo, is only that of the file there.
    private func isFound(_ known: Known, at place: PhotoPath) -> Bool {
        guard let record = now[place], hasRecord(at: place, for: known) else { return false }
        guard let photo = record.stated.photo.flatMap(PhotoIdentifier.init),
            let own = known.photo ?? identifier(of: known.place), !photo.isSame(own)
        else { return true }
        return isWhole(record, for: known)
    }

    /// Whether a record has all tags of the known one that were restricted at a refresh since.
    private func isWhole(_ record: StoredRecord, for known: Known) -> Bool {
        let tags = record.record.values.tags
        // To compare texts takes a fraction of the time, and mostly nothing has changed.
        return tags.map(\.text) == known.tags || restrictedTags(of: known).without(tags).isEmpty
    }

    private func restrictedTags(of known: Known) -> [TagPath] {
        let before = Set(known.restricted)
        return known.tags.filter { before.contains($0) || restricted.covers(TagPath($0)) }.map { TagPath($0) }
    }

    /// The items that have or had the file of a record beside their main file.
    private func items(with photos: Set<PhotoPath>, of known: Known) -> [PhotoPath: Int] {
        var result: [PhotoPath: Int] = [:]
        var more = Array(photos)
        for (main, time) in known.items {
            for place in places(ofMain: main) {
                if items[place]?.photo ?? place != place {
                    more.append(place)
                } else {
                    result[place] = known.state == .isLost ? time : max(time, lastChange(at: place))
                }
            }
        }
        for photo in more {
            guard let main = items[photo]?.photo, main != photo, result[main] == nil else { continue }
            result[main] = lastChange(at: main)
        }
        return result
    }

    /// In milliseconds since 1970, or 0 where no record states one.
    private func lastChange(at place: PhotoPath) -> Int { now[place]?.record.changedInMilliseconds ?? 0 }

    // MARK: - Which file is the photo

    /// The files that are the same photo as the one that was at a path at the last refresh.
    ///
    /// "A file that is gone from its path, or changed there, is the same photo as a photo or a video that appeared at
    /// another path, whatever the name is there, with its size and the same modification time, within two seconds […],
    /// unless that one's record states the identifier of another photo that the list had. Unless the core finds the record
    /// for such a one, the file that is at its path now is the same photo too, changed. Where the file is gone, the same
    /// photo is also one that appeared at another path together with a file of its item that has this size and time and is
    /// no photo or video by its name".
    ///
    /// The file can be at its path too where the folder lists nothing for now.
    private func photos(from place: PhotoPath, of known: Known) -> [PhotoPath] {
        let stamp = files[place]?.stamp
        let here = stamp != nil || isUnlisted(place.folder) ? [place] : []
        guard let last = lastFiles[place]?.stamp, stamp != last else { return here }
        let others = (appeared[last.size] ?? []).filter { $0 != place && files[$0]?.stamp.isSame(as: last) == true }
            .flatMap { file in
                if file.isNamedAsPhoto || !place.isNamedAsPhoto { return [file] }
                return stamp == nil ? photos(beside: file) : []
            }
            .filter { !isOfAnother($0, than: known) }
        return others + here
    }

    /// The photo that appeared with a file that is none by its name, such as `b.png_original`, and that this is named
    /// after, or else those of the item that this file belongs to.
    private func photos(beside file: PhotoPath) -> [PhotoPath] {
        func photos(_ names: [String]) -> [PhotoPath] {
            names.map { PhotoPath(folder: file.folder, filename: $0) }.filter { $0.isNamedAsPhoto && hasAppeared($0) }
        }
        let named = photos(file.filename.indices.map { String(file.filename[..<$0]) })
        return named.isEmpty ? photos(items[file]?.files ?? []) : named
    }

    private func hasAppeared(_ place: PhotoPath) -> Bool {
        files[place].map { $0.stamp != lastFiles[place]?.stamp } ?? false
    }

    /// Whether the record at a place "states the identifier of another photo that the list had".
    private func isOfAnother(_ place: PhotoPath, than known: Known) -> Bool {
        guard let photo = now[place]?.stated.photo.flatMap(PhotoIdentifier.init) else { return false }
        let own = known.photos.compactMap(identifier) + [known.photo].compactMap(\.self)
        let others = (identifiers[photo.place] ?? []) + [identifier(of: photo.place)].compactMap(\.self)
        return !own.contains(where: photo.isSame) && others.contains(where: photo.isSame)
    }

    /// The identifier that a photo of the last list had, or would have got.
    private func identifier(of place: PhotoPath) -> PhotoIdentifier? {
        lastFiles[place].map { file in
            file.photo.flatMap(PhotoIdentifier.init) ?? PhotoIdentifier(place: place, stamp: file.stamp)
        }
    }

    /// Where the main file of an item of the last list can be now.
    private func places(ofMain main: PhotoPath) -> [PhotoPath] {
        let own = gone[main]
        let photos = photos(from: main, of: own ?? Known(place: main, tags: [], photos: [main]))
        let found = photos.filter { photo in photo != main && own.map { isFound($0, at: photo) } == true }
        return found.isEmpty ? photos : found
    }

    // MARK: - As the list keeps them

    /// Many records can be about the same files, such as those of one cover that was in each folder. The list then has
    /// these files once.
    private static func stored(_ known: [Known]) -> [StoredPhotoList.Away] {
        struct Whose: Hashable {
            var state: State
            var photos: [PhotoPath]
            var items: [PhotoPath: Int]
        }
        return Dictionary(grouping: known) { Whose(state: $0.state, photos: $0.photos, items: $0.items) }
            .map { whose, records in
                StoredPhotoList.Away(
                    records: records.map { record in
                        .init(
                            place: record.place.path, photo: record.photo?.text ?? "",
                            tags: record.tags.isEmpty ? nil : record.tags,
                            restricted: record.restricted.isEmpty ? nil : record.restricted)
                    }.inOrder { ([$0.place, $0.photo] + ($0.tags ?? [])).joined(separator: "\n") },
                    photos: whose.photos.map(\.path),
                    items: whose.items.isEmpty
                        ? nil : whose.items.map { .init(main: $0.key.path, changed: $0.value) }.inOrder(of: \.main),
                    waits: whose.state == .waits ? true : nil)
            }
            .inOrder { (["\($0.records[0])"] + $0.photos).joined(separator: "\n") }
    }
}

extension Record {
    /// The time of its last change, in milliseconds since 1970.
    var changedInMilliseconds: Int? { changed.map { Int(($0.timeIntervalSince1970 * 1000).rounded()) } }
}
