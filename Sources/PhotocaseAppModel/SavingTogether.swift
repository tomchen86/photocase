import Foundation
import PhotocaseCore

/// What it takes to save as one change what a person did to several photos at once (EDITING-15.1), away from the main actor:
/// to make them private, to take their private tags off, or to give them a heart or take it away.
struct GroupSaving: Sendable {
    private let photos: [PhotoPath]
    private let changes: [PhotoPath: [PhotoChange]]
    /// The photos as the app knew them before.
    private let known: [PhotoPath: PhotoItem]
    private let restrictedTags: [TagPath]
    /// Those for which the person agreed to begin a new record where nobody knows the old one.
    private let agreed: Set<PhotoPath>

    /// The photos that have the change now, with their records after that.
    private(set) var saved: [PhotoPath: PhotoItem] = [:]
    /// Why each of the others does not.
    private(set) var failed: [PhotoPath: any Error] = [:]
    /// The tag of EDITING-16.1 once the library was asked for it, and then the names that it had before.
    private(set) var privateTags: [TagPath] = []
    /// Whether the settings or the tag list were written, or maybe a part of them.
    private(set) var changedTagList = false

    /// - Parameter items: The photos after the last save of a change, where `known` does not have that yet.
    init(
        _ group: [UnsavedChange], _ items: [PhotoPath: PhotoItem], _ known: KnownPhotos?, agreed: Set<PhotoPath>
    ) {
        changes = Dictionary(grouping: group, by: \.photo).mapValues { $0.map(\.change) }
        var seen = Set<PhotoPath>()
        photos = group.map(\.photo).filter { seen.insert($0).inserted }
        self.known = (known?.items(seen) ?? [:]).merging(items.filter { seen.contains($0.key) }) { $1 }
        restrictedTags = known?.restrictedTags ?? []
        self.agreed = agreed
    }

    /// Saves the changes on top of what the records hold now (EDITING-2.1). `library` then has the tag list and the rules as
    /// they are by then.
    mutating func run(in library: inout Library) {
        var (now, gone) = ([PhotoPath: PhotoItem](), Set<PhotoPath>())
        var problem: (any Error)?
        repeat {
            do {
                problem = nil
                try save(in: &library, &now, without: gone)
            } catch RecordsError.notAPhoto(let file) where !gone.contains(file) {
                // It went just now. The next look tells whether it is the only one, or all of the library.
                gone.insert(file)
                problem = RecordsError.notAPhoto(file)
            } catch {
                problem = error
                break
            }
        } while problem != nil

        let left = photos.filter { failed[$0] == nil }
        let before = left.compactMap { photo in (known[photo] ?? now[photo]).map { (photo, $0) } }
        let records = library.withRecordsNow(before.map(\.1))
        // After the records, so that what is restricted is never older. Where this fails, the next refresh tells why.
        try? library.readAgain()
        let restricted = library.rules.restrictedTags + restrictedTags + privateTags
        for ((photo, old), item) in zip(before, records) {
            let changes = changes[photo] ?? []
            if problem != nil, !has(item, changes, restricted) { continue }
            saved[photo] = item.keepingRestricted(restricted, of: old, after: changes)
        }
        // The core writes one folder after another, and ends at the first that it cannot write.
        for photo in left where saved[photo] == nil { failed[photo] = problem ?? RecordsError.notAPhoto(photo) }
    }

    /// - Parameter now: What the look at the library's files has found of the photos.
    private mutating func save(
        in library: inout Library, _ now: inout [PhotoPath: PhotoItem], without gone: Set<PhotoPath>
    ) throws {
        // This gives a photo a record of what it carries, and a tag file what it lacks of a change that failed. It throws
        // where the drive lists no photo at all just now, so that none of them is gone.
        let report = try library.bringUpToDateWithList()
        now = report.list.items(having: Set(photos).subtracting(gone))
        failed = [:]
        for photo in photos where now[photo] == nil { failed[photo] = RecordsError.notAPhoto(photo) }
        checkThatRecordsAreKnown(now, in: library)
        let left = changes.filter { failed[$0.key] == nil }
        if left.isEmpty { return }

        if left.values.contains(where: { $0.contains { $0.privateTag != nil } }) {
            let tag = try privateTag(in: &library, report)
            let restricted = TagSet(library.rules.restrictedTags + privateTags)
            try library.change(photos.filter { left[$0] != nil }) { _, values in
                if !values.tags.contains(where: restricted.covers) { values.tags.append(tag) }
            }
            return
        }
        if case .favorite(let hasOne)? = left.values.first?.first {
            try library.change(photos.filter { left[$0] != nil }) { $1.isFavorite = hasOne }
            return
        }
        var takenOff: [PhotoPath: [TagPath]] = [:]
        for (photo, changes) in left {
            for change in changes {
                guard let tag = change.tagTakenOff else { continue }
                let name = change.file ?? photo.filename
                let file = PhotoPath(folder: photo.folder, filename: name)
                // Where another file is gone, nothing is left to do.
                if now[photo]?.files.contains(name) == true, !gone.contains(file) {
                    takenOff[file, default: []].append(tag)
                }
            }
        }
        let files = takenOff.keys.sorted { $0.path < $1.path }
        try library.change(files) { file, values in values.tags = values.tags.without(takenOff[file] ?? []) }
    }

    /// Leaves out each photo that would get a record although nobody knows what it carries, or what its record was
    /// (EDITING-9.1, EDITING-10.1).
    private mutating func checkThatRecordsAreKnown(_ now: [PhotoPath: PhotoItem], in library: Library) {
        // What the photo carries, and its record, do not matter to a change of another file.
        let changed = photos.filter { photo in changes[photo]?.contains { $0.file == nil } == true }
        for photo in changed where now[photo]?.record == .unreadable && !agreed.contains(photo) {
            failed[photo] = Problem.recordNotKnown
        }
        let unread = changed.compactMap { photo in
            now[photo].flatMap { $0.isUnread && failed[photo] == nil ? (photo, $0) : nil }
        }
        for ((photo, item), place) in zip(unread, library.look(at: unread.map(\.1))) {
            do { try library.checkCanBeRead(item, place) } catch { failed[photo] = error }
        }
    }

    /// The tag of EDITING-16.1, which the library restricts then, and has in its tag list.
    private mutating func privateTag(in library: inout Library, _ now: RefreshReport) throws -> TagPath {
        privateTags = try PrivateTag.names(in: library)
        if privateTags.isEmpty {
            var tags = Set(now.upToDate.notMoved.flatMap { $0.tags ?? [] })
            for item in now.list.items {
                tags.formUnion(item.record.values.tags)
                tags.formUnion(item.otherTags)
                for photo in item.lookAlikes { tags.formUnion(photo.tags) }
            }
            // A tag that was called so once, and has another name now, would be restricted too.
            let tag = try PrivateTag.new(besides: library.tagList.categories) { name in
                try tags.contains(where: TagSet([name] + library.otherNames(of: name)).covers)
            }
            (privateTags, changedTagList) = ([tag], true)
            var rules = library.rules
            rules.restrictedTags.append(tag)
            try library.save(rules)
        }
        let tag = privateTags[0]
        if !TagSet(library.tagList.tags).contains(tag) {
            changedTagList = true
            var tagList = library.tagList
            try tagList.addTag(tag.name, in: nil)
            try library.save(tagList)
        }
        return tag
    }

    /// Whether a photo has the changes, as its tag file has it now.
    private func has(_ item: PhotoItem, _ changes: [PhotoChange], _ restricted: [TagPath]) -> Bool {
        if item.record == .unreadable { return false }
        return changes.allSatisfy { change in
            switch change {
            case .makePrivate: item.record.values.tags.contains(where: TagSet(restricted).covers)
            case .takeOff(let tag): !TagSet(item.record.values.tags).contains(tag)
            case .takeOffFile(let tag, let file): !TagSet(item.tagsOfOthers[file] ?? []).contains(tag)
            case .favorite(let hasOne): item.record.values.isFavorite == hasOne
            default: false
            }
        }
    }
}

extension PhotoList {
    /// Those of the photos that are there, each by the file that is asked for, which can be any of its files.
    fileprivate func items(having photos: Set<PhotoPath>) -> [PhotoPath: PhotoItem] {
        var found: [PhotoPath: PhotoItem] = [:]
        for item in items {
            for name in item.files {
                let file = PhotoPath(folder: item.photo.folder, filename: name)
                if photos.contains(file) { found[file] = item }
            }
        }
        return found
    }
}
