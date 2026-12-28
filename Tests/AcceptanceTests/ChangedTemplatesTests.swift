import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Saved templates that a person renames or deletes in the app.
@Suite @MainActor struct ChangedTemplatesTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    private func file(_ name: String) -> String { "_photocase/templates/\(name).json" }

    /// A library with templates, each with one category of its own.
    private func makeLibrary(_ folder: TestFolder, templates: String...) throws {
        try folder.makeLibrary(tags: ["待整理"])
        let library = try folder.library()
        for name in templates {
            let tagList = try makeTagList(categories: [TagPath("\(name)的分類")])
            _ = try library.add(Template(name: name, tagList: tagList, rules: defaultRules))
        }
    }

    private func id(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> TemplateRow.ID {
        try #require(
            app.model.templates.first { $0.title == title }, "no template \(title)", sourceLocation: sourceLocation
        ).id
    }

    private func askToRename(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        app.model.renameTemplate(try id(title, sourceLocation: sourceLocation))
        await app.model.finishWork()
        try #require(app.model.templateForm != nil, "the app asks for no name", sourceLocation: sourceLocation)
    }

    private func askToDelete(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        app.model.deleteTemplate(try id(title, sourceLocation: sourceLocation))
        await app.model.finishWork()
        try #require(app.model.question != nil, "the app asks nothing", sourceLocation: sourceLocation)
    }

    private func save(as name: String) async {
        app.model.enterTemplate(name: name)
        app.model.saveTemplateForm()
        await app.model.finishWork()
    }

    @Test func TEMPLATES_9_1_renamesATemplate() async throws {
        try makeLibrary(folder, templates: "Travel", "旅行")
        try await app.add(folder)
        let content = folder.data(file("旅行"))

        try await askToRename("旅行")
        #expect(app.model.templateForm?.name == "旅行")
        for (name, note) in [("travel", "已經有「Travel」範本"), ("旅行/2026", "名稱不能有「/」")] {
            app.model.enterTemplate(name: name)
            #expect(app.model.templateForm?.note?.contains(note) == true)
            #expect(app.model.templateForm?.canSave == false)
        }
        await save(as: " 出遊 ")

        #expect(app.model.templateForm == nil && app.model.notice == nil)
        #expect(try folder.library().templateNames() == ["Travel", "出遊"])
        #expect(folder.data(file("出遊")) == content)
        let row = app.model.templates.first { $0.title == "出遊" }
        #expect(row?.text.contains("旅行的分類") == true && !app.model.templates.contains { $0.title == "旅行" })

        try await askToRename("Travel")
        await save(as: "travel")
        #expect(app.model.templateForm == nil)
        #expect(Set(try folder.library().templateNames()) == ["travel", "出遊"])
    }

    @Test func TEMPLATES_9_1_asksBeforeATemplateIsDeleted() async throws {
        try makeLibrary(folder, templates: "工作", "旅行")
        try await app.add(folder)
        let before = folder.allFiles

        try await askToDelete("旅行")
        let asked = try app.asked()
        #expect(["旅行", "標籤和照片都不會更動", "在 App 裡不能還原"].filter { !asked.contains($0) } == [])
        try await app.answer(agree: false)
        #expect(folder.allFiles == before && app.model.templates.contains { $0.title == "旅行" })

        try await askToDelete("旅行")
        try await app.answer(agree: true)
        #expect(folder.allFiles == before.filter { $0.key != file("旅行") })
        #expect(!app.model.templates.contains { $0.title == "旅行" })
        #expect(app.model.question == nil && app.model.notice == nil)
    }

    @Test func TEMPLATES_9_1_offersItForTheOpenLibraryAlone() async throws {
        let other = try TestFolder(named: "乙")
        try makeLibrary(other, templates: "工作")
        try makeLibrary(folder, templates: "旅行")
        try await app.add(other)
        try await app.add(folder)

        let titles = app.model.templates.filter(\.canBeChanged).map(\.title)
        #expect(titles == ["旅行"])
        #expect(app.model.templates.contains { $0.title == "工作" })
        for title in ["工作", "生活照片"] {
            app.model.renameTemplate(try id(title))
            app.model.deleteTemplate(try id(title))
            await app.model.finishWork()
            #expect(app.model.templateForm == nil && app.model.question == nil)
        }
        try await app.open("乙")
        #expect(app.model.templates.filter(\.canBeChanged).map(\.title) == ["工作"])
    }

    @Test(arguments: [true, false])
    func TEMPLATES_9_1_dropsWhatItAsksOnceAnotherLibraryIsOpened(renames: Bool) async throws {
        let other = try TestFolder(named: "乙")
        try makeLibrary(other, templates: "旅行")
        try makeLibrary(folder, templates: "旅行")
        try await app.add(other)
        try await app.add(folder)
        // That of the open library comes first.
        if renames { try await askToRename("旅行") } else { try await askToDelete("旅行") }

        try await app.open("乙")

        #expect(app.model.templateForm == nil && app.model.question == nil)
        app.model.saveTemplateForm()
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(try folder.library().templateNames() == ["旅行"] && other.library().templateNames() == ["旅行"])
    }

    @Test(arguments: [true, false])
    func TEMPLATES_9_1_saysWhyItCouldNotBeDone(renames: Bool) async throws {
        try makeLibrary(folder, templates: "旅行")
        try await app.add(folder)
        if renames { try await askToRename("旅行") } else { try await askToDelete("旅行") }
        try folder.setRights(0o555, of: "_photocase/templates")
        defer { try? folder.setRights(0o755, of: "_photocase/templates") }

        if renames { await save(as: "出遊") } else { try await app.answer(agree: true) }

        if renames {
            #expect(app.model.templateForm?.name == "出遊" && app.model.templateForm?.note?.isEmpty == false)
        } else {
            #expect(app.model.notice?.text.contains("旅行") == true)
        }
        #expect(try folder.library().templateNames() == ["旅行"])
        #expect(app.model.templates.contains { $0.title == "旅行" })
    }
}
