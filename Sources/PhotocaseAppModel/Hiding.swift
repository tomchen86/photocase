import Foundation
import PhotocaseCore

// Which photos are shown (BROWSE-28.2, BROWSE-29.2). It is decided here and nowhere else: everything on the screen is
// made from a `ShownPhotos`, and `PhotosToShow` is the only one that makes them.

/// What the app knows of the photos of the open library, and which of them could be restricted.
struct KnownPhotos: Equatable, Sendable {
    /// Every photo of the last list.
    let all: SortedPhotos
    /// What the last list, the library's files since then, or a save since then restrict. Only a refresh that succeeded
    /// takes one off, or the person.
    private(set) var restrictedTags: [TagPath]
    /// Files that were found to be restricted, or of which nobody can tell.
    private(set) var doubtful: Set<PhotoPath>
    /// Those that could be the photo of a record that waits for its file, whatever its tags are.
    private var candidates: Set<PhotoPath> = []
    /// Whether the library is up to date, so that the two above are all there is.
    private(set) var isUpToDate: Bool

    /// The list of the last refresh, in a library that was only just opened.
    init(last list: SortedPhotos, restrictedTags: [TagPath]) {
        (all, self.restrictedTags, doubtful, isUpToDate) = (list, restrictedTags, [], false)
    }

    /// The list of a refresh that has just succeeded.
    init(refreshed list: SortedPhotos, _ found: Restrictions) {
        (all, restrictedTags, doubtful, isUpToDate) = (list, found.tags, found.files, true)
        candidates = found.candidates
    }

    /// The library was brought up to date without a new list. What was hidden before stays so.
    mutating func hideToo(_ found: Restrictions) {
        restrictedTags += found.tags.without(restrictedTags)
        doubtful.formUnion(found.files)
        candidates.formUnion(found.candidates)
        isUpToDate = true
    }

    /// The library cannot be brought up to date, so any photo could be restricted.
    mutating func cannotTell() {
        isUpToDate = false
    }

    /// A save restricted tags, or tried to, and took others off.
    mutating func saved(restricting added: [TagPath], takingOff removed: [TagPath] = []) {
        restrictedTags = restrictedTags.without(removed)
        let new = added.without(restrictedTags)
        restrictedTags += new
        // Until the refresh after the save, nobody knows whether a record that waits has one of these.
        if !new.isEmpty { doubtful.formUnion(candidates) }
    }

    static func == (one: KnownPhotos, other: KnownPhotos) -> Bool {
        one.all === other.all && one.restrictedTags == other.restrictedTags && one.doubtful == other.doubtful
            && one.isUpToDate == other.isUpToDate
    }

    /// The photos that can be shown while restricted ones are hidden. Nil while nobody knows which.
    fileprivate var notHidden: SortedPhotos? {
        guard isUpToDate else { return nil }
        let filter = PhotoFilter(hiddenTags: restrictedTags)
        return all.filter { item in
            filter.matches(item) && (doubtful.isEmpty || !item.allFiles.contains(where: doubtful.contains))
        }
    }
}

/// What is shown at each side of the switch. Making it takes a while, so it is there before the switch is used.
struct PhotosToShow: Sendable {
    let whileShowing: ShownPhotos
    /// Nil where no photo may be shown.
    let whileHiding: ShownPhotos?
    /// Whether that one lacks a photo of which the last list says that its record is not known.
    let hidesNotKnown: Bool
    private let known: KnownPhotos
    private let tagList: TagList

    init(_ known: KnownPhotos, tagList: TagList, locale: Locale) {
        (self.known, self.tagList) = (known, tagList)
        whileShowing = ShownPhotos(known.all, tagList: tagList, leavingOut: [], locale: locale)
        whileHiding = known.notHidden.map {
            ShownPhotos($0, tagList: tagList, leavingOut: known.restrictedTags, locale: locale)
        }
        hidesNotKnown =
            whileHiding != nil && !known.restrictedTags.isEmpty
            && known.all.items.contains { $0.record == .unreadable }
    }

    /// Whether they would be the same again.
    func areMade(from known: KnownPhotos, tagList: TagList) -> Bool {
        self.known == known && self.tagList.isSame(as: tagList)
    }
}

/// What the library's files restrict, whatever the last list says.
struct Restrictions: Sendable {
    var tags: [TagPath]
    var files: Set<PhotoPath> = []
    /// The files that could take a record that waits for its own.
    private(set) var candidates: Set<PhotoPath> = []

    /// What is known right after a refresh, whose list has the records as they are: a record that waits for its file can
    /// be that of a photo which has none. Reads no file again, since the restricted tags could then be older than a record.
    /// The tags of `before` count as restricted too.
    init(in library: Library, notMoved: [RecordWithoutFile], before: [TagPath] = []) {
        tags = library.rules.restrictedTags
        let restricted = TagSet(tags + before)
        for waiting in notMoved {
            candidates.formUnion(waiting.couldTake)
            if waiting.tags?.contains(where: restricted.covers) ?? true { files.formUnion(waiting.couldTake) }
        }
    }

    /// Brings the library up to date, and compares its files with an older list: a photo of that one stays if one that is
    /// there now has the same file and is not hidden. A tag that is known to be restricted counts also where the library no
    /// longer says so: where another device gives it a new name just then, its settings can come after the records were
    /// read. Throws where that cannot be done.
    init(bringingUpToDate library: inout Library, comparedWith known: KnownPhotos) throws {
        let now = try library.bringUpToDateWithList()
        self.init(in: library, notMoved: now.upToDate.notMoved, before: known.restrictedTags)
        let filter = PhotoFilter(hiddenTags: tags + known.restrictedTags)
        var shown: [PhotoPath: PhotoItem] = [:]
        for item in now.list.items where filter.matches(item) { for file in item.allFiles { shown[file] = item } }
        // A run can have moved a photo away and hidden it, and have given its name to another one.
        for old in known.all.items where !(shown[old.photo].map { library.has(old, stillIn: $0) } ?? false) {
            files.insert(old.photo)
        }
    }
}

extension PhotoItem {
    fileprivate var allFiles: [PhotoPath] {
        [photo] + files.map { PhotoPath(folder: photo.folder, filename: $0) }
    }
}

extension ShownPhotos? {
    /// Whether a text may name a file of the library while restricted photos are hidden: one of the library's own, or a
    /// tag file in a folder that is shown.
    func mayName(_ file: String) -> Bool {
        if Library.isOwnFile(file) { return true }
        guard let folder = Library.folder(ofTagFile: file) else { return false }
        return folder.isEmpty || self?.row(of: .folder(folder)) != nil
    }
}
