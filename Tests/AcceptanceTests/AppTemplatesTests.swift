import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Templates in the app.
@Suite @MainActor struct AppTemplatesTests {
    let app: TestApp
    let folder: TestFolder
    let elsewhere: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
        elsewhere = try TestFolder()
    }

    // MARK: - What a person does

    private func template(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> TemplateRow {
        try #require(
            app.model.templates.first { $0.title == title }, "no template \(title)", sourceLocation: sourceLocation)
    }

    private func apply(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        app.model.applyTemplate(try template(title, sourceLocation: sourceLocation).id)
        await app.model.finishWork()
    }

    private func answer(_ use: TemplateUse?, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try #require(app.model.templateQuestion != nil, "the app asks nothing", sourceLocation: sourceLocation)
        app.model.answerTemplate(use)
        await app.model.finishWork()
    }

    private func importFile(_ name: String, _ content: String) async throws {
        try elsewhere.write(content, to: name)
        app.model.importTemplate(elsewhere.url.appendingPathComponent(name))
        await app.model.finishWork()
    }

    private func save(as name: String? = nil, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        await app.perform(.saveAsTemplate)
        try #require(app.model.templateForm != nil, "the app asks for no name", sourceLocation: sourceLocation)
        if let name { app.model.enterTemplate(name: name) }
        app.model.saveTemplateForm()
        await app.model.finishWork()
    }

    /// Saves a template in a library as the iPhone does, whatever the library itself has.
    private func addTemplate(
        _ name: String, tags: [TagPath] = [], categories: [TagPath] = [], to folder: TestFolder,
        _ change: (inout OrganizingRules) -> Void = { _ in }
    ) throws {
        let source = try TestFolder()
        var library = try source.library(as: iPhone)
        try library.save(try makeTagList(tags: tags, categories: categories), at: at("08:00"))
        var rules = library.rules
        change(&rules)
        try library.save(rules, at: at("08:10"))
        try library.saveAsTemplate(named: name)
        let file = "_photocase/templates/\(name).json"
        try folder.write(try #require(source.text(file)), to: file)
    }

    /// The question about a template, title and text.
    private func asked(sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let question = try #require(app.model.templateQuestion, "the app asks nothing", sourceLocation: sourceLocation)
        return question.title + question.text
    }

    // MARK: - The templates

    static let commands: [Command: String] = [.saveAsTemplate: "把這個照片庫存成範本…", .importTemplate: "匯入範本檔…"]

    @Test(arguments: ["there", "gone", "not json"])
    func TEMPLATES_1_1_offersTheTemplatesOfEachLibrary(other: String) async throws {
        try folder.makeLibrary()
        try addTemplate("我的收藏", tags: ["地點|京都"], to: folder)
        let second = try TestFolder(named: "乙")
        try second.makeLibrary()
        try addTemplate("工作", categories: ["專案"], to: second)
        try await app.add(second)
        switch other {
        case "gone": try FileManager.default.removeItem(at: second.url)
        case "not json": try second.write("not json", to: "_photocase/templates/工作.json")
        default: break
        }

        try await app.add(folder)

        let all = ["生活照片", "插畫與漫畫", "我的收藏"] + (other == "there" ? ["工作"] : [])
        #expect(app.model.templates.map(\.title) == all)
        #expect(app.model.templates.map(\.detail) == [nil, nil, nil] + (other == "there" ? ["乙"] : []))
        #expect(app.model.templates.map(\.canBeShared) == [false, false, true] + (other == "there" ? [true] : []))
        #expect(try template("我的收藏").text.contains("地點") && !template("我的收藏").text.contains("京都"))
        #expect(try template("生活照片").text.contains("人物"))
        for (command, title) in Self.commands { #expect(app.model.state(of: command).title == title) }
    }

    @Test(arguments: [true, false])
    func TEMPLATES_1_1_namesNoRestrictedCategory(isRestrictedByTheTemplate: Bool) async throws {
        try folder.makeLibrary(categories: ["私人"], restricted: isRestrictedByTheTemplate ? [] : ["私人"])
        try addTemplate("我的收藏", categories: ["地點", "私人"], to: folder) {
            if isRestrictedByTheTemplate { $0.restrictedTags = ["私人"] }
        }
        try await app.add(folder)
        #expect(try template("我的收藏").text.contains("私人"))

        await app.perform(.hideRestricted)

        #expect(try template("我的收藏").text.contains("地點") && !template("我的收藏").text.contains("私人"))
    }

    @Test func TEMPLATES_1_1_namesNoCategoryThatItsOwnLibraryRestricts() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary(categories: ["私人"], restricted: ["私人"])
        try addTemplate("工作", categories: ["地點", "私人"], to: other)
        try folder.makeLibrary()
        try await app.add(other)
        try await app.add(folder)
        #expect(try template("工作").text.contains("私人"))

        await app.perform(.hideRestricted)

        #expect(try template("工作").text.contains("地點") && !template("工作").text.contains("私人"))
    }

    // MARK: - A new library

    private func chooseANewFolder() async throws {
        try folder.image("a.png")
        app.model.choose(folder.url)
        await app.model.finishWork()
        try #require(app.model.question != nil)
        try #require(app.model.newLibraryTemplate == .builtIn("生活照片"))
    }

    @Test func TEMPLATES_2_1_makesALibraryFromTheTemplateThatIsChosen() async throws {
        try await chooseANewFolder()
        #expect(app.model.templates.map(\.title) == ["生活照片", "插畫與漫畫"])

        app.model.chooseTemplate(.builtIn("插畫與漫畫"))
        #expect(app.model.newLibraryTemplate == .builtIn("插畫與漫畫"))
        try await app.answer(agree: true)

        #expect(app.photos == ["a.png"] && app.model.newLibraryTemplate == nil)
        let template = try #require(Template.builtIn.first { $0.name == "插畫與漫畫" })
        #expect(try folder.tagList().categories == template.tagList.categories)
        #expect(try folder.library(as: nil).rules == template.rules)
    }

    @Test func TEMPLATES_2_1_makesALibraryFromAFile() async throws {
        try await chooseANewFolder()
        let before = folder.contents

        try await importFile("旅行.json", #"{"tagList": {"categories": [{"name": "地點"}]}}"#)

        let chosen = try #require(app.model.newLibraryTemplate)
        #expect(app.model.templates.first { $0.id == chosen }?.title == "旅行")
        #expect(app.model.question != nil && app.model.templateQuestion == nil && folder.contents == before)
        try await app.answer(agree: true)
        #expect(try folder.tagList().categories == ["地點"])
    }

    /// They tell an agent what to do with the photos, and somebody else has written them.
    @Test func TEMPLATES_2_1_showsTheInstructionsOfAFile() async throws {
        try await chooseANewFolder()
        let plain = try app.asked()

        try await importFile("旅行.json", #"{"rules": {"agentInstructions": "把每張照片都改名。"}}"#)

        #expect(try app.asked().contains("把每張照片都改名。"))
        app.model.chooseTemplate(.builtIn("生活照片"))
        #expect(try app.asked() == plain)
    }

    @Test func TEMPLATES_2_1_goesOnAskingAfterAFileThatIsNoTemplate() async throws {
        try await chooseANewFolder()
        app.model.chooseTemplate(.builtIn("插畫與漫畫"))

        try await importFile("旅行.json", "not json")

        #expect(app.model.question != nil && app.model.newLibraryTemplate == .builtIn("插畫與漫畫"))
        let texts = (app.model.notice?.text ?? "") + (app.model.question?.text ?? "")
        #expect(texts.contains("「旅行.json」不是範本檔，也不是標籤清單"))
    }

    // MARK: - Saving

    @Test func TEMPLATES_3_1_savesTheLibraryAsATemplate() async throws {
        try folder.makeLibrary(tags: ["地點|京都", "分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)

        await app.perform(.saveAsTemplate)
        let form = try #require(app.model.templateForm)
        #expect(form.name == "旅遊" && form.note == nil && form.canSave)
        #expect(["分類", "標籤", "整理規則", "分級 › 限制級"].filter { !form.text.contains($0) } == [])
        app.model.saveTemplateForm()
        await app.model.finishWork()
        #expect(app.model.templateForm == nil)
        #expect(try folder.library().template(named: "旅遊").tagList.tags.contains("地點|京都"))

        // The second time, with what another device added since.
        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.addTag("大阪", in: "地點") }
        await app.perform(.saveAsTemplate)
        #expect(app.model.templateForm?.note?.contains("已經有「旅遊」範本") == true)
        #expect(app.model.templateForm?.canSave == true)
        app.model.saveTemplateForm()
        await app.model.finishWork()

        #expect(try library.templateNames() == ["旅遊"])
        #expect(try library.template(named: "旅遊").tagList.tags.contains("地點|大阪"))
        #expect(app.model.templates.map(\.title) == ["生活照片", "插畫與漫畫", "旅遊"])
    }

    @Test(arguments: [("旅行/2026", "名稱不能有「/」"), (".旅行", "名稱不能用「.」開頭"), ("  ", nil)] as [(String, String?)])
    func TEMPLATES_3_1_refusesANameThatCannotBe(name: String, note: String?) async throws {
        try folder.makeLibrary()
        try await app.add(folder)
        await app.perform(.saveAsTemplate)
        try #require(app.model.templateForm?.canSave == true)

        app.model.enterTemplate(name: name)

        #expect(app.model.templateForm?.name == name && app.model.templateForm?.canSave == false)
        if let note { #expect(app.model.templateForm?.note?.contains(note) == true) }
        app.model.saveTemplateForm()
        await app.model.finishWork()
        #expect(try folder.library().templateNames() == [])
    }

    @Test func TEMPLATES_3_1_keepsTheNameWhereTheTemplateCannotBeSaved() async throws {
        let file = "_photocase/templates/旅遊.json"
        try folder.makeLibrary()
        try folder.write("not json", to: file)
        try await app.add(folder)

        try await save()

        #expect(app.model.templateForm?.name == "旅遊" && folder.text(file) == "not json")
        let texts = (app.model.notice?.text ?? "") + (app.model.templateForm?.note ?? "")
        #expect(texts.contains(file))
    }

    /// The names go into the file, so the person is told without them.
    @Test func TEMPLATES_3_1_namesNoPrivateTagWhileTheyAreHidden() async throws {
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        await app.perform(.hideRestricted)

        await app.perform(.saveAsTemplate)

        let form = try #require(app.model.templateForm)
        #expect(form.text.contains("可能有私密標籤的名稱") && !form.text.contains("限制級"))
    }

    @Test func TEMPLATES_3_1_saysThatATemplateOfThisNameInAnotherCaseIsReplaced() async throws {
        try folder.makeLibrary()
        try addTemplate("Travel", tags: ["海邊"], to: folder)
        try await app.add(folder)
        await app.perform(.saveAsTemplate)

        app.model.enterTemplate(name: "travel")

        #expect(app.model.templateForm?.note?.contains("已經有「Travel」範本") == true)
    }

    // MARK: - Importing

    @Test func TEMPLATES_4_1_importsAFile() async throws {
        try folder.makeLibrary()
        try addTemplate("旅行", tags: ["海邊"], to: folder)
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        let old = folder.data("_photocase/templates/旅行.json")

        try await importFile("旅行.json", #"{"tagList": {"categories": [{"name": "地點"}]}}"#)

        #expect(try folder.library().templateNames() == ["旅行", "旅行 2"])
        #expect(folder.data("_photocase/templates/旅行.json") == old)
        #expect(try folder.library().template(named: "旅行 2").tagList.categories == ["地點"])
        #expect(try asked().contains("旅行 2"))
        try await answer(nil)
        #expect(app.model.templateQuestion == nil && folder.data(tagListFile) == tagList)
        #expect(app.model.templates.map(\.title) == ["生活照片", "插畫與漫畫", "旅行", "旅行 2"])
    }

    @Test(arguments: ["not json", #"{"photos": []}"#, #"{"categories": [{"name": "地點|日本"}]}"#, "a folder"])
    func TEMPLATES_4_1_refusesAFileThatIsNoTemplate(content: String) async throws {
        try folder.makeLibrary()
        try await app.add(folder)

        if content == "a folder" {
            try elsewhere.write("{}", to: "旅行.json/a.json")
            app.model.importTemplate(elsewhere.url.appendingPathComponent("旅行.json"))
            await app.model.finishWork()
        } else {
            try await importFile("旅行.json", content)
        }

        #expect(app.model.notice?.text.contains("「旅行.json」不是範本檔，也不是標籤清單") == true)
        #expect(app.model.templateQuestion == nil)
        #expect(try folder.library().templateNames() == [])
    }

    // MARK: - Applying

    /// A library with `地點|京都`, and the template `旅行` with two more tags and other rules.
    private func addTravel() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        var library = try folder.library(as: macBook)
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules, at: at("08:30"))
        try addTemplate("旅行", tags: ["地點|京都", "地點|大阪", "人物|家人"], to: folder) {
            $0.folderRule = "{yyyy}/{mm}"
            $0.agentInstructions = "同一趟旅行放在一起。"
        }
        try await app.add(folder)
    }

    @Test(arguments: TemplateUse.allCases)
    func TEMPLATES_5_1_appliesATemplate(use: TemplateUse) async throws {
        try await addTravel()
        let tagList = folder.data(tagListFile)

        try await apply("旅行")
        let text = try asked()
        let parts = ["旅行", "1 個分類", "2 個標籤", "{yyyy}/{mm}", "同一趟旅行放在一起。"]
        #expect(parts.filter { !text.contains($0) } == [])
        #expect(app.model.templateQuestion?.uses.map(\.value) == [.categoriesAndTags, .everything])
        #expect(app.model.templateQuestion?.uses.first?.title == "加入分類和標籤")
        #expect(app.model.templateQuestion?.uses.last?.title.contains("都套用") == true)
        #expect(folder.data(tagListFile) == tagList)
        try await answer(use)

        #expect(app.model.templateQuestion == nil && app.model.places.last == .allTags)
        #expect(app.allTags == ["地點 1", "  京都 1", "  大阪 0", "人物 0", "  家人 0"])
        let rules = try folder.library().rules
        #expect(rules.folderRule == (use == .everything ? "{yyyy}/{mm}" : "{yyyy}"))
        #expect(rules.agentInstructions == (use == .everything ? "同一趟旅行放在一起。" : defaultRules.agentInstructions))
        #expect(try folder.tags(of: "a.png") == ["地點|京都"])
    }

    @Test(arguments: [true, false])
    func TEMPLATES_5_1_refusesATagWhereTheTemplateHasACategory(hides: Bool) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["角色|原神"], restricted: hides ? ["角色|原神"] : [])
        try addTemplate("遊戲", tags: ["地點|京都", "角色|原神|胡桃"], to: folder)
        try await app.add(folder)
        if hides { await app.perform(.hideRestricted) }
        let tagList = folder.data(tagListFile)

        try await apply("遊戲")
        if app.model.templateQuestion != nil { try await answer(.categoriesAndTags) }

        let text = try #require(app.model.notice?.text)
        if hides {
            #expect(text.contains("隱藏私密照片") && !text.contains("原神"))
        } else {
            #expect(text.contains("角色 › 原神"))
        }
        #expect(app.model.templateQuestion == nil && folder.data(tagListFile) == tagList)
    }

    // MARK: - Private photos

    /// Adds a template that restricts another tag than the library does.
    private func addTemplateWithAPrivateTag() throws {
        try addTemplate("我的收藏", tags: ["分級|限制級"], to: folder) { $0.restrictedTags = ["分級|限制級"] }
    }

    private func addPrivatePhotos() async throws {
        try folder.images("a.png", "b.png", "c.png", "d.png")
        try folder.makeLibrary(
            tags: ["私人", "分級|限制級"], restricted: ["私人"],
            photos: ["a.png": ["私人"], "b.png": ["私人"], "c.png": ["分級|限制級"]])
        try addTemplateWithAPrivateTag()
        try await app.add(folder)
    }

    @Test(arguments: TemplateUse.allCases)
    func TEMPLATES_6_1_saysWhichPhotosOtherRulesShowAndHide(use: TemplateUse) async throws {
        try await addPrivatePhotos()

        try await apply("我的收藏")
        let text = try asked()
        #expect(text.contains("2 張照片不再是私密照片") && text.contains("1 張照片會變成私密照片"))
        #expect(text.contains("私人") && text.contains("分級 › 限制級"))
        try await answer(use)

        app.model.show(.allPhotos)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == (use == .everything ? ["a.png", "b.png", "d.png"] : ["c.png", "d.png"]))
    }

    @Test(arguments: [true, false])
    func TEMPLATES_6_1_appliesNoRulesWhileRestrictedPhotosAreHidden(isSomethingRestricted: Bool) async throws {
        if isSomethingRestricted {
            try await addPrivatePhotos()
        } else {
            try folder.makeLibrary(tags: ["地點|京都"])
            try addTemplateWithAPrivateTag()
            try await app.add(folder)
        }
        await app.perform(.hideRestricted)

        try await apply("我的收藏")

        #expect(app.model.templateQuestion?.uses.map(\.value) == [.categoriesAndTags])
        let text = try asked()
        #expect(text.contains("隱藏私密照片") && !text.contains(/[0-9]/))
        #expect(!text.contains("私人") && !text.contains("限制級"))
        app.model.answerTemplate(.everything)
        await app.model.finishWork()
        #expect(try folder.library().rules.restrictedTags == (isSomethingRestricted ? ["私人"] : []))
    }

    @Test func TAGMANAGER_10_1_asksAgainBeforeATemplateIsApplied() async throws {
        try await addPrivatePhotos()
        try await apply("我的收藏")
        #expect(try asked().contains("2 張照片不再是私密照片"))
        let tagList = folder.data(tagListFile)

        try folder.library(as: iPhone).set("d.png", at: at("10:00")) { $0.tags = ["私人"] }
        try await answer(.everything)

        #expect(try asked().contains("3 張照片不再是私密照片") && folder.data(tagListFile) == tagList)
        try await answer(.everything)
        #expect(app.model.templateQuestion == nil)
        #expect(try folder.library().rules.restrictedTags == ["分級|限制級"])
    }

    /// A template is applied, saved, or shared. Each says private names while they are shown.
    @Test(arguments: ["apply", "save", "share"], [true, false])
    func TAGMANAGER_10_1_dropsWhatATemplateAsksOncePhotosAreHidden(what: String, hides: Bool) async throws {
        try await addPrivatePhotos()
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try await app.add(other)
        try await app.open("旅遊")
        try await save(as: "旅行")
        let before = folder.contents
        let settings = folder.data(settingsFile)
        switch what {
        case "apply":
            try await apply("我的收藏")
            #expect(try asked().contains("私人"))
        case "save":
            await app.perform(.saveAsTemplate)
            #expect(app.model.templateForm?.text.contains("私人") == true)
        default:
            try await share("旅行")
            #expect(try app.asked().contains("私人"))
        }

        if hides { await app.perform(.hideRestricted) } else { try await app.open("乙") }

        #expect(app.model.templateQuestion == nil && app.model.templateForm == nil && app.model.question == nil)
        app.model.answerTemplate(.everything)
        app.model.saveTemplateForm()
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.model.sharedTemplate == nil)
        #expect(folder.contents == before && folder.data(settingsFile) == settings)
    }

    // MARK: - Sharing

    private func share(_ title: String) async throws {
        app.model.shareTemplate(try template(title).id)
        await app.model.finishWork()
    }

    @Test(arguments: [true, false])
    func TEMPLATES_7_1_saysThatPrivateNamesGoAlong(isRestrictedByTheTemplate: Bool) async throws {
        try folder.makeLibrary(restricted: isRestrictedByTheTemplate ? [] : ["分級|限制級"])
        try addTemplate("我的收藏", tags: ["地點|京都", "分級|限制級"], to: folder) {
            if isRestrictedByTheTemplate { $0.restrictedTags = ["分級|限制級"] }
        }
        try await app.add(folder)

        try await share("我的收藏")
        #expect(try app.asked().contains("分級 › 限制級"))
        #expect(app.model.sharedTemplate == nil)
        try await app.answer(agree: true)

        let file = try #require(app.model.sharedTemplate)
        #expect(file.lastPathComponent == "我的收藏.json")
        #expect(!file.path.hasPrefix(folder.url.path))
        #expect(try Data(contentsOf: file) == folder.data("_photocase/templates/我的收藏.json"))
        app.model.endSharing()
        #expect(app.model.sharedTemplate == nil)
    }

    /// The restricted tags of a library keep the names that its private tags had (LIBRARY-24.1).
    @Test(arguments: [true, false])
    func TEMPLATES_7_1_namesAPrivateTagThatIsGone(isRenamed: Bool) async throws {
        try folder.makeLibrary(tags: ["地點|京都", "分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        if isRenamed {
            try await app.rename("分級|限制級", to: "R18")
        } else {
            try await app.choose("刪除…", on: "分級|限制級")
            try await app.answer(agree: true)
        }

        await app.perform(.saveAsTemplate)
        let text = try #require(app.model.templateForm?.text)
        #expect(text.contains("分級 › 限制級") && text.contains("分級 › R18") == isRenamed)
        app.model.saveTemplateForm()
        await app.model.finishWork()
        try await share("旅遊")

        #expect(folder.text("_photocase/templates/旅遊.json")?.contains("限制級") == true)
        #expect(try app.asked().contains("分級 › 限制級") && app.asked().contains("分級 › R18") == isRenamed)
        #expect(app.model.sharedTemplate == nil)
    }

    @Test func TEMPLATES_7_1_namesWhatTheLibraryOfTheTemplateRestricts() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary(restricted: ["私人"])
        try addTemplate("工作", categories: ["地點", "私人"], to: other)
        try folder.makeLibrary()
        try await app.add(other)
        try await app.add(folder)

        try await share("工作")

        #expect(try app.asked().contains("私人"))
        #expect(app.model.sharedTemplate == nil)
    }

    @Test(arguments: [true, false], [true, false])
    func TEMPLATES_7_1_asksInEachCaseWhileTheyAreHidden(hides: Bool, isRestricted: Bool) async throws {
        try folder.makeLibrary(restricted: isRestricted ? ["分級|限制級"] : [])
        try addTemplate("我的收藏", tags: ["地點|京都", "分級|限制級"], to: folder)
        try await app.add(folder)
        if hides { await app.perform(.hideRestricted) }

        try await share("我的收藏")

        #expect((app.model.question != nil) == (hides || isRestricted))
        if hides {
            let text = try app.asked()
            #expect(text.contains("可能有私密標籤的名稱") && !text.contains("限制級"))
        }
        #expect((app.model.sharedTemplate == nil) == (hides || isRestricted))
    }
}
