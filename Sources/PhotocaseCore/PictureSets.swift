import Foundation

// Folders whose photos are one set, such as a comic (RECORDS-68.1). Where that is kept, and why: ADR-0030.

/// What a tag file, or an entry of a log, says of a folder.
struct SetMark: Equatable, Sendable {
    let isSet: Bool
    /// When this was said, and of which folder. The core states both, which another program may not.
    let changed: Date?
    let folder: String?
    /// All of it as it is written, also the fields that the core does not recognize (ADR-0020).
    let json: JSONObject

    /// The field of a tag file that has it.
    static let field = "pictureSet"

    init(json: JSONObject) throws {
        isSet = try json["is"]?.boolean() ?? false
        changed = try json["changed"]?.date()
        folder = try json["folder"]?.stringValue()
        self.json = json
    }

    /// What is said of a folder now. It keeps what else the last one says.
    init(_ isSet: Bool, of folder: String, after last: SetMark?, at time: Date) {
        let changed = time.following(last?.changed)
        var json = last?.json ?? JSONObject()
        json["is"] = .bool(isSet)
        json["changed"] = .string(changed.timestamp)
        json["folder"] = .string(folder)
        (self.isSet, self.changed, self.folder, self.json) = (isSet, changed, folder, json)
    }

    /// Whether both are what was said of a folder at one moment.
    static func == (one: SetMark, other: SetMark) -> Bool {
        one.isSet == other.isSet && one.changed == other.changed && one.folder == other.folder
    }

    /// Whether it counts before another one: "the latest time […], of two with one time the one that says that it is a set"
    /// (RECORDS-69.1).
    func isNewer(than other: SetMark?) -> Bool {
        guard let other else { return true }
        return changed.isLater(than: other.changed) || changed == other.changed && isSet && !other.isSet
    }

    /// By what a tag file and a log know that they speak of one folder, which can be elsewhere by now.
    struct Origin: Hashable {
        let folder: String
        let changed: Date
    }

    var origin: Origin? {
        guard let folder, let changed else { return nil }
        return Origin(folder: folder, changed: changed)
    }
}

/// What a logged change said of one folder.
public struct LoggedSet: Equatable, Sendable {
    /// The path of the folder at that moment.
    public let folder: String
    /// Whether the change made it a set, or ended that.
    public var isSet: Bool { mark.isSet }
    let mark: SetMark
    /// The mark that the folder had until then.
    let before: SetMark?

    init(_ isSet: Bool, of folder: String, after last: SetMark?, at time: Date) {
        (self.folder, before) = (folder, last)
        mark = SetMark(isSet, of: folder, after: last, at: time)
    }

    init(json: JSONObject) throws {
        mark = try SetMark(json: json.removingKeys(["before"]))
        guard let origin = mark.origin, PhotoPath.isFolder(origin.folder) else { throw UnexpectedContent() }
        folder = origin.folder
        before = try json["before"].map { try SetMark(json: $0.objectValue()) }
    }

    var json: JSONValue {
        var entry = mark.json
        entry["before"] = before.map { .object($0.json) }
        return .object(entry)
    }
}

/// What was said last of each folder (RECORDS-69.1), by the tag files, which have taken in their other versions, and by the
/// logs. It writes nothing.
struct SetMarks {
    private let folders: PhotoFolders
    /// The last that the logs say of the folder at each path.
    private var logged: [String: SetMark] = [:]

    init(_ folders: PhotoFolders, _ lines: [LoggedChange]) {
        self.folders = folders
        let entries = lines.flatMap(\.sets)
        if entries.isEmpty { return }
        // Of a folder that is elsewhere by now, and what a later entry replaced, which can be of such a folder too.
        let elsewhere = folders.folders.values.compactMap { folder in
            folder.tags.mark.flatMap { $0.folder == folder.path ? nil : $0 }
        }
        let past = Set((elsewhere + entries.compactMap(\.before)).compactMap(\.origin))
        for entry in entries where entry.mark.isNewer(than: logged[entry.folder]) {
            if let origin = entry.mark.origin, !past.contains(origin) { logged[entry.folder] = entry.mark }
        }
    }

    /// Also for a path at which no folder is now: then it is what the logs say.
    func last(of folder: String) -> SetMark? {
        let own = folders.folders[folder]?.tags.mark
        return logged[folder].flatMap { $0.isNewer(than: own) ? $0 : nil } ?? own
    }

    func isSet(_ folder: String) -> Bool { !folder.isEmpty && last(of: folder)?.isSet == true }

    /// The folders with a photo of their own that are sets.
    var sets: [String] { folders.files.keys.filter { isSet($0) && folders.canBeASet($0) }.inOrder }

    /// What the tag files do not say yet of the folders with a photo of their own. One that cannot be read is among them only
    /// where a person asked for `some` folders.
    func missing(of some: Set<String>? = nil) -> [String: SetMark] {
        logged.filter { path, mark in
            some?.contains(path) ?? true && folders.canBeASet(path)
                && folders.folders[path].map { mark.isNewer(than: $0.tags.mark) } ?? (some != nil)
        }
    }

    /// What the undo of a change says of its folders, and those that it leaves as they are (RECORDS-70.1). `hasPhoto` tells
    /// whether a folder has a photo of its own once all is undone: that of a run leaves "a new set in which a photo stays", and
    /// does "not report a folder that has it back already" (ORGANIZE-38.1).
    func undo(_ change: LoggedChange, at time: Date, hasPhoto: (String) -> Bool) -> (sets: [LoggedSet], left: [String])
    {
        var (sets, left): ([LoggedSet], [String]) = ([], [])
        for entry in change.sets {
            let (last, wasSet) = (last(of: entry.folder), entry.before?.isSet == true)
            let isOfRun = !change.moves.isEmpty
            if isOfRun, (last?.isSet == true) == wasSet { continue }
            if last == entry.mark, hasPhoto(entry.folder) == (isOfRun ? wasSet : true) {
                sets.append(LoggedSet(wasSet, of: entry.folder, after: last, at: time))
            } else {
                left.append(entry.folder)
            }
        }
        return (sets, left)
    }
}

extension PhotoFolders {
    /// Whether a folder has a photo of its own: "a photo or a video by its name" (Purpose of `docs/specs/records/spec.md`).
    func hasPhoto(_ folder: String) -> Bool {
        files[folder]?.keys.contains { PhotoPath(folder: folder, filename: $0).isNamedAsPhoto } == true
    }

    /// Whether a person can make it a set.
    func canBeASet(_ folder: String) -> Bool { !folder.isEmpty && hasPhoto(folder) }

    /// Has tag files say these things of their folders. One that cannot be written does not hold up the others: the logs have
    /// it, and the next update writes it. Returns those, each with the reason.
    func write(_ marks: [String: SetMark], in library: Library, willWrite: (String) -> Void = { _ in }) throws
        -> [UnsavedMark]
    {
        var unsaved: [UnsavedMark] = []
        for (path, mark) in marks.sorted(by: { $0.key < $1.key }) {
            do {
                let file = TagFile.path(in: path)
                guard let folder = folders[path] else { throw LibraryError.unreadable(file: file) }
                let change = (folder.photo(TagFile.name), folder.tags.mark?.json, mark.json)
                folder.tags.mark = mark
                willWrite(path)
                try folder.tags.writeIfChanged(in: library, folder: path)
                library.changesMade.add([(change.0, change.1.map(JSONValue.object), .object(change.2))])
            } catch {
                try library.checkIsThere()
                unsaved.append(UnsavedMark(folder: path, error: error))
            }
        }
        return unsaved
    }
}

/// A folder of which the log says something that its tag file does not say yet, and why.
package struct UnsavedMark: Sendable {
    package let folder: String
    package let error: any Error
}

/// What came of making many folders sets.
package struct MarkedFolders: Sendable {
    /// As the log holds it, or nil where nothing was new.
    package let change: LoggedChange?
    /// The folders that cannot be sets: they are gone, or have no photo of their own.
    package let gone: [String]
    package let unsaved: [UnsavedMark]
}

extension Library {
    /// Makes folders sets, or ends that they are, as one change in the device's log. Returns the change as the log holds it,
    /// or nil where each folder is what was asked already.
    ///
    /// Throws `RecordsError.cannotBeASet`, and changes nothing, where one of them is not there or has no photo of its own, or
    /// is the library's own folder.
    @discardableResult
    public func mark(_ folders: [String], asSets areSets: Bool, at time: Date = Date()) throws -> LoggedChange? {
        let marked = try mark(folders, asSets: areSets, refusing: true, at: time)
        if let error = marked.unsaved.first?.error { throw error }
        return marked.change
    }

    /// Does the same with those of the folders that can be sets, and says which cannot, and which tag files could not be
    /// written. These get what the logs say last of their folders, and no log a new line, where `areSets` is nil.
    package func markThose(of folders: [String], asSets areSets: Bool?, at time: Date = Date()) throws -> MarkedFolders
    {
        try mark(folders, asSets: areSets, refusing: false, at: time)
    }

    /// Reads the library once, however many folders these are. Where it is `refusing`, one that cannot be a set refuses all of
    /// them, as in the first of the two above.
    package func mark(
        _ folders: [String], asSets areSets: Bool?, refusing: Bool, at time: Date = Date()
    ) throws -> MarkedFolders {
        guard let device else { throw RecordsError.noDevice }
        return try whereItIsThere {
            let (now, line, changes, gone) = try workingOut {
                // The logs first, as in an update.
                let logs = try DeviceLogs(in: self)
                let now = try PhotoFolders(in: self)
                let marks = SetMarks(now, logs.lines)
                let gone = folders.filter { !now.canBeASet($0) }
                if refusing {
                    if let folder = gone.first { throw RecordsError.cannotBeASet(folder: folder) }
                    try now.checkTagFiles(in: folders)
                }
                var changes = RecordChanges()
                var sets: [LoggedSet] = []
                if let areSets {
                    for folder in folders
                    where now.canBeASet(folder) && marks.isSet(folder) != areSets && changes.marks[folder] == nil {
                        let new = LoggedSet(areSets, of: folder, after: marks.last(of: folder), at: time)
                        sets.append(new)
                        changes.marks[folder] = new.mark
                    }
                } else {
                    changes.marks = marks.missing(of: Set(folders))
                }
                let line = try line([], sets: sets, at: time)
                let log = line == nil ? [] : [DeviceLogs.file(of: device, at: time)]
                return ((now, line, changes, gone), changes.files + log)
            }
            try log(line)
            return MarkedFolders(change: line, gone: gone, unsaved: try now.write(changes.marks, in: self))
        }
    }

    /// Which of these folders their tag files call sets now. One whose tag file cannot be read, or says nothing, is not among
    /// the keys.
    package func setsNow(of folders: some Sequence<String>) -> [String: Bool] {
        folders.reduce(into: [:]) { $0[$1] = (try? readTagFile(in: $1))?.mark?.isSet }
    }
}
