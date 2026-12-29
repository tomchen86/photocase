/// The files of a library as its folders list them now, each with what the last refresh knew of it.
struct KnownFiles {
    struct File: Sendable {
        let stamp: FileStamp
        var known = FileKnowledge()
        /// Whether the last refresh found the file at this path as it is now.
        fileprivate(set) var isUnchanged = false
        /// Where the last refresh found the file, when that was at another path. One of them where it could be several
        /// that are all the same.
        fileprivate(set) var origin: Origin?
    }

    /// Whether nobody has read a main file yet, and this device can.
    func isToBeRead(_ photo: PhotoPath) -> Bool {
        self[photo]?.known.isRead == false && PhotoFormat(filename: photo.filename)?.isSupported == true
    }

    /// Whether a file can be the main one of an item. A refresh reads no other.
    func canBeMain(_ photo: PhotoPath) -> Bool {
        guard photo.isRawOrVideo else { return true }
        let stem = PhotoPath.stem(of: photo.filename)
        let names = (folders[photo.folder] ?? [:]).keys.filter { PhotoPath.stem(of: $0) == stem }
        return ItemFiles.items(in: photo.folder, names: names).contains { $0.candidates.contains(photo.filename) }
    }

    struct Origin: Sendable {
        var photo: PhotoPath
        /// Whether the file is no longer there.
        var isGone: Bool
        /// Whether another file comes from there too, or the file can still be there, in a folder that lists nothing for now.
        var isShared = false
    }

    private(set) var folders: [String: [String: File]]
    private var lastItems: [PhotoPath: StoredPhotoList.Item] = [:]

    subscript(photo: PhotoPath) -> File? {
        get { folders[photo.folder]?[photo.filename] }
        set { folders[photo.folder]?[photo.filename] = newValue }
    }

    /// Files of which nothing is known.
    init(_ listing: [String: [String: FileStamp]]) {
        folders = listing.mapValues { $0.mapValues { File(stamp: $0) } }
    }

    init(
        _ listing: [String: [String: FileStamp]], last: StoredPhotoList?, thumbnails: Thumbnails,
        isUnlisted: (String) -> Bool
    ) {
        self.init(listing)
        guard let last else { return }
        var lastFiles: [PhotoPath: StoredPhotoList.File] = [:]
        for folder in last.allFolders {
            for file in folder.files { lastFiles[PhotoPath(folder: folder.path, filename: file.name)] = file }
            for item in folder.items { lastItems[PhotoPath(folder: folder.path, filename: item.main)] = item }
        }

        var others: [PhotoPath] = []
        for (folder, files) in listing {
            for (name, stamp) in files {
                let photo = PhotoPath(folder: folder, filename: name)
                if let file = lastFiles[photo], file.stamp == stamp {
                    self[photo]?.isUnchanged = true
                    self[photo]?.known = file.known ?? FileKnowledge()
                } else {
                    others.append(photo)
                }
            }
        }
        guard !others.isEmpty else { return }

        // A file that appeared at a path is one that was elsewhere before, where nothing tells them apart. Where that
        // could be several, and they are not the same, a guess could show one photo in the place of another.
        struct Look: Hashable {
            var name: String
            var stamp: FileStamp
        }
        let appeared = Dictionary(grouping: others) { photo in
            self[photo].map { Look(name: photo.filename, stamp: $0.stamp) }
        }
        var places: [Look: [PhotoPath]] = [:]
        for (photo, file) in lastFiles {
            let look = Look(name: photo.filename, stamp: file.stamp)
            if appeared[look] != nil { places[look, default: []].append(photo) }
        }
        // Many files can look the same, such as one cover in each folder, so all of them are looked at together.
        for (look, found) in places {
            let known = found.first.flatMap { lastFiles[$0]?.known }
            guard let photos = appeared[look], found.allSatisfy({ lastFiles[$0]?.known == known }),
                thumbnails.areSame(found, look.stamp)
            else { continue }
            let found = found.inOrder(of: \.folder)
            let gone = found.filter { self[$0]?.stamp != look.stamp }
            let kept = found.first { self[$0]?.stamp == look.stamp }
            // In one order, so that files that moved together come from one folder.
            for (index, photo) in photos.inOrder(of: \.folder).enumerated() {
                self[photo]?.known = known ?? FileKnowledge()
                self[photo]?.origin =
                    if index >= gone.count, let kept {
                        Origin(photo: kept, isGone: false)
                    } else {
                        Origin(
                            photo: gone[index % gone.count], isGone: true,
                            isShared: kept == nil && photos.count > gone.count
                                || isUnlisted(gone[index % gone.count].folder))
                    }
            }
        }
    }

    /// Where the files were that are at another path now.
    var origins: Set<PhotoPath> { Set(folders.values.flatMap { $0.values.compactMap(\.origin?.photo) }) }

    /// The main file that the last list names for an item, unless one of its files came, went, or changed since. An item
    /// whose files were all moved to one folder together is still the same item.
    func lastMain(of item: ItemFiles) -> String? {
        let cameFrom = item.files.map { name -> String? in
            guard let file = folders[item.folder]?[name] else { return nil }
            if file.isUnchanged { return item.folder }
            return file.origin.flatMap { $0.isGone ? $0.photo.folder : nil }
        }
        guard let folder = cameFrom[0], cameFrom.allSatisfy({ $0 == folder }) else { return nil }
        return item.candidates.first { name in
            lastItems[PhotoPath(folder: folder, filename: name)]?.files == item.files
        }
    }
}

extension [ItemFiles] {
    /// Puts those first whose main file, as far as that is known before it is read, was changed last.
    mutating func sortNewestFirst(_ files: KnownFiles) {
        self = map { ($0, files[$0.photo($0.candidates[0])]?.stamp.modified ?? 0) }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}

/// The files that are one item, before it is known which of several videos is the main file.
struct ItemFiles: Sendable {
    var folder: String
    /// The names of all files, in order.
    var files: [String]
    /// The files that can be the main file, in order. More than one only where all are videos: which of them the
    /// system plays decides then.
    var candidates: [String]

    func photo(_ name: String) -> PhotoPath { PhotoPath(folder: folder, filename: name) }

    /// The items of a folder with files of these names.
    static func items(in folder: String, names: some Sequence<String>) -> [ItemFiles] {
        let groups = Dictionary(grouping: names.filter { $0.contains(".") }) { name in
            name[..<(name.lastIndex(of: ".") ?? name.endIndex)]
        }
        return groups.values.flatMap { names -> [ItemFiles] in
            let names = names.inOrder
            func members(_ family: PhotoFormat.Family) -> [String] {
                names.filter { PhotoFormat(filename: $0)?.family == family }
            }
            func rank(_ photo: String) -> Int {
                switch PhotoFormat(filename: photo)?.name {
                case "heic": 0
                case "jpg": 1
                default: 2
                }
            }
            let all = members(.photo)
            let photos = (0...2).flatMap { wanted in all.filter { rank($0) == wanted } }
            if let first = photos.first {
                let others = photos.dropFirst()
                return [ItemFiles(folder: folder, files: names.filter { !others.contains($0) }, candidates: [first])]
                    + others.map { ItemFiles(folder: folder, files: [$0], candidates: [$0]) }
            }
            let candidates = members(.raw).first.map { [$0] } ?? members(.video)
            return candidates.isEmpty ? [] : [ItemFiles(folder: folder, files: names, candidates: candidates)]
        }
    }
}
