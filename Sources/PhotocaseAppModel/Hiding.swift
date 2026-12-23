import Foundation
import PhotocaseCore

// Which photos are shown (BROWSE-28.1, BROWSE-29.1). It is decided here and nowhere else: everything on the screen is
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
    /// Whether the library is up to date, so that the two above are all there is.
    private(set) var isUpToDate: Bool

    /// The list of the last refresh, in a library that was only just opened.
    init(last list: SortedPhotos, restrictedTags: [TagPath]) {
        (all, self.restrictedTags, doubtful, isUpToDate) = (list, restrictedTags, [], false)
    }

    /// The list of a refresh that has just succeeded.
    init(refreshed list: SortedPhotos, _ found: Restrictions) {
        (all, restrictedTags, doubtful, isUpToDate) = (list, found.tags, found.files, true)
    }

    /// The library was brought up to date without a new list. What was hidden before stays so.
    mutating func hideToo(_ found: Restrictions) {
        restrictedTags += found.tags.without(restrictedTags)
        doubtful.formUnion(found.files)
        isUpToDate = true
    }

    /// The library cannot be brought up to date, so any photo could be restricted.
    mutating func cannotTell() {
        isUpToDate = false
    }

    /// A save restricted tags, or tried to, and took others off.
    mutating func saved(restricting added: [TagPath], takingOff removed: [TagPath] = []) {
        restrictedTags = restrictedTags.without(removed)
        restrictedTags += added.without(restrictedTags)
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
    private let known: KnownPhotos
    private let tagList: TagList

    init(_ known: KnownPhotos, tagList: TagList, locale: Locale) {
        (self.known, self.tagList) = (known, tagList)
        whileShowing = ShownPhotos(known.all, tagList: tagList, leavingOut: [], locale: locale)
        whileHiding = known.notHidden.map {
            ShownPhotos($0, tagList: tagList, leavingOut: known.restrictedTags, locale: locale)
        }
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

    /// What is known right after a refresh, whose list has the records as they are: a record that waits for its file can
    /// be that of a photo which has none.
    init(in library: Library, notMoved: [RecordWithoutFile]) {
        tags = library.rules.restrictedTags
        let restricted = TagSet(tags)
        for waiting in notMoved {
            let record = try? library.record(of: waiting.record)
            if record?.isRestricted(by: restricted) ?? true { files.formUnion(waiting.couldTake) }
        }
    }

    /// Brings the library up to date, and compares its files with an older list. Throws where that cannot be done.
    init(bringingUpToDate library: inout Library, comparedWith list: SortedPhotos) throws {
        let report = try library.bringUpToDate()
        self.init(in: library, notMoved: report.notMoved)
        let restricted = TagSet(tags)
        for (folder, items) in Dictionary(grouping: list.items, by: \.photo.folder) {
            let url = library.folder.appendingPathComponent(folder, isDirectory: true)
            let there = Set((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
            files.formUnion(items.map(\.photo).filter { !there.contains($0.filename) })
            do {
                let records = try library.records(in: folder).filter { $0.isRestricted(by: restricted) }
                files.formUnion(records.map { PhotoPath(folder: folder, filename: $0.filename) })
            } catch LibraryError.unreadable {
                if !tags.isEmpty { files.formUnion(items.map(\.photo)) }
            }
        }
    }
}

extension Record {
    fileprivate func isRestricted(by tags: TagSet) -> Bool {
        values.tags.contains(where: tags.covers)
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
