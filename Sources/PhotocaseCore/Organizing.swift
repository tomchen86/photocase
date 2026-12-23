import Foundation

// Organizing a library by a plan (`docs/specs/organize/spec.md`). How a run is logged, and in which order it works:
// ADR-0012.

extension Library {
    /// Says what a run of a plan would do, and changes nothing. `plan` is the plan's JSON. Throws `PlanError` where a
    /// run would refuse the plan, but for a tag that the tag list does not have.
    public func dryRun(of plan: Data, restricted: RestrictedPhotos = .placesOnly) async throws -> OrganizingPreview {
        OrganizingPreview()
    }

    /// Brings the library up to date and does what a plan says, as one change in the device's log. `plan` is the
    /// plan's JSON. Throws `PlanError`, and changes nothing, where the plan has a mistake, such as a value for a
    /// restricted photo while `restricted` is `placesOnly`.
    ///
    /// `onStep` is called just before each change that the run makes to a file or a folder of the library, the cache
    /// aside, and the run goes on when it returns. What bringing the library up to date changes comes before the first
    /// step, which is always the log.
    @discardableResult
    public mutating func organize(
        by plan: Data, at time: Date = Date(), restricted: RestrictedPhotos = .placesOnly,
        onStep: (@Sendable (OrganizingStep) -> Void)? = nil
    ) async throws -> OrganizingReport {
        OrganizingReport()
    }

    /// Undoes a change as `undo(_:at:)` does, which undoes a run in the same way. `onStep` is called as in a run. Where
    /// the change is a run, the report names of each item that was left the main file, where the run had put it.
    @discardableResult
    public mutating func undo(
        _ id: String, at time: Date = Date(), onStep: (@Sendable (OrganizingStep) -> Void)?
    ) throws -> UndoReport {
        try undo(id, at: time)
    }
}

/// One change to the files of a library that a run or an undo is about to make. Folders are paths from the library's
/// folder.
public enum OrganizingStep: Equatable, Sendable {
    /// Its line in the device's log.
    case log
    /// The restricted tags in the library's settings: an undo can give a photo a tag that must be one of them then
    /// (LIBRARY-25.1).
    case writeSettings
    /// A new folder, with those above it that are missing.
    case makeFolder(String)
    case move(PhotoPath, to: PhotoPath)
    /// The records in a folder's tag file.
    case writeTagFile(in: String)
    /// A folder that holds no photo any more, with its empty tag file.
    case removeFolder(String)
}

/// What a run of a plan would do.
public struct OrganizingPreview: Equatable, Sendable {
    /// The items of the plan, in its order.
    public var items: [PlannedItem]
    /// The folders that the run would empty and remove, as paths from the library's folder.
    public var removedFolders: [String]

    public init(items: [PlannedItem] = [], removedFolders: [String] = []) {
        self.items = items
        self.removedFolders = removedFolders
    }
}

/// What a run would do with one item.
public struct PlannedItem: Equatable, Sendable {
    /// All files of the item, the main file first.
    public var files: [PlannedFile]
    public var isRestricted: Bool
    /// What the main file's record holds now, empty where it has none, or nil where the item is restricted and only
    /// its place is said.
    public var before: RecordValues?
    /// What it would hold, or nil in the same way.
    public var after: RecordValues?
    /// The tags of `after` that the tag list does not have yet. A run refuses the plan until it has them.
    public var newTags: [TagPath]

    public init(
        files: [PlannedFile], isRestricted: Bool = false, before: RecordValues?, after: RecordValues?,
        newTags: [TagPath] = []
    ) {
        self.files = files
        self.isRestricted = isRestricted
        self.before = before
        self.after = after
        self.newTags = newTags
    }
}

/// Where a file is, and where a run would put it: the same place where the file stays.
public struct PlannedFile: Equatable, Sendable {
    public var from: PhotoPath
    public var to: PhotoPath

    public init(from: PhotoPath, to: PhotoPath) {
        self.from = from
        self.to = to
    }
}

/// What a run did.
public struct OrganizingReport: Equatable, Sendable {
    /// The run as the device's log now holds it, or nil when there was nothing to do.
    public var run: LoggedChange?
    /// The items that the run left as they were.
    public var left: [LeftItem]

    public init(run: LoggedChange? = nil, left: [LeftItem] = []) {
        self.run = run
        self.left = left
    }
}

/// An item that a run left as it was, and why.
public struct LeftItem: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        /// A file of the item or its record is no longer as it was when the plan was checked.
        case changed
        /// Something has the name that one of the item's files would get.
        case nameTaken
        /// A file, a record, or the folder cannot be moved, written, or made.
        case failed
    }

    /// The main file.
    public var photo: PhotoPath
    public var reason: Reason

    public init(photo: PhotoPath, reason: Reason) {
        self.photo = photo
        self.reason = reason
    }
}

/// Why the core refused a plan: every mistake in it, in the plan's order.
public struct PlanError: Error, Equatable, Sendable {
    public var mistakes: [PlanMistake]

    public init(mistakes: [PlanMistake]) {
        self.mistakes = mistakes
    }
}

/// One mistake in a plan.
public struct PlanMistake: Equatable, Sendable {
    /// Which item of the plan has it, from 0, or nil where it is in the plan itself.
    public var item: Int?
    /// The item's `path` as the plan states it, or nil.
    public var path: String?
    /// The field that has it, such as `folder`, or nil where the item or the plan is not an object.
    public var field: String?
    /// What is wrong, in Traditional Chinese, with the value that is wrong.
    public var explanation: String

    public init(item: Int?, path: String?, field: String?, explanation: String) {
        self.item = item
        self.path = path
        self.field = field
        self.explanation = explanation
    }
}

/// One file that a run or an undo moves, as its line of the log states it.
public struct LoggedMove: Equatable, Sendable {
    public var from: PhotoPath
    public var to: PhotoPath
    /// The size of the file in bytes.
    public var size: Int
    /// When the file was last modified, in whole seconds.
    public var modified: Date
    /// The file's record from before the run, under its old name, or nil where it had none.
    public var record: Record?

    public init(from: PhotoPath, to: PhotoPath, size: Int, modified: Date, record: Record? = nil) {
        self.from = from
        self.to = to
        self.size = size
        self.modified = modified
        self.record = record
    }
}
