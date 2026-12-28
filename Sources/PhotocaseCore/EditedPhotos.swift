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
    }

    /// Thousands of files can have one filename, as in many sets of drawings: nothing here goes by the name alone but for the
    /// few that are unread or new.
    struct NameAndSecond: Hashable { let name, second: String }

    private(set) var files: [File] = []
    private(set) var alike: [NameAndSecond: [Int]] = [:]
    private(set) var unread: [String: [Int]] = [:]
    /// Of those only that can have come after a missing photo, or beside it.
    private(set) var new: [String: [Int]] = [:]
    private(set) var takenAt: [String: [Int]] = [:]
    private(set) var at: [PhotoPath: Int] = [:]

    init(_ items: [MainFile], _ known: KnownFiles, _ comings: Comings) {
        files.reserveCapacity(items.count)
        for item in items {
            guard let file = known[item.photo] else { continue }
            let (name, taken, isUnread) = (item.photo.filename, file.known.stated, known.isToBeRead(item.photo))
            if let taken { alike[.init(name: name, second: taken.second), default: []].append(files.count) }
            if isUnread { unread[name, default: []].append(files.count) }
            if comings.isNew(item.photo) || comings.keptFiles.contains(item.photo) {
                at[item.photo] = files.count
                new[name, default: []].append(files.count)
                if let taken { takenAt[taken.second, default: []].append(files.count) }
            }
            files.append(File(place: item.photo, stamp: file.stamp, isUnread: isUnread, taken: taken))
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
            let names = which.stated.filenames(of: photo)
            let taken = there.map { files[$0]?.known.stated } ?? listed?.taken
            // Lines 1 and 2.
            var alike =
                taken.map { taken in
                    names.flatMap { mains.alike[.init(name: $0, second: taken.second)] ?? [] }
                } ?? []
            let unread = names.flatMap { mains.unread[$0] ?? [] }
            if !unread.isEmpty, tags(of: photo, at: there).contains(where: restricted.covers) { alike += unread }
            var found: [Int: Link] = [:]
            for main in alike where mains.files[main].place != there { found[main] = Link(photo: photo) }
            // Lines 3 and 4.
            if there == nil, let listed, listed.isGone {
                let named = names.flatMap { mains.new[$0] ?? [] }
                let same = taken.flatMap { mains.takenAt[$0.second] } ?? []
                let kept = comings.filesKept(of: listed).compactMap { mains.at[$0] }
                for main in Set(named + same + kept) {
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
        return (mains.new[name] ?? []).map { mains.files[$0] }.contains { file in
            file.taken == taken && comings.came(file.place) >= listed.went
                && which.stated.fileAt[file.place].map { which.photo[$0] == nil } == true
                && !comings.cameAfter(file.place, file.stamp, listed)
        }
    }
}
