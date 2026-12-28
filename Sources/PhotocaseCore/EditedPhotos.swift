import Foundation

/// What a photo list keeps of the photos that another program changed (PHOTOLIST-41.1).
struct EditedPhotos {
    let comings: Comings
    let gone: [StoredPhotoList.Gone]
    let photos: [StoredPhotoList.Edited]
    let unreadWithoutRecord: Set<PhotoPath>
}

/// The main files of the items, by what a photo and its edited version can have in common.
private struct MainFiles {
    struct File {
        let place: PhotoPath
        let stamp: FileStamp
        /// Whether nobody has read it yet, though the system can. One that it cannot open is as one that states no time.
        let isUnread: Bool
        let taken: FileKnowledge.StatedTime?
        /// Whether it can have come after a missing photo, or beside it.
        let isNew: Bool
    }

    private(set) var files: [File] = []
    private var ofName: [String: Int] = [:]
    /// The file before each one that has its name.
    private var before: [Int?] = []
    /// Of the new ones only.
    private(set) var takenAt: [String: [Int]] = [:]
    private(set) var at: [PhotoPath: Int] = [:]

    init(_ items: [MainFile], _ known: KnownFiles, _ comings: Comings) {
        files.reserveCapacity(items.count)
        for item in items {
            guard let file = known[item.photo] else { continue }
            let isNew = comings.isNew(item.photo) || comings.keptFiles.contains(item.photo)
            let taken = file.known.stated
            before.append(ofName.updateValue(files.count, forKey: item.photo.filename))
            if isNew {
                at[item.photo] = files.count
                if let taken { takenAt[taken.second, default: []].append(files.count) }
            }
            files.append(
                File(
                    place: item.photo, stamp: file.stamp, isUnread: known.isToBeRead(item.photo), taken: taken,
                    isNew: isNew))
        }
    }

    func forEach(named name: String, _ body: (Int) -> Void) {
        var next = ofName[name]
        while let file = next {
            next = before[file]
            body(file)
        }
    }
}

extension UpToDateRecords {
    /// A photo that a main file could be, and how the file came where that is so by line 3 or 4.
    private struct Link {
        let photo: Int
        var coming: Comings.Coming?
        var isKept = false
    }

    /// The photos that main files could be by the table of PHOTOLIST-41.1, and what the list keeps for that. `files` is what is
    /// known once the refresh has read them.
    func edited(_ items: [MainFile], _ files: KnownFiles, _ restricted: [TagPath], _ comings: Comings) -> EditedPhotos {
        let (mains, restricted) = (MainFiles(items, files, comings), TagSet(restricted))
        var links: [Int: [Link]] = [:]
        var missing: [(photo: Int, name: Comings.Name, listed: Comings.Photo)] = []
        var gone: [StoredPhotoList.Gone] = []
        for photo in which.stated.photos.indices {
            guard let name = which.stated.name(of: photo) else { continue }
            let there = which.file[photo].map { which.stated.files[$0].place }
            let listed = there == nil || comings.keeps(name) ? comings.photo(name) : nil
            if let listed {
                if there == nil, listed.isGone {
                    missing.append((photo, name, listed))
                } else if comings.keeps(name) {
                    gone.append(
                        comings.kept(name, listed, isMissing: false, after: [], beside: [], isInDoubt: false))
                }
            }
            var named: [Int] = []
            for filename in which.stated.filenames(of: photo) {
                mains.forEach(named: filename) { if mains.files[$0].place != there { named.append($0) } }
            }
            let taken = there == nil ? listed?.taken : named.isEmpty ? nil : files[there!]?.known.stated
            var found: [Int: Link] = [:]
            // Lines 1 and 2.
            if !named.isEmpty {
                lazy var isPrivate = tags(of: photo, at: there).contains(where: restricted.covers)
                for main in named {
                    let file = mains.files[main]
                    let isIt = file.isUnread ? isPrivate : taken != nil && file.taken?.second == taken?.second
                    if isIt { found[main] = Link(photo: photo) }
                }
            }
            // Lines 3 and 4.
            if there == nil, let listed, listed.isGone {
                let same = taken.flatMap { mains.takenAt[$0.second] } ?? []
                let kept = comings.filesKept(of: listed).compactMap { mains.at[$0] }
                for main in Set(named + same + kept) where mains.files[main].isNew {
                    let file = mains.files[main]
                    guard let (coming, isKept) = comings.cameAround(file.place, file.stamp, listed) else { continue }
                    let isSame = taken != nil && file.taken?.second == taken?.second
                    // "Nothing says so where one of the two states no time, or only a date of TIFF."
                    let isAnother = !isSame && file.taken?.isOfTIFF == false && taken?.isOfTIFF == false
                    guard isKept || !file.isUnread && (isSame || named.contains(main) && !isAnother) else { continue }
                    found[main] = Link(photo: photo, coming: coming, isKept: isKept)
                }
            }
            for (main, link) in found { links[main, default: []].append(link) }
        }

        var filesOf: [Int: [(main: Int, coming: Comings.Coming?)]] = [:]
        for (main, links) in links {
            for link in needed(links) { filesOf[link.photo, default: []].append((main, link.coming)) }
        }
        for (photo, name, listed) in missing {
            func files(_ coming: Comings.Coming) -> [StoredPhotoList.PlacedFile] {
                (filesOf[photo] ?? []).filter { $0.coming == coming }
                    .map { .init(mains.files[$0.main].place, mains.files[$0.main].stamp) }
            }
            gone.append(
                comings.kept(
                    name, listed, isMissing: true, after: files(.after), beside: files(.beside),
                    isInDoubt: listed.isInDoubt || isInDoubt(photo, listed, mains, comings)))
        }
        let edited = filesOf.compactMap { photo, files -> StoredPhotoList.Edited? in
            guard let place = lastPlace(of: photo) else { return nil }
            let tags = which.file[photo] == nil ? values(of: photo, lastAt: place).tags : nil
            if tags?.isEmpty == true { return nil }
            return StoredPhotoList.Edited(
                photo: place.path, tags: tags?.map(\.text), files: files.map { mains.files[$0.main].place.path }.inOrder
            )
        }
        return EditedPhotos(
            comings: comings, gone: gone.sorted { $0.photo.utf8.lexicographicallyPrecedes($1.photo.utf8) },
            photos: edited.inOrder { "\($0.photo)\n\($0.files)\n\($0.tags ?? [])" },
            unreadWithoutRecord: unreadWithoutRecord)
    }

    /// The tags of a photo, which is at a place or missing.
    private func tags(of photo: Int, at place: PhotoPath?) -> [TagPath] {
        if let place { return folders.folders[place.folder]?.tags[place.filename]?.record.values.tags ?? [] }
        return lastPlace(of: photo).map { values(of: photo, lastAt: $0).tags } ?? []
    }

    /// Of the photos that a file could be, those that say which tags it gets: "each tag […] with the first of their paths in
    /// order", and with the next one, since the first can come back. Thousands of files can have one name, and each could be
    /// each of as many photos.
    private func needed(_ links: [Link]) -> [Link] {
        guard links.count > 2 else { return links }
        var count: [[String]: Int] = [:]
        return links.map { (link: $0, place: lastPlace(of: $0.photo)) }.inOrder {
            "\($0.place?.path ?? "")\n\($0.link.photo)"
        }
        .filter { link, _ in
            let tags = tags(of: link.photo, at: which.file[link.photo].map { which.stated.files[$0].place }).map(\.key)
            // One without a tag can get one.
            let keys = tags.isEmpty ? [[]] : tags
            guard link.isKept || keys.contains(where: { count[$0, default: 0] < 2 }) else { return false }
            for key in keys { count[key, default: 0] += 1 }
            return true
        }.map(\.link)
    }

    /// Whether step 9 can no longer tell which file a missing photo is: another one of its name and its second went, of which
    /// the new list knows nothing any more, or one is here that did not come after the photo by one of the lists, though it did
    /// by the earlier times of both, which are all that the new list has.
    private func isInDoubt(_ photo: Int, _ listed: Comings.Photo, _ mains: MainFiles, _ comings: Comings) -> Bool {
        guard let name = which.stated.lastFilename(of: photo), let taken = listed.taken, !taken.isOfTIFF else {
            return false
        }
        if which.isAnotherGone(named: name, takenAt: taken.second, besides: listed, forGood: true, comings) {
            return true
        }
        var isOne = false
        mains.forEach(named: name) { main in
            let file = mains.files[main]
            guard file.isNew, file.taken == taken, comings.came(file.place) >= listed.went,
                which.stated.fileAt[file.place].map({ which.photo[$0] == nil }) == true
            else { return }
            if !comings.cameAfter(file.place, file.stamp, listed) { isOne = true }
        }
        return isOne
    }
}
