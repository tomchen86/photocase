/// Photos by what others look like them by: a size with a time (Purpose of `docs/specs/photo-list/spec.md`), or that a file
/// could be them after another program changed it (PHOTOLIST-41.1). What looks like one size and time is worked out once,
/// however many files have these, as thousands of raws of one camera can.
package struct Looks {
    fileprivate struct Photo {
        let place: PhotoPath
        let tags: [TagPath]
        /// Those that a raw or a video has from its photo. Another item looks like it with these only by its main file.
        var fromPhoto: [TagPath] = []
        let stamps: [FileStamp]
        /// The main files that could be it after another program changed them.
        var editions: [PhotoPath] = []
        /// Whether it can have the file at its place. Another photo can be there by now.
        var isThere = true
        /// Whether it is missing and its record waits.
        var isMissing = false
    }

    /// A tag of a photo, by their places in the lists. `name` is one number for all that name the same tag.
    private struct Tag {
        let photo: Int
        let index: Int
        let name: Int
        let isFromPhoto: Bool
    }

    /// In the order of their paths.
    private let photos: [Photo]
    /// The tags of the photos that something states a size and a time for.
    private var tags: [FileStamp: [Tag]] = [:]
    /// Those of the photos that a main file could be after another program changed it.
    private var ofEditions: [PhotoPath: [Tag]] = [:]
    /// Those of the photos that a file looks like with a size and a time, each tag with its photos in order.
    private var found: [FileStamp: [[Tag]]] = [:]

    private init(_ photos: [Photo]) {
        self.photos = photos.inOrder(of: \.place.path)
        // Most tags come many times.
        var (names, ofKeys): ([TagPath: Int], [[String]: Int]) = ([:], [:])
        func name(_ tag: TagPath) -> Int {
            if let name = names[tag] { return name }
            let name = ofKeys[tag.key, default: ofKeys.count]
            (names[tag], ofKeys[tag.key]) = (name, name)
            return name
        }
        for (number, photo) in self.photos.enumerated() {
            let own = photo.tags.enumerated().map {
                Tag(photo: number, index: $0, name: name($1), isFromPhoto: photo.fromPhoto.contains($1))
            }
            for stamp in Set(photo.stamps) { tags[stamp, default: []] += own }
            for file in photo.editions { ofEditions[file, default: []] += own }
        }
    }

    /// The main files of items, with the tags of their records, and the raws and the videos beside them, which get those that
    /// are restricted (RECORDS-56.1).
    package init(of items: [PhotoItem]) {
        self.init(
            items.flatMap { item in
                let (main, tags) = (item.photo, item.record.values.tags)
                let others = item.files.map { PhotoPath(folder: main.folder, filename: $0) }
                    .filter { $0 != main && $0.isNamedAsPhoto }
                let parts = zip(others, item.state.others).filter { $0.0.isRawOrVideo && main.family != .video }
                return [
                    Photo(
                        place: main, tags: tags, stamps: [item.state.stamp].compactMap(\.self) + item.state.stated,
                        editions: item.state.editions)
                ]
                    + parts.map { place, stamp in
                        Photo(
                            place: place, tags: tags, fromPhoto: main.isRawOrVideo ? [] : tags, stamps: [stamp])
                    }
            })
    }

    /// All that a list tells of, but for photos that no file of it looks like: those with files, also in folders that list
    /// nothing for now, those that are missing, and those whose records are lost.
    init(of list: StoredPhotoList) {
        // What has no tag but those of its photo can only be what a main file looks like.
        var (count, ofMains): ([Int: Int], Set<Int>) = ([:], [])
        for folder in list.allFolders {
            let mains = Set(folder.items.map(\.main))
            for file in folder.files {
                count[file.size, default: 0] += 1
                if mains.contains(file.name) { ofMains.insert(file.size) }
            }
        }
        let (stated, editions) = (list.statedLooks, list.editions)
        let isStated = Set(stated.keys).union(editions.keys)
        var photos: [Photo] = []
        for folder in list.allFolders {
            func isAlike(_ file: StoredPhotoList.File) -> Bool {
                (file.fromPhoto != nil && file.fromPhoto == file.tags
                    ? ofMains.contains(file.size) : count[file.size] != 1)
                    || !isStated.isEmpty && isStated.contains(PhotoPath(folder: folder.path, filename: file.name).path)
            }
            let files = folder.files.filter(isAlike)
            if files.isEmpty { continue }
            let mains = Dictionary(uniqueKeysWithValues: folder.items.map { ($0.main, $0.record?.tags) })
            for file in files {
                guard let tags = mains[file.name] ?? file.tags else { continue }
                let place = PhotoPath(folder: folder.path, filename: file.name)
                let stamps = [file.stamp] + (stated[place.path] ?? [])
                photos.append(
                    Photo(
                        place: place, tags, fromPhoto: file.fromPhoto, stamps: stamps,
                        editions: editions[place.path] ?? []))
            }
        }
        for look in list.looks ?? [] {
            guard let tags = look.tags else { continue }
            var photo = Photo(place: PhotoPath(look.photo), tags, fromPhoto: look.fromPhoto, stamps: look.stamps)
            (photo.isThere, photo.isMissing) = (false, true)
            photos.append(photo)
        }
        for edited in list.edited ?? [] {
            guard let tags = edited.tags else { continue }
            var photo = Photo(
                place: PhotoPath(edited.photo), tags, fromPhoto: nil, stamps: [],
                editions: edited.files.map { PhotoPath($0) })
            (photo.isThere, photo.isMissing) = (false, true)
            photos.append(photo)
        }
        for record in (list.away ?? []).filter({ $0.waits != true }).flatMap(\.records) {
            let stamps = [record.stamp, PhotoIdentifier(record.photo)?.stamp].compactMap(\.self)
            photos.append(
                Photo(place: PhotoPath(record.place), record.tags ?? [], fromPhoto: record.fromPhoto, stamps: stamps))
        }
        self.init(photos)
    }

    /// The photos that an item looks like (PHOTOLIST-39.2).
    package mutating func lookAlikes(of item: PhotoItem) -> [LookAlike] {
        if tags.isEmpty, ofEditions.isEmpty { return [] }
        func isOwn(_ tag: Tag) -> Bool {
            let (photo, own) = (photos[tag.photo], item.photo.folder)
            return photo.isThere && photo.place.folder == own && item.files.contains(photo.place.filename)
        }
        let stamps = [item.state.stamp].compactMap(\.self).map { ($0, isMain: true) }
        let first = (stamps + item.state.others.map { ($0, isMain: false) }).flatMap { stamp, isMain in
            tags(like: stamp).compactMap { tags in tags.first { !isOwn($0) && (isMain || !$0.isFromPhoto) } }
        }
        let byEdits = ofEditions.isEmpty ? [] : (ofEditions[item.photo] ?? []).filter { !isOwn($0) }
        return [LookAlike](
            [(first, false), (byEdits, true)].flatMap { tags, isOnlyByAnEdit in
                tags.sorted { ($0.photo, $0.index) < ($1.photo, $1.index) }.map { tag in
                    let photo = photos[tag.photo]
                    var look = LookAlike(photo: photo.place, tags: [photo.tags[tag.index]])
                    (look.isOnlyByAnEdit, look.isMissing) = (isOnlyByAnEdit, photo.isMissing)
                    return look
                }
            })
    }

    private mutating func tags(like stamp: FileStamp) -> [[Tag]] {
        if let known = found[stamp] { return known }
        let near = (-FileStamp.sameTime...FileStamp.sameTime).flatMap { seconds in
            tags[FileStamp(size: stamp.size, modified: stamp.modified + seconds)] ?? []
        }
        // Most look like nothing, which needs no place.
        if near.isEmpty { return [] }
        let tags = Dictionary(grouping: near, by: \.name).values.map { $0.sorted { $0.photo < $1.photo } }
        found[stamp] = tags
        return tags
    }
}

extension Looks.Photo {
    /// As a list tells of it.
    fileprivate init(
        place: PhotoPath, _ tags: [String], fromPhoto: [String]?, stamps: [FileStamp], editions: [PhotoPath] = []
    ) {
        let fromPhoto = (fromPhoto ?? []).map { TagPath($0) }
        self.init(
            place: place, tags: tags.map { TagPath($0) }, fromPhoto: fromPhoto, stamps: stamps, editions: editions)
    }
}

extension [LookAlike] {
    /// Each tag once, with the first path that has it, in the order of the paths. Of one path, those by the size and the time
    /// come first.
    fileprivate init(_ looks: [LookAlike]) {
        self = []
        var known = TagSet([])
        for look in looks.inOrder(of: \.photo.path) {
            for tag in look.tags where !known.contains(tag) {
                known.insert(tag)
                if last?.photo != look.photo {
                    append(look)
                    self[count - 1].tags = []
                }
                self[count - 1].tags.append(tag)
            }
        }
    }
}

extension PhotoItem {
    /// Adds the tags of photos that the item looks like from now on. It keeps those that it had: another photo can have one
    /// of them too.
    package mutating func add(_ looks: [LookAlike]) {
        guard !looks.isEmpty else { return }
        lookAlikes = [LookAlike](lookAlikes + looks)
    }
}
