import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Several tags that are selected in the table of a Mac, and deleted or dragged together.
@Suite @MainActor struct SeveralTagsTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    private func delete(_ tags: [TagPath]) async {
        app.model.delete(tags)
        await app.model.finishWork()
    }

    private func drop(_ tags: [TagPath], on category: TagPath?) async {
        #expect(app.model.canDrop(tags, on: category))
        app.model.drop(tags, on: category)
        await app.model.finishWork()
    }

    /// How many changes the logs of all devices hold.
    private var logLines: Int {
        folder.files(under: "_photocase/logs").values.reduce(0) { $0 + $1.split(separator: UInt8(ascii: "\n")).count }
    }

    /// Expects that the app asks with each of these texts and has not changed the tag list.
    private func expectQuestion(
        _ texts: [String], since tagList: Data?, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let asked = try app.asked(sourceLocation: sourceLocation)
        #expect(texts.filter { !asked.contains($0) } == [], sourceLocation: sourceLocation)
        #expect(folder.data(tagListFile) == tagList, sourceLocation: sourceLocation)
    }

    // MARK: - Deleting

    @Test func TAGMANAGER_20_1_deletesSeveralTagsInOneChange() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|大阪", "地點|奈良", "作品|原神"],
            photos: ["a.png": ["地點|京都", "地點|大阪"], "b.png": ["地點|大阪", "作品|原神"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        // A view has what is selected in no order.
        let tags: [TagPath] = ["地點|奈良", "地點|京都", "地點|大阪"]

        let menu = app.model.tagMenu(on: tags)
        #expect(menu.map(\.title) == ["刪除 3 個標籤…"] && menu.map(\.action) == [.delete])
        await delete(tags)
        // Each photo counts once: one has two of them.
        try expectQuestion(
            ["刪除 3 個標籤", "京都", "大阪", "奈良", "2 張", "照片本身不會被刪除", "在 App 裡不能還原"], since: tagList)
        let places = try ["京都", "大阪", "奈良"].map { try app.asked().range(of: $0)?.lowerBound }.compactMap(\.self)
        #expect(places.count == 3 && places == places.sorted())
        try await app.answer(agree: false)
        #expect(folder.data(tagListFile) == tagList)
        await delete(tags)
        await app.perform(.hideRestricted)
        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        await app.perform(.hideRestricted)

        await delete(tags)
        let log = ScreenLog(app.model)
        let lines = logLines
        try await app.answer(agree: true)

        #expect(try folder.tagList().tags == ["作品|原神"])
        #expect(try folder.tags(of: "a.png") == [] && folder.tags(of: "b.png") == ["作品|原神"])
        #expect(app.allTags == ["地點 0", "作品 1", "  原神 1"])
        let numbers = Set(log.screens.map { screen in outline(screen.allTags).filter { $0.hasPrefix("  ") }.count })
        #expect(numbers == [4, 1])
        #expect(logLines == lines + 1)
    }

    @Test func TAGMANAGER_20_1_namesSixOfManyTags() async throws {
        let names = (1...8).map { "標籤\($0)" }
        try folder.makeLibrary(tags: names.map { TagPath($0) })
        try await app.add(folder)

        await delete(names.map { TagPath($0) })

        let asked = try app.asked()
        #expect(names.filter(asked.contains).count == 6 && asked.contains("還有 2 個"))
        #expect(asked.contains("刪除 8 個標籤") && asked.contains("目前沒有照片用到"))
    }

    /// Neither tag alone would make the photo that has both public.
    @Test func TAGMANAGER_20_1_saysWhatDeletingPrivateTagsTogetherShows() async throws {
        try folder.images("a.png", "b.png", "c.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "分級|R15", "私人|日記"], restricted: ["分級|限制級", "分級|R15", "私人"],
            photos: [
                "a.png": ["分級|限制級", "分級|R15"], "b.png": ["分級|R15"], "c.png": ["分級|限制級", "私人|日記"],
            ])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        await delete(["分級|限制級", "分級|R15"])

        try expectQuestion(["3 張", "2 張照片不再是私密照片"], since: tagList)
        await app.perform(.hideRestricted)
        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        await app.perform(.hideRestricted)
        await delete(["分級|限制級", "分級|R15"])
        try await app.answer(agree: true)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "b.png"])
    }

    @Test func TAGMANAGER_20_1_saysThatHiddenPhotosChangeToo() async throws {
        try folder.images("a.png", "b.png", "c.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|大阪", "私人"], restricted: ["私人"],
            photos: ["a.png": ["地點|京都"], "b.png": ["地點|大阪"], "c.png": ["地點|京都", "地點|大阪", "私人"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        let tagList = folder.data(tagListFile)

        await delete(["地點|京都", "地點|大阪"])

        try expectQuestion(["2 張", "沒有顯示的照片也會一起改"], since: tagList)
        #expect(try !app.asked().contains("私人"))
        try await app.answer(agree: true)
        #expect(try folder.tags(of: "c.png") == ["私人"])
    }

    @Test func TAGMANAGER_20_1_changesNothingWhereOneIsGone() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["地點|京都", "地點|大阪"], photos: ["a.png": ["地點|京都"]])
        try await app.add(folder)
        await delete(["地點|京都", "地點|大阪"])
        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.delete("地點|大阪") }

        try await app.answer(agree: true)

        let text = try #require(app.model.notice?.text, "the app says nothing")
        #expect(text.contains("大阪") && text.contains("已經不在標籤清單裡"))
        #expect(app.model.question == nil)
        #expect(try folder.tagList().tags == ["地點|京都"] && folder.tags(of: "a.png") == ["地點|京都"])

        // The same where it was gone before the app asked: no question about the other one alone.
        await delete(["地點|京都", "地點|大阪"])
        #expect(app.model.question == nil && app.model.notice?.text.contains("大阪") == true)
        #expect(try folder.tagList().tags == ["地點|京都"])
    }

    /// Another device makes one of them private while the app asks, and private photos are hidden. No text names it from
    /// then on, also not until the refresh ends.
    @Test(arguments: [true, false])
    func TAGMANAGER_10_1_namesNoTagThatBecamePrivateMeanwhile(answers: Bool) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華"], photos: ["a.png": ["人物|小明"], "b.png": ["人物|小華"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        await delete(["人物|小明", "人物|小華"])
        #expect(try app.asked().contains("小華"))
        let tagList = folder.data(tagListFile)
        var library = try folder.library(as: iPhone)
        var rules = library.rules
        rules.restrictedTags = ["人物|小華"]
        try library.save(rules, at: at("10:00"))

        let log = ScreenLog(app.model)
        if answers { try await app.answer(agree: true) } else { await app.refresh() }

        #expect(!log.screens.contains { $0.notice?.text.contains("小華") == true })
        #expect(app.model.question == nil && app.model.notice == nil && app.photos == ["a.png"])
        #expect(folder.data(tagListFile) == tagList)
    }

    // MARK: - Dragging

    @Test func TAGMANAGER_20_1_movesSeveralTagsInOneChange() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華", "待整理"], categories: ["朋友"],
            photos: ["a.png": ["人物|小明", "人物|小華"], "b.png": ["人物|小美"]])
        try await app.add(folder)
        #expect(!app.model.canDrop(["待整理"], on: nil))
        #expect(!app.model.canDrop(["人物|小明", "人物|小華"], on: "人物"))

        let log = ScreenLog(app.model)
        // The tag list lacks the one that comes last.
        await drop(["人物|小美", "人物|小華", "人物|小明"], on: "朋友")

        #expect(app.model.question == nil && app.model.notice == nil)
        #expect(try folder.tagList().tags.filter { $0 != "待整理" } == ["朋友|小明", "朋友|小華", "朋友|小美"])
        #expect(try Set(folder.tags(of: "a.png")) == ["朋友|小明", "朋友|小華"])
        #expect(try folder.tags(of: "b.png") == ["朋友|小美"])
        let friends = Set(log.screens.map { $0.allTags.first { $0.title == "朋友" }?.inside.count })
        #expect(friends == [0, 3])

        // Only those go that are not there yet.
        await drop(["朋友|小美", "待整理"], on: nil)
        #expect(Set(try folder.tagList().tags) == ["朋友|小明", "朋友|小華", "小美", "待整理"])
    }

    @Test func TAGMANAGER_20_1_saysWhatAPrivateCategoryHidesTogether() async throws {
        try folder.images("d.png", "e.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華"], categories: ["私人"], restricted: ["私人"],
            photos: ["d.png": ["人物|小明", "人物|小華"], "e.png": ["人物|小華"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        await drop(["人物|小明", "人物|小華"], on: "私人")

        try expectQuestion(["2 張照片會變成私密照片"], since: tagList)
        try await app.answer(agree: true)
        #expect(try Set(folder.tags(of: "d.png")) == ["私人|小明", "私人|小華"])

        await drop(["私人|小明", "私人|小華"], on: nil)
        #expect(["仍然是私密的", "設定"].filter { app.model.question?.text.contains($0) != true } == [])
        #expect(try Set(folder.tags(of: "d.png")) == ["私人|小明", "私人|小華"])
    }

    @Test func TAGMANAGER_20_1_asksWhereOneOfThemIsMerged() async throws {
        try folder.images("a.png", "b.png", "c.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華", "朋友|小明"],
            photos: ["a.png": ["人物|小明"], "b.png": ["人物|小明", "朋友|小明"], "c.png": ["人物|小華"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        await drop(["人物|小明", "人物|小華"], on: "朋友")

        try expectQuestion(["人物 › 小明", "朋友 › 小明", "2 張", "在 App 裡不能還原"], since: tagList)
        #expect(try !app.asked().contains("人物 › 小華"))
        try await app.answer(agree: true)
        #expect(Set(try folder.tagList().tags) == ["朋友|小明", "朋友|小華"])
        #expect(try folder.tags(of: "a.png") == ["朋友|小明"] && folder.tags(of: "b.png") == ["朋友|小明"])
        #expect(try folder.tags(of: "c.png") == ["朋友|小華"])
    }

    @Test func TAGMANAGER_20_1_namesSixOfManyThatAreMerged() async throws {
        let names = (1...8).map { "標籤\($0)" }
        try folder.makeLibrary(tags: names.flatMap { [TagPath("人物|" + $0), TagPath("朋友|" + $0)] })
        try await app.add(folder)

        await drop(names.map { TagPath("人物|" + $0) }, on: "朋友")

        let asked = try app.asked()
        #expect(names.filter { asked.contains("人物 › " + $0) && asked.contains("朋友 › " + $0) }.count == 6)
        #expect(asked.contains("還有 2 個"))
    }

    @Test func TAGMANAGER_20_1_movesNoneWhereOneCannotBeThere() async throws {
        try folder.makeLibrary(tags: ["人物|小華", "人物|小明"], categories: ["朋友|小明"])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        await drop(["人物|小華", "人物|小明"], on: "朋友")

        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        let text = try #require(app.model.notice?.text, "the app says nothing")
        #expect(text.contains("小明") && text.contains("不能在同一層同名"))
    }
}
