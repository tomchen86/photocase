/// Photos by what others look like them by: a size with a time (Purpose of `docs/specs/photo-list/spec.md`). What looks like
/// one size and time is worked out once, however many files have these, as thousands of raws of one camera can.
package struct Looks {
    private struct Photo {
        let place: PhotoPath
        let tags: [TagPath]
        let stamps: [FileStamp]
        /// Whether it can have the file at its place. Another photo can be there by now.
        var isThere = true
    }

    /// A tag of a photo, by their places in the lists. `name` is one number for all that name the same tag.
    private struct Tag {
        let photo: Int
        let index: Int
        let name: Int
    }

    /// In the order of their paths.
    private let photos: [Photo]
    /// The tags of the photos that something states a size and a time for.
    private var tags: [FileStamp: [Tag]] = [:]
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
            let own = photo.tags.enumerated().map { Tag(photo: number, index: $0, name: name($1)) }
            for stamp in Set(photo.stamps) { tags[stamp, default: []] += own }
        }
    }

    /// The main files of items, with the tags of their records.
    package init(of items: [PhotoItem]) {
        self.init(
            items.map { item in
                Photo(
                    place: item.photo, tags: item.record.values.tags,
                    stamps: [item.state.stamp].compactMap(\.self) + item.state.stated)
            })
    }

    /// All that a list tells of, but for photos that no file of it looks like: those with files, also in folders that list
    /// nothing for now, those that are missing, and those whose records are lost.
    init(of list: StoredPhotoList) {
        var count: [Int: Int] = [:]
        for file in list.allFolders.lazy.flatMap(\.files) { count[file.size, default: 0] += 1 }
        let stated = list.statedLooks
        var photos: [Photo] = []
        for folder in list.allFolders {
            func isAlike(_ file: StoredPhotoList.File) -> Bool {
                count[file.size] != 1
                    || !stated.isEmpty && stated[PhotoPath(folder: folder.path, filename: file.name).path] != nil
            }
            let files = folder.files.filter(isAlike)
            if files.isEmpty { continue }
            let mains = Dictionary(uniqueKeysWithValues: folder.items.map { ($0.main, $0.record?.tags) })
            for file in files {
                guard let tags = mains[file.name] ?? file.tags else { continue }
                let place = PhotoPath(folder: folder.path, filename: file.name)
                let stamps = [file.stamp] + (stated[place.path] ?? [])
                photos.append(Photo(place: place, tags: tags.map { TagPath($0) }, stamps: stamps))
            }
        }
        for look in list.looks ?? [] {
            guard let tags = look.tags else { continue }
            photos.append(
                Photo(
                    place: PhotoPath(look.photo), tags: tags.map { TagPath($0) }, stamps: look.stamps, isThere: false))
        }
        for record in (list.away ?? []).filter({ $0.waits != true }).flatMap(\.records) {
            let stamps = [record.stamp, PhotoIdentifier(record.photo)?.stamp].compactMap(\.self)
            photos.append(
                Photo(place: PhotoPath(record.place), tags: (record.tags ?? []).map { TagPath($0) }, stamps: stamps))
        }
        self.init(photos)
    }

    /// The photos that an item looks like (PHOTOLIST-39.2).
    package mutating func lookAlikes(of item: PhotoItem) -> [LookAlike] {
        if tags.isEmpty { return [] }
        func isOwn(_ tag: Tag) -> Bool {
            let (photo, own) = (photos[tag.photo], item.photo.folder)
            return photo.isThere && photo.place.folder == own && item.files.contains(photo.place.filename)
        }
        let first = ([item.state.stamp].compactMap(\.self) + item.state.others).flatMap { stamp in
            tags(like: stamp).compactMap { tags in tags.first { !isOwn($0) } }
        }
        return [LookAlike](
            first.sorted { ($0.photo, $0.index) < ($1.photo, $1.index) }
                .map { (photos[$0.photo].place, photos[$0.photo].tags[$0.index]) })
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

extension [LookAlike] {
    /// Each tag once, with the first path that has it, in the order of the paths.
    fileprivate init(_ tags: [(photo: PhotoPath, tag: TagPath)]) {
        self = []
        var known = TagSet([])
        for (photo, tag) in tags.inOrder(of: \.photo.path) where !known.contains(tag) {
            known.insert(tag)
            if last?.photo != photo { append(LookAlike(photo: photo, tags: [])) }
            self[count - 1].tags.append(tag)
        }
    }
}

extension PhotoItem {
    /// Adds the tags of photos that the item looks like from now on. It keeps those that it had: another photo can have one
    /// of them too.
    package mutating func add(_ looks: [LookAlike]) {
        guard !looks.isEmpty else { return }
        lookAlikes = [LookAlike]((lookAlikes + looks).flatMap { look in look.tags.map { (look.photo, $0) } })
    }
}
