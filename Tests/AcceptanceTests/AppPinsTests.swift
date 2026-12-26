import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Names that are used more than once, pins, colours, and icons.
@Suite @MainActor struct AppPinsTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - Names that are used more than once

    @Test func TAGMANAGER_14_1_listsTheNamesThatAreUsedMoreThanOnce() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "朋友|小明", "作品|原神", "類型|cosplay"],
            categories: ["人物", "朋友", "作品", "角色|原神", "類型"],
            photos: ["a.png": ["Cosplay"]])
        try await app.add(folder)

        app.openAllTags()
        let line = try #require(try app.page().sameNames)
        #expect(line.title == "同名的分類和標籤" && line.count == 3 && line.place == .sameNames)
        app.model.enter(line.place)
        #expect(app.model.main == .allTags)
        let groups = [
            ["人物 › 小明 標籤 0", "朋友 › 小明 標籤 0"], ["作品 › 原神 標籤 0", "角色 › 原神 分類 0"],
            ["類型 › cosplay 標籤 0", "Cosplay 標籤 1"],
        ]
        #expect(app.sameNames == groups)
        #expect(app.model.sameNames?.text.contains("合併成一個") == true)

        try await app.choose("合併到「朋友 › 小明」", on: "人物|小明")
        try await app.answer(agree: true)

        #expect(app.model.places.last == .sameNames)
        #expect(app.sameNames == Array(groups.dropFirst()))
    }

    @Test func TAGMANAGER_14_1_saysThatNoNameIsUsedMoreThanOnce() async throws {
        try folder.makeLibrary(tags: ["人物|小明", "朋友|小明"])
        try await app.add(folder)
        app.openAllTags()
        app.model.enter(.sameNames)

        try await app.choose("合併到「朋友 › 小明」", on: "人物|小明")
        try await app.answer(agree: true)

        #expect(app.sameNames.isEmpty && app.model.sameNames?.emptyText == "沒有同名的分類或標籤")
        #expect(app.model.tagPage(at: .allTags) != nil && app.model.tagPage(at: .allTags)?.sameNames == nil)
    }

    // MARK: - Pins

    @Test func TAGMANAGER_15_1_pinsAnItemAfterTheOthers() async throws {
        try folder.makeLibrary(tags: ["作品|原神"], categories: ["地點"])
        // As a tag list is of which nobody has set the pins.
        var file = try #require(folder.json(tagListFile))
        file["pinned"] = nil
        try folder.write(jsonText(file), to: tagListFile)
        try await app.add(folder)
        let before = app.lines(.pins)
        #expect(Set(before) == ["地點 0", "作品 0"])

        try await app.choose("釘選到側邊欄", on: "作品|原神")
        #expect(app.lines(.pins) == before + ["原神 0"])
        try await app.choose("從側邊欄移除", on: "地點")
        #expect(app.lines(.pins) == ["作品 0", "原神 0"])
        #expect(try folder.tagList().categories == ["地點", "作品"] && folder.tagList().tags == ["作品|原神"])

        try await app.choose("從側邊欄移除", on: "作品")
        try await app.choose("從側邊欄移除", on: "作品|原神")
        await app.restart()
        #expect(app.model.sidebar.map(\.kind).contains(.library) && !app.model.sidebar.map(\.kind).contains(.pins))
    }

    /// Without pins of its own, a tag list has each category that stands by itself among them.
    @Test func TAGMANAGER_15_1_pinsNoCategoryThatOnlyPhotosHaveWithATagInIt() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(categories: ["地點"], photos: ["a.png": ["旅行|海邊"]])
        var file = try #require(folder.json(tagListFile))
        file["pinned"] = nil
        try folder.write(jsonText(file), to: tagListFile)
        try await app.add(folder)
        #expect(app.lines(.pins) == ["地點 0"])

        try await app.choose("釘選到側邊欄", on: "旅行|海邊")

        #expect(app.lines(.pins) == ["地點 0", "海邊 1"])
    }

    @Test func TAGMANAGER_15_1_putsPinsInAnotherOrder() async throws {
        let app = try TestApp(.mac)
        try folder.makeLibrary(
            tags: ["分級|限制級"], categories: ["地點", "作品", "人物"], restricted: ["分級|限制級"],
            pins: ["地點", "分級|限制級", "作品", "人物"])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.lines(.pins) == ["地點 0", "作品 0", "人物 0"])

        app.model.movePin("人物", before: "地點")
        await app.model.finishWork()
        #expect(app.lines(.pins) == ["人物 0", "地點 0", "作品 0"])
        app.model.movePin("地點", before: nil)
        await app.model.finishWork()
        #expect(app.lines(.pins) == ["人物 0", "作品 0", "地點 0"])

        await app.perform(.hideRestricted)
        #expect(app.lines(.pins) == ["人物 0", "作品 0", "地點 0", "限制級 0"])
    }

    // MARK: - Colours and icons

    @Test func TAGMANAGER_16_1_givesACategoryAColour() async throws {
        try folder.makeLibrary(tags: ["地點|京都"], categories: ["地點|關西"], pins: ["地點|京都"])
        var library = try folder.library(as: macBook)
        try library.editTagList(at: at("08:30")) {
            try $0.setStyle(CategoryStyle(color: nil, icon: "leaf.fill"), of: "地點")
        }
        try await app.add(folder)

        var menu = try #require(app.model.styleMenu(of: "地點"))
        #expect(menu.style.icon == "leaf.fill" && menu.style.color == nil)
        #expect(
            menu.colors.map(\.title) == [
                "藍", "紫", "粉紅", "紅", "橘", "黃", "綠", "薄荷", "藍綠", "青", "靛", "棕", "灰",
            ])
        #expect(
            menu.colors.map(\.value) == [
                "blue", "purple", "pink", "red", "orange", "yellow", "green", "mint", "teal", "cyan", "indigo", "brown",
                "gray",
            ])
        #expect(menu.icons.count == 25 && menu.icons.first == "tag.fill" && menu.icons.last == "calendar")
        #expect(app.model.styleMenu(of: "地點|關西") == nil && app.model.styleMenu(of: "地點|京都") == nil)

        menu.style.color = menu.colors.first { $0.title == "紅" }?.value
        app.model.setStyle(menu.style, of: "地點")
        await app.model.finishWork()

        let style = CategoryStyle(color: "red", icon: "leaf.fill")
        #expect(try folder.tagList().style(of: "地點") == style)
        #expect(app.model.styleMenu(of: "地點")?.style == style)
        #expect(app.model.allTags.first?.color == "red" && app.model.allTags.first?.symbol == "leaf.fill")
        #expect(app.model.sidebar.first { $0.kind == .pins }?.rows.map(\.color) == ["red"])
    }
}
