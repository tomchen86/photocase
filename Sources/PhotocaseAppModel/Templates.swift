import Foundation
import PhotocaseCore

// What a person sees and enters while they work with templates (`docs/specs/templates/spec.md`), as values.

/// A template to choose.
public struct TemplateRow: Identifiable, Equatable, Sendable {
    public enum ID: Hashable, Sendable {
        case builtIn(String)
        case saved(String, in: LibraryEntry.ID)
        /// One that was read from a file while the app asks whether to make a library.
        case file(String)
    }

    public var id: ID
    public var title: String
    /// The library that it is saved in, where that is not the open one.
    public var detail: String?
    /// The names of its top-level categories.
    public var text: String
    /// Whether there is a file of it to share.
    public var canBeShared: Bool
    /// Whether it can be renamed and deleted: where it is saved in the open library.
    public var canBeChanged: Bool

    public init(
        id: ID, title: String, detail: String? = nil, text: String, canBeShared: Bool, canBeChanged: Bool = false
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.text = text
        self.canBeShared = canBeShared
        self.canBeChanged = canBeChanged
    }
}

/// What a person enters to save the library as a template, or for another name of one.
public struct TemplateForm: Equatable, Sendable {
    public var title: String
    /// What goes into it.
    public var text: String
    public var name: String
    /// Why it cannot have this name, or that it replaces another one.
    public var note: String?
    /// What the button that saves it says.
    public var agree: String
    public var canSave: Bool

    public init(title: String, text: String, name: String, note: String? = nil, agree: String, canSave: Bool) {
        self.title = title
        self.text = text
        self.name = name
        self.note = note
        self.agree = agree
        self.canSave = canSave
    }
}

/// How to apply a template.
public enum TemplateUse: Equatable, Sendable, CaseIterable {
    case categoriesAndTags, everything
}

/// The app asks whether and how to apply a template.
public struct TemplateQuestion: Equatable, Sendable {
    public var title: String
    public var text: String
    /// What the buttons that agree say.
    public var uses: [SortMenu.Choice<TemplateUse>]

    public init(title: String, text: String, uses: [SortMenu.Choice<TemplateUse>]) {
        self.title = title
        self.text = text
        self.uses = uses
    }
}

extension TemplateQuestion {
    /// - Parameter hides: Whether restricted photos are hidden: what other rules do to them could not be told then.
    init(_ question: Question, hides: Bool) {
        self.init(
            title: question.title, text: question.text,
            uses: [.init(.categoriesAndTags, title: PhotocaseAppModel.text("加入分類和標籤"))]
                + (hides ? [] : [.init(.everything, title: PhotocaseAppModel.text("都套用"))]))
    }
}

/// What a person has chosen for the library that is to be made.
struct NewLibrary {
    /// What the app tells whichever template it is.
    let text: String
    private(set) var id = TemplateRow.ID.builtIn("生活照片")
    private(set) var template = OfferedTemplate.builtIn[0]
    /// Those from files.
    private(set) var files: [OfferedTemplate] = []
    /// The name of a file that was none, until the person chooses something else.
    var refused: String?

    mutating func choose(_ id: TemplateRow.ID, _ template: OfferedTemplate) {
        (self.id, self.template, refused) = (id, template, nil)
    }

    /// Takes one from a file, in the place of an earlier one of its name.
    mutating func add(_ template: OfferedTemplate) {
        let name = template.template.name
        files.removeAll { $0.template.name == name }
        files.append(template)
        choose(.file(name), template)
    }

    /// What somebody else tells an agent to do with the photos. Nil where the file says nothing.
    var instructions: String? {
        guard case .file = id else { return nil }
        let instructions = template.template.rules.agentInstructions
        let isOwn = instructions == OfferedTemplate.builtIn[0].template.rules.agentInstructions
        return instructions.isEmpty || isOwn ? nil : instructions
    }
}

extension OfferedTemplate {
    static let builtIn = Template.builtIn.map { OfferedTemplate($0) }
}

/// What a person has entered to save the library as a template, or for another name of one.
struct TypedTemplate {
    let id = UUID()
    /// The template that gets another name (TEMPLATES-9.1). Nil where the library is saved as one.
    var renamed: String?
    var name: String
    /// Why it could not be saved, until they enter something else.
    var problem: Problem?
    var isSaving = false
    /// The private names that go into it, as they were in these photos.
    var privateNames: (names: [TagPath], in: ShownPhotos)?

    /// The name that it gets.
    var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Why it cannot have this name (LIBRARY-12.1).
    var refusal: String? {
        if trimmed.contains("/") { return text("名稱不能有「/」，它用來分開資料夾。") }
        return trimmed.hasPrefix(".") ? text("名稱不能用「.」開頭，那樣的檔案會看不到。") : nil
    }
}

// MARK: - The templates to choose from

extension AppModel {
    /// Reads what each library of the list has.
    func readTemplates() {
        for library in kept.libraries { savedTemplates.read(library) }
    }

    func showTemplates() {
        // Without that, nobody knows what is private in the open library.
        let isKnown = !kept.hidesRestricted || open == nil || shown != nil
        let hidden = kept.hidesRestricted ? TagSet(open?.restrictedTags ?? []) : nil
        func row(_ id: TemplateRow.ID, _ offered: OfferedTemplate, in library: KeptLibrary? = nil) -> TemplateRow {
            TemplateRow(
                id: id, title: offered.template.name, detail: library?.id == open?.id ? nil : library?.name,
                text: isKnown ? offered.text(hiding: hidden) : "", canBeShared: library != nil,
                canBeChanged: library != nil && library?.id == open?.id)
        }
        var rows = OfferedTemplate.builtIn.map { row(.builtIn($0.template.name), $0) }
        // The open one is the first.
        for library in kept.libraries {
            rows += savedTemplates.all(in: library.id).map {
                row(.saved($0.template.name, in: library.id), $0, in: library)
            }
        }
        rows += newLibrary?.files.map { row(.file($0.template.name), $0) } ?? []
        if rows != templates { templates = rows }
    }

    private func offered(_ id: TemplateRow.ID) -> OfferedTemplate? {
        switch id {
        case .builtIn(let name): OfferedTemplate.builtIn.first { $0.template.name == name }
        case .saved(let name, let library): savedTemplates.template(name, in: library)
        case .file(let name): newLibrary?.files.first { $0.template.name == name }
        }
    }

    // MARK: For a library that is to be made

    func showNewLibrary() {
        guard let new = newLibrary else { return }
        newLibraryTemplate = new.id
        // The instructions can be long, so what is new comes before the rest.
        let texts = [
            new.refused.map(Self.notATemplate), new.text,
            new.instructions.map { text("這個範本有給 AI 的說明，AI 會照著做，請先看過：") + "\n" + $0 },
        ]
        question?.text = texts.compactMap(\.self).joined(separator: "\n\n")
        showTemplates()
    }

    private static func notATemplate(_ file: String) -> String {
        text("「\(file)」不是範本檔，也不是標籤清單，或是讀不了。")
    }

    /// A person chose the template for the library that is to be made.
    public func chooseTemplate(_ template: TemplateRow.ID) {
        guard let offered = offered(template) else { return }
        newLibrary?.choose(template, offered)
        showNewLibrary()
    }

    // MARK: - Importing

    /// A person chose a file, for the library that is to be made, or else for the open one.
    public func importTemplate(_ file: URL) {
        let isForNew = newLibrary != nil
        if !isForNew {
            guard state(of: .importTemplate).isEnabled else { return }
            tagTexts = TagTexts()
            begin(Wish(.readTemplate))
        }
        guard let wish else { return }
        let library = open
        run { [self, surroundings] in
            let read = try? await SavedTemplates.inAThreadOfItsOwn {
                OfferedTemplate(try surroundings.folderAccess.readTemplate(file))
            }
            if !isForNew {
                if let library, open === library { await take(read, from: file, in: library, for: wish) }
            } else if self.wish === wish, newLibrary != nil {
                if let read { newLibrary?.add(read) } else { newLibrary?.refused = file.lastPathComponent }
                showNewLibrary()
            }
        }
    }

    private func take(_ read: OfferedTemplate?, from file: URL, in library: OpenLibrary, for wish: Wish) async {
        let name = file.lastPathComponent
        guard var template = read?.template else { return refuse(Self.notATemplate(name), wish) }
        do {
            template.name = try await library.add(template)
            readTemplates(of: library.id)
            if self.wish === wish { ask(toApply: template) }
        } catch {
            guard open === library else { return }
            refuse(text("沒能匯入「\(name)」。") + words(Problem(error), library: libraryName), wish)
        }
    }

    private func readTemplates(of library: KeptLibrary.ID) {
        if let kept = kept.libraries.first(where: { $0.id == library }) { savedTemplates.read(kept) }
    }

    /// Says why nothing came of a wish.
    private func refuse(_ text: String, _ wish: Wish) {
        if self.wish === wish { begin(nil) }
        tagTexts.refusal = (text, [])
        showTexts()
    }

    func run(_ body: @escaping @MainActor () async -> Void) {
        work.begin()
        Task {
            await body()
            work.end()
        }
    }

    // MARK: - Applying

    /// A person chose a template for the open library.
    public func applyTemplate(_ template: TemplateRow.ID) {
        guard state(of: .importTemplate).isEnabled, let template = offered(template)?.template else { return }
        tagTexts = TagTexts()
        ask(toApply: template)
    }

    /// Asks by what is known now. With a file from elsewhere, to find out what it would do can take a while.
    private func ask(toApply template: Template) {
        let edit = TagEdit.apply(TemplateToApply(template: template), nil)
        let wish = Wish(.change(edit, naming: []))
        begin(wish)
        guard open?.canChangeTags == true, let scene = tagScene else { return begin(nil) }
        run { [self] in
            let answer = await Self.answer(edit, in: scene)
            guard self.wish === wish else { return }
            begin(nil)
            take(answer, to: edit)
        }
    }

    @concurrent private static func answer(_ edit: TagEdit, in scene: TagScene) async -> TagAnswer {
        scene.answer(edit)
    }

    /// Answers `templateQuestion`. Nil is not to apply it.
    public func answerTemplate(_ use: TemplateUse?) {
        guard let asked = templateQuestion, case .change(.apply(let template, _), _) = wish?.kind else { return }
        guard let use else { return begin(nil) }
        guard asked.uses.contains(where: { $0.value == use }) else { return }
        begin(nil)
        change(.apply(template, use), agreed: Question(title: asked.title, text: asked.text, agree: ""))
    }

    // MARK: - Saving

    /// A person wants to save the library as a template.
    func askForTemplateName() {
        begin(nil)
        (typedTemplate, tagTexts) = (TypedTemplate(name: libraryName), TagTexts())
        if let open { readTemplates(of: open.id) }
        showTexts()
    }

    func showTemplateForm() {
        let form = tagScene.flatMap(templateForm)
        if form != templateForm { templateForm = form }
    }

    private func templateForm(_ scene: TagScene) -> TemplateForm? {
        guard var typed = typedTemplate, let photos = open?.photos?.whileShowing else { return nil }
        if let renamed = typed.renamed { return form(toRename: renamed, typed) }
        var texts = [text("分類、標籤和整理規則會存進範本，照片不會。之後建立新照片庫，或在其他照片庫，都能套用，也可以把檔案分享給別人。")]
        if kept.hidesRestricted {
            texts.append(text("裡面可能有私密標籤的名稱，現在沒有列出來。"))
        } else {
            // It takes a while, and a person types.
            if typed.privateNames?.in !== photos {
                typed.privateNames = (scene.privateNames, photos)
                typedTemplate = typed
            }
            if let names = typed.privateNames?.names, !names.isEmpty {
                texts.append(text("這些私密標籤的名稱也會存進去：\(names.listed())"))
            }
        }
        let replaced = replacedTemplate
        let note =
            typed.problem.map { words($0, library: libraryName) } ?? typed.refusal
            ?? replaced.map { text("已經有「\($0)」範本，儲存會取代它。") }
        return TemplateForm(
            title: text("把「\(libraryName)」存成範本"), text: texts.joined(separator: "\n"), name: typed.name, note: note,
            agree: replaced == nil ? text("儲存") : text("取代"),
            canSave: canSave(typed))
    }

    private func form(toRename template: String, _ typed: TypedTemplate) -> TemplateForm {
        let taken = replacedTemplate
        let note =
            typed.problem.map { words($0, library: libraryName) } ?? typed.refusal
            ?? taken.map { text("已經有「\($0)」範本，請換一個名稱。") }
        return TemplateForm(
            title: text("重新命名「\(template)」範本"), text: text("只會改範本的名稱，裡面的分類、標籤和規則都不會更動。"), name: typed.name,
            note: note, agree: text("改名"), canSave: canSave(typed) && taken == nil)
    }

    private func canSave(_ typed: TypedTemplate) -> Bool {
        !typed.isSaving && !typed.trimmed.isEmpty && typed.refusal == nil && open?.canChangeTags == true
    }

    /// The template of the open library, but not the one that is renamed, that has the name which is typed.
    private var replacedTemplate: String? {
        guard let open, let typed = typedTemplate else { return nil }
        return savedTemplates.names(in: open.id).first { $0 != typed.renamed && $0.isTemplateName(typed.trimmed) }
    }

    /// The field of `templateForm` has this name now.
    public func enterTemplate(name: String) {
        guard var typed = typedTemplate, !typed.isSaving else { return }
        (typed.name, typed.problem) = (name, nil)
        typedTemplate = typed
        showTemplateForm()
    }

    public func saveTemplateForm() {
        guard templateForm?.canSave == true, var typed = typedTemplate, let library = open else { return }
        if typed.trimmed == typed.renamed { return closeTemplateForm() }
        let replaced = replacedTemplate
        (typed.isSaving, typed.problem) = (true, nil)
        typedTemplate = typed
        showTemplateForm()
        run { [self] in
            var isSaved = false
            do {
                if let renamed = typed.renamed {
                    try await library.renameTemplate(renamed, to: typed.trimmed)
                    isSaved = true
                } else {
                    isSaved = try await library.saveAsTemplate(typed.trimmed, replacing: replaced)
                }
            } catch {
                typed.problem = Problem(error)
            }
            // Where there is another one that nobody told of, the form says so then.
            readTemplates(of: library.id)
            if typedTemplate?.id == typed.id {
                typed.isSaving = false
                typedTemplate = isSaved ? nil : typed
            } else if let problem = typed.problem, open === library {
                let what = typed.renamed.map { text("沒能改「\($0)」範本的名稱。") } ?? text("沒能存成範本。")
                tagTexts.refusal = (what + words(problem, library: libraryName), [])
            }
            showTexts()
        }
    }

    /// A save that is under way goes on.
    public func closeTemplateForm() {
        typedTemplate = nil
        showTemplateForm()
    }

    // MARK: - Renaming and deleting

    /// A person wants to give a saved template another name, for which `templateForm` asks.
    public func renameTemplate(_ template: TemplateRow.ID) {
        guard let name = nameToChange(template) else { return }
        begin(nil)
        (typedTemplate, tagTexts) = (TypedTemplate(renamed: name, name: name), TagTexts())
        showTexts()
    }

    /// A person wants to delete a saved template, about which `question` asks.
    public func deleteTemplate(_ template: TemplateRow.ID) {
        guard let name = nameToChange(template) else { return }
        tagTexts = TagTexts()
        begin(Wish(.deleteTemplate(name)))
        question = Question(
            title: text("刪除「\(name)」範本？"), text: text("標籤和照片都不會更動。") + text("在 App 裡不能還原。"),
            agree: text("刪除"), destroys: true)
    }

    /// Nil where it is not one that is saved in the open library, or where that cannot be done now.
    private func nameToChange(_ template: TemplateRow.ID) -> String? {
        guard state(of: .importTemplate).isEnabled, case .saved(let name, let library) = template,
            library == open?.id, templates.contains(where: { $0.id == template })
        else { return nil }
        return name
    }

    /// The person has agreed to it.
    func deleteTemplate(named name: String) {
        guard let library = open else { return }
        run { [self] in
            do {
                try await library.deleteTemplate(name)
            } catch  where open === library {
                tagTexts.refusal = (text("沒能刪除「\(name)」範本。") + words(Problem(error), library: libraryName), [])
            } catch {}
            readTemplates(of: library.id)
            showTexts()
        }
    }

    // MARK: - Sharing

    /// A person wants to give a saved template to somebody.
    public func shareTemplate(_ template: TemplateRow.ID) {
        guard state(of: .importTemplate).isEnabled, case .saved(let name, let id) = template,
            let library = kept.libraries.first(where: { $0.id == id })
        else { return }
        let wish = Wish(.readTemplate)
        tagTexts = TagTexts()
        begin(wish)
        run { [self, surroundings] in
            do {
                // The file as it is now: what the person agrees to is what goes out.
                let file = try await SavedTemplates.inAThreadOfItsOwn {
                    try surroundings.folderAccess.lookingInto(library.access) {
                        try SavedTemplate(name, in: $0, surroundings.cloudDrive, readsLogs: true)
                    }
                }
                let restricted = (file.restrictedTags ?? []) + (open?.restrictedTags ?? [])
                let names = await Self.privateNames(of: file.template, restrictedBy: restricted)
                if self.wish === wish { share(file, naming: names, for: wish) }
            } catch {
                guard self.wish === wish else { return }
                let why = Problem(error).words(library: library.name, in: nil) { Library.isOwnFile($0) }
                refuse(text("沒能分享「\(name)」範本。") + why, wish)
            }
        }
    }

    @concurrent private static func privateNames(of template: Template, restrictedBy others: [TagPath]) async
        -> [TagPath]
    {
        template.privateNames(restrictedBy: others)
    }

    /// Asks first where a private name goes out with the file, or could (TEMPLATES-7.1).
    private func share(_ file: SavedTemplate, naming names: [TagPath], for wish: Wish) {
        let name = file.template.name
        var texts: [String] = []
        if !kept.hidesRestricted, !names.isEmpty {
            texts.append(text("這些私密標籤的名稱會跟著檔案給出去：\(names.listed())"))
        }
        if kept.hidesRestricted || file.holdsMore || file.restrictedTags == nil {
            texts.append(text("檔案裡可能有私密標籤的名稱，會跟著給出去。"))
        }
        guard !texts.isEmpty else { return handOut(file.contents, named: name, for: wish) }
        begin(Wish(.share(file.contents, named: name)))
        question = Question(
            title: text("分享「\(name)」範本？"), text: texts.joined(separator: "\n"), agree: text("分享"))
    }

    /// Gives the system a copy, which another app can still read after the sharing is closed.
    func handOut(_ contents: Data, named name: String, for wish: Wish) {
        run { [self, folder = Self.sharedTemplates(in: surroundings.ownFolder)] in
            do {
                let file = try await Self.copy(contents, named: name, to: folder)
                guard self.wish === wish else { return }
                begin(nil)
                sharedTemplate = file
            } catch {
                let why = Problem(error).words(library: name, in: nil) { _ in false }
                if self.wish === wish { refuse(text("沒能分享「\(name)」範本。") + why, wish) }
            }
        }
    }

    private static func sharedTemplates(in ownFolder: URL) -> URL {
        ownFolder.appendingPathComponent("shared", isDirectory: true)
    }

    @concurrent private static func copy(_ contents: Data, named name: String, to folder: URL) async throws -> URL {
        let folder = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(name + ".json", isDirectory: false)
        try contents.write(to: file)
        return file
    }

    /// The system's sharing is closed.
    public func endSharing() {
        sharedTemplate = nil
    }

    /// Nobody reads the copies any more that were made before the app was started.
    func forgetSharedTemplates() {
        let folder = Self.sharedTemplates(in: surroundings.ownFolder)
        run { await Self.remove(folder) }
    }

    @concurrent private static func remove(_ folder: URL) async {
        try? FileManager.default.removeItem(at: folder)
    }
}

extension TagScene {
    /// Those that go into a template of the library.
    var privateNames: [TagPath] {
        Template(name: "", tagList: tagList, rules: rules).privateNames(restrictedBy: restrictedTags)
    }
}
