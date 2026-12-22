/// The files of a library as its folders list them now, each with what the last refresh knew of it.
struct KnownFiles {
    struct File: Sendable {
        let stamp: FileStamp
        var known = FileKnowledge()
        /// Whether the last refresh found the file at this path as it is now.
        fileprivate(set) var isUnchanged = false
        /// Where the last refresh found the file, when that was at another path. More than one where all are the same.
        fileprivate(set) var origins: [Origin] = []
    }

    struct Origin: Sendable {
        var photo: PhotoPath
        /// Whether the file is no longer there.
        var isGone: Bool
        /// Whether another file comes from there too.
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

    init(_ listing: [String: [String: FileStamp]], last: StoredPhotoList?, thumbnails: Thumbnails) {
        self.init(listing)
        guard let last else { return }
        var lastFiles: [PhotoPath: StoredPhotoList.File] = [:]
        for folder in last.folders {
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
        let looks = Dictionary(grouping: lastFiles.keys) { photo in
            lastFiles[photo].map { Look(name: photo.filename, stamp: $0.stamp) }
        }
        var claims: [PhotoPath: Int] = [:]
        for photo in others {
            guard let stamp = self[photo]?.stamp, let found = looks[Look(name: photo.filename, stamp: stamp)],
                let first = found.first, let known = lastFiles[first],
                found.dropFirst().allSatisfy({
                    lastFiles[$0]?.known == known.known && thumbnails.areSame(first, $0, stamp)
                })
            else { continue }
            self[photo]?.known = known.known ?? FileKnowledge()
            let origins = found.map { Origin(photo: $0, isGone: self[$0]?.stamp != stamp) }
            self[photo]?.origins = origins.filter(\.isGone) + origins.filter { !$0.isGone }
            for origin in found { claims[origin, default: 0] += 1 }
        }
        for photo in others {
            guard var file = self[photo], !file.origins.isEmpty else { continue }
            for index in file.origins.indices {
                file.origins[index].isShared = claims[file.origins[index].photo, default: 0] > 1
            }
            self[photo] = file
        }
    }

    /// The main file that the last list names for an item, unless one of its files came, went, or changed since.
    func lastMain(of item: ItemFiles) -> String? {
        guard item.files.allSatisfy({ folders[item.folder]?[$0]?.isUnchanged == true }) else { return nil }
        return item.candidates.first { name in
            lastItems[PhotoPath(folder: item.folder, filename: name)]?.files == item.files
        }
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
