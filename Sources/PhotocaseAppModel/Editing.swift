import Foundation
import PhotocaseCore

// What a person changes of the open photo (`docs/specs/editing/spec.md`).

/// A field of the details in which a person types.
public enum EditedText: Sendable, CaseIterable {
    case title, description, source
    /// The field for a tag. Its text is in `TagEntry`, and comes with `typeTag`.
    case tag
}

/// The field for a tag, with what is offered for the text in it (EDITING-4.1).
public struct TagEntry: Equatable, Sendable {
    public var text: String
    /// The tags to add, the best one first.
    public var offered: [PlaceRow]
    /// What the line says that adds a tag of this name, or nil where there is none.
    public var new: String?
    /// Why the text cannot be a name.
    public var problem: String?
    /// The categories in which a tag of this name can be made, in the order of `allTags`.
    public var categories: [PlaceRow]

    public init(
        text: String = "", offered: [PlaceRow] = [], new: String? = nil, problem: String? = nil,
        categories: [PlaceRow] = []
    ) {
        self.text = text
        self.offered = offered
        self.new = new
        self.problem = problem
        self.categories = categories
    }
}

/// What a person does to the open photo, of which the app can have to ask first (EDITING-9.1).
enum Editing {
    case change(PhotoChange)
    case typing(EditedText)
}

/// The field in which the person is. A refresh leaves it as it is (EDITING-2.1).
struct Typing {
    let field: EditedText
    let photo: PhotoPath
    /// What the field had when the person went into it, or when it was saved last.
    var saved: String
    var text: String
    /// Saves the text once nothing was typed for two seconds.
    var saving: Task<Void, Never>?
}

extension AppModel {
    // MARK: Changes

    private var openItem: PhotoItem? { viewing.flatMap { shown?.item($0.photo) } }

    /// The record of a photo with the changes that are not saved yet.
    func values(of item: PhotoItem) -> RecordValues {
        open?.changes.values(of: item) ?? item.record.values
    }

    var rating: Int { openItem.map { values(of: $0).rating } ?? 0 }

    /// - Parameter stars: From 0, which is no rating, to 5.
    public func rate(_ stars: Int) {
        edit(.change(.rating(stars)))
    }

    /// Adds a tag that is offered. The line can be a moment behind a change of the tags (TAGMANAGER-11.1).
    public func add(_ tag: TagPath) {
        now(tag).map(give)
    }

    private func give(_ tag: TagPath) {
        edit(.change(.add(tag)))
    }

    public func takeOff(_ tag: TagPath) {
        now(tag).map { edit(.change(.takeOff($0))) }
    }

    /// Where a category or a tag of a line is now that the person changed, or nil where it is gone.
    public func now(_ tag: TagPath) -> TagPath? { open.flatMap { $0.now(tag) } }

    /// Adds the tag that was pressed among `allTags`, or takes it off. Nothing where it is a category.
    /// - Parameter photo: The one for which the tree was opened. Nothing where it is not open any more.
    public func pick(_ tag: TagPath, for photo: PhotoPath) {
        guard photo == viewing?.photo, let item = openItem, let tag = now(tag), isTag(.tag(tag)) else { return }
        if TagSet(values(of: item).tags).contains(tag) { takeOff(tag) } else { add(tag) }
    }

    /// Whether a line of `allTags` can be picked, and is no category.
    public func isTag(_ place: Place) -> Bool {
        shown?.tags.contains { $0.place == place } == true
    }

    /// Does what a person begins, unless the app has to ask first.
    func edit(_ editing: Editing) {
        guard viewer?.canChange == true, let item = openItem, let open else { return }
        guard item.record == .unreadable, !open.changes.agreed.contains(item.photo) else { return begin(editing) }
        // The name of a tag can be typed before that, since nothing is changed by it.
        if case .typing(.tag) = editing { return begin(editing) }
        begin(Wish(.beginRecord(for: item.photo, with: editing)))
        question = Question(
            title: text("為「\(item.name)」建立新的記錄？"),
            text: text("現在讀不到「\(item.name)」的標籤。更改會開始一份新的記錄，裡面沒有它原本的標籤和文字。"),
            agree: text("建立新的記錄"))
    }

    func begin(_ editing: Editing) {
        guard let item = openItem else { return }
        switch editing {
        case .typing(let field): begin(field, of: item)
        case .change(let change): make(change, of: item)
        }
    }

    private func make(_ change: PhotoChange, of item: PhotoItem) {
        let before = values(of: item)
        var after = before
        change.apply(to: &after)
        if change.line == .tags { viewing?.tagText = "" }
        // The tag list can lack a tag that the photo has, and another file can have one that it lacks.
        if after != before || change.isOfTagList || change.file != nil {
            open?.change(item.photo, change)
            noteUnsaved()
        }
        // The photo can have become private by its tags (EDITING-7.3).
        if change.line == .tags { showPhotos() } else { showViewer() }
        showTexts()
    }

    // MARK: Texts

    /// The person is in a field.
    public func beginTyping(_ text: EditedText) {
        guard viewer?.details != nil, typing?.field != text else { return }
        endTyping()
        edit(.typing(text))
    }

    private func begin(_ field: EditedText, of item: PhotoItem) {
        let text =
            switch field {
            case .title: values(of: item).title
            case .description: values(of: item).description
            case .source: values(of: item).source
            case .tag: ""
            }
        typing = Typing(field: field, photo: item.photo, saved: text, text: text)
        showViewer()
    }

    /// The field that the person is in has this text now, without a word that an input method has not finished.
    public func type(_ text: String) {
        guard let field = typing?.field, field != .tag else { return }
        typing?.saving?.cancel()
        typing?.text = text
        typing?.saving = Task {
            try? await surroundings.clock.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            saveTyped()
            showViewer()
            showTexts()
        }
        showViewer()
    }

    /// The person left the field, or pressed Return in it.
    public func endTyping() {
        guard typing != nil else { return }
        leaveField()
        showViewer()
        showTexts()
    }

    /// Saves the whole text of the field and has nobody in it any more. The system finishes a word then as it stands.
    func leaveField() {
        if let text = textInField?(), typing?.field != .tag { typing?.text = text }
        saveTyped()
        (typing, textInField) = (nil, nil)
    }

    /// Saves the text of the field, in which the person can stay, as where they go to another app. A record that got lost
    /// meanwhile keeps the change waiting (EDITING-9.1).
    public func saveTyped() {
        guard var typing else { return }
        typing.saving?.cancel()
        if typing.text != typing.saved {
            open?.change(typing.photo, .text(typing.field, typing.text))
            typing.saved = typing.text
            noteUnsaved()
        }
        self.typing = typing
    }

    // MARK: Tags by their names

    /// The field for a tag has this text now.
    public func typeTag(_ text: String) {
        guard viewer?.canChange == true else { return }
        viewing?.tagText = text
        showViewer()
    }

    /// Return in the field for a tag, or a press on the line for a new one.
    public func addTypedTag() {
        guard let item = openItem, let name = typedName, !name.contains("|") else { return }
        give(tag(named: name, for: item))
    }

    /// Makes a tag of the name in the field in a category of the tag list, and adds it.
    public func addTypedTag(in category: TagPath) {
        guard let name = typedName, !name.contains("|"), let category = now(category) else { return }
        let new = TagPath(names: category.names + [name])
        let listed = shown?.tags.lazy.compactMap(\.place.tag).first { $0.key == new.key }
        edit(.change(listed.map(PhotoChange.add) ?? .addNew(new)))
    }

    /// The field for a tag has the new name of the one that it named, or nothing where that is gone (TAGMANAGER-11.1).
    /// - Parameter now: Where a tag is after the change. `shown` is from before.
    func followTypedTag(_ now: (TagPath) -> TagPath?) {
        guard let name = typedName else { return }
        func isNamed(_ tag: TagPath) -> Bool { TagList.isSameName(tag.name, name) }
        func tags(_ photos: ShownPhotos?) -> [TagPath] { (photos?.tags ?? []).compactMap(\.place.tag) }
        guard let old = tags(shown).first(where: isNamed),
            !tags(open?.photos(hiding: kept.hidesRestricted)).contains(where: isNamed)
        else { return }
        let new = now(old)
        if new?.key != old.key { viewing?.tagText = new?.name ?? "" }
    }

    private var typedName: String? {
        let name = viewing?.tagText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    /// The tag that a person means by a whole name (EDITING-4.1, EDITING-6.1).
    private func tag(named name: String, for item: PhotoItem) -> TagPath {
        func isNamed(_ tag: TagPath) -> Bool { TagList.isSameName(tag.names.last ?? "", name) }
        let own = values(of: item).tags
        let offered = (shown?.tags ?? []).compactMap(\.place.tag).without(own)
        if let tag = offered.first(where: isNamed) ?? own.first(where: isNamed) { return tag }
        // Nothing on the screen tells that there is one which is hidden, but the photo gets it, and goes.
        let restricted = TagSet(open?.restrictedTags ?? [])
        let everything = open?.photos?.whileShowing
        let tags = (everything?.tags ?? []).compactMap(\.place.tag).filter(restricted.covers)
        // A category can be restricted too, and is no tag.
        let others = (open?.restrictedTags ?? []).without((everything?.categories ?? []).compactMap(\.place.tag))
        return (tags + others).first(where: isNamed) ?? TagPath(names: [name])
    }

    /// What the field for a tag offers for a text (EDITING-4.1).
    func tagEntry(for text: String) -> TagEntry {
        var entry = TagEntry(text: text)
        guard let shown, let item = openItem, let name = typedName else { return entry }
        if name.contains("|") {
            entry.problem = PhotocaseAppModel.text("標籤的名稱裡不能有「|」。")
            return entry
        }
        let own = values(of: item).tags
        let ownTags = TagSet(own)
        let rows = shown.tags.filter { $0.place.tag.map(ownTags.contains) == false }
        let typed = ComparedText(name)
        var groups: [[PlaceRow]] = [[], [], []]
        for row in rows {
            let names = (row.place.tag?.names ?? []).map(ComparedText.init)
            guard let last = names.last else { continue }
            if typed.begins(last) {
                groups[0].append(row)
            } else if typed.isIn(last) {
                groups[1].append(row)
            } else if names.dropLast().contains(where: typed.isIn) {
                groups[2].append(row)
            }
        }
        entry.offered = Array(groups.joined().prefix(8))
        func isNamed(_ tag: TagPath?) -> Bool { TagList.isSameName(tag?.names.last ?? "", name) }
        if !own.contains(where: isNamed), !rows.contains(where: { isNamed($0.place.tag) }) {
            entry.new = PhotocaseAppModel.text("新增「\(name)」")
        }
        let categories = shown.categories.compactMap(\.place.tag)
        entry.categories = shown.categories.filter { row in
            guard let category = row.place.tag else { return false }
            return !TagSet(categories).contains(TagPath(names: category.names + [name]))
        }
        return entry
    }
}
