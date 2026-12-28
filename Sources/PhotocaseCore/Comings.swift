import Foundation

/// When each file came, and when each photo went, as two photo lists say together: the one that the core goes by, and the
/// one that the last refresh on this device gave. These are the points of the Purpose of `docs/specs/photo-list/spec.md`,
/// in its words, and nothing else: step 9 (`WhichFile`) and the look-alikes (PHOTOLIST-41.1) ask here what came after what.
///
/// All times are in milliseconds since 1970: two refreshes can begin within one second.
struct Comings {
    /// How a file came with regard to a photo that is missing.
    enum Coming { case after, beside }

    /// What tells a photo from others in a list.
    struct Name {
        /// The photo's identifier, or the place of its record where it has none.
        let text: String
        let identifier: PhotoIdentifier?
        /// Where its record is, if that states no identifier.
        let place: PhotoPath?
    }

    /// What the lists say of a photo.
    struct Photo {
        fileprivate struct Listed {
            /// "By its file or as a missing one." Nil where the list has its file.
            var went: Int?
            var kept: StoredPhotoList.Gone?
            /// Its file in the list.
            var file: StoredPhotoList.PlacedFile?
        }

        /// Nil for a list that does not know the photo.
        fileprivate var listed: [Listed?] = []
        /// When it was taken, where its file stated it.
        fileprivate(set) var taken: FileKnowledge.StatedTime?
        fileprivate(set) var came: Int
        fileprivate(set) var went: Int
        /// When the last list that still had the photo did not find it any more.
        fileprivate(set) var missed: Int?
        /// False where its folder lists nothing for now: the list keeps what is known of its file (PHOTOLIST-36.1).
        fileprivate(set) var isGone = true
        /// Whether a list says that it cannot be told any more which file the photo is.
        var isInDoubt: Bool { listed.contains { $0?.kept?.isInDoubt == true } }
    }

    /// A file of a list, by the numbers of its folder and its own.
    private struct Index {
        let folder: Int
        let file: Int
    }

    /// One of the two lists, beside the files that are here now.
    private struct List {
        /// When the files came for which it states no other time.
        let came: Int
        let folders: [StoredPhotoList.Folder]
        let gone: [String: StoredPhotoList.Gone]
        /// Its files that are not here as they were, by their places.
        var left: [PhotoPath: Index] = [:]
        /// Its files that state an identifier.
        var named: [String: Index] = [:]
        /// The files here that it has, and for which it states another time, and those that it does not have.
        var times: [PhotoPath: Int] = [:]
        var lacks: Set<PhotoPath> = []

        subscript(index: Index) -> StoredPhotoList.File { folders[index.folder].files[index.file] }

        func place(_ index: Index) -> PhotoPath {
            PhotoPath(folder: folders[index.folder].path, filename: self[index].name)
        }

        func came(_ index: Index) -> Int { self[index].came ?? came }

        /// When a file that is here came, or nil where the list does not have it.
        func came(_ file: PhotoPath) -> Int? { lacks.contains(file) ? nil : times[file] ?? came }

        /// The photo's file. One that states no identifier here is at the place in it, with its size and its time.
        func file(of name: Name) -> Index? {
            if let index = named[name.text] { return index }
            if let identifier = name.identifier, identifier.number == 1, let index = left[identifier.place],
                self[index].photo == nil, self[index].stamp == identifier.stamp
            {
                return index
            }
            return name.place.flatMap { left[$0] }.flatMap { self[$0].photo == nil ? $0 : nil }
        }
    }

    static let day = 86_400_000

    /// When this refresh began.
    let now: Int
    private let files: [String: [String: FileStamp]]
    private let isUnlisted: (String) -> Bool
    private var lists: [List]
    /// Where photos and videos have the sizes and times now that the lists have at places which no longer do. What exiftool
    /// leaves of a photo beside it is none by its name: the photo was changed in its place (ADR-0014).
    private var places: [FileStamp: [PhotoPath]] = [:]
    /// The files of the lists that are gone, by their names, and those in folders that list nothing for now.
    private var gone: [String: [(list: Int, index: Index)]] = [:]
    /// The files that a list keeps as ones that came after a photo or beside it, where they are now.
    private(set) var keptFiles: Set<PhotoPath> = []

    /// - Parameter files: Those that are here now, by folder and name.
    init(
        after last: StoredPhotoList?, and own: StoredPhotoList?, files: [String: [String: FileStamp]],
        isUnlisted: @escaping (String) -> Bool, at time: Date
    ) {
        now = Int(time.timeIntervalSince1970 * 1000)
        (self.files, self.isUnlisted) = (files, isUnlisted)
        var new: [[PhotoPath: FileStamp]] = []
        lists = []
        for list in [last, own].compactMap(\.self) {
            let (list, others) = Self.compare(list, files, now: now)
            lists.append(list)
            new.append(others)
        }
        let kept = lists.flatMap { $0.gone.values.flatMap { ($0.after ?? []) + ($0.beside ?? []) } }
        findPlaces(of: Set(lists.flatMap { list in list.left.values.map { list[$0].stamp } } + kept.map(\.stamp)))
        for (number, new) in new.enumerated() where !new.isEmpty { findTimes(of: new, in: number) }
        keptFiles = Set(kept.flatMap(filesNow).map(\.place))
        for (number, list) in lists.enumerated() {
            for (place, index) in list.left
            where places[list[index].stamp] == nil && files[place.folder]?[place.filename] == nil {
                gone[place.filename, default: []].append((number, index))
            }
        }
    }

    // MARK: - The files

    /// "A file is one that a list has […] when it has the size and the modification time of that one, at its place": the
    /// others that are here are for `findTimes`.
    private static func compare(_ stored: StoredPhotoList, _ files: [String: [String: FileStamp]], now: Int)
        -> (list: List, others: [PhotoPath: FileStamp])
    {
        // "Where none states one, as in the first refresh with a list of an app without this rule, it is when this refresh
        // began." But what such a list has was there before what is new now, and before a photo went that is gone now.
        var list = List(
            came: stored.came ?? now - 1, folders: stored.allFolders,
            gone: Dictionary((stored.gone ?? []).map { ($0.photo, $0) }, uniquingKeysWith: { one, _ in one }))
        var others: [PhotoPath: FileStamp] = [:]
        var known = Set<String>()
        for (number, folder) in list.folders.enumerated() {
            let here = files[folder.path] ?? [:]
            known.insert(folder.path)
            var same = 0
            for (index, file) in folder.files.enumerated() {
                let index = Index(folder: number, file: index)
                if let photo = file.photo { list.named[photo] = index }
                if here[file.name] == file.stamp {
                    same += 1
                    if let came = file.came { list.times[PhotoPath(folder: folder.path, filename: file.name)] = came }
                } else {
                    list.left[PhotoPath(folder: folder.path, filename: file.name)] = index
                }
            }
            if same == here.count { continue }
            let listed = Dictionary(uniqueKeysWithValues: folder.files.map { ($0.name, $0.stamp) })
            for (name, stamp) in here where listed[name] != stamp {
                others[PhotoPath(folder: folder.path, filename: name)] = stamp
            }
        }
        for (folder, here) in files where !known.contains(folder) {
            for (name, stamp) in here { others[PhotoPath(folder: folder, filename: name)] = stamp }
        }
        return (list, others)
    }

    private mutating func findPlaces(of stamps: Set<FileStamp>) {
        if stamps.isEmpty { return }
        for (folder, here) in files {
            for (name, stamp) in here where stamps.contains(stamp) {
                let place = PhotoPath(folder: folder, filename: name)
                if place.isNamedAsPhoto { places[stamp, default: []].append(place) }
            }
        }
    }

    /// "[…] or elsewhere. It is so too when it is at the place of that one while no photo or video has this size and this time any
    /// more: another program has changed it […]."
    private mutating func findTimes(of new: [PhotoPath: FileStamp], in number: Int) {
        let (list, stamps) = (lists[number], Set(new.values))
        var times: [FileStamp: Int] = [:]
        for folder in list.folders {
            for file in folder.files where stamps.contains(file.stamp) {
                let came = file.came ?? list.came
                times[file.stamp] = min(came, times[file.stamp] ?? came)
            }
        }
        for (file, stamp) in new {
            let changed = list.left[file].flatMap { places[list[$0].stamp] == nil ? list.came($0) : nil }
            if let came = times[stamp] ?? changed {
                if came != list.came { lists[number].times[file] = came }
            } else {
                lists[number].lacks.insert(file)
            }
        }
    }

    /// When the files came for which the new list states no other time.
    var came: Int { lists.map(\.came).min() ?? now }

    /// How the new list states when a file came.
    func stated(_ time: Int?) -> Int? { time == came ? nil : time }

    /// "A file came when the first refresh began that found it. […] Where the lists state different times, the earlier one
    /// counts."
    func came(_ file: PhotoPath) -> Int {
        var first: Int?
        for list in lists {
            guard let came = list.came(file) else { continue }
            first = min(came, first ?? came)
        }
        return first ?? now
    }

    /// The same of a file in a folder that lists nothing for now.
    func came(_ file: StoredPhotoList.File, unlistedAt place: PhotoPath) -> Int {
        lists.compactMap { list in list.left[place].flatMap { list[$0].stamp == file.stamp ? list.came($0) : nil } }
            .min()
            ?? came
    }

    /// Whether a file can have come after a photo that one of the lists knows, or beside it.
    func isNew(_ file: PhotoPath) -> Bool { lists.contains { $0.lacks.contains(file) || $0.times[file] != nil } }

    /// The files that are here now for one that a list keeps, or that one where there are none.
    private func filesNow(_ kept: StoredPhotoList.PlacedFile) -> [StoredPhotoList.PlacedFile] {
        if let places = places[kept.stamp] { return places.map { .init($0, kept.stamp) } }
        let place = kept.place
        return [.init(place, files[place.folder]?[place.filename] ?? kept.stamp)]
    }

    /// Where the files are that a list keeps as ones that came after a photo or beside it.
    func filesKept(of photo: Photo) -> [PhotoPath] {
        photo.listed.compactMap { $0?.kept }.flatMap { ($0.after ?? []) + ($0.beside ?? []) }.flatMap(filesNow).map(
            \.place)
    }

    private func isHere(_ file: StoredPhotoList.PlacedFile) -> Bool {
        files[file.place.folder]?[file.place.filename] == file.stamp
    }

    // MARK: - The photos

    /// Nil where "neither list knows the photo, by its file or as a missing one".
    func photo(_ name: Name) -> Photo? {
        var photo = Photo(came: now, went: now)
        var wents: [Int] = []
        for list in lists {
            let (index, kept) = (list.file(of: name), list.gone[name.text])
            guard index != nil || kept != nil else {
                photo.listed.append(nil)
                continue
            }
            let went = index == nil ? kept?.went : nil
            if let went { wents.append(went) }
            photo.listed.append(
                Photo.Listed(went: went, kept: kept, file: index.map { .init(list.place($0), list[$0].stamp) }))
            if let index {
                photo.missed = now
                if isUnlisted(list.folders[index.folder].path) { photo.isGone = false }
            } else if let missed = kept?.missed ?? kept?.went {
                photo.missed = max(missed, photo.missed ?? missed)
            }
            let came = [index.map(list.came), kept.map { $0.came ?? list.came }].compactMap(\.self)
            photo.came = min(photo.came, came.min() ?? now)
            for taken in [index.flatMap { list[$0].known?.stated }, kept?.stated].compactMap(\.self)
            where photo.taken?.isOfTIFF != false {
                if photo.taken == nil || !taken.isOfTIFF { photo.taken = taken }
            }
        }
        guard photo.listed.contains(where: { $0 != nil }) else { return nil }
        photo.went = wents.min() ?? now
        return photo
    }

    /// Whether a list keeps anything of a photo.
    func keeps(_ name: Name) -> Bool { lists.contains { $0.gone[name.text] != nil } }

    /// Whether a file came after a missing photo, as step 9 asks. A list can also say that the file is this photo, while no tag
    /// file does: the drive could not bring the one that would (RECORDS-43.2).
    func cameAfter(_ file: PhotoPath, _ stamp: FileStamp, _ photo: Photo) -> Bool {
        coming(of: file, stamp, to: photo)?.coming == .after
            || photo.listed.contains { $0?.file?.stamp == stamp }
    }

    /// How a file came that "came around the time when that photo went", or that a list keeps so. Nil for any other.
    func cameAround(_ file: PhotoPath, _ stamp: FileStamp, _ photo: Photo) -> (coming: Coming, isKept: Bool)? {
        guard photo.isGone, let found = coming(of: file, stamp, to: photo) else { return nil }
        let came = came(file)
        // The last of these is "where one of the two lists still has that photo and neither has the file", also later.
        return found.isKept || came <= photo.went + Self.day || came == photo.missed ? found : nil
    }

    private func coming(of file: PhotoPath, _ stamp: FileStamp, to photo: Photo) -> (coming: Coming, isKept: Bool)? {
        /// "What a list keeps as a file that came after a photo, or beside it, stays that."
        func isAmong(_ kept: [StoredPhotoList.PlacedFile]?) -> Bool {
            kept?.contains { $0.stamp == stamp || places[$0.stamp] == nil && $0.place == file } ?? false
        }
        let kept = photo.listed.map { list -> Coming? in
            isAmong(list?.kept?.after) ? .after : isAmong(list?.kept?.beside) ? .beside : nil
        }
        let times = lists.map { $0.came(file) }
        if kept.contains(where: { $0 != nil }) {
            // "It came neither after it nor beside it only where the other list knows the photo too, does not keep the file
            // so, and says that it was there for more than a day before the photo went."
            let isDenied = photo.listed.indices.contains { list in
                photo.listed[list] != nil && kept[list] == nil && times[list].map { $0 < photo.went - Self.day } == true
            }
            return isDenied ? nil : (kept.contains(.after) ? .after : .beside, true)
        }
        // "[…] at least one of the two lists knows the photo […], and each that does either does not have the file, or states
        // both that the photo went and that the file came then or later."
        let isAfter = zip(photo.listed, times).allSatisfy { list, came in
            guard let list, let came else { return true }
            return list.went.map { came >= $0 } ?? false
        }
        if isAfter { return (.after, false) }
        // "Else it came beside that photo when it came later than the photo itself, and at most a day before the photo went."
        let came = came(file)
        return came > photo.came && came >= photo.went - Self.day ? (.beside, false) : nil
    }

    /// Whether a file of a list is gone that has this filename and stated this second, and is not the photo's. `isFound` says
    /// of one that it is a photo which is elsewhere now. One in a folder that lists nothing for now counts too, but not where
    /// `forGood`: the list keeps that one.
    func isAnotherGone(
        named name: String, takenAt second: String, besides photo: Photo, forGood: Bool = false,
        isFound: (PhotoPath, StoredPhotoList.File) -> Bool
    ) -> Bool {
        gone[name]?.contains { list, index in
            let (place, file) = (lists[list].place(index), lists[list][index])
            return file.known?.stated?.second == second && !(forGood && isUnlisted(place.folder))
                && !photo.listed.contains { $0?.file == .init(place, file.stamp) } && !isFound(place, file)
        } ?? false
    }

    /// What the new list keeps of a photo: `after` and `beside` are the files of lines 3 and 4, and the ones here that a list
    /// keeps so. "Also those that are not there on this device."
    func kept(
        _ name: Name, _ photo: Photo, isMissing: Bool, after: [StoredPhotoList.PlacedFile],
        beside: [StoredPhotoList.PlacedFile], isInDoubt: Bool
    ) -> StoredPhotoList.Gone {
        var (after, beside) = (Set(after), Set(beside))
        for kept in photo.listed.compactMap({ $0?.kept }) {
            for (coming, kept) in [(Coming.after, kept.after ?? []), (.beside, kept.beside ?? [])] {
                for file in kept.flatMap(filesNow) {
                    let now =
                        isMissing && isHere(file) ? self.coming(of: file.place, file.stamp, to: photo)?.coming : coming
                    if now == .after { after.insert(file) } else if now == .beside { beside.insert(file) }
                }
            }
        }
        beside.subtract(after)
        func inOrder(_ files: Set<StoredPhotoList.PlacedFile>) -> [StoredPhotoList.PlacedFile]? {
            files.isEmpty ? nil : files.inOrder { "\($0.path)\n\($0.stamp)" }
        }
        return StoredPhotoList.Gone(
            photo: name.text, taken: photo.taken?.second, takenIsOfTIFF: photo.taken?.isOfTIFF == true ? true : nil,
            came: stated(photo.came), went: isMissing ? photo.went : nil,
            missed: isMissing && photo.missed != photo.went ? photo.missed : nil, after: inOrder(after),
            beside: inOrder(beside), isInDoubt: isMissing && isInDoubt ? true : nil)
    }
}
