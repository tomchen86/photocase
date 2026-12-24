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
/// last photo list has them all. Each is looked for once, however many files can be its photo, and those that can be about
/// the same files are looked for together. Reads no file.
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
        /// Where the record was at the last refresh.
        var place: PhotoPath
        /// The identifier of its photo.
        var photo: PhotoIdentifier
        var tags: [String]
        /// Those of its tags that were restricted at a refresh since it was found.
        var restricted: [String]
    }

    /// Known records that can be about the same files.
    private struct Group {
        /// What had become of them at the last refresh.
        var state = State.isAtItsFile
        var records: [Known] = []
        /// The files that could be their photos.
        var photos: [PhotoPath]
        /// The items that have or had one of these files beside their main file, by the main file, each with the time of the
        /// last change that the record of the main file stated when the records were lost.
        var items: [PhotoPath: Int] = [:]
    }

    /// A record that a tag file has now for a file that can be the photo of a known one.
    private struct Found {
        let file: PhotoPath
        let record: StoredRecord
        /// The identifier of its photo, where that is known.
        let photo: PhotoIdentifier?
        /// Whether this is the identifier of another photo that the last list had.
        let isAnothers: Bool
    }

    /// The files that can be the photos of known records now.
    private struct Candidates {
        var files: Set<PhotoPath>
        var withoutRecord: [PhotoPath] = []
        var withRecord: [Found] = []
        /// The records that state the identifier of a photo of the last list, by the path in it. A file with such a one is
        /// not among the others, unless it is at the path of a known record: only this photo can be there.
        var stating: [PhotoPath: [Found]] = [:]
    }

    /// What has to be known of a file of the last list that is gone, or changed, to find where its photo appeared.
    private struct Look: Hashable {
        let stamp: FileStamp
        let isNamedAsPhoto: Bool
        let isGone: Bool
    }

    private let files: KnownFiles
    private let now: RecordsNow
    private let restricted: TagSet
    private let isUnlisted: (String) -> Bool
    /// The records that the core reports, by their places and by the identifiers that they state.
    private var reported: [String: RecordWithoutFile] = [:]
    private var lastFiles: [PhotoPath: StoredPhotoList.File] = [:]
    /// The identifiers that records of the last list stated, by the paths in them, where they are not those of the files
    /// there. Each is with its file, or with nil where the record had none any more.
    private var stated: [PhotoPath: [(photo: PhotoIdentifier, file: PhotoPath?)]] = [:]
    /// The files that had a record at their place, where the file or the record is not as it was.
    private var hadRecord: Set<PhotoPath> = []
    /// The photos and videos that the last list does not have as they are now.
    private var appeared: [FileStamp: [PhotoPath]] = [:]
    /// The files that are no photos by their names. They can have come before their photo did.
    private var others: [FileStamp: [PhotoPath]] = [:]
    /// The item of each file.
    private var items: [PhotoPath: MainFile] = [:]
    private var candidates: [Look: Candidates] = [:]
    /// The files whose record is taken for a known one that states another identifier. One record is not two.
    private var taken: Set<PhotoPath> = []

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
        let groups = groups(of: last)
        guard !groups.isEmpty else { return }

        for record in now.reported {
            reported[record.record.path] = record
            if let photo = now[record.record]?.stated.photo { reported[photo] = record }
        }
        for (place, file) in lastFiles {
            guard let photo = file.photo.flatMap(PhotoIdentifier.init) else { continue }
            stated[photo.place, default: []].append((photo, place))
        }
        for group in groups {
            if group.state == .isAtItsFile {
                hadRecord.formUnion(group.photos)
            } else {
                for known in group.records { stated[known.photo.place, default: []].append((known.photo, nil)) }
            }
        }
        for item in items {
            for name in item.files { self.items[PhotoPath(folder: item.photo.folder, filename: name)] = item }
        }
        for (folder, files) in files.folders {
            for (name, file) in files {
                let place = PhotoPath(folder: folder, filename: name)
                if !place.isNamedAsPhoto {
                    others[file.stamp, default: []].append(place)
                } else if hasAppeared(place) {
                    appeared[file.stamp, default: []].append(place)
                }
            }
        }
        away = Self.stored(groups.flatMap { look(for: $0) })
    }

    /// The records that the last list knows, without those that are still at their files.
    private func groups(of list: StoredPhotoList) -> [Group] {
        var groups: [Group] = []
        // Many files can be the same, such as a cover in each folder.
        var gone: [Look: Int] = [:]
        for folder in list.allFolders {
            func add(_ name: String, _ tags: [String]?, _ items: [PhotoPath: Int] = [:]) {
                let (place, tags) = (PhotoPath(folder: folder.path, filename: name), tags ?? [])
                if files[place] != nil, !hasAppeared(place), let record = now[place] {
                    // To compare texts takes a fraction of the time, and mostly nothing has changed.
                    let isSame = record.record.changed != nil || record.record.values.tags.map(\.text) == tags
                    if isSame || isWhole(record, restrictedTags(tags)) { return }
                }
                guard let photo = identifier(of: place) else { return }
                let known = Known(place: place, photo: photo, tags: tags, restricted: restrictedTags(tags))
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
                let main = PhotoPath(folder: folder.path, filename: item.main)
                for name in item.others ?? [] {
                    guard let tags = lastFiles[PhotoPath(folder: folder.path, filename: name)]?.tags else { continue }
                    add(name, tags, [main: item.changed ?? 0])
                }
            }
        }
        for away in list.away ?? [] {
            let records = away.records.compactMap { record in
                PhotoIdentifier(record.photo).map {
                    Known(
                        place: PhotoPath(record.place), photo: $0, tags: record.tags ?? [],
                        restricted: restrictedTags(record.tags ?? [], record.restricted ?? []))
                }
            }
            let items = Dictionary((away.items ?? []).map { (PhotoPath($0.main), $0.changed) }, uniquingKeysWith: max)
            groups.append(
                Group(
                    state: away.waits == true ? .waits : .isLost, records: records,
                    photos: away.photos.map { PhotoPath($0) }, items: items))
        }
        return groups
    }

    // MARK: - Whether a record is lost

    /// Looks for known records at all files that can be their photos. Returns what the list has to keep of those that are
    /// at none.
    private mutating func look(for group: Group) -> [Group] {
        let candidates = candidates(for: group)
        var (kept, left): ([Group], [Known]) = ([], [])
        var waiting: [(files: [PhotoPath], last: [Known], now: [Known])] = []
        for known in group.records {
            let own = (candidates.stating[known.photo.place] ?? []).filter { $0.photo?.isSame(known.photo) == true }
            if own.contains(where: { isIt($0.record, known.restricted) }) { continue }
            if own.isEmpty, candidates.files.isEmpty, isStill(known) { continue }
            let more = own.filter { !candidates.files.contains($0.file) }
            if let (files, found) = report(of: known, at: candidates.files) {
                if waiting.last?.files != files { waiting.append((files, [], [])) }
                waiting[waiting.count - 1].last.append(known)
                waiting[waiting.count - 1].now.append(found)
            } else if more.isEmpty {
                left.append(known)
            } else {
                var candidates = candidates
                candidates.files.formUnion(more.map(\.file))
                candidates.withRecord += more
                kept += lost([known], among: candidates, of: group)
            }
        }
        for (files, last, now) in waiting {
            let photos = candidates.files.intersection(files).inOrder(of: \.path)
            kept.append(Group(state: .waits, records: now, photos: photos, items: items(with: photos, of: group)))
            // For another file, the core does not find what it only finds "while the core reports that record with the file".
            var rest = candidates
            rest.files.subtract(photos)
            rest.withoutRecord.removeAll { !rest.files.contains($0) }
            rest.withRecord.removeAll { !rest.files.contains($0.file) }
            guard !rest.files.isEmpty else { continue }
            kept += lost(last, among: rest, of: Group(state: group.state, photos: rest.withoutRecord))
        }
        return kept + lost(left, among: candidates, of: group)
    }

    /// What the list keeps of known records that no tag file has under their identifiers.
    private mutating func lost(_ known: [Known], among candidates: Candidates, of group: Group) -> [Group] {
        func order(_ tags: [String]?) -> (Int, String) { (tags?.count ?? -1, (tags ?? []).joined(separator: "\n")) }
        var kept: [Group] = []
        // Those with the most restricted tags first: more of the records can be one of the others.
        for (tags, known) in Dictionary(grouping: known, by: { $0.tags.isEmpty ? nil : $0.restricted })
            .sorted(by: { order($0.key) > order($1.key) })
        {
            let restricted = tags ?? []
            let found = candidates.withRecord.filter { found in
                !found.isAnothers && !taken.contains(found.file)
                    && (found.photo == nil && found.record.record.changed != nil || isWhole(found.record, restricted))
            }.prefix(known.count)
            taken.formUnion(found.map(\.file))
            // One that a person gave to a file since says nothing of the others that can be the photo.
            let others = candidates.withRecord.filter { !isIt($0.record, restricted) }.map(\.file)
            let photos = (candidates.withoutRecord + others).inOrder(of: \.path)
            guard found.count < known.count, !photos.isEmpty || candidates.files.isEmpty else { continue }

            var lost = Group(state: .isLost, records: Array(known.dropFirst(found.count)), photos: photos)
            if tags != nil { lost.items = items(with: photos, of: group) }
            // What the list keeps of a file that its folder does not list for now, it keeps with the file.
            let places = photos + lost.items.keys
            let isNew = group.state == .isAtItsFile
            guard isNew ? places.contains(where: { files[$0] != nil }) : !places.isEmpty else { continue }
            filesWithout.formUnion(photos)
            filesWithout.formUnion(lost.items.filter { lastChange(at: $0.key) <= $0.value }.keys)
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

    /// Whether the record of a photo that is nowhere is still where it was.
    private func isStill(_ known: Known) -> Bool {
        guard let record = now[known.place], isIt(record, known.restricted) else { return false }
        let photo = record.stated.photo.flatMap(PhotoIdentifier.init)
        return photo?.isSame(known.photo) ?? true || isWhole(record, known.restricted)
    }

    /// The files of a report about a known record, and this record as it is now: the core finds it "while the core reports
    /// that record with the file (RECORDS-25.4), under one that the file had".
    private func report(of known: Known, at files: Set<PhotoPath>) -> (files: [PhotoPath], now: Known)? {
        guard !reported.isEmpty else { return nil }
        for name in [known.place.path, known.photo.text] {
            guard let report = reported[name], let record = now[report.record], isIt(record, known.restricted),
                report.couldTake.contains(where: files.contains)
            else { continue }
            let photo = record.stated.photo.flatMap(PhotoIdentifier.init) ?? known.photo
            let tags = record.record.values.tags.map(\.text)
            return (report.couldTake, Known(place: report.record, photo: photo, tags: tags, restricted: []))
        }
        return nil
    }

    /// The items that have or had one of these files beside their main file. `group` has those that did at the last refresh.
    private mutating func items(with photos: [PhotoPath], of group: Group) -> [PhotoPath: Int] {
        var result: [PhotoPath: Int] = [:]
        var more = photos
        for (main, time) in group.items {
            for place in places(ofMain: main) {
                if items[place]?.photo ?? place != place {
                    more.append(place)
                } else {
                    result[place] = group.state == .isLost ? time : max(time, lastChange(at: place))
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

    /// The files that can be the photos of known records.
    ///
    /// "A file that is gone from its path, or changed there, is the same photo as a photo or a video that appeared at
    /// another path, whatever the name is there, with its size and the same modification time, within two seconds […],
    /// unless that one's record states the identifier of another photo that the list had. Unless the core finds the record
    /// for such a one, the file that is at its path now is the same photo too, changed."
    private mutating func candidates(for group: Group) -> Candidates {
        var (here, looks) = (Set<PhotoPath>(), Set<Look>())
        for photo in group.photos {
            // It can be at its path too where the folder lists nothing for now.
            if files[photo] != nil || isUnlisted(photo.folder) { here.insert(photo) }
            if let look = look(of: photo) { looks.insert(look) }
        }
        let shared = group.state == .isAtItsFile && here.isEmpty && looks.count == 1 ? looks.first : nil
        if let known = shared.flatMap({ candidates[$0] }) { return known }

        let photos = group.state == .isAtItsFile ? [] : Set(group.photos)
        var result = Candidates(files: here.union(looks.flatMap(photosThatAppeared)))
        for file in result.files.inOrder(of: \.path) {
            guard let record = now[file] else {
                result.withoutRecord.append(file)
                continue
            }
            // One that states no identifier is that of the photo that had it at this place.
            let photo =
                record.stated.photo.flatMap(PhotoIdentifier.init)
                ?? (hadRecord.contains(file) ? identifier(of: file) : nil)
            let last = photo.map(filesOfLast) ?? []
            // The identifier of a file that can be the photo is not another photo's.
            let isAnothers = last.contains(nil) || !last.isEmpty && photos.isDisjoint(with: last.compactMap(\.self))
            let found = Found(file: file, record: record, photo: photo, isAnothers: isAnothers)
            if let photo, !last.isEmpty { result.stating[photo.place, default: []].append(found) }
            if !isAnothers || here.contains(file) {
                result.withRecord.append(found)
            } else {
                result.files.remove(file)
            }
        }
        if let shared { candidates[shared] = result }
        return result
    }

    /// The photos that appeared with the size and the time that a file had.
    ///
    /// "Where the file is gone, the same photo is also one that appeared at another path together with a file of its item
    /// that has this size and time and is no photo or video by its name".
    private func photosThatAppeared(_ look: Look) -> [PhotoPath] {
        let time = look.stamp.modified
        return (time - FileStamp.sameTime...time + FileStamp.sameTime).flatMap { modified -> [PhotoPath] in
            let stamp = FileStamp(size: look.stamp.size, modified: modified)
            let (photos, others) = (appeared[stamp] ?? [], others[stamp] ?? [])
            if !look.isNamedAsPhoto { return photos + others.filter(hasAppeared) }
            return look.isGone ? photos + others.flatMap(photos(beside:)) : photos
        }
    }

    /// The photo that appeared beside a file that is none by its name, such as `b.png_original`, and that this is named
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

    /// Nil for a file that is as it was in the last list.
    private func look(of place: PhotoPath) -> Look? {
        let stamp = files[place]?.stamp
        guard let last = lastFiles[place]?.stamp, stamp != last else { return nil }
        return Look(stamp: last, isNamedAsPhoto: place.isNamedAsPhoto, isGone: stamp == nil)
    }

    /// The files of the last list that had an identifier, and nil where a record without a file did.
    private func filesOfLast(_ photo: PhotoIdentifier) -> [PhotoPath?] {
        let files = (stated[photo.place] ?? []).filter { $0.photo.isSame(photo) }.map(\.file)
        guard let file = lastFiles[photo.place], file.photo == nil, photo.number == 1,
            file.stamp.isSame(as: photo.stamp)
        else { return files }
        return files + [photo.place]
    }

    /// The identifier that a photo of the last list had, or would have got.
    private func identifier(of place: PhotoPath) -> PhotoIdentifier? {
        lastFiles[place].map { file in
            file.photo.flatMap(PhotoIdentifier.init) ?? PhotoIdentifier(place: place, stamp: file.stamp)
        }
    }

    /// Where the main file of an item of the last list can be now.
    private mutating func places(ofMain main: PhotoPath) -> [PhotoPath] {
        guard look(of: main) != nil, let photo = identifier(of: main) else { return [main] }
        let candidates = candidates(for: Group(photos: [main]))
        let own = (candidates.stating[photo.place] ?? []).filter { $0.photo?.isSame(photo) == true }.map(\.file)
        return own.isEmpty ? Array(candidates.files) : own
    }

    // MARK: - As the list keeps them

    /// The list has the same files once, however many records can be about them.
    private static func stored(_ groups: [Group]) -> [StoredPhotoList.Away] {
        struct Whose: Hashable {
            let state: State
            let photos: [PhotoPath]
            let mains: Set<PhotoPath>
        }
        var (merged, numbers): ([Group], [Whose: Int]) = ([], [:])
        for group in groups {
            let whose = Whose(state: group.state, photos: group.photos, mains: Set(group.items.keys))
            if let number = numbers[whose] {
                merged[number].records += group.records
                merged[number].items.merge(group.items, uniquingKeysWith: max)
            } else {
                numbers[whose] = merged.count
                merged.append(group)
            }
        }
        return merged.map { group in
            StoredPhotoList.Away(
                records: group.records.map { record in
                    .init(
                        place: record.place.path, photo: record.photo.text,
                        tags: record.tags.isEmpty ? nil : record.tags,
                        restricted: record.restricted.isEmpty ? nil : record.restricted)
                }
                .inOrder { ([$0.place, $0.photo] + ($0.tags ?? [])).joined(separator: "\n") },
                photos: group.photos.map(\.path),
                items: group.items.isEmpty
                    ? nil : group.items.map { .init(main: $0.key.path, changed: $0.value) }.inOrder(of: \.main),
                waits: group.state == .waits ? true : nil)
        }
        .inOrder { ([$0.records[0].place, $0.records[0].photo] + $0.photos).joined(separator: "\n") }
    }
}

extension Record {
    /// The time of its last change, in milliseconds since 1970.
    var changedInMilliseconds: Int? { changed.map { Int(($0.timeIntervalSince1970 * 1000).rounded()) } }
}
