import Foundation

// What is recorded for each photo, in the tag file of its folder (`docs/specs/records/spec.md`).

/// A file in a library: the folder it is in and its name.
public struct PhotoPath: Hashable, Sendable {
    /// The folder, as a path from the library's folder with `/` between the names. Empty for the library's folder.
    public var folder: String
    public var filename: String

    public init(folder: String, filename: String) {
        self.folder = folder
        self.filename = filename
    }

    /// Reads a path from the library's folder, such as `旅行/京都/IMG_0001.jpg`.
    public init(_ path: String) {
        if let slash = path.lastIndex(of: "/") {
            folder = slash == path.startIndex ? "/" : String(path[..<slash])
            filename = String(path[path.index(after: slash)...])
        } else {
            folder = ""
            filename = path
        }
    }

    /// The path from the library's folder.
    public var path: String {
        folder.isEmpty ? filename : folder + "/" + filename
    }

    /// The filename up to its last dot, which the files of one item share.
    var stem: String { Self.stem(of: filename) }

    static func stem(of filename: String) -> String {
        String(filename[..<(filename.lastIndex(of: ".") ?? filename.endIndex)])
    }
}

extension PhotoPath: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

/// What a user records for a photo. Empty values mean nothing is recorded.
public struct RecordValues: Equatable, Sendable {
    public var tags: [TagPath]
    public var title: String
    public var description: String
    /// From 0 to 5, where 0 is no rating.
    public var rating: Int
    public var source: String
    /// Whether a person has said that the photo is not restricted, though it looks like one that is (RECORDS-49.1).
    public var isNotRestricted: Bool
    /// Whether a person has given the photo a heart, or has taken it away again. Nil where nobody has done either
    /// (RECORDS-65.1).
    public var favorite: Bool?

    public init(
        tags: [TagPath] = [],
        title: String = "",
        description: String = "",
        rating: Int = 0,
        source: String = "",
        isNotRestricted: Bool = false,
        favorite: Bool? = nil
    ) {
        self.tags = tags
        self.title = title
        self.description = description
        self.rating = rating
        self.source = source
        self.isNotRestricted = isNotRestricted
        self.favorite = favorite
    }

    /// Whether the photo has a heart. To take one away that it does not have changes nothing.
    public var isFavorite: Bool {
        get { favorite == true }
        set { if newValue != isFavorite { favorite = newValue } }
    }

    /// Whether nothing is recorded but a heart, or that one was taken away. The photo counts as one without a record then, as
    /// it does for a version of the app that does not know of hearts (RECORDS-65.1).
    package var isNothingButAHeart: Bool { tags.isEmpty && isSameBesideTags(as: RecordValues()) }
}

/// A photo's record as its folder's tag file holds it.
public struct Record: Equatable, Sendable {
    public var filename: String
    /// The size of the photo's file in bytes when the record was written, or nil where the tag file states none.
    public var size: Int?
    public var values: RecordValues
    /// When the record last changed, or nil where the tag file states no time: before every other time.
    public var changed: Date?

    public init(filename: String, size: Int?, values: RecordValues, changed: Date?) {
        self.filename = filename
        self.size = size
        self.values = values
        self.changed = changed
    }
}

/// A device that changes records: one install of the app or of the tool. Its identifier names the folder of its
/// log, `_photocase/logs/<identifier>`; its name is what a person calls it, written in each line of the log.
public struct Device: Hashable, Sendable {
    /// The identifier the core made for the install: a random UUID in lowercase.
    public let id: String
    /// The name the app or the tool gave, such as `Tom 的 MacBook Air`. Two devices may have the same name.
    public let name: String

}

/// One change that a device's log holds: one line of the log.
public struct LoggedChange: Equatable, Sendable {
    public var id: String
    /// The device whose log holds the change.
    public var device: Device
    public var time: Date
    /// The `id` of the change this one undoes, or nil.
    public var undoes: String?
    public var records: [LoggedRecord]
    /// What the change says about the restricted tags, or nil when it says nothing.
    public var restrictedTags: LoggedRestrictedTags?
    /// The files that a run or its undo moves, item by item, the main file first. Empty for any other change.
    public var moves: [LoggedMove] = []
    /// The folders that the change made sets, or no sets any more (RECORDS-68.1).
    public internal(set) var sets: [LoggedSet] = []
    /// The tags that a save of the tag list, or its undo, put in the place of others in the records.
    var tagChanges: [LoggedTagChange] = []

    /// How many items the change moves, and how many records it gives other values. `left` are the items that a report says
    /// were left, as it names them: they do not count.
    public func counts(without left: [PhotoPath] = []) -> (moved: Int, changed: Int) {
        let mainFiles = movesOfItems.map { moves[$0[0]] }
        let leftThere = mainFiles.filter { left.contains($0.from) }
        // An entry names a photo that moves by its new place.
        let still = Set(left).subtracting(leftThere.map(\.from)).union(leftThere.map(\.to))
        return (mainFiles.count - leftThere.count, records.count { !still.contains($0.photo) })
    }

    /// Which of the moves are those of each item, by their numbers.
    var movesOfItems: [[Int]] {
        moves.indices.reduce(into: []) { items, move in
            if move > 0, moves[move].isOfTheItem(of: moves[move - 1]) {
                items[items.count - 1].append(move)
            } else {
                items.append([move])
            }
        }
    }

    public init(
        id: String,
        device: Device,
        time: Date,
        undoes: String?,
        records: [LoggedRecord],
        restrictedTags: LoggedRestrictedTags? = nil
    ) {
        self.id = id
        self.device = device
        self.time = time
        self.undoes = undoes
        self.records = records
        self.restrictedTags = restrictedTags
    }
}

/// What a logged change did to the restricted tags of the settings.
public struct LoggedRestrictedTags: Equatable, Sendable {
    /// The time the change gave the restricted tags.
    public var changed: Date
    /// The tags that the change restricts, also those that were restricted before, and the other names that stay of a
    /// tag in `removed` (LIBRARY-22.3).
    public var added: [TagPath]
    /// The tags that stopped being restricted.
    public var removed: [TagPath]

    public init(changed: Date, added: [TagPath], removed: [TagPath]) {
        self.changed = changed
        self.added = added
        self.removed = removed
    }
}

/// One tag whose place another took in records.
struct LoggedTagChange: Equatable, Sendable {
    var from: TagPath
    var to: TagPath
}

/// One file that a run or its undo moves, as its line of the log states it: as it was before the first move was made. The
/// move may not have been made.
public struct LoggedMove: Equatable, Sendable {
    public var from: PhotoPath
    public var to: PhotoPath
    /// The size of the file in bytes, or nil where the line, which another program can have written, states none.
    public var size: Int?
    /// When the file was last modified, in whole seconds, or nil in the same way.
    public var modified: Date?
    var stated = StatedIdentifier()
    /// The file's record from before, with every field, or nil where it had none.
    var stored: StoredRecord?

    /// The file's record from before the run, under its old name, or nil where it had none.
    public var record: Record? { stored?.record }

    /// The size and the time that it states of the file, where it states both.
    var stamp: FileStamp? {
        guard let size, let modified else { return nil }
        return FileStamp(size: size, modified: modified.wholeSecond)
    }

    /// Whether this file belongs to the item of the one that its line moves just before it. Such files differ only in what
    /// comes after the last dot of their names, but a photo that shares its name with another one is an item of its own.
    func isOfTheItem(of previous: LoggedMove) -> Bool {
        from.folder == previous.from.folder && from.stem == previous.from.stem
            && to.folder == previous.to.folder && to.stem == previous.to.stem
            && PhotoFormat(filename: from.filename)?.family != .photo
    }

    public init(from: PhotoPath, to: PhotoPath, size: Int?, modified: Date?, record: Record? = nil) {
        self.init(
            from: from, to: to, size: size, modified: modified, stated: StatedIdentifier(),
            record: record.map { StoredRecord($0) })
    }

    init(
        from: PhotoPath, to: PhotoPath, size: Int?, modified: Date?, stated: StatedIdentifier, record: StoredRecord?
    ) {
        self.from = from
        self.to = to
        self.size = size
        self.modified = modified
        self.stated = stated
        stored = record
    }

    public static func == (one: LoggedMove, other: LoggedMove) -> Bool {
        one.from == other.from && one.to == other.to && one.size == other.size && one.modified == other.modified
            && one.record == other.record
    }
}

/// Whose a record, an entry of a log, or a move is, in its own words. It tells the core which photo that is, and says
/// nothing about what was recorded.
struct StatedIdentifier: Equatable, Sendable {
    /// The photo's identifier, or nil where there is none, or a text that is none.
    var photo: String?
    /// How many other files of the library fitted the photo at that moment, or nil where there were none.
    var copies: Int?

    static func == (_: StatedIdentifier, _: StatedIdentifier) -> Bool { true }
}

/// What an entry of a log says of the record beside its values. It tells no two changes apart: what they recorded does.
struct LoggedState: Equatable, Sendable {
    /// The time that the record had until the change, or nil where it had none, or the line does not say.
    var since: Date?
    /// Whether the photo had no record until the change, and whether it has none after it (RECORDS-51.1).
    var hadNone = false
    var hasNone = false
    /// The filename that the photo had before, where the change gives it (RECORDS-54.1).
    var originalFilename: String?
    /// The fields of `after` that the core does not recognize.
    var unrecognized = JSONObject()

    static func == (_: LoggedState, _: LoggedState) -> Bool { true }
}

/// What a logged change did to one record.
public struct LoggedRecord: Equatable, Sendable {
    public var photo: PhotoPath
    /// The size of the photo's file at the time of the change, or nil where the file was missing and its record
    /// stated none.
    public var size: Int?
    /// When the photo's file was last modified, cut to whole seconds, or nil where the file was missing or the log
    /// does not say.
    public var modified: Date?
    /// The time the change gave the record.
    public var changed: Date
    public var before: RecordValues
    public var after: RecordValues
    var stated = StatedIdentifier()
    var state = LoggedState()

    public init(
        photo: PhotoPath, size: Int?, modified: Date? = nil, changed: Date, before: RecordValues, after: RecordValues
    ) {
        self.photo = photo
        self.size = size
        self.modified = modified
        self.changed = changed
        self.before = before
        self.after = after
    }
}

/// What saving a tag list did to the records.
public struct TagListSaveReport: Equatable, Sendable {
    /// The change the device's log now holds, or nil when no record changed.
    public var change: LoggedChange?
    /// The tag files that could not be read, as paths from the library's folder. Their records did not follow.
    public var unreadable: [String]

    public init(change: LoggedChange? = nil, unreadable: [String] = []) {
        self.change = change
        self.unreadable = unreadable
    }
}

/// What an undo did.
public struct UndoReport: Equatable, Sendable {
    /// The undo as the device's log now holds it, or nil when nothing was put back.
    public var undo: LoggedChange?
    /// The photos that were left as they are: they or their records changed again, they are no longer there, or, where a
    /// run had moved them, they cannot go back.
    public var left: [PhotoPath]
    /// The folders of which something else was said since, by their paths in the change (RECORDS-70.1).
    public var leftFolders: [String]

    public init(undo: LoggedChange? = nil, left: [PhotoPath] = [], leftFolders: [String] = []) {
        self.undo = undo
        self.left = left
        self.leftFolders = leftFolders
    }
}

/// What bringing a library up to date found that it could not settle.
public struct UpToDateReport: Equatable, Sendable {
    /// The files that could not be read, or that have an other version that could not be read, as paths from the
    /// library's folder, each once. Among them are the folder of the templates, and a template that is not downloaded.
    public var unreadable: [String]
    /// The names in the tag list that an other version of it collides with, each once. Such a version was not
    /// added and is kept until the user renames what collides.
    public var tagListCollisions: [TagListItem]
    /// The records whose file is missing and that stayed where they are because more than one file could take
    /// them, a file could take more than one of them, or the only file that could take them has a first record.
    public var notMoved: [RecordWithoutFile]

    public init(
        unreadable: [String] = [],
        tagListCollisions: [TagListItem] = [],
        notMoved: [RecordWithoutFile] = []
    ) {
        self.unreadable = unreadable
        self.tagListCollisions = tagListCollisions
        self.notMoved = notMoved
    }

    /// Takes the tags of the records that wait from the tag files that a photo list is made of, by folder.
    mutating func takeTags(from files: [String: TagFile]) {
        for index in notMoved.indices {
            let place = notMoved[index].record
            notMoved[index].tags = files[place.folder]?[place.filename]?.record.values.tags
        }
    }
}

/// A record whose file is missing, with the files that could take it.
public struct RecordWithoutFile: Equatable, Sendable {
    /// Where the record is: its folder and the filename it states.
    public var record: PhotoPath
    public var couldTake: [PhotoPath]
    /// The tags that the record has for the photo list that comes with this report. Nil without a list, and where the tag
    /// file could not be read or no longer has the record.
    package var tags: [TagPath]?

    public init(record: PhotoPath, couldTake: [PhotoPath]) {
        self.record = record
        self.couldTake = couldTake
    }
}

/// Why the core refused to change or undo records. A tag file that cannot be read is `LibraryError.unreadable`.
public enum RecordsError: Error, Equatable, Sendable {
    /// A device's name cannot be empty or only white space.
    case invalidDeviceName(String)
    /// The library was opened without a device, so it has no log to write a change to.
    case noDevice
    /// The path names nothing that can have a record: no file is there, or it is a folder, one of the library's
    /// own files, an `.xmp` file, a file whose name starts with `.` or that is inside such a folder, or outside the
    /// library.
    case notAPhoto(PhotoPath)
    /// A rating is from 0 to 5.
    case invalidRating(Int)
    /// A tag's path has a name that is empty or only white space.
    case invalidTag(TagPath)
    /// No photo can have had this name: it is empty, or the path of a file in a folder, or the like.
    case invalidFilename(String)
    /// No log holds a change with this `id`.
    case noLoggedChange(id: String)
    /// No folder of the library that has a photo of its own is at this path, or it is the library's own.
    case cannotBeASet(folder: String)
}

/// What the core asks the cloud drive that a library is in. `Library.open` asks the system unless it is given
/// another, which is how the tests stand in for iCloud Drive and Google Drive.
public protocol CloudDrive: Sendable {
    /// Whether the file's contents are on this device. A file outside a cloud drive is.
    func isDownloaded(_ file: URL) -> Bool
    /// The same of many files at once.
    func areDownloaded(_ files: [URL]) -> [Bool]
    /// The other versions the drive keeps of a file, such as iCloud Drive's unresolved conflict versions, in the
    /// drive's order.
    func otherVersions(of file: URL) throws -> [FileVersion]
    /// Removes other versions of a file, once what they held is in the file.
    func remove(_ versions: [FileVersion], of file: URL) throws
    /// Asks the drive to download a file, and does not wait for it.
    func download(_ file: URL) throws
}

extension CloudDrive {
    public func areDownloaded(_ files: [URL]) -> [Bool] { files.map(isDownloaded) }
}

/// One of the other versions a cloud drive keeps of a file.
public struct FileVersion: Hashable, Sendable {
    /// What the drive calls the version, so it can be removed.
    public var id: String
    public var contents: Data
    // Only unarchive data produced here by the system drive, never a caller-supplied public id.
    var systemArchive: Data?

    public init(id: String, contents: Data) {
        self.id = id
        self.contents = contents
    }
}
