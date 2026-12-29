import Foundation
import PhotocaseCore

/// A change of the categories and tags, as a person asks for it (`docs/specs/tag-manager/spec.md`).
enum TagEdit: Equatable, Sendable {
    case add(TagListItem.Kind, String, in: TagPath?)
    case rename(TagPath, to: String)
    case move(TagPath, to: TagPath?)
    case merge(TagPath, into: TagPath)
    case delete(TagPath)
    /// Deletes or moves several tags at once (TAGMANAGER-20.1).
    case several(SeveralTags)
    case pin(TagPath)
    case unpin(TagPath)
    /// Before another pin, or to the end.
    case movePin(TagPath, before: TagPath?)
    /// Gives a category what is not nil.
    case style(TagPath, color: String?, icon: String?)
    /// Adds what the tag list lacks of a template, with or without its rules. Nil until the person has chosen that.
    case apply(TemplateToApply, TemplateUse?)

    /// The category or the tag that it is about, which has to be there.
    var item: TagPath? {
        switch self {
        case .add, .several, .apply: nil
        case .rename(let item, _), .move(let item, _), .merge(let item, _), .delete(let item), .pin(let item),
            .unpin(let item), .movePin(let item, _), .style(let item, _, _):
            item
        }
    }

    /// The category or the tag that something goes into, which has to be there too.
    var destination: TagPath? {
        switch self {
        case .add(_, _, let category), .move(_, let category): category
        case .merge(_, let into): into
        case .rename, .delete, .several, .pin, .unpin, .movePin, .style, .apply: nil
        }
    }

    /// The path that the item has afterwards. Nil where that is gone, or stays where it is.
    var target: TagPath? {
        switch self {
        case .add(_, let name, let category): category.holding(name)
        case .rename(let item, let name): item.above.holding(name)
        case .move(let item, let category): category.holding(item.name)
        case .merge(_, let into): into
        case .delete, .several, .pin, .unpin, .movePin, .style, .apply: nil
        }
    }

    /// The changes of one category or one tag that it is made of.
    var parts: [TagEdit] {
        if case .several(let several) = self { several.edits } else { [self] }
    }

    /// Whether photos change with it.
    var isOfPhotos: Bool {
        switch self {
        case .rename, .move, .merge, .delete, .several: true
        case .add, .pin, .unpin, .movePin, .style, .apply: false
        }
    }

    /// Where it takes a category or a tag. Nil where it is gone afterwards.
    func follow(_ tag: TagPath) -> TagPath? {
        if case .several(let several) = self {
            guard let edit = several.edit(of: tag) else { return tag }
            return edit.follow(tag)
        }
        guard isOfPhotos, let item, tag.isOrIsIn(item) else { return tag }
        return target.map { TagPath(names: $0.names + tag.names.dropFirst(item.names.count)) }
    }
}

/// Tags that are deleted, or moved into one category or out of all of them, in the order in which they were listed.
struct SeveralTags: Equatable, Sendable {
    /// Each one of `delete`, `move`, and `merge`, about another tag.
    let edits: [TagEdit]
    /// By the keys of the tags. There can be hundreds, and each tag of each photo is looked up.
    private let places: [[String]: Int]

    init(_ edits: [TagEdit]) {
        self.edits = edits
        let keys = edits.enumerated().compactMap { place, edit in edit.item.map { ($0.key, place) } }
        places = Dictionary(keys, uniquingKeysWith: { first, _ in first })
    }

    /// The change that is about a tag, or about the one that it is in.
    func edit(of tag: TagPath) -> TagEdit? {
        let key = tag.key
        return key.indices.lazy.compactMap { places[Array(key[...$0])] }.first.map { edits[$0] }
    }
}

/// A template as it was when the person chose it, so that nothing is applied that they were not told.
struct TemplateToApply: Equatable, Sendable {
    let template: Template

    static func == (one: TemplateToApply, other: TemplateToApply) -> Bool {
        one.template.name == other.template.name && one.template.rules == other.template.rules
            && one.template.tagList.isSame(as: other.template.tagList)
    }

    /// Whether a library has all that applying it gives.
    func isIn(_ library: Library, _ use: TemplateUse?) -> Bool {
        var tagList = library.tagList
        guard (try? tagList.addMissing(from: template.tagList)) != nil, tagList.isSame(as: library.tagList) else {
            return false
        }
        return use != .everything || library.rules.differences(from: template.rules).isEmpty
    }
}

extension OrganizingRules {
    enum Rule: CaseIterable {
        case folder, screenshotsFolder, renaming, filename, agentInstructions, restrictedTags
    }

    /// The rules that others have different, however the names of tags are written.
    func differences(from other: OrganizingRules) -> [Rule] {
        Rule.allCases.filter { rule in
            switch rule {
            case .folder: folderRule != other.folderRule
            case .screenshotsFolder: screenshotsFolderRule != other.screenshotsFolderRule
            case .renaming: renaming != other.renaming
            case .filename: filenameRule != other.filenameRule
            case .agentInstructions: agentInstructions != other.agentInstructions
            case .restrictedTags: Set(restrictedTags.map(\.key)) != Set(other.restrictedTags.map(\.key))
            }
        }
    }
}

extension TagPath? {
    /// What has a name in this category, or in none.
    fileprivate func holding(_ name: String) -> TagPath { TagPath(names: (self?.names ?? []) + [name]) }
}

extension PhotoChange {
    /// The same after a change of the categories and tags (TAGMANAGER-11.1). Nil where nothing is left of it.
    /// - Parameter tags: Those that the photo, or the other file that is changed, had before that.
    func following(_ edits: [TagEdit], of tags: [TagPath]) -> PhotoChange? {
        func follow(_ tag: TagPath) -> TagPath? {
            edits.reduce(Optional(tag)) { tag, edit in tag.flatMap(edit.follow) }
        }
        // One keeps a tag into which the one was merged that was taken off.
        func followOff(_ tag: TagPath) -> TagPath? {
            follow(tag).flatMap { new in tags.contains { $0.key != tag.key && follow($0)?.key == new.key } ? nil : new }
        }
        return switch self {
        case .rating, .text, .notRestricted, .favorite: self
        case .isThatPhoto(let missing):
            .isThatPhoto(LookAlike(photo: missing.photo, tags: missing.tags.compactMap(follow)))
        case .add(let tag): follow(tag).map(PhotoChange.add)
        case .addNew(let tag): follow(tag).map(PhotoChange.addNew)
        case .takeOff(let tag): followOff(tag).map(PhotoChange.takeOff)
        // The photo stays private also where the tag is gone. The save makes it anew.
        case .makePrivate(let tag): .makePrivate(follow(tag) ?? tag)
        case .takeOffFile(let tag, let file): followOff(tag).map { .takeOffFile($0, file) }
        }
    }
}

/// What became of the categories and tags that a person renamed, moved, merged, or deleted since the library was opened.
struct TagFates {
    private struct Fate {
        var old: TagPath
        var now: TagPath?
        /// Whether a refresh brought the old one back.
        var isBack = false
    }

    private var fates: [[String]: Fate] = [:]

    /// - Parameter items: Those that were there before the change.
    mutating func note(_ edit: TagEdit, of items: [TagListItem]) {
        for (key, fate) in fates { fates[key]?.now = fate.now.flatMap(edit.follow) }
        for item in items.map(\.path) {
            let now = edit.follow(item)
            guard now?.key != item.key else { continue }
            fates[item.key] = Fate(old: item, now: now)
            now.map { noteAdded($0) }
        }
        edit.target.map { noteAdded($0) }
        if case .apply(let applied, _) = edit, !fates.isEmpty {
            for item in applied.template.tagList.categories + applied.template.tagList.tags { noteAdded(item) }
        }
    }

    /// The person made one of this path.
    mutating func noteAdded(_ tag: TagPath) {
        fates[tag.key] = nil
    }

    /// Where a category or a tag is now that a line has which is a moment behind. Nil where it is gone.
    func now(_ tag: TagPath) -> TagPath? {
        fates[tag.key].map(\.now) ?? tag
    }

    /// Those of the old ones that are there again (TAGMANAGER-13.1), each once until it is gone again.
    /// - Parameter items: What is there now.
    mutating func comeBack(among items: [TagListItem]) -> [TagPath] {
        let there = TagSet(items.map(\.path))
        for (key, fate) in fates where fate.isBack && !there.contains(fate.old) { fates[key]?.isBack = false }
        return items.map(\.path).filter { tag in
            guard fates[tag.key]?.isBack == false else { return false }
            fates[tag.key]?.isBack = true
            return true
        }
    }
}
