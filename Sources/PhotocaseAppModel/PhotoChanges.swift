import Foundation
import PhotocaseCore

/// What a person changed of a photo (`docs/specs/editing/spec.md`). To do it twice is to do it once.
enum PhotoChange: Equatable, Sendable {
    case rating(Int)
    case text(EditedText, String)
    case add(TagPath)
    /// Adds a tag that the tag list gets too.
    case addNew(TagPath)
    case takeOff(TagPath)

    /// The line of the details that shows it.
    var line: DetailRow.Kind {
        switch self {
        case .rating: .rating
        case .text(let text, _): text.line
        case .add, .addNew, .takeOff: .tags
        }
    }

    var takenOff: [TagPath] { if case .takeOff(let tag) = self { [tag] } else { [] } }

    /// Whether the tag list changes too.
    var isOfTagList: Bool { if case .addNew = self { true } else { false } }

    func apply(to values: inout RecordValues) {
        switch self {
        case .rating(let rating): values.rating = rating
        case .text(.title, let text): values.title = text
        case .text(.description, let text): values.description = text
        case .text(.source, let text): values.source = text
        // It is a change once it is added.
        case .text(.tag, _): break
        case .add(let tag), .addNew(let tag): values.tags += [tag].without(values.tags)
        case .takeOff(let tag): values.tags = values.tags.without([tag])
        }
    }
}

extension EditedText {
    var line: DetailRow.Kind {
        switch self {
        case .title: .title
        case .description: .description
        case .source: .source
        case .tag: .tags
        }
    }
}

/// A change from when it is made until the photos that are shown have it.
struct UnsavedChange: Identifiable, Sendable {
    enum Stage { case unsaved, saved, known }

    /// What it waits for before the app tries once more.
    enum Wait { case aSecond, download }

    let id: Int
    let photo: PhotoPath
    let change: PhotoChange
    var stage = Stage.unsaved
    var waits: Wait?
    /// How often it was tried again by itself, since another program held the file.
    var tries = 0
    /// Whether a save of it failed. The log can have it then, and the tag file not.
    var hasFailed = false
    /// Why it is not saved, once the app says so.
    var problem: Problem?
}

/// The changes of the photos of one library. They stay where the library is left, opened again, or found in another
/// place, and are saved by the opening of it that is the last one (EDITING-11.1).
@MainActor final class PhotoChanges {
    /// In the order in which they were made.
    private(set) var all: [UnsavedChange] = []
    private var lastID = 0
    weak var library: OpenLibrary?
    /// The photos with a record that is not known for which the person agreed to begin a new one (EDITING-9.1).
    var agreed: Set<PhotoPath> = []
    /// Those that are hidden while restricted photos are. Of a photo that is not there any more, what was known last.
    var hidden: Set<PhotoPath> = []
    /// Those whose download a change waits for.
    var downloading: Set<PhotoPath> = []
    /// Those that were downloaded for a change that is not saved yet.
    var arrived: Set<PhotoPath> = []
    var isSaving = false
    var isAskedAgain = false

    /// Those that the library's files do not have.
    var unsaved: [UnsavedChange] { all.filter { $0.stage == .unsaved } }
    var unsavedPhotos: Set<PhotoPath> { Set(unsaved.map(\.photo)) }

    /// Whether some are being saved, or will be in a moment, and not only after a download or another try.
    var areUnderWay: Bool {
        var seen = Set<PhotoPath>()
        return isSaving
            || unsaved.contains { seen.insert($0.photo).inserted && $0.problem == nil && $0.waits != .download }
    }

    subscript(id: Int) -> UnsavedChange? { all.first { $0.id == id } }

    /// The record of a photo as a person sees it.
    func values(of item: PhotoItem) -> RecordValues {
        all.filter { $0.photo == item.photo }.reduce(into: item.record.values) { $1.change.apply(to: &$0) }
    }

    func add(_ change: PhotoChange, to photo: PhotoPath) {
        lastID += 1
        all.append(UnsavedChange(id: lastID, photo: photo, change: change))
    }

    func update(where isIncluded: (UnsavedChange) -> Bool, to change: (inout UnsavedChange) -> Void) {
        for index in all.indices where isIncluded(all[index]) { change(&all[index]) }
    }

    func remove(where isIncluded: (UnsavedChange) -> Bool) {
        all.removeAll(where: isIncluded)
    }
}

/// A photo that went before a change of it was saved.
struct LostPhoto {
    var library: KeptLibrary.ID
    var photo: PhotoPath
    /// What was typed for it.
    var texts: [(field: EditedText, text: String)]
    var isHidden: Bool
}

/// The downloads of photos that the app has begun: one for each file, also where both the open photo and a change of it
/// wait.
@MainActor final class Downloads {
    private let drive: any PhotoDownloads
    private var tasks: [URL: Task<Bool, Never>] = [:]

    init(_ drive: any PhotoDownloads) {
        self.drive = drive
    }

    /// Its value is whether the file has arrived.
    func fetch(_ file: URL) -> Task<Bool, Never> {
        if let task = tasks[file] { return task }
        let task = Task {
            let hasArrived = (try? await drive.download(file)) != nil
            // Another one can have begun since this one was stopped.
            if !Task.isCancelled { tasks[file] = nil }
            return hasArrived
        }
        tasks[file] = task
        return task
    }

    func isUnderWay(_ file: URL) -> Bool { tasks[file] != nil }

    func stop(_ file: URL) {
        tasks.removeValue(forKey: file)?.cancel()
    }
}

// MARK: - In the library's files

/// What it takes to save one change, away from the main actor.
struct ChangeSaving: Sendable {
    enum Failure: Error { case isNotDownloaded }

    var change: UnsavedChange
    /// The photo after the last save of a change, where `known` does not have that yet.
    var item: PhotoItem?
    var known: KnownPhotos?
    /// Whether the person agreed to begin a new record where nobody knows the old one.
    var mayBeginRecord: Bool

    /// Saves the change on top of what the record holds now (EDITING-2.1), and gives the photo with its record after
    /// that. `library` then has the tag list and the rules as they are by then.
    /// - Parameter list: What an earlier look at the library's files found, so that one is enough for several changes.
    func run(in library: inout Library, _ list: inout PhotoList?) throws -> PhotoItem {
        let photo = change.photo
        let last = item ?? known?.item(photo)
        if let last, last.isUnread { try checkCanBeRead(last, in: library) }
        var now = last
        // The core writes a change to the log first, and does not write it again where only the log has it. To bring the
        // library up to date gives the tag file what it lacks, and a photo a record of what it carries.
        if change.hasFailed || last?.isUnread != false || last?.record == .unreadable && !mayBeginRecord {
            let isIt = { (item: PhotoItem) in
                item.photo.folder == photo.folder && item.files.contains(photo.filename)
            }
            now = list?.items.first(where: isIt)
            // The photo can have arrived after the look for an earlier change.
            if now?.isUnread != false {
                list = try library.bringUpToDateWithList().list
                now = list?.items.first(where: isIt)
            }
        }
        guard let now else { throw RecordsError.notAPhoto(photo) }
        if now.isUnread { try checkCanBeRead(now, in: library) }
        if now.record == .unreadable, !mayBeginRecord { throw Problem.recordNotKnown }

        if case .addNew(let tag) = change.change { try add(tag, toTheListOf: &library) }
        do {
            try library.change([photo]) { _, values in change.change.apply(to: &values) }
        } catch RecordsError.notAPhoto(let photo) {
            // This throws where the drive lists no photo at all just now, so that none of them is gone.
            if list == nil { list = try library.bringUpToDateWithList().list }
            throw RecordsError.notAPhoto(photo)
        }
        let saved = library.withRecordsNow([last ?? now])[0]
        // After the record, so that what is restricted is never older. Where this fails, the next refresh tells why.
        try? library.readAgain()
        let restricted = library.rules.restrictedTags + (known?.restrictedTags ?? [])
        return saved.keepingRestricted(restricted, of: last ?? now, but: change.change.takenOff)
    }

    /// Throws where nobody can find out what the photo carries, which a record that is begun now would hide for good
    /// (EDITING-10.1).
    private func checkCanBeRead(_ item: PhotoItem, in library: Library) throws {
        switch library.look(at: item) {
        // To save the change tells whether the photo is gone, or all of the library.
        case .nothing: break
        case .notDownloaded: throw Failure.isNotDownloaded
        case .file:
            _ = try Data(contentsOf: library.folder.appendingPathComponent(item.photo.path), options: .mappedIfSafe)
        }
    }

    private func add(_ tag: TagPath, toTheListOf library: inout Library) throws {
        try library.readAgain()
        guard let name = tag.names.last, !TagSet(library.tagList.tags).contains(tag) else { return }
        var tagList = library.tagList
        do {
            try tagList.addTag(name, in: tag.names.count > 1 ? TagPath(names: tag.names.dropLast()) : nil)
            try library.save(tagList)
        } catch is TagListError {
            // The category is gone, or has another one of this name. The photo still gets the tag.
        }
    }
}

extension PhotoItem {
    /// Whether nobody has read what the photo carries, and it has no record.
    var isUnread: Bool { contents == .pending && record == .none }
}
