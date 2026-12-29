import Foundation
import PhotocaseCore

// What a person sees and enters while they arrange the categories and tags (`docs/specs/tag-manager/spec.md`), as
// values.

/// All Tags, or a category that was opened there.
public struct TagPage: Equatable, Sendable {
    public struct Lines: Equatable, Sendable {
        public var title: String
        public var rows: [PlaceRow]

        public init(title: String, rows: [PlaceRow]) {
            self.title = title
            self.rows = rows
        }
    }

    public var title: String
    /// The path of the category that this one is in. Nil at the top.
    public var path: String?
    /// The line with `path` and the numbers of the category, which a Mac shows under its name. Nil for All Tags.
    public var numbers: String?
    /// The line that shows the photos of the category. Nil for All Tags.
    public var photos: PlaceRow?
    /// The categories directly in it, each with those in it as `inside`, for the list of a Mac.
    public var categories: Lines
    /// The tags directly in it.
    public var tags: Lines
    /// The line that leads to the names that are used more than once, with how many there are, or nil where there are
    /// none.
    public var sameNames: PlaceRow?
    /// What stands there when there is nothing in it.
    public var emptyText: String?

    public init(
        title: String, path: String? = nil, numbers: String? = nil, photos: PlaceRow? = nil, categories: Lines,
        tags: Lines,
        sameNames: PlaceRow? = nil, emptyText: String? = nil
    ) {
        self.title = title
        self.path = path
        self.numbers = numbers
        self.photos = photos
        self.categories = categories
        self.tags = tags
        self.sameNames = sameNames
        self.emptyText = emptyText
    }
}

/// The names that are used more than once, with who has them.
public struct SameNames: Equatable, Sendable {
    public struct Group: Equatable, Sendable {
        /// Each with its path as the title, and whether it is a category or a tag as the detail.
        public var rows: [PlaceRow]

        public init(rows: [PlaceRow]) {
            self.rows = rows
        }
    }

    public var title: String
    /// What counts as the same name, and what can be left as it is.
    public var text: String
    public var groups: [Group]
    /// What stands there when there is none.
    public var emptyText: String?

    public init(title: String, text: String, groups: [Group], emptyText: String? = nil) {
        self.title = title
        self.text = text
        self.groups = groups
        self.emptyText = emptyText
    }
}

/// What a person can do with a category or a tag.
public enum TagAction: Hashable, Sendable {
    case showPhotos, addTag, addCategory, pin, unpin
    /// Opens the menu for its colour and its icon (`AppModel.styleMenu`).
    case style
    case rename, move
    /// Merges it into another one of the same name.
    case merge(into: TagPath)
    case delete
}

public struct TagMenuItem: Equatable, Sendable {
    public var action: TagAction
    public var title: String

    public init(action: TagAction, title: String) {
        self.action = action
        self.title = title
    }
}

/// The colours and icons for a category, with those that it has.
public struct StyleMenu: Equatable, Sendable {
    public var style: CategoryStyle
    /// By the name that the tag list keeps, such as `red`.
    public var colors: [SortMenu.Choice<String>]
    /// By the name of the system's symbol, which is also what the tag list keeps.
    public var icons: [String]

    public init(style: CategoryStyle, colors: [SortMenu.Choice<String>], icons: [String]) {
        self.style = style
        self.colors = colors
        self.icons = icons
    }
}

/// What a person enters while they add, rename, or move a category or a tag. A Mac shows the name of one that is renamed as
/// a field in its line.
public struct TagForm: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case addTag, addCategory
        case rename(TagPath)
        case move(TagPath)
    }

    public var kind: Kind
    public var title: String
    /// What a category, or a tag, is for, or how many photos change with one that is renamed or moved.
    public var text: String?
    public var name: String
    /// The category that it goes into. Nil is none. One that is moved has the present one at first, which is not among
    /// `categories`.
    public var category: TagPath?
    /// The categories to choose from. Empty where it is renamed.
    public var categories: [SortMenu.Choice<TagPath?>]
    /// Why it cannot be saved like this.
    public var problem: String?
    /// What the button that saves it says.
    public var agree: String
    /// False while it is saved.
    public var canEnter: Bool
    public var canSave: Bool

    public init(
        kind: Kind, title: String, text: String? = nil, name: String = "", category: TagPath? = nil,
        categories: [SortMenu.Choice<TagPath?>] = [], problem: String? = nil,
        agree: String, canEnter: Bool = true,
        canSave: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.text = text
        self.name = name
        self.category = category
        self.categories = categories
        self.problem = problem
        self.agree = agree
        self.canEnter = canEnter
        self.canSave = canSave
    }
}

/// What a person entered so far in `AppModel.tagForm`.
struct EditedTag {
    private(set) var kind: TagForm.Kind
    var name = ""
    var category: TagPath?
    /// Why it could not be saved like this, until they enter something else.
    var refusal: OpenLibrary.TagRefusal?

    init(_ kind: TagForm.Kind, in category: TagPath? = nil) {
        (self.kind, self.category) = (kind, category)
        if case .rename(let item) = kind { name = item.shownName }
        if case .move(let item) = kind { self.category = item.above }
    }

    /// The one that has to be there, which is renamed or moved.
    var item: TagPath? {
        switch kind {
        case .addTag, .addCategory: nil
        case .rename(let item), .move(let item): item
        }
    }

    /// What is saved, or nil while something is missing.
    var edit: TagEdit? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .addTag: return name.isEmpty ? nil : .add(.tag, name, in: category)
        case .addCategory: return name.isEmpty ? nil : .add(.category, name, in: category)
        case .rename(let item): return name.isEmpty ? nil : .rename(item, to: name)
        case .move(let item): return category?.key == item.above?.key ? nil : .move(item, to: category)
        }
    }

    /// Goes on with what became of its item and its category. One that is gone stays, and the form says so.
    mutating func follow(_ now: (TagPath) -> TagPath?) {
        category = category.map { now($0) ?? $0 }
        switch kind {
        case .addTag, .addCategory: break
        case .rename(let item): kind = .rename(now(item) ?? item)
        case .move(let item): kind = .move(now(item) ?? item)
        }
    }
}

/// What the app says beside the photos of a change that has ended, until the person goes on (TAGMANAGER-12.1).
struct TagTexts {
    /// Why nothing was changed, with the categories and tags that the text names.
    var refusal: (text: String, names: [TagPath])?
    /// The tag files whose photos did not get the change.
    var unreadable: [String] = []
    /// Those that are there again.
    var back: [TagPath] = []
}

// MARK: - What is on the screen

extension AppModel {
    /// What All Tags shows at one of `places`, or nil for a place that is none of its pages.
    public func tagPage(at place: Place) -> TagPage? { shown?.tagPage(at: place) }

    /// What `Place.sameNames` shows.
    public var sameNames: SameNames? { shown?.sameNames }

    /// What is known now of the categories, tags, and photos.
    var tagScene: TagScene? {
        guard shown != nil, let open, let photos = open.photos, let library = open.library else { return nil }
        return TagScene(photos, rules: library.rules, hides: kept.hidesRestricted)
    }

    func showTagForm() {
        let canChange = open?.canChangeTags == true
        if canChange != canChangeTags { canChangeTags = canChange }
        // The person goes on while a change takes long, of which nothing is left to ask.
        if open?.isTagChangeSlow == true, open?.isWritingTags == true { editedTag = nil }
        let form = editedTag.flatMap { edited in tagScene.map { self.form(for: edited, $0) } }
        if form != tagForm { tagForm = form }
    }

    private func form(for edited: EditedTag, _ scene: TagScene) -> TagForm {
        var form: TagForm
        let categories = scene.categories(for: edited.item).map { SortMenu.Choice(Optional($0), title: $0.title) }
        switch edited.kind {
        case .addTag:
            form = TagForm(
                kind: edited.kind, title: text("新增標籤"),
                text: text("標籤會標在照片上。要分得更細，可以先新增子分類，再把標籤放進去。"),
                categories: [.init(nil, title: text("不放在分類裡"))] + categories, agree: text("新增"))
        case .addCategory:
            form = TagForm(
                kind: edited.kind, title: text("新增分類"),
                text: text("分類像資料夾，裡面放標籤，也可以再放子分類。分類本身不會標在照片上。"),
                categories: [.init(nil, title: text("最上層"))] + categories, agree: text("新增"))
        case .rename(let item):
            form = TagForm(
                kind: edited.kind, title: text("重新命名「\(item.shownName)」"), text: scene.reach(of: item),
                agree: text("改名"))
        case .move(let item):
            let none = item.above == nil ? [] : [SortMenu.Choice(nil as TagPath?, title: text("不放在分類裡"))]
            form = TagForm(
                kind: edited.kind, title: text("把「\(item.shownName)」移到…"), text: scene.reach(of: item),
                categories: none + categories, agree: text("移動"))
            if form.categories.isEmpty { form.text = text("沒有別的分類可以放。先新增一個分類，再移過去。") }
        }
        (form.name, form.category) = (edited.name, edited.category)
        form.canEnter = canChangeTags
        form.problem = edited.refusal.map(words) ?? edited.edit.flatMap(scene.refusal)?.text
        // The library can be brought up to date the next time.
        let canTryAgain = if case .notUpToDate = edited.refusal { true } else { form.problem == nil }
        form.canSave = form.canEnter && edited.edit != nil && canTryAgain
        return form
    }

    private func words(_ refusal: OpenLibrary.TagRefusal) -> String {
        switch refusal {
        case .cannotBe(let text, _): text
        case .notUpToDate(let problem): words(problem, library: libraryName)
        }
    }

    /// The menu on a category or a tag, by a right click or a long press, and on the page of a category. Empty for every
    /// other place.
    public func tagMenu(on place: Place) -> [TagMenuItem] {
        guard let shown, let item = place.item.flatMap(shown.listed) else { return [] }
        let tag = item.path
        var items = [TagMenuItem(action: .showPhotos, title: text("看照片"))]
        guard canChangeTags else { return items }
        if item.kind == .category {
            items += [
                TagMenuItem(action: .addTag, title: text("新增標籤…")),
                TagMenuItem(action: .addCategory, title: text("新增子分類…")),
            ]
        }
        items.append(
            shown.pins.contains { $0.place.tag?.key == tag.key }
                ? TagMenuItem(action: .unpin, title: text("從側邊欄移除"))
                : TagMenuItem(action: .pin, title: text("釘選到側邊欄")))
        if item.kind == .category, tag.above == nil { items.append(TagMenuItem(action: .style, title: text("外觀"))) }
        items += [
            TagMenuItem(action: .rename, title: text("重新命名")), TagMenuItem(action: .move, title: text("移到…")),
        ]
        items += namesakes(of: item, in: shown).map {
            TagMenuItem(action: .merge(into: $0), title: text("合併到「\($0.title)」"))
        }
        return items + [TagMenuItem(action: .delete, title: text("刪除…"))]
    }

    /// Those that a category or a tag can be merged into.
    private func namesakes(of item: TagListItem, in shown: ShownPhotos) -> [TagPath] {
        shown.namesakes(of: item.path).filter {
            $0.kind == item.kind && !$0.path.isOrIsIn(item.path) && !item.path.isOrIsIn($0.path)
        }.map(\.path)
    }

    /// Nil for all but a top-level category.
    public func styleMenu(of category: TagPath) -> StyleMenu? {
        guard let tagList = open?.photos?.tagList, category.above == nil, shown?.kind(of: category) == .category
        else { return nil }
        return StyleMenu(style: tagList.style(of: category), colors: StyleMenu.colors, icons: StyleMenu.icons)
    }

    /// What the app says of a change that has ended, but for one that could not be made as it was asked for.
    var noticeOfTags: Notice? {
        if let library = unfinishedTagChange, let change = library.changes.ofTags {
            let name = name(of: library.id)
            let why = change.problem?.words(library: name, in: library.library?.folder ?? library.folder) { file in
                !kept.hidesRestricted || library.photos(hiding: true).mayName(file)
            }
            return Notice(
                text: text("「\(name)」的標籤還沒有改好。") + (why ?? ""),
                offersToTryAgain: library === open && change.isRefreshed)
        }
        if !tagTexts.unreadable.isEmpty {
            let files = tagTexts.unreadable.filter(mayName).joined(separator: "、")
            return Notice(
                text: files.isEmpty
                    ? text("有記錄標籤的檔案讀不了，那裡的照片沒有改到。") : text("這些檔案讀不了，那裡的照片沒有改到：\(files)"),
                offersToTryAgain: false)
        }
        // Not also those in one that is named.
        let back = tagTexts.back.filter { shown?.kind(of: $0) != nil }
        let names = back.filter { !TagSet(back).holds($0) }.prefix(6).map { text("「\($0.title)」") }
        guard !names.isEmpty else { return nil }
        return Notice(
            text: text("\(names.joined(separator: text("、")))又出現了，可能是另一台裝置上還有。"), offersToTryAgain: false)
    }

    /// The library in which a change is not finished, the open one first.
    var unfinishedTagChange: OpenLibrary? {
        openLibraries.first { $0.changes.ofTags?.isUnderWay == false }
    }

    func changingTags(_ progress: RefreshProgress?) -> Activity {
        // The numbers count the hidden photos too.
        guard !kept.hidesRestricted, let progress, progress.total > 0 else { return Activity(text: text("正在更改標籤…")) }
        return Activity(text: text("正在更改標籤：\(progress.done)／\(progress.total)"), progress: progress)
    }

    // MARK: - What a person does

    /// A person asks for a new category or tag, which goes where they are.
    func addItem(_ kind: TagForm.Kind) {
        let category = places.last?.item.flatMap { shown?.listed($0) }
        begin(EditedTag(kind, in: category?.kind == .category ? category?.path : nil))
    }

    private func begin(_ edited: EditedTag) {
        (editedTag, tagTexts) = (edited, TagTexts())
        showTexts()
    }

    /// A person chose a line of `tagMenu`, or pressed its key. `style` is the view's.
    public func perform(_ action: TagAction, on tag: TagPath) {
        guard tagMenu(on: .tag(tag)).contains(where: { $0.action == action }) else { return }
        switch action {
        case .showPhotos: enter(.tag(tag))
        case .addTag: begin(EditedTag(.addTag, in: tag))
        case .addCategory: begin(EditedTag(.addCategory, in: tag))
        case .pin: change(.pin(tag))
        case .unpin: change(.unpin(tag))
        case .style: break
        // Where it is a category that cannot be changed now, no form comes.
        case .rename: if !isRefused(.rename(tag, to: tag.name)) { begin(EditedTag(.rename(tag))) }
        case .move: if !isRefused(.move(tag, to: tag.above)) { begin(EditedTag(.move(tag))) }
        case .merge(let into): ask(.merge(tag, into: into))
        case .delete: ask(.delete(tag))
        }
    }

    private func isRefused(_ edit: TagEdit) -> Bool {
        guard let refusal = tagScene?.refusal(of: edit) else { return false }
        (tagTexts, tagTexts.refusal) = (TagTexts(), refusal)
        showTexts()
        return true
    }

    /// Makes a change, or asks first, by what is known now.
    private func ask(_ edit: TagEdit) {
        guard let scene = tagScene else { return }
        tagTexts = TagTexts()
        take(scene.answer(edit), to: edit)
    }

    func take(_ answer: TagAnswer, to edit: TagEdit) {
        switch answer {
        case .goes: change(edit)
        case .asks(let question, let names): ask(question, about: edit, naming: names)
        case .refused(let text, let names):
            tagTexts.refusal = (text, names)
            showTexts()
        }
    }

    private func ask(_ question: Question, about edit: TagEdit, naming names: [TagPath]) {
        begin(Wish(.change(edit, naming: names)))
        if case .apply = edit {
            templateQuestion = TemplateQuestion(question, hides: kept.hidesRestricted)
        } else {
            self.question = question
        }
    }

    /// - Parameter agreed: The question to which the person agreed, or nil where there was none.
    func change(_ edit: TagEdit, agreed: Question? = nil) {
        guard let open, open.canChangeTags else { return }
        for library in left where library.changes.ofTags?.isUnderWay == false { library.dropTagChange() }
        tagTexts = TagTexts()
        editedTag?.refusal = nil
        showsAddedItem =
            switch edit {
            case .add, .apply: true
            default: false
            }
        open.change(edit, agreed: agreed, hides: kept.hidesRestricted)
        showTexts()
    }

    public func setStyle(_ style: CategoryStyle, of category: TagPath) {
        guard let old = styleMenu(of: category)?.style, style != old else { return }
        change(
            .style(
                category, color: style.color == old.color ? nil : style.color,
                icon: style.icon == old.icon ? nil : style.icon))
    }

    /// The field of `tagForm` has this name now.
    public func enterTag(name: String) {
        enter { $0.name = name }
    }

    /// A person chose the category in `tagForm`.
    public func enterTag(category: TagPath?) {
        enter { $0.category = category }
    }

    private func enter(_ change: (inout EditedTag) -> Void) {
        guard tagForm?.canEnter == true, var edited = editedTag else { return }
        change(&edited)
        edited.refusal = nil
        editedTag = edited
        showTagForm()
    }

    public func saveTagForm() {
        guard tagForm?.canSave == true, let edit = editedTag?.edit else { return }
        if case .rename(let item, let name) = edit, name == item.name { closeTagForm() } else { change(edit) }
    }

    /// A change that is being written goes on.
    public func closeTagForm() {
        if tagForm?.canEnter == false { open?.dropTagChange() }
        editedTag = nil
        showTexts()
    }

    /// Whether a category or a tag that is dragged can go into a category, or out of all of them. A view marks only these.
    public func canDrop(_ tag: TagPath, on category: TagPath?) -> Bool {
        guard let shown, open?.canChangeTags == true, shown.kind(of: tag) != nil, category?.key != tag.above?.key
        else { return false }
        return category.map { shown.kind(of: $0) == .category && !$0.isOrIsIn(tag) } ?? true
    }

    /// A category or a tag was dragged onto a category, or out of all of them.
    public func drop(_ tag: TagPath, on category: TagPath?) {
        if canDrop(tag, on: category) { ask(.move(tag, to: category)) }
    }

    // MARK: Several tags at once (TAGMANAGER-20.1)

    /// The menu on several tags that are selected in the table of a Mac.
    public func tagMenu(on tags: [TagPath]) -> [TagMenuItem] {
        let tags = inOrder(tags)
        if tags.count == 1 { return tagMenu(on: .tag(tags[0])) }
        guard canChangeTags, !tags.isEmpty else { return [] }
        return [TagMenuItem(action: .delete, title: text("刪除 \(tags.count) 個標籤…"))]
    }

    /// A person deletes the tags that are selected.
    public func delete(_ tags: [TagPath]) {
        let tags = inOrder(tags)
        if tags.count == 1 { return perform(.delete, on: tags[0]) }
        if canChangeTags, !tags.isEmpty { ask(.several(SeveralTags(tags.map { .delete($0) }))) }
    }

    /// Whether any of the tags that are dragged can go into a category, or out of all of them.
    public func canDrop(_ tags: [TagPath], on category: TagPath?) -> Bool {
        tags.contains { canDrop($0, on: category) }
    }

    /// Those that are in that category already stay as they are.
    public func drop(_ tags: [TagPath], on category: TagPath?) {
        guard canDrop(tags, on: category) else { return }
        let moved = inOrder(tags).filter { $0.above?.key != category?.key }
        if moved.count == 1 { return drop(moved[0], on: category) }
        ask(.several(SeveralTags(moved.map { .move($0, to: category) })))
    }

    /// In the order in which the table has them. One that is gone comes last, and one that was hidden meanwhile not at all.
    private func inOrder(_ tags: [TagPath]) -> [TagPath] {
        guard let scene = tagScene, let shown else { return [] }
        let selected = TagSet(tags)
        let there = shown.tagItems.map(\.path).filter(selected.contains)
        return there + tags.distinct.without(there).filter { !scene.isHidden($0) }
    }

    /// A pin was dragged before another one, or to the end.
    public func movePin(_ pin: TagPath, before next: TagPath?) {
        change(.movePin(pin, before: next))
    }

    // MARK: - How a change ends

    /// The places, the form, and the field for a tag go on with what became of their categories and tags
    /// (TAGMANAGER-6.1, TAGMANAGER-11.1).
    func follow(_ edits: [TagEdit]) {
        func now(_ tag: TagPath) -> TagPath? { edits.reduce(Optional(tag)) { tag, edit in tag.flatMap(edit.follow) } }
        func now(_ place: Place) -> Place {
            switch place {
            case .tag(let tag): now(tag).map(Place.tag) ?? place
            case .category(let tag): now(tag).map(Place.category) ?? place
            case .allPhotos, .unfiled, .untagged, .allTags, .favorites, .sameNames, .folder: place
            }
        }
        path = path.map(now)
        otherPaths = otherPaths.mapValues { $0.map(now) }
        editedTag?.follow(now)
        followTypedTag(now)
    }

    func take(_ end: OpenLibrary.TagEnd, of change: UnsavedTagChange) {
        switch end {
        case .saved(let unreadable):
            editedTag = nil
            if showsAddedItem, case .add(_, _, let category) = change.edit { show(path: self.path(to: category)) }
            if showsAddedItem, case .apply = change.edit { show(.allTags) }
            tagTexts.unreadable = unreadable
            showEverything()
        case .failed:
            editedTag = nil
            showEverything()
        case .asks(let question, let names): ask(question, about: change.edit, naming: names)
        case .refused(let refusal):
            if editedTag != nil {
                editedTag?.refusal = refusal
            } else if case .cannotBe(_, let names) = refusal {
                tagTexts.refusal = (words(refusal), names)
            } else {
                tagTexts.refusal = (words(refusal), [])
            }
            showEverything()
        }
    }

    /// By which a person comes to a category in All Tags.
    private func path(to category: TagPath?) -> [Place] {
        guard let category else { return [.allTags] }
        if surroundings.device == .mac { return [.allTags, .category(category)] }
        return [.allTags] + category.names.indices.map { .category(TagPath(names: Array(category.names[...$0]))) }
    }

    // MARK: - What is hidden

    /// Another library is opened, or restricted photos are hidden: every question, form, and text can have a name or a number
    /// in it that is not for the screen any more (TAGMANAGER-10.1).
    func dropTagWork() {
        open?.changes.ofTags?.mayAsk = false
        (editedTag, typedTemplate) = (nil, nil)
        switch wish?.kind {
        case .change, .deleteTemplate, .share, .endPrivate: begin(nil as Wish?)
        default: break
        }
    }

    /// The same where one category or tag became private by something else.
    func dropWhatIsHidden() {
        guard kept.hidesRestricted, let scene = tagScene else { return }
        if case .change(_, let names) = wish?.kind, names.contains(where: scene.isHidden) { begin(nil as Wish?) }
        if [editedTag?.item, editedTag?.category].compactMap(\.self).contains(where: scene.isHidden) {
            editedTag = nil
        }
        if tagTexts.refusal?.names.contains(where: scene.isHidden) == true { tagTexts.refusal = nil }
    }
}

extension StyleMenu {
    /// Those of TAGMANAGER-16.1.
    fileprivate static let icons = [
        "tag.fill", "square.stack.fill", "books.vertical.fill", "theatermasks.fill", "paintbrush.pointed.fill",
        "person.fill", "person.2.fill", "tshirt.fill", "sparkles", "exclamationmark.shield.fill", "mappin.and.ellipse",
        "mountain.2.fill", "figure.walk", "leaf.fill", "star.fill", "heart.fill", "camera.fill", "film.fill",
        "gamecontroller.fill", "music.note", "pawprint.fill", "fork.knife", "car.fill", "house.fill", "calendar",
    ]

    fileprivate static var colors: [SortMenu.Choice<String>] {
        [
            .init("blue", title: text("藍")), .init("purple", title: text("紫")), .init("pink", title: text("粉紅")),
            .init("red", title: text("紅")), .init("orange", title: text("橘")), .init("yellow", title: text("黃")),
            .init("green", title: text("綠")), .init("mint", title: text("薄荷")), .init("teal", title: text("藍綠")),
            .init("cyan", title: text("青")), .init("indigo", title: text("靛")), .init("brown", title: text("棕")),
            .init("gray", title: text("灰")),
        ]
    }
}
