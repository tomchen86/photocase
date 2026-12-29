// The photo list of a library (`docs/specs/photo-list/spec.md`).

/// Everything in a library, as the last refresh found it.
public struct PhotoList: Equatable, Sendable {
    /// The items, each once.
    public var items: [PhotoItem]
    /// The paths of the folders that are sets (PHOTOLIST-46.1).
    public var sets: Set<String> = []

    public init(items: [PhotoItem] = [], sets: Set<String> = []) {
        self.items = items
        self.sets = sets
    }

    /// The items at the top of the library, in no folder.
    public var unfiled: [PhotoItem] { items.filter { $0.photo.folder.isEmpty } }

    /// The items without tags, by the main file's record. One whose record is not known is not among them.
    public var untagged: [PhotoItem] { items.filter(\.isUntagged) }

    /// The library's folder, with the folders that hold items inside it.
    public var folders: FolderCount {
        let own = Dictionary(grouping: items, by: \.photo.folder).mapValues(\.count)
        var inside: [String: Set<String>] = [:]
        for folder in own.keys {
            var path = folder
            // Up to a folder that is in the tree already.
            while !path.isEmpty {
                let parent = PhotoPath(path).folder
                guard inside[parent, default: []].insert(path).inserted else { break }
                path = parent
            }
        }
        func count(_ path: String) -> FolderCount {
            let folders = (inside[path] ?? []).inOrder.map(count)
            let own = own[path] ?? 0
            return FolderCount(
                path: path, own: own, total: folders.reduce(own) { $0 + $1.total }, folders: folders)
        }
        return count("")
    }
}

/// A folder of a library, with how many items it holds.
public struct FolderCount: Equatable, Sendable {
    /// The path from the library's folder. Empty for the library's folder.
    public var path: String
    /// The number of items in the folder itself.
    public var own: Int
    /// The number of items in the folder and in every folder inside it.
    public var total: Int
    /// The folders in this one that hold an item at any depth.
    public var folders: [FolderCount]

    public init(path: String, own: Int, total: Int, folders: [FolderCount]) {
        self.path = path
        self.own = own
        self.total = total
        self.folders = folders
    }
}

/// One photo or video, with the files that belong to it. Two items are equal when they say the same. The thumbnail is
/// not a part of that: ask for it again after each refresh.
public struct PhotoItem: Equatable, Sendable {
    /// The main file: the one that is shown, and whose record is the item's.
    public var photo: PhotoPath
    /// The names of all files of the item, the main file's among them. They are in the main file's folder.
    public var files: [String]
    public var kind: PhotoKind
    /// The main file's format, such as `jpg`.
    public var format: String
    /// The main file's size in bytes.
    public var size: Int
    /// Whether the main file was read, and if not, why.
    public var contents: ItemContents
    /// When the photo was taken, or nil while the main file is pending.
    public var taken: DateTaken?
    /// The width in pixels as the photo is shown, or nil where it could not be read.
    public var width: Int?
    /// The height in pixels as the photo is shown, or nil where it could not be read.
    public var height: Int?
    /// How long a video is, in seconds, or nil.
    public var duration: Double?
    /// The maker and the model of the camera, or nil.
    public var camera: String?
    /// Where the photo was taken, or nil.
    public var place: Coordinates?
    /// Whether the system of this device plays a video. Nil for a photo, and while the main file is pending.
    public var playback: Playback?
    /// What the main file's record holds.
    public var record: ItemRecord
    /// The tags that the records of the item's other files have and the main file's record does not, each once.
    public var otherTags: [TagPath]
    /// Which of the item's other files has which tags, by its name. Also those that the main file's record has, but no file
    /// without a tag.
    public var tagsOfOthers: [String: [TagPath]]
    /// The photos that the item looks like, with their tags, each tag with the first of them. Also those that the item has
    /// itself, so that this stays right when only its own record changes.
    public var lookAlikes: [LookAlike]
    /// Which state of the main file all this is about.
    var state = FileState()

    /// Makes an item for a test or a preview. Only an item that the core gives has a thumbnail.
    public init(
        photo: PhotoPath,
        files: [String],
        kind: PhotoKind,
        format: String,
        size: Int,
        contents: ItemContents,
        taken: DateTaken? = nil,
        width: Int? = nil,
        height: Int? = nil,
        duration: Double? = nil,
        camera: String? = nil,
        place: Coordinates? = nil,
        playback: Playback? = nil,
        record: ItemRecord = .none,
        otherTags: [TagPath] = [],
        tagsOfOthers: [String: [TagPath]] = [:],
        lookAlikes: [LookAlike] = []
    ) {
        self.photo = photo
        self.files = files
        self.kind = kind
        self.format = format
        self.size = size
        self.contents = contents
        self.taken = taken
        self.width = width
        self.height = height
        self.duration = duration
        self.camera = camera
        self.place = place
        self.playback = playback
        self.record = record
        self.otherTags = otherTags
        self.tagsOfOthers = tagsOfOthers
        self.lookAlikes = lookAlikes
    }

    static func tagsOfOthers(_ files: [String], _ tags: (String) -> [TagPath]?) -> [String: [TagPath]] {
        files.reduce(into: [:]) { all, name in
            if let tags = tags(name), !tags.isEmpty { all[name] = tags }
        }
    }

    /// This item, of which the main file was not read yet, with what `read` says of the photo. Its record stays, which can be
    /// a newer one. Where `read` has another main file of the same item, that one is the main file.
    package func asRead(in read: PhotoItem) -> PhotoItem {
        if photo != read.photo {
            var item = read
            item.otherTags = (read.otherTags + record.values.tags + otherTags).distinct.without(read.record.values.tags)
            return item
        }
        var item = self
        (item.kind, item.contents, item.taken) = (read.kind, read.contents, read.taken)
        (item.width, item.height, item.duration) = (read.width, read.height, read.duration)
        (item.camera, item.place, item.playback) = (read.camera, read.place, read.playback)
        return item
    }

    /// Whether the main file's record has no tags. Not where the record is not known.
    var isUntagged: Bool {
        switch record {
        case .none: true
        case .values(let values): values.tags.isEmpty
        case .unreadable: false
        }
    }
}

/// A photo that an item looks like: one of its files has the size and the time that the library states for this photo, which is
/// none of them (PHOTOLIST-39.2).
public struct LookAlike: Equatable, Sendable {
    /// Where the photo is, or was last.
    public var photo: PhotoPath
    public var tags: [TagPath]
    /// Whether the item looks like it only because it could be that photo after another program changed it (PHOTOLIST-41.1).
    /// Two are equal without this and the next one, which only say how a person is asked about it (VIEWER-30.1).
    package var isOnlyByAnEdit = false
    /// Whether the photo is missing, and its record waits.
    package var isMissing = false

    public init(photo: PhotoPath, tags: [TagPath]) {
        self.photo = photo
        self.tags = tags
    }

    public static func == (one: LookAlike, other: LookAlike) -> Bool {
        one.photo == other.photo && one.tags == other.tags
    }
}

/// Tells an item's thumbnail, and which items look like each other, and says nothing about the item.
struct FileState: Equatable, Sendable {
    /// Nil in an item that is not the core's.
    var stamp: FileStamp?
    /// Those of the item's other photos and videos.
    var others: [FileStamp] = []
    /// What the library states for the photo of the main file besides, and another file has.
    var stated: [FileStamp] = []
    /// The main files of other items that could be the photo of this one after another program changed it (PHOTOLIST-41.1).
    var editions: [PhotoPath] = []

    static func == (_: FileState, _: FileState) -> Bool { true }
}

extension Library {
    /// Whether the main file of an item of an older list is the same file still, now that `item` has a file at its path. Looks
    /// at the file only where that is not the main one of `item`, as can be with several videos.
    package func has(_ old: PhotoItem, stillIn item: PhotoItem) -> Bool {
        let place = folder.appendingPathComponent(old.photo.path)
        let now = item.photo == old.photo ? item.state.stamp : FileStamp(of: place)
        guard let now, let before = old.state.stamp else { return false }
        return now.isSame(as: before)
    }
}

public enum PhotoKind: String, Sendable, CaseIterable {
    case photo, animated, video, raw
}

/// Whether an item's main file was read, and if not, why.
public enum ItemContents: Equatable, Sendable {
    /// This device or another one read the file.
    case read
    /// The file is in a cloud drive and not downloaded, or it is here and cannot be read at the moment, as for want of
    /// the right to read it. Each refresh tries again.
    case pending
    /// No device read the file, and the system of this one cannot open files of its format, downloaded or not.
    case unsupportedFormat
    /// The system opens files of this format, and not this one.
    case damaged
}

/// Whether the system of this device plays a video.
public enum Playback: Equatable, Sendable {
    case plays
    /// The system cannot open files of this format.
    case unsupportedFormat
    /// The system opens the file and cannot decode the video in it. `codec` is the four characters that the file
    /// names it by, such as `vp09`.
    case unsupportedCodec(String)
    /// The system opens files of this format, and not this one.
    case damaged
}

/// What an item's record holds.
public enum ItemRecord: Equatable, Sendable {
    /// The photo has no record.
    case none
    case values(RecordValues)
    /// Nobody knows what is recorded: the folder's tag file or an `.xmp` file cannot be read, or the record that a photo
    /// had is not there any more.
    case unreadable
}

/// When a photo was taken, and what says so.
public struct DateTaken: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// The date is written in the photo or the video.
        case photo
        /// The date is the file's modification time.
        case file
    }

    public var time: LocalTime
    public var source: Source

    public init(time: LocalTime, source: Source) {
        self.time = time
        self.source = source
    }
}

/// A day and a time as a clock on the wall shows them, without a time zone.
public struct LocalTime: Hashable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int
    public var hour: Int
    public var minute: Int
    public var second: Int

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
        self.second = second
    }
}

/// A place on the earth, in degrees. South and west are negative.
public struct Coordinates: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// How far a refresh is, or a save that changes records.
public struct RefreshProgress: Equatable, Sendable {
    /// How many items, or records, are done.
    public var done: Int
    /// How many there are.
    public var total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }
}

/// What a refresh gives.
public struct RefreshReport: Equatable, Sendable {
    public var list: PhotoList
    /// What bringing the library up to date could not settle.
    public var upToDate: UpToDateReport

    public init(list: PhotoList, upToDate: UpToDateReport) {
        self.list = list
        self.upToDate = upToDate
    }
}

/// One refresh that watching a library made: the library as its files hold it then, and what the refresh gave.
public struct WatchedRefresh: Sendable {
    public var library: Library
    public var report: RefreshReport

    public init(library: Library, report: RefreshReport) {
        self.library = library
        self.report = report
    }
}

/// What the first refresh of a library gives before it ends (PHOTOLIST-42.1).
public enum EarlyPhotos: Sendable {
    /// The library before it is brought up to date, with a list of all items, none of which has been read, and the records
    /// that the tag files have. It comes before all others, and once more where the refresh starts over.
    case begun(WatchedRefresh)
    /// The library as it was brought up to date, with a list of all items and their records. Those that were given before are
    /// read in it.
    case found(WatchedRefresh)
    /// An item that has been read since. After `found` it is as the list at the end will have it, and before, all but its
    /// record is. Of several videos that are one item, another one can be the main file than in the list that was given;
    /// its `files` are the same.
    case read(PhotoItem)
}
