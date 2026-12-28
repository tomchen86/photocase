import Foundation
import PhotocaseCore

// Which photos are shown (BROWSE-28.2, BROWSE-29.2). It is decided here and nowhere else: everything on the screen is
// made from a `ShownPhotos`, and `PhotosToShow` is the only one that makes them.

/// What the app knows of the photos of the open library, and which of them could be restricted.
struct KnownPhotos: Equatable, Sendable {
    /// Every photo of the last list, with the records that were read again since.
    private(set) var all: SortedPhotos
    /// Photos whose records were read again, which `all` does not have yet.
    private var changed: [PhotoPath: PhotoItem] = [:]
    /// What the last list, the library's files since then, or a save since then restrict. Only a refresh that succeeded
    /// takes one off, or the person.
    private(set) var restrictedTags: [TagPath]
    /// Photos of an older list that are not there so any more, or are restricted by now.
    private var doubtful: Set<PhotoPath> = []
    /// Those of `Restrictions`.
    private var candidates: [PhotoPath: Bool] = [:]
    /// Whether the library is up to date, so that the two above are all there is.
    private(set) var isUpToDate: Bool

    /// The list of the last refresh, in a library that was only just opened.
    init(last list: SortedPhotos, restrictedTags: [TagPath]) {
        (all, self.restrictedTags, isUpToDate) = (list, restrictedTags, false)
    }

    /// The list of a refresh that has just succeeded.
    init(refreshed list: SortedPhotos, _ found: Restrictions) {
        (all, restrictedTags, isUpToDate) = (list, found.tags, true)
        (doubtful, candidates) = (found.files, found.candidates)
    }

    /// The library was brought up to date without a new list. What was hidden before stays so.
    mutating func hideToo(_ found: Restrictions) {
        restrictedTags += found.tags.without(restrictedTags)
        doubtful.formUnion(found.files)
        candidates.merge(found.candidates) { $0 || $1 }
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
        if !new.isEmpty { candidates = candidates.mapValues { _ in true } }
    }

    /// Photos with their records as the tag files have them now, after a change to them.
    mutating func take(_ items: [PhotoItem]) {
        for item in items { changed[item.photo] = item }
    }

    /// Those of which the library's files have another record than what is known, with the one that they have. It takes a
    /// while.
    func changed(in list: PhotoList) -> [PhotoItem] {
        let found = list.byFile
        return all.items.compactMap { item in
            let old = changed[item.photo] ?? item
            guard let new = found[item.photo] else { return nil }
            var item = old
            (item.record, item.lookAlikes) = (new.record, new.lookAlikes)
            (item.otherTags, item.tagsOfOthers) = (new.otherTags, new.tagsOfOthers)
            return item == old ? nil : item
        }
    }

    /// The same with exactly the photos that a look at the library's files found, for what is known only of their tags:
    /// their order is that of now, with new ones at the end, and nothing is sorted.
    mutating func take(allOf list: PhotoList) {
        take(changed(in: list))
        let found = list.byFile
        let old = all.items.filter { found[$0.photo] != nil }.map { changed[$0.photo] ?? $0 }
        let known = Set(old.flatMap(\.allFiles))
        let items = old + list.items.filter { !known.contains($0.photo) }
        (all, changed) = (SortedPhotos(unsorted: items), [:])
    }

    /// The same, with what was taken where it belongs. What looks like a photo that was taken has its tags too from now on,
    /// and keeps those that it had until a refresh. It takes a while.
    func settled(_ locale: Locale) -> KnownPhotos {
        if changed.isEmpty { return self }
        var (settled, new, looks) = (self, changed, Looks(of: Array(changed.values)))
        for item in all.items {
            let found = looks.lookAlikes(of: item)
            if !found.isEmpty { new[item.photo, default: item].add(found) }
        }
        (settled.all, settled.changed) = (all.replacing(new, locale: locale), [:])
        return settled
    }

    /// What the app knows of a photo now, or nil where it is not there. It takes a while.
    func item(_ photo: PhotoPath) -> PhotoItem? {
        changed[photo] ?? all.items.first { $0.photo == photo }
    }

    static func == (one: KnownPhotos, other: KnownPhotos) -> Bool {
        one.all === other.all && one.changed == other.changed && one.restrictedTags == other.restrictedTags
            && one.doubtful == other.doubtful && one.candidates == other.candidates
            && one.isUpToDate == other.isUpToDate
    }

    /// The photos that can be shown while restricted ones are hidden. Nil while nobody knows which.
    fileprivate func notHidden(without madePrivate: MadePrivate) -> SortedPhotos? {
        guard isUpToDate else { return nil }
        var madePrivate = madePrivate
        return all.filter { !madePrivate.hides($0) && !isInDoubt($0) }
    }

    /// Whether one of an item's files is, but not for a record that it could belong to where a person has said that the
    /// photo is not restricted (VIEWER-24.1).
    private func isInDoubt(_ item: PhotoItem) -> Bool {
        if doubtful.isEmpty, candidates.isEmpty { return false }
        let isAnswered = item.record.values.isNotRestricted
        return item.allFiles.contains { doubtful.contains($0) || !isAnswered && candidates[$0] == true }
    }
}

/// What changes hide before they are saved: the photos that have a restricted tag by them, and what looks like one of these
/// (EDITING-7.3). A change only hides: a photo is shown for what its record says, never for what waits (EDITING-9.1).
struct MadePrivate {
    let photos: Set<PhotoPath>
    private var looks: Looks
    private let filter: PhotoFilter

    init(by changes: [UnsavedChange], of photos: ShownPhotos, _ known: KnownPhotos) {
        let restricted = TagSet(known.restrictedTags)
        let items = Dictionary(grouping: changes, by: \.photo).compactMap { photo, changes -> PhotoItem? in
            guard var item = photos.item(photo) else { return nil }
            let values = changes.reduce(into: item.record.values) { $1.change.apply(to: &$0) }
            item.record = .values(values)
            return values.tags.contains(where: restricted.covers) ? item : nil
        }
        (self.photos, looks) = (Set(items.map(\.photo)), Looks(of: items))
        filter = PhotoFilter(hiddenTags: known.restrictedTags)
    }

    /// An item with what it looks like by the changes.
    mutating func item(_ item: PhotoItem) -> PhotoItem {
        var item = item
        item.add(looks.lookAlikes(of: item))
        return item
    }

    /// Also for what is known of the item without them.
    mutating func hides(_ item: PhotoItem) -> Bool {
        photos.contains(item.photo) || !filter.matches(self.item(item))
    }
}

/// What is shown at each side of the switch. Making it takes a while, so it is there before the switch is used.
struct PhotosToShow: Sendable {
    let whileShowing: ShownPhotos
    /// Nil where no photo may be shown.
    private(set) var whileHiding: ShownPhotos?
    /// Whether that one lacks a photo of which the last list says that its record is not known.
    let hidesNotKnown: Bool
    /// The photos that have a restricted tag only by a change that is not saved yet (EDITING-7.3).
    private(set) var madePrivate: Set<PhotoPath> = []
    let tagList: TagList
    private let known: KnownPhotos
    private let locale: Locale

    var restrictedTags: [TagPath] { known.restrictedTags }

    init(_ known: KnownPhotos, _ changes: [UnsavedChange], tagList: TagList, locale: Locale) {
        (self.known, self.tagList, self.locale) = (known, tagList, locale)
        whileShowing = ShownPhotos(known.all, tagList: tagList, leavingOut: [], locale: locale)
        hidesNotKnown =
            known.isUpToDate && !known.restrictedTags.isEmpty
            && known.all.items.contains { $0.record == .unreadable }
        hide(madePrivate(by: changes))
    }

    private func madePrivate(by changes: [UnsavedChange]) -> MadePrivate {
        MadePrivate(by: changes, of: whileShowing, known)
    }

    private mutating func hide(_ new: MadePrivate) {
        madePrivate = new.photos
        whileHiding = known.notHidden(without: new).map {
            ShownPhotos($0, tagList: tagList, leavingOut: known.restrictedTags, locale: locale)
        }
    }

    /// Hides at once what these changes make private.
    mutating func take(_ changes: [UnsavedChange]) {
        let new = madePrivate(by: changes)
        if new.photos != madePrivate { hide(new) }
    }

    /// Whether a photo of the list is hidden while restricted ones are.
    func hides(_ photo: PhotoPath, with changes: [UnsavedChange]) -> Bool {
        var new = madePrivate(by: changes)
        return whileHiding?.item(photo).map { new.hides($0) } ?? true
    }

    /// An item with what it looks like once these changes are saved.
    func item(_ item: PhotoItem, with changes: [UnsavedChange]) -> PhotoItem {
        var new = madePrivate(by: changes)
        return new.item(item)
    }

    /// Whether they would be the same again.
    func areMade(from known: KnownPhotos, _ changes: [UnsavedChange], tagList: TagList) -> Bool {
        self.known == known && self.tagList.isSame(as: tagList)
            && madePrivate == madePrivate(by: changes).photos
    }
}

/// What the library's files restrict, whatever the last list says.
struct Restrictions: Sendable {
    var tags: [TagPath]
    /// The photos of an older list that are not there so any more, or are restricted by now.
    private(set) var files: Set<PhotoPath> = []
    /// The files that could take a record that waits for its own, and whether one of these is restricted, or may be.
    private(set) var candidates: [PhotoPath: Bool] = [:]

    /// What is known right after a refresh, whose list has the records as they are: a record that waits for its file can
    /// be that of a photo which has none. Reads no file again, since the restricted tags could then be older than a record.
    /// The tags of `before` count as restricted too.
    init(in library: Library, notMoved: [RecordWithoutFile], before: [TagPath] = []) {
        tags = library.rules.restrictedTags
        let restricted = TagSet(tags + before)
        for waiting in notMoved {
            let isRestricted = waiting.tags?.contains(where: restricted.covers) ?? true
            candidates.merge(waiting.couldTake.map { ($0, isRestricted) }) { $0 || $1 }
        }
    }

    /// Brings the library up to date, and compares its files with an older list: a photo of that one stays if one that is
    /// there now has the same file and is not hidden. A tag that is known to be restricted counts also where the library no
    /// longer says so: where another device gives it a new name just then, its settings can come after the records were
    /// read. Throws where that cannot be done.
    init(bringingUpToDate library: inout Library, comparedWith known: KnownPhotos) throws {
        let now = try library.bringUpToDateWithList()
        self.init(in: library, broughtUpToDate: now, comparedWith: known)
    }

    /// - Parameter now: What the library was brought up to date with.
    init(in library: Library, broughtUpToDate now: RefreshReport, comparedWith known: KnownPhotos) {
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
    /// With the restricted tags that the app knew the photo to have, where the tag files, which were read again, have none.
    /// Only a log can have one yet (ADR-0018), until the next refresh writes it, and the photo would show until then.
    /// - Parameter changes: What the person changed since the app knew `old`.
    func keepingRestricted(_ restricted: [TagPath], of old: PhotoItem, after changes: [PhotoChange]) -> PhotoItem {
        keepingRestricted(restricted, of: old.without(tagsTakenOffFiles: changes), but: changes.flatMap(\.takenOff))
    }

    /// - Parameter takenOff: What the person took off the photo since the app knew `old`.
    func keepingRestricted(_ restricted: [TagPath], of old: PhotoItem, but takenOff: [TagPath]) -> PhotoItem {
        guard PhotoFilter(hiddenTags: restricted).matches(withoutLooks) else { return self }
        let covered = TagSet(restricted)
        func kept(_ tags: [TagPath]) -> [TagPath] { tags.filter(covered.covers).without(takenOff) }
        var (item, values) = (self, record.values)
        values.tags += kept(old.record.values.tags)
        if values != record.values { item.record = .values(values) }
        item.otherTags += kept(old.otherTags)
        for (file, tags) in old.tagsOfOthers where !kept(tags).isEmpty {
            item.tagsOfOthers[file, default: []] += kept(tags).without(item.tagsOfOthers[file] ?? [])
        }
        return item
    }

    /// The item without the tags that these changes take off its other files (VIEWER-29.1).
    func without(tagsTakenOffFiles changes: [PhotoChange]) -> PhotoItem {
        var item = self
        for case .takeOffFile(let tag, let file) in changes {
            item.tagsOfOthers[file] = item.tagsOfOthers[file]?.without([tag])
            if !TagSet(item.tagsOfOthers.values.flatMap(\.self)).contains(tag) {
                item.otherTags = item.otherTags.without([tag])
            }
        }
        return item
    }

    /// The item as it would be if it looked like no other photo.
    var withoutLooks: PhotoItem {
        var item = self
        item.lookAlikes = []
        return item
    }

    fileprivate var allFiles: [PhotoPath] {
        [photo] + files.map { PhotoPath(folder: photo.folder, filename: $0) }
    }
}

extension PhotoList {
    /// Each photo by any of its files, since any of several can be the main one.
    fileprivate var byFile: [PhotoPath: PhotoItem] {
        Dictionary(items.flatMap { item in item.allFiles.map { ($0, item) } }, uniquingKeysWith: { first, _ in first })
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
