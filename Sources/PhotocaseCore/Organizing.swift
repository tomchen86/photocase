import Foundation

// Organizing a library by a plan (`docs/specs/organize/spec.md`). How a run is logged, and in which order it works:
// ADR-0012.

extension Library {
    /// Says what a run of a plan would do, and changes nothing. `plan` is the plan's JSON. Throws `PlanError` where a
    /// run would refuse the plan, but for a tag that the tag list does not have.
    public func dryRun(of plan: Data, restricted: RestrictedPhotos = .placesOnly) async throws -> OrganizingPreview {
        var library = asDraft
        var now = try library.updated()
        let checked = try await CheckedPlan(plan, of: library, &now, restricted: restricted, takesNewTags: true)
        let items = checked.items.map { item in
            let isShown = !item.isRestricted || restricted == .everything
            return PlannedItem(
                files: item.files, isRestricted: item.isRestricted, before: isShown ? item.before : nil,
                after: isShown ? item.after : nil, newTags: item.newTags)
        }
        let files = items.flatMap(\.files)
        return OrganizingPreview(
            items: items, removedFolders: now.removedFolders(by: files, in: library),
            newSets: now.sets(by: files, at: Date()).filter(\.isSet).map(\.folder))
    }

    /// Brings the library up to date and does what a plan says, as one change in the device's log. `plan` is the
    /// plan's JSON. Throws `PlanError`, and changes nothing, where the plan has a mistake, such as a value for a
    /// restricted photo while `restricted` is `placesOnly`.
    ///
    /// `onStep` is called just before each change that the run makes to a file or a folder of the library, the cache
    /// aside, and the run goes on when it returns. What bringing the library up to date changes comes before the first
    /// step, which is always the log. `onLogged` is called with the identifier of the run once the log has it, before
    /// anything is moved: from then on, the run can be undone, also where it fails.
    @discardableResult
    public mutating func organize(
        by plan: Data, at time: Date = Date(), restricted: RestrictedPhotos = .placesOnly,
        onStep: (@Sendable (OrganizingStep) -> Void)? = nil, onLogged: (@Sendable (String) -> Void)? = nil
    ) async throws -> OrganizingReport {
        guard device != nil else { throw RecordsError.noDevice }
        while true {
            // A plan that is refused, or changes nothing, changes nothing at all, so the first look writes nothing.
            var library = asDraft
            guard var work = try await library.workOut(plan, at: time, restricted) else { return OrganizingReport() }
            // The drive brings what is to change before anything is written. Where that holds something else than this device
            // remembers, all of it is worked out again (LIBRARY-31.2).
            if try fetch(work.files) { continue }
            if library.draft?.hasChanges == true {
                guard let now = try await workOut(plan, at: time, restricted) else { return OrganizingReport() }
                if try fetch(now.files) { continue }
                work = now
            } else {
                (rules, tagList) = (library.rules, library.tagList)
            }
            return try run(work, onStep: { onStep?($0) }, onLogged: { onLogged?($0) })
        }
    }

    /// Reads the library, and brings it up to date. Starts over once where a record changes meanwhile (RECORDS-45.1).
    mutating func updated() throws -> UpdatedLibrary {
        try whereItIsThere {
            // Those that the first look found, where it starts over.
            var records: StoredPhotoList?
            return try startingOver { try UpdatedLibrary(&self, records: &records) }
        }
    }

    /// Brings the library up to date, checks a plan, and says what a run of it does, or nil where that is nothing.
    private mutating func workOut(_ plan: Data, at time: Date, _ restricted: RestrictedPhotos) async throws
        -> WorkedOut?
    {
        var now = try updated()
        let plan = try await CheckedPlan(plan, of: self, &now, restricted: restricted, takesNewTags: false)
        let items = try plan.items.compactMap { item in
            let files = item.isMoved ? item.files : [item.files[0]]
            return try now.log(files, item.after, as: item.files[0].from, at: time)
        }
        return try workedOut(items, now.sets(by: items.flatMap(\.files), at: time), now, at: time)
    }

    /// What a run or an undo does, once its items are known, and what it says of folders, or nil where that is nothing.
    func workedOut(
        _ items: [LoggedItem], _ sets: [LoggedSet], _ now: UpdatedLibrary, undoing id: String? = nil, at time: Date
    ) throws -> WorkedOut? {
        let (entries, moves) = (items.compactMap(\.entry), items.flatMap(\.moves))
        guard let line = try line(entries, moves: moves, sets: sets, undoing: id, at: time) else { return nil }
        let undone = id.flatMap { id in now.logs.lines.first { $0.id == id } }
        let restricted = restrictedTags(after: now.logs, undoing: undone, entries)
        let moved = now.items(items, by: line, restricted: restricted)
        let files =
            now.tagFiles(changedBy: moved, sets, in: self) + [DeviceLogs.file(of: line.device, at: line.time)]
        return WorkedOut(now: now, items: moved, line: line, tags: now.tags(of: items), files: files)
    }

    private func run(_ work: WorkedOut, onStep: @escaping (OrganizingStep) -> Void, onLogged: (String) -> Void) throws
        -> OrganizingReport
    {
        let (now, line) = (work.now, work.line)
        let mover = Mover(line, in: self, now.folders, onStep: onStep)
        // The update did this, but the plan was checked since, and the drive can have brought older settings (LIBRARY-26.2).
        try restrict(before: work.tags, after: now.logs)
        onStep(.log)
        try log(line)
        onLogged(line.id)
        try mover.move(work.items)
        let places = Set(mover.moved.map { FileName.key($0.path) })
        try mover.removeEmptiedFolders { now.missing.isAny(in: $0, but: places) }
        let takenBack = try mover.writeMarks()
        return OrganizingReport(
            run: line, left: mover.left.map { LeftItem(photo: $0.item.name, reason: $0.reason) },
            newSets: line.sets.filter(\.isSet).map(\.folder).filter { !takenBack.contains($0) })
    }

    /// Undoes a change as `undo(_:at:)` does, which undoes a run in the same way. `onStep` is called as in a run. Where
    /// the change is a run, the report names of each item that was left the main file, where the run had put it.
    ///
    /// Throws `OpeningUndoError`, and changes nothing, where the undo would take a restricted tag off a photo while
    /// `restricted` is `placesOnly`.
    @discardableResult
    public mutating func undo(
        _ id: String, at time: Date = Date(), restricted: RestrictedPhotos = .everything,
        onStep: (@Sendable (OrganizingStep) -> Void)?
    ) throws -> UndoReport {
        // An undo is itself a new change: the line that it undoes stays as it is.
        guard device != nil else { throw RecordsError.noDevice }
        return try whereItIsThere { try undoLogged(id, at: time, restricted: restricted) { onStep?($0) } }
    }
}

/// What a run or an undo is about to do, before anything of it is written.
struct WorkedOut {
    let now: UpdatedLibrary
    let items: [MovedItem]
    let line: LoggedChange
    /// The tags that the records of the items have, or get.
    let tags: [TagPath]
    /// Which of the library's own files it changes.
    let files: [String]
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
    /// The folders that would become sets with the run, in the order of their paths (ORGANIZE-38.1).
    public var newSets: [String]

    public init(items: [PlannedItem] = [], removedFolders: [String] = [], newSets: [String] = []) {
        self.items = items
        self.removedFolders = removedFolders
        self.newSets = newSets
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
    /// The folders that became sets with the run, in the order of their paths (ORGANIZE-38.1).
    public var newSets: [String]

    public init(run: LoggedChange? = nil, left: [LeftItem] = [], newSets: [String] = []) {
        self.run = run
        self.left = left
        self.newSets = newSets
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

/// Why an undo was refused: it would take a restricted tag off these photos.
public struct OpeningUndoError: Error, Equatable, Sendable {
    /// Where the photos are.
    public var photos: [PhotoPath]

    public init(photos: [PhotoPath]) {
        self.photos = photos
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
