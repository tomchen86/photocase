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
        return others.isNothingButAHeart && !others.isFavorite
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
        let changes = changes(of: photo.mentions, photo.entry, stating: tag)
        let last = changes.last { !Optional($0.changed).isLater(than: time) }
        return TagSet(last?.after.tags ?? changes.first?.before.tags ?? []).contains(tag)
    }

    /// Whether a photo lost a tag that it has or had after one time and until another one, also one that it got only after the
    /// first of them. Where no log says so, or not yet, its record of the second time does, or the `before` of a later change.
    private func lost(_ tag: TagPath, _ photo: StatedPhoto, after start: Date?, until end: Date?) -> Bool {
        let last = changes(of: photo.mentions, stating: tag).last { !Optional($0.changed).isLater(than: end) }
        if let last, !TagSet(last.after.tags).contains(tag) { return Optional(last.changed).isLater(than: start) }
        guard TagSet(which.stated.tags(of: photo)).contains(tag) else { return false }
        let records = photo.records.map { which.stated.records[$0].stored.record }.map { ($0.changed, $0.values.tags) }
        let befores = photo.mentions.compactMap(which.stated.entry).map { ($0.state.since, $0.before.tags) }
        return (records + befores).contains { $0.0 == end && !TagSet($0.1).contains(tag) }
    }

    /// What the logs say of a photo in which they state a tag, and `entry`, in the order of the times.
    private func changes(of mentions: [Int], _ entry: LoggedRecord? = nil, stating tag: TagPath) -> [LoggedRecord] {
        (mentions.compactMap(which.stated.entry) + [entry].compactMap(\.self)).sorted { $0.changed < $1.changed }
            .filter { TagSet($0.before.tags + $0.after.tags).contains(tag) }
    }
}

// MARK: - What it has from its photo takes nothing else away (RECORDS-62.1)

/// The photos that raws and videos can follow.
struct Leaders {
    /// A name up to the last `.`, and the time of a record.
    private struct NameAndTime: Hashable {
        let name: String
        let time: Date?
    }

    /// All photos. A file of which only a record without an identifier says something has no number elsewhere, and comes last.
    private var photos: [StatedPhoto] = []
    /// The names that each raw and each video has or had in any folder: only of one of which the library holds more than one
    /// record.
    private var names: [Int: [String]] = [:]
    /// The photos that are no videos and have or had such a name in any folder, and a record of this time.
    private var having: [NameAndTime: [Int]] = [:]

    init() {}

    init(_ which: WhichFile) {
        let stated = which.stated
        photos = stated.photos
        for index in stated.records.indices where stated.records[index].photo == nil {
            if let photo = stated.records[index].file.flatMap({ which.photo[$0] }) {
                photos[photo].records.append(index)
            } else {
                photos.append(StatedPhoto(records: [index]))
            }
        }
        var others: [(photo: Int, names: [String], times: [Date?])] = []
        for (number, photo) in photos.enumerated() {
            let file = number < which.file.count ? which.file[number].map { stated.files[$0] } : nil
            var places = [file?.place, photo.identifier?.place].compactMap(\.self)
            var times = stated.versions(of: photo, own: nil).map(\.record.changed)
            for index in photo.records {
                places.append(stated.records[index].place)
                times.append(stated.records[index].stored.record.changed)
            }
            for mention in photo.mentions {
                if let entry = stated.entry(mention) {
                    places.append(entry.photo)
                    times += entry.state.hadNone ? [entry.changed] : [entry.changed, entry.state.since]
                } else if let move = stated.move(mention) {
                    places += [move.from, move.to]
                    if let stored = move.stored { times.append(stored.record.changed) }
                }
            }
            let family = file?.family ?? places.first?.family
            let names = places.map(\.filename).withoutRepeats.map(PhotoPath.stem)
            // Somebody can have given a raw the name of a photo.
            if places.contains(where: \.isRawOrVideo), times.count > 1 || !stated.versions.isEmpty {
                self.names[number] = names
            }
            if family != .video { others.append((number, names, times.withoutRepeats)) }
        }
        let ofParts = Set(names.values.joined())
        for (photo, names, times) in others {
            for name in names where ofParts.contains(name) {
                for time in times { having[NameAndTime(name: name, time: time), default: []].append(photo) }
            }
        }
    }

    /// Those that a raw or a video can follow with a record of this time.
    func of(_ part: Int, at time: Date?) -> [StatedPhoto] {
        let found = (names[part] ?? []).flatMap { having[NameAndTime(name: $0, time: time)] ?? [] }
        return found.withoutRepeats.filter { $0 != part }.map { photos[$0] }
    }
}

extension Array where Element: Equatable {
    /// Each element once, for a few of them.
    fileprivate var withoutRepeats: [Element] { reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
}

extension StatedPhotos {
    /// The tags of all records that a photo has or had, as the tag files, other versions of them, moves, and lines state them.
    fileprivate func tags(of photo: StatedPhoto) -> [TagPath] {
        let stored =
            photo.records.map { records[$0].stored } + photo.moves.compactMap { move($0)?.stored }
            + versions(of: photo, own: nil)
        let tags =
            stored.flatMap(\.record.values.tags)
            + photo.mentions.compactMap(entry).flatMap { $0.before.tags + $0.after.tags }
        return Array(Set(tags))
    }
}

extension UpToDateRecords {
    /// The newest of a raw or a video, where the newest of the records `held` for it only follows a photo. That one says that it
    /// is private, and nothing else: "SHALL take the record that there would be without those that only follow, if there is any".
    func withItsOwn(_ newest: StoredRecord, of number: Int, _ held: [StoredRecord], own: Int?) -> StoredRecord {
        guard !leaders.of(number, at: newest.record.changed).isEmpty, let last = held.newest,
            last.record.changed == newest.record.changed
        else { return newest }
        let (stated, part) = (which.stated, which.stated.photos[number])
        let lines = part.mentions.compactMap(stated.entry)
        /// "A record only follows the photo where […]": the photos of which that is so.
        func followed(by record: StoredRecord) -> [Leader] {
            leaders.of(number, at: record.record.changed).compactMap { photo in
                let tags = stated.tags(of: photo).filter(restricted.covers)
                let isFollowing = ([RecordValues()] + lines.flatMap { [$0.before, $0.after] }).contains {
                    $0.isSame(as: record.record.values, but: tags)
                }
                return tags.isEmpty || !isFollowing ? nil : Leader(tags: tags, changed: nil, mentions: photo.mentions)
            }
        }
        let leading = followed(by: last)
        guard !leading.isEmpty else { return newest }
        let (given, hidden) = (TagSet(leading.flatMap(\.tags)), newest.record.values.tags.filter(restricted.covers))
        let (itself, latest) = (Leader(tags: [], changed: nil, mentions: part.mentions), lines.map(\.changed).max())
        /// A device whose log has not come can have taken off a private tag of the raw's own, or not have heard of it. Until a
        /// line tells which, its record does not count.
        func isOpen(_ record: Record) -> Bool {
            record.changed.isLater(than: latest)
                && hidden.without(record.values.tags).contains {
                    !given.contains($0) && had($0, itself, at: last.record.changed)
                }
        }
        let versions = stated.versions(of: part, own: own, orAlike: true).filter { !$0.isOnlyAName }
        let left = (held + versions).filter { $0 != last && followed(by: $0).isEmpty && !isOpen($0.record) }
        guard let without = stated.newest(among: left, [], changedBy: part) else { return newest }

        let old = without.record
        // One that it follows can follow another one of them itself, and no line of it says what it lost so.
        let all = leaders.of(number, at: last.record.changed)
        let tags = old.values.tags.filter { tag in
            !given.contains(tag) || !all.contains { lost(tag, $0, after: old.changed, until: last.record.changed) }
        }
        // One of which no line of the raw says anything, an older record has.
        let others = hidden.filter {
            given.contains($0) || !TagSet(lines.flatMap { $0.before.tags + $0.after.tags }).contains($0)
        }
        var record = newest
        record.record.values = old.values
        record.record.values.tags = tags + others.without(tags)
        record.record.values.isNotRestricted =
            old.values.isNotRestricted && newest.record.values.isNotRestricted
        // Where only what follows a photo says something of a heart, the line that gave it has yet to come.
        record.record.values.favorite = old.values.favorite ?? newest.record.values.favorite
        // The same tags in another order are no reason to write.
        if record.record.values.isSame(as: newest.record.values),
            record.record.values.favorite == newest.record.values.favorite
        {
            record = newest
        }
        record.add(without.unrecognized)
        return record
    }
}
