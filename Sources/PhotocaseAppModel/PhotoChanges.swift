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
    /// Gives the photo the tag of EDITING-16.1, unless its record has a restricted one by then. Until the save has found
    /// out which tag that is, this is the one that the app takes it for.
    case makePrivate(TagPath)
    /// The person said that the photo is not restricted (VIEWER-24.1).
    case notRestricted
    /// The person said that the photo is a missing one that it looks like, whose record it gets (VIEWER-30.1).
    case isThatPhoto(LookAlike)
    /// Takes a tag off another file of the photo's item, by its name (VIEWER-29.1).
    case takeOffFile(TagPath, String)
    /// Gives the photo a heart, or takes it away (EDITING-19.1).
    case favorite(Bool)

    /// The line of the details that shows it, or nil where there is none.
    var line: DetailRow.Kind? {
        switch self {
        case .rating: .rating
        case .text(let text, _): text.line
        case .add, .addNew, .takeOff, .makePrivate: .tags
        case .notRestricted, .isThatPhoto, .takeOffFile, .favorite: nil
        }
    }

    /// Whether it only says something of what hides the photo, of which nothing is said while restricted photos are hidden.
    var isOfHiding: Bool {
        switch self {
        case .notRestricted, .isThatPhoto, .takeOffFile: true
        case .rating, .text, .add, .addNew, .takeOff, .makePrivate, .favorite: false
        }
    }

    /// The other file whose record it changes, instead of the photo's.
    var file: String? { if case .takeOffFile(_, let file) = self { file } else { nil } }

    /// The tags that it takes off the photo.
    var takenOff: [TagPath] { if case .takeOff(let tag) = self { [tag] } else { [] } }

    /// The tag by which it makes the photo private, also where the library does not restrict that yet.
    var privateTag: TagPath? { if case .makePrivate(let tag) = self { tag } else { nil } }

    /// The tag that it takes off the photo, or off the other file.
    var tagTakenOff: TagPath? {
        switch self {
        case .takeOff(let tag), .takeOffFile(let tag, _): tag
        default: nil
        }
    }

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
        case .add(let tag), .addNew(let tag), .makePrivate(let tag): values.tags += [tag].without(values.tags)
        case .takeOff(let tag): values.tags = values.tags.without([tag])
        case .notRestricted: values.isNotRestricted = true
        // Until it is saved, nobody has read what else that one's record has.
        case .isThatPhoto(let missing): values.tags += missing.tags.without(values.tags)
        case .takeOffFile: break
        case .favorite(let hasOne): values.isFavorite = hasOne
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
    fileprivate(set) var change: PhotoChange
    /// The same number for all that a person did at once, which is saved as one change (EDITING-15.1). Nil for a change in
    /// the details.
    var group: Int?
    var stage = Stage.unsaved
    var waits: Wait?
    /// How often it was tried again by itself, since another program held the file.
    var tries = 0
    /// Whether a save of it failed. The log can have it then, and the tag file not.
    var hasFailed = false
    /// Why it is not saved, once the app says so.
    var problem: Problem?

    /// Whether it changes the record of this photo, for which the app has to know what the photo carries (EDITING-10.1), and
    /// not that of another file of its item.
    func isOf(_ photo: PhotoPath) -> Bool { self.photo == photo && change.file == nil }

    /// - Parameter photos: Those that were shown before the changes of the categories and tags.
    func following(_ edits: [TagEdit], in photos: PhotosToShow?) -> UnsavedChange? {
        var new = self
        let item = photos?.whileShowing.item(photo)
        let tags = change.file.map { item?.tagsOfOthers[$0] } ?? item?.record.values.tags
        guard let change = change.following(edits, of: tags ?? []) else { return nil }
        new.change = change
        return new
    }
}

/// A change of the categories and tags from when a person asked for it until it is saved (TAGMANAGER-10.1 to
/// TAGMANAGER-12.1).
struct UnsavedTagChange: Identifiable, Sendable {
    let id: Int
    let edit: TagEdit
    /// The question to which the person agreed, or nil where there was none.
    let agreed: Question?
    /// Whether restricted photos were hidden then.
    let hides: Bool
    /// Whether the app may still ask about it, or say why it cannot be.
    var mayAsk = true
    /// The tag list with it, once it is certain. A save that did not end goes on with the same one.
    var tagList: TagList?
    /// Whether it is being saved, so that what a refresh finds meanwhile can have a part of it.
    var isSaving = false
    var waitsASecond = false
    /// How often it was tried again by itself.
    var tries = 0
    /// Why it is not finished, once the app says so.
    var problem: Problem?
    /// Whether the refresh after that has ended.
    var isRefreshed = false

    var isUnderWay: Bool { problem == nil }
}

/// Folders of which a person said at once that they are sets, or are none any more, until the library's files say so
/// (EDITING-25.1).
struct UnsavedSets: Identifiable, Sendable {
    let id: Int
    /// Those that are left to save.
    var folders: [String]
    let areSets: Bool
    /// Whether the log says it, and only the tag files of these do not.
    var isLogged = false
    var waitsASecond = false
    /// How often it was tried again by itself.
    var tries = 0
    /// Why it is not saved, once the app says so.
    var problem: Problem?
}

/// Folders that were gone, or had no photo any more, before a person's word about them was saved.
struct LostFolders {
    var library: KeptLibrary.ID
    var folders: [String]
    /// Whether one of them is not shown while restricted photos are hidden.
    var isHidden: Bool
}

/// What a person changed in one library: the changes of its photos, one of its categories and tags, and which folders are
/// sets. They stay where the library is left, opened again, or found in another place, and are saved by the opening of it
/// that is the last one (EDITING-11.1), one after another.
@MainActor final class PhotoChanges {
    /// Those of photos, in the order in which they were made.
    private(set) var all: [UnsavedChange] = []
    /// That of the categories and tags. It goes before those of photos that are not begun by then.
    var ofTags: UnsavedTagChange?
    /// What was said of folders, in the order in which it was said.
    private(set) var sets: [UnsavedSets] = []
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
    var unsavedFolders: Set<String> { Set(sets.flatMap(\.folders)) }

    /// Those of which the app may tell: while restricted photos are hidden, not where all that waits of a photo is that
    /// something else does not hide it any more (VIEWER-24.1, VIEWER-29.1).
    func unsaved(hiding: Bool) -> [UnsavedChange] {
        let told = Set(unsaved.filter { !hiding || !$0.change.isOfHiding }.map(\.photo))
        return unsaved.filter { told.contains($0.photo) }
    }

    /// Whether nothing is left of them, not even what the app says.
    var areDone: Bool { unsaved.isEmpty && ofTags == nil && sets.isEmpty }

    /// Whether some are being saved, or will be in a moment, and not only after a download or another try.
    var areUnderWay: Bool {
        var seen = Set<PhotoPath>()
        return isSaving || ofTags?.isUnderWay == true || sets.contains { $0.problem == nil }
            || unsaved.contains { seen.insert($0.photo).inserted && $0.problem == nil && $0.waits != .download }
    }

    subscript(id: Int) -> UnsavedChange? { all.first { $0.id == id } }

    /// The record of a photo as a person sees it.
    func values(of item: PhotoItem) -> RecordValues {
        all.filter { $0.photo == item.photo }.reduce(into: item.record.values) { $1.change.apply(to: &$0) }
    }

    /// Whether each photo has a heart whose heart was changed.
    var hearts: [PhotoPath: Bool] {
        all.reduce(into: [:]) { if case .favorite(let hasOne) = $1.change { $0[$1.photo] = hasOne } }
    }

    /// Takes a change of the categories and tags in the place of the one before, which is not under way any more.
    func begin(_ edit: TagEdit, agreed: Question?, hides: Bool) {
        lastID += 1
        ofTags = UnsavedTagChange(id: lastID, edit: edit, agreed: agreed, hides: hides)
    }

    func updateTags(_ change: (inout UnsavedTagChange) -> Void) {
        guard var changed = ofTags else { return }
        change(&changed)
        ofTags = changed
    }

    /// Has the changes of photos as they are after these of the categories and tags.
    func follow(_ edits: [TagEdit], in photos: PhotosToShow?) {
        all = all.compactMap { $0.following(edits, in: photos) }
    }

    func add(_ change: PhotoChange, to photo: PhotoPath) {
        lastID += 1
        all.append(UnsavedChange(id: lastID, photo: photo, change: change))
    }

    /// Adds what a person did to several photos at once.
    func add(together new: [(photo: PhotoPath, changes: [PhotoChange])]) {
        lastID += 1
        let group = lastID
        for (photo, changes) in new {
            for change in changes {
                lastID += 1
                all.append(UnsavedChange(id: lastID, photo: photo, change: change, group: group))
            }
        }
    }

    /// Those that can be saved now as one change, with this one: not of a photo that waits, or of which an earlier change is
    /// not saved.
    func group(of change: UnsavedChange, without waiting: Set<PhotoPath>) -> [UnsavedChange] {
        var waiting = waiting
        return unsaved.filter { other in
            if other.group == change.group, other.waits == nil { return !waiting.contains(other.photo) }
            waiting.insert(other.photo)
            return false
        }
    }

    /// A save has found out with which tag these make photos private. What was taken off one of them since is that one too.
    func makePrivate(_ ids: Set<Int>, with tag: TagPath) {
        var taken: [PhotoPath: TagPath] = [:]
        for index in all.indices {
            let photo = all[index].photo
            if ids.contains(all[index].id), let old = all[index].change.privateTag {
                (taken[photo], all[index].change) = (old, .makePrivate(tag))
            } else if case .takeOff(let off) = all[index].change, off.key == taken[photo]?.key {
                all[index].change = .takeOff(tag)
            }
        }
    }

    /// The last word about a folder counts: an earlier one that no log has yet would come after it.
    func add(_ folders: [String], areSets: Bool) {
        updateSets(where: { !$0.isLogged }, to: { $0.folders.removeAll(where: Set(folders).contains) })
        lastID += 1
        sets.append(UnsavedSets(id: lastID, folders: folders, areSets: areSets))
    }

    /// Changes what is known of folders that are not saved, and forgets those of which none is left.
    func updateSets(where isIncluded: (UnsavedSets) -> Bool, to change: (inout UnsavedSets) -> Void) {
        for index in sets.indices where isIncluded(sets[index]) { change(&sets[index]) }
        sets.removeAll(where: \.folders.isEmpty)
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

/// The downloads of photos that the app has begun: one for each file, also where the open photo, a change of it, and a
/// copy of it wait.
@MainActor final class Downloads {
    private let drive: any PhotoDownloads
    private var tasks: [URL: Task<Bool, Never>] = [:]
    /// How many wait for each.
    private var waiting: [URL: Int] = [:]

    init(_ drive: any PhotoDownloads) {
        self.drive = drive
    }

    /// Its value is whether the file has arrived.
    func fetch(_ file: URL) -> Task<Bool, Never> {
        waiting[file, default: 0] += 1
        if let task = tasks[file] { return task }
        let task = Task {
            let hasArrived = (try? await drive.download(file)) != nil
            // Another one can have begun since this one was stopped.
            if !Task.isCancelled { (tasks[file], waiting[file]) = (nil, nil) }
            return hasArrived
        }
        tasks[file] = task
        return task
    }

    func isUnderWay(_ file: URL) -> Bool { tasks[file] != nil }

    /// One who waited does not need the file any more. The download ends where nobody else does.
    func stop(_ file: URL) {
        guard let count = waiting[file] else { return }
        waiting[file] = count > 1 ? count - 1 : nil
        if count == 1 { tasks.removeValue(forKey: file)?.cancel() }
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
        // What the photo carries, and its record, do not matter to a change of another file.
        let isOfPhoto = change.change.file == nil
        let last = item ?? known?.item(photo)
        if isOfPhoto, let last, last.isUnread { try library.checkCanBeRead(last, library.look(at: last)) }
        var now = last
        // The core writes a change to the log first, and does not write it again where only the log has it. To bring the
        // library up to date gives the tag file what it lacks, and a photo a record of what it carries.
        if change.hasFailed || last == nil
            || isOfPhoto && (last?.isUnread == true || last?.record == .unreadable && !mayBeginRecord)
        {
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
        if isOfPhoto {
            if now.isUnread { try library.checkCanBeRead(now, library.look(at: now)) }
            if now.record == .unreadable, !mayBeginRecord { throw Problem.recordNotKnown }
        }

        if case .addNew(let tag) = change.change { try add(tag, toTheListOf: &library) }
        do {
            switch change.change {
            case .takeOffFile(let tag, let file):
                let path = PhotoPath(folder: photo.folder, filename: file)
                try library.change([path]) { $1.tags = $1.tags.without([tag]) }
            case .isThatPhoto(let missing): try library.change(photo, toBe: missing)
            default: try library.change([photo]) { _, values in change.change.apply(to: &values) }
            }
        } catch RecordsError.notAPhoto(let missing) {
            // This throws where the drive lists no photo at all just now, so that none of them is gone.
            if list == nil { list = try library.bringUpToDateWithList().list }
            // Where the other file is gone, nothing is left to do, and the next refresh tells what hides the photo.
            if missing == photo { throw RecordsError.notAPhoto(photo) }
        }
        let saved = library.withRecordsNow([last ?? now])[0]
        // After the record, so that what is restricted is never older. Where this fails, the next refresh tells why.
        try? library.readAgain()
        let restricted = library.rules.restrictedTags + (known?.restrictedTags ?? [])
        return saved.keepingRestricted(restricted, of: last ?? now, after: [change.change])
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

extension Library {
    /// Throws where nobody can find out what the photo carries, which a record that is begun now would hide for good
    /// (EDITING-10.1).
    /// - Parameter place: What a look at the place of the photo found.
    func checkCanBeRead(_ item: PhotoItem, _ place: FileInPlace) throws {
        switch place {
        // To save the change tells whether the photo is gone, or all of the library.
        case .nothing: break
        case .notDownloaded: throw ChangeSaving.Failure.isNotDownloaded
        case .file: _ = try Data(contentsOf: folder.appendingPathComponent(item.photo.path), options: .mappedIfSafe)
        }
    }
}

extension PhotoItem {
    /// Whether nobody has read what the photo carries, and it has no record, or one that maybe says only that it has a heart
    /// (RECORDS-65.1).
    var isUnread: Bool {
        guard contents == .pending else { return false }
        if case .values(let values) = record { return values.favorite != nil && values.isNothingButAHeart }
        return record == .none
    }
}
