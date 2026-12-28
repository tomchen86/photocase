import Foundation

// The raws and the videos of photos, and those of the names of photos, in the words of the Purpose of
// `docs/specs/records/spec.md`. Why they have the restricted tags of their photos, and no log says so: ADR-0022.

extension PhotoPath {
    /// Whether a file at this path is a raw or a video by its name.
    var isRawOrVideo: Bool { family.map { $0 != .photo } ?? false }
}

extension TagFile {
    /// The tags of the photos that are neither raws nor videos, by their names up to the last dot. A raw or a video of such a
    /// name has those of them from its photo that its own record has.
    var tagsOfPhotos: [String: [TagPath]] {
        var found: [String: [TagPath]] = [:]
        for (name, stored) in records where !stored.record.values.tags.isEmpty && PhotoPath(name).family == .photo {
            found[PhotoPath.stem(of: name), default: []] += stored.record.values.tags
        }
        return found
    }
}

extension [TagPath] {
    /// Those that are among `others` too. Mostly, they are written the same there, and to compare that takes a fraction of the
    /// time.
    func of(_ others: [TagPath]) -> [TagPath] {
        filter { tag in others.contains(tag) || others.contains { $0.key == tag.key } }
    }
}

extension RecordValues {
    /// Whether a record holds nothing but restricted tags, as that of a raw or a video which only follows its photo.
    func hasNone(but restricted: TagSet) -> Bool {
        var others = self
        others.tags.removeAll(where: restricted.covers)
        return others == RecordValues()
    }
}

/// What has one name up to the last dot in a folder: the files, and the places of the records that have no file there.
private struct Namesakes {
    var files: [ListedFile] = []
    var missing: [PhotoPath] = []
}

/// A raw or a video that follows a photo, or a place where the record of a missing one does.
struct FollowingPart {
    let place: PhotoPath
    let photo: PhotoPath
    /// Whether its record is another one for that than the tag file has.
    let isChanged: Bool
}

/// A photo that raws and videos follow: the restricted tags of its record, the time of that, and what the logs say about the
/// photo and the change that is being made to it, which tell what tags it had.
private struct Leader {
    let tags: [TagPath]
    let changed: Date?
    var mentions: [Int] = []
    var entry: LoggedRecord?
}

extension UpToDateRecords {
    /// Has raws and videos follow their photos (RECORDS-56.1, RECORDS-57.1), and adds to `changes` what that changes: those of
    /// the photos to which `entries` are the changes, or all of them once `changes` has brought every photo up to date, and then
    /// also where the photo is gone (RECORDS-59.1). Returns those, but for the ones that have no restricted tag then, nor has
    /// their photo.
    @discardableResult
    mutating func followPhotos(
        _ restricted: [TagPath], changedBy entries: [LoggedRecord]? = nil, in changes: inout RecordChanges
    ) -> [FollowingPart] {
        guard !restricted.isEmpty else { return [] }
        let restricted = TagSet(restricted)
        let entries = entries.map { Dictionary($0.map { ($0.photo, $0) }, uniquingKeysWith: { $1 }) }
        var following: [FollowingPart] = []
        for (name, all) in namesakes(of: entries.map { Array($0.keys) }) {
            // In the order of their names, in which a run writes their first records, whichever device it runs on.
            func files(_ families: PhotoFormat.Family...) -> [PhotoPath] {
                all.files.filter { $0.family.map(families.contains) == true }.map(\.place).inOrder(of: \.filename)
            }
            let (photos, parts) = (files(.photo), files(.raw, .video))
            let gone = all.missing.filter { $0.family == .photo }
            if entries == nil, photos.isEmpty {
                for place in parts where record(at: place, after: changes)?.record.changed == nil {
                    let moved = photoMovedWithout(place)
                    let others = gone.compactMap(photo).filter { $0 != moved?.photo }
                    // Such a photo can be somewhere else by now, with other tags. It gives them, and takes none off.
                    let leaders = (others + (moved.map { $0.isThere ? [] : [$0.photo] } ?? [])).map { photo in
                        let there = self.place(of: photo).flatMap { record(at: $0, after: changes) }
                        let now = (there ?? newest(of: photo))?.record
                        return Leader(tags: now?.values.tags.filter(restricted.covers) ?? [], changed: now?.changed)
                    }
                    follow(leaders, at: place, restricted, isAll: true, in: &changes)
                }
            }
            // The main file of the only item here that can have more than one.
            let items =
                photos.count == 1 ? [] : ItemFiles.items(in: name.folder, names: all.files.map(\.place.filename))
            let main = items.first.map { $0.photo($0.candidates[0]) } ?? photos.first
            let first = main.map { leader(at: $0, entries?[$0], restricted, after: changes) }
            if entries == nil, first?.tags.isEmpty != false,
                !(parts + all.missing).contains(where: { isPrivate($0, restricted, after: changes) })
            {
                continue
            }
            if let main, let first, main.family != .video, entries.map({ $0[main] != nil }) ?? true {
                for place in parts where place != main {
                    let isChanged = follow([first], at: place, restricted, isAll: entries == nil, in: &changes)
                    following.append(FollowingPart(place: place, photo: main, isChanged: isChanged))
                }
            }
            let missing = all.missing.filter { place in
                place.isRawOrVideo && photo(at: place).map { which.file[$0] == nil } == true
            }
            guard !missing.isEmpty, photos.contains(where: { entries == nil || entries?[$0] != nil }) else { continue }
            // One that another photo of the name still has stays.
            let leaders = (photos + gone.filter { record(at: $0, after: changes) != nil }).map {
                leader(at: $0, entries?[$0], restricted, after: changes)
            }
            for place in missing {
                let isChanged = follow(leaders, at: place, restricted, isAll: entries == nil, in: &changes)
                following += photos.map { FollowingPart(place: place, photo: $0, isChanged: isChanged) }
            }
        }
        if entries != nil { complete(&changes) }
        return following
    }

    /// The files and the records of the names that these photos have, or, without them, that any raw or video has.
    private func namesakes(of photos: [PhotoPath]?) -> [PhotoPath: Namesakes] {
        let (files, missing) = (which.stated.files, which.stated.recordAt.keys.inOrder(of: \.path))
        func name(of place: PhotoPath) -> PhotoPath { PhotoPath(folder: place.folder, filename: place.stem) }
        let places =
            photos ?? files.filter { $0.family == .raw || $0.family == .video }.map(\.place)
            + missing.filter(\.isRawOrVideo)
        var found = Dictionary(places.map { (name(of: $0), Namesakes()) }, uniquingKeysWith: { first, _ in first })
        let folders = Set(places.map(\.folder))
        for file in files where !file.isUnknown && folders.contains(file.place.folder) {
            found[name(of: file.place)]?.files.append(file)
        }
        for place in missing where folders.contains(place.folder) { found[name(of: place)]?.missing.append(place) }
        return found
    }

    /// The photo with which a run or an undo was to move the raw or the video at a place, and has not, and whether it is where
    /// that took it. As long as it is, the record of the raw or the video is not known (PHOTOLIST-38.2).
    private func photoMovedWithout(_ place: PhotoPath) -> (photo: Int, isThere: Bool)? {
        let stated = which.stated
        guard let own = photo(at: place).flatMap({ stated.photos[$0].moves.last }), stated.move(own)?.from == place
        else { return nil }
        let main = stated.moveOfMainFile(own)
        guard main != own, let move = stated.move(main), move.from.family != .video else { return nil }
        let photo = stated.photo(of: main)
        return (photo, move.to == self.place(of: photo))
    }

    /// Whether the record at a place has a restricted tag once `changes` are made.
    private func isPrivate(_ place: PhotoPath, _ restricted: TagSet, after changes: RecordChanges) -> Bool {
        record(at: place, after: changes)?.record.values.tags.contains(where: restricted.covers) == true
    }

    private func leader(
        at photo: PhotoPath, _ entry: LoggedRecord?, _ restricted: TagSet, after changes: RecordChanges
    ) -> Leader {
        let record = record(at: photo, after: changes)?.record
        return Leader(
            tags: record?.values.tags.filter(restricted.covers) ?? [], changed: record?.changed,
            mentions: self.photo(at: photo).map { which.stated.photos[$0].mentions } ?? [], entry: entry)
    }

    /// Has the record at a place follow photos: it gets the tags that it lacks of theirs where its file is there, and loses
    /// those that one of them had when it last changed, and that none has any more. Returns whether that changes it.
    @discardableResult
    private mutating func follow(
        _ photos: [Leader], at place: PhotoPath, _ restricted: TagSet, isAll: Bool, in changes: inout RecordChanges
    ) -> Bool {
        // It can still be in the folder from which somebody took the file.
        var own = RecordChanges()
        if !isAll, changes.at[place] == nil, let photo = photo(at: place) { own.add(self.changes(of: photo)) }
        let old = own.at[place].map(\.record) ?? record(at: place, after: changes)
        let (tags, given) = (old?.record.values.tags ?? [], photos.flatMap(\.tags))
        if tags == given { return false }
        let lost = tags.without(given).filter { tag in
            restricted.covers(tag) && photos.contains { had(tag, $0, at: old?.record.changed) }
        }
        let new = hasFile(at: place) ? given.distinct.without(tags) : []
        guard !lost.isEmpty || !new.isEmpty else { return false }

        var record = old ?? .empty
        record.record.values.tags = tags.without(lost) + new
        let changed = photos.compactMap(\.changed).max()
        if changed.isLater(than: record.record.changed) { record.record.changed = changed }
        // One that is empty later is a record all the same, so that no `.xmp` file gives it the tag again.
        record.saysNone = false
        changes.add(own, ofPhotoAt: place)
        // The logs can have given it back what this takes off again.
        guard put(record, at: place, in: &changes) != folders.folders[place.folder]?.tags[place.filename] else {
            changes.remove(place)
            return false
        }
        return true
    }

    /// Whether a photo had a tag at a time (RECORDS-57.1). "Of the changes of the photo in the logs that state the tag […], the
    /// last one until then tells that by its `after`, or, where there is none, the first one by its `before`."
    private func had(_ tag: TagPath, _ photo: Leader, at time: Date?) -> Bool {
        let logged = photo.mentions.compactMap(which.stated.entry)
        let changes = (logged + [photo.entry].compactMap(\.self)).sorted { $0.changed < $1.changed }
            .filter { TagSet($0.before.tags + $0.after.tags).contains(tag) }
        let last = changes.last { !Optional($0.changed).isLater(than: time) }
        return TagSet(last?.after.tags ?? changes.first?.before.tags ?? []).contains(tag)
    }
}

// MARK: - What it has from its photo takes nothing else away (RECORDS-62.1)

extension WhichFile {
    /// The photos that each raw and each video can follow, by its number: those that have or had in any folder a name that it
    /// has or had, up to the last `.`, and are no videos. Only for one of which the library holds more than one record.
    var leaders: [Int: [StatedPhoto]] {
        // A record that states no identifier can be about a file that is no photo's by its number.
        var photos = stated.photos
        for (index, record) in stated.records.enumerated() where record.photo == nil {
            if let photo = record.file.flatMap({ photo[$0] }) {
                photos[photo].records.append(index)
            } else {
                photos.append(StatedPhoto(records: [index]))
            }
        }
        var (parts, named): ([(number: Int, names: Set<String>)], [String: [Int]]) = ([], [:])
        for (number, photo) in photos.enumerated() {
            let file = number < file.count ? file[number].map { stated.files[$0].place } : nil
            let places =
                [file, photo.identifier?.place].compactMap(\.self) + photo.records.map { stated.records[$0].place }
                + photo.mentions.flatMap(stated.places)
            let (family, names) = (places.first?.family, Set(places.map(\.stem)))
            if family == .raw || family == .video, number < stated.photos.count,
                photo.records.count + photo.mentions.count > 1 || !stated.versions.isEmpty
            {
                parts.append((number, names))
            }
            if family != .video { for name in names { named[name, default: []].append(number) } }
        }
        return Dictionary(
            uniqueKeysWithValues: parts.map { part, names in
                (part, names.flatMap { named[$0] ?? [] }.filter { $0 != part }.map { photos[$0] })
            })
    }
}

extension StatedPhotos {
    /// Each record that a photo has or had, as a tag file, another version of one, or a line states it.
    fileprivate func states(of photo: StatedPhoto) -> [(values: RecordValues, time: Date?)] {
        let entries = photo.mentions.compactMap(entry)
        let stored =
            photo.records.map { records[$0].stored } + versions(of: photo, own: nil)
            + photo.moves.compactMap { move($0)?.stored }
        return stored.map { ($0.record.values, $0.record.changed) } + entries.map { ($0.after, $0.changed) }
            + entries.filter { !$0.state.hadNone }.map { ($0.before, $0.state.since) }
    }
}

extension UpToDateRecords {
    /// The newest of a raw or a video, where the newest of the records `held` for it only follows a photo. That one says that it
    /// is private, and nothing else: "SHALL take the record that there would be without those that only follow, if there is any".
    func withItsOwn(_ newest: StoredRecord, of part: Int, _ held: [StoredRecord], own: Int?) -> StoredRecord {
        guard let last = held.newest, last.record.changed == newest.record.changed, let photos = leaders[part] else {
            return newest
        }
        let (stated, part) = (which.stated, which.stated.photos[part])
        let logged = part.mentions.compactMap(stated.entry).flatMap { [$0.before, $0.after] }
        /// "A record only follows the photo where […]": the photos of which that is so.
        func followed(by record: StoredRecord) -> [Leader] {
            photos.compactMap { photo -> Leader? in
                let states = stated.states(of: photo)
                guard states.contains(where: { $0.time == record.record.changed }) else { return nil }
                let tags = states.flatMap(\.values.tags).filter(restricted.covers)
                let isFollowing = ([RecordValues()] + logged).contains {
                    $0.isSame(as: record.record.values, but: tags)
                }
                return tags.isEmpty || !isFollowing ? nil : Leader(tags: tags, changed: nil, mentions: photo.mentions)
            }
        }
        let leading = followed(by: last)
        guard !leading.isEmpty else { return newest }
        let versions = stated.versions(of: part, own: own, orAlike: true).filter { !$0.isOnlyAName }
        let others = (held + versions).filter { followed(by: $0).isEmpty }
        guard let without = stated.newest(among: others, [], changedBy: part) else { return newest }

        let (given, old) = (TagSet(leading.flatMap(\.tags)), without.record)
        let tags = old.values.tags.filter { tag in
            !given.contains(tag)
                || !leading.contains { had(tag, $0, at: old.changed) && !had(tag, $0, at: last.record.changed) }
        }
        var record = newest
        record.record.values = old.values
        record.record.values.tags = tags + last.record.values.tags.filter(given.contains).without(tags)
        record.record.values.isNotRestricted =
            old.values.isNotRestricted && newest.record.values.isNotRestricted
        record.saysNone = newest.saysNone && record.record.values == RecordValues()
        record.add(without.unrecognized)
        return record
    }
}
