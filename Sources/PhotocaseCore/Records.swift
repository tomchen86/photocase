import Foundation

// What is recorded for each photo, in the tag file of its folder (`docs/specs/records/spec.md`).
// The types here are the boundary the acceptance tests use. Nothing in this file is implemented yet.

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
            folder = String(path[..<slash])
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

    public init(
        tags: [TagPath] = [],
        title: String = "",
        description: String = "",
        rating: Int = 0,
        source: String = ""
    ) {
        self.tags = tags
        self.title = title
        self.description = description
        self.rating = rating
        self.source = source
    }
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

    /// The device of this install. `folder` is where the app or the tool keeps its own data on this device, outside
    /// every library and every cloud drive. The identifier is in its file `device-id`, which the core marks as
    /// excluded from backups; the core makes one, and the folder, where the file is missing or holds anything else.
    /// Refuses, with `RecordsError.invalidDeviceName`, a
    /// name that is empty or only white space. Not implemented yet.
    public static func ofInstall(keptIn folder: URL, name: String) throws -> Device {
        Device(id: "", name: name)
    }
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
    /// What the change did to the restricted tags of the settings, or nil when it left them as they were.
    public var restrictedTags: LoggedRestrictedTags?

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
    /// The tags that became restricted.
    public var added: [TagPath]
    /// The tags that stopped being restricted.
    public var removed: [TagPath]

    public init(changed: Date, added: [TagPath], removed: [TagPath]) {
        self.changed = changed
        self.added = added
        self.removed = removed
    }
}

/// What a logged change did to one record.
public struct LoggedRecord: Equatable, Sendable {
    public var photo: PhotoPath
    /// The size of the photo's file at the time of the change, or nil where the file was missing and its record
    /// stated none.
    public var size: Int?
    /// The time the change gave the record.
    public var changed: Date
    public var before: RecordValues
    public var after: RecordValues

    public init(photo: PhotoPath, size: Int?, changed: Date, before: RecordValues, after: RecordValues) {
        self.photo = photo
        self.size = size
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
    /// The undo as the device's log now holds it, or nil when no record was put back.
    public var undo: LoggedChange?
    /// The photos whose records were left as they are: they changed again, or the photo is no longer there.
    public var left: [PhotoPath]

    public init(undo: LoggedChange? = nil, left: [PhotoPath] = []) {
        self.undo = undo
        self.left = left
    }
}

/// What bringing a library up to date found that it could not settle.
public struct UpToDateReport: Equatable, Sendable {
    /// The files that could not be read, or that have an other version that could not be read, as paths from the
    /// library's folder, each once.
    public var unreadable: [String]
    /// The names in the tag list that an other version of it collides with, each once. Such a version was not
    /// added and is kept until the user renames what collides.
    public var tagListCollisions: [TagListItem]
    /// The records whose file is missing and that stayed where they are because more than one file could take
    /// them, or more than one record could take the same file.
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
}

/// A record whose file is missing, with the files that could take it.
public struct RecordWithoutFile: Equatable, Sendable {
    /// Where the record is: its folder and the filename it states.
    public var record: PhotoPath
    public var couldTake: [PhotoPath]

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
    /// No log holds a change with this `id`.
    case noLoggedChange(id: String)
}

/// What the core asks the cloud drive that a library is in. `Library.open` asks the system unless it is given
/// another, which is how the tests stand in for iCloud Drive and Google Drive.
public protocol CloudDrive: Sendable {
    /// Whether the file's contents are on this device. A file outside a cloud drive is.
    func isDownloaded(_ file: URL) -> Bool
    /// The other versions the drive keeps of a file, such as iCloud Drive's unresolved conflict versions, in the
    /// drive's order.
    func otherVersions(of file: URL) throws -> [FileVersion]
    /// Removes other versions of a file, once what they held is in the file.
    func remove(_ versions: [FileVersion], of file: URL) throws
}

/// One of the other versions a cloud drive keeps of a file.
public struct FileVersion: Hashable, Sendable {
    /// What the drive calls the version, so it can be removed.
    public var id: String
    public var contents: Data

    public init(id: String, contents: Data) {
        self.id = id
        self.contents = contents
    }
}

/// The system's answers: iCloud Drive's unresolved conflict versions, and whether a file is downloaded.
public struct SystemCloudDrive: CloudDrive {
    public init() {}

    public func isDownloaded(_ file: URL) -> Bool {
        true
    }

    public func otherVersions(of file: URL) throws -> [FileVersion] {
        []
    }

    public func remove(_ versions: [FileVersion], of file: URL) throws {}
}

extension Library {
    /// Opens a folder as a library on a device. Without a device, records can be read and the library brought up
    /// to date, and a change to records is refused with `RecordsError.noDevice`.
    public static func open(_ folder: URL, as device: Device?, cloudDrive: any CloudDrive = SystemCloudDrive()) throws
        -> Library
    {
        var library = try open(folder)
        library.device = device
        library.cloudDrive = cloudDrive
        return library
    }

    /// The record of a photo as its folder's tag file holds it now, or nil when the photo has none.
    public func record(of photo: PhotoPath) throws -> Record? {
        nil
    }

    /// The records in a folder's tag file, in the file's order. `folder` is a path from the library's folder, empty
    /// for the library's folder.
    public func records(in folder: String) throws -> [Record] {
        []
    }

    /// Changes what is recorded for photos, as one change in the device's log. `edit` is given each photo's values
    /// as its record holds them at that moment, empty where it has no record, and changes them. Returns the change
    /// as the log holds it, or nil when no record changed.
    @discardableResult
    public func change(
        _ photos: [PhotoPath],
        at time: Date = Date(),
        _ edit: (PhotoPath, inout RecordValues) throws -> Void
    ) throws -> LoggedChange? {
        nil
    }

    /// The changes that the logs of every device hold, in the order of their times; those of the same time in the
    /// order of the devices' identifiers, then of the lines.
    public func loggedChanges() throws -> [LoggedChange] {
        []
    }

    /// Undoes what a change that a log holds did to records, and logs the undo. The restricted tags stay.
    @discardableResult
    public func undo(_ id: String, at time: Date = Date()) throws -> UndoReport {
        UndoReport()
    }

    /// Brings the library up to date: joins the versions a cloud drive kept of a file, applies the logs to the
    /// records and to the restricted tags, lets records follow files that moved, and reads first records, in this
    /// order. Afterwards this library has the
    /// rules and the tag list that its files hold.
    @discardableResult
    public mutating func bringUpToDate() throws -> UpToDateReport {
        UpToDateReport()
    }
}
