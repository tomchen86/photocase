import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// All Tags, and how items are added, named, and moved there.
@Suite @MainActor struct AppTagsTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - All Tags

    private func addPlaces(to app: TestApp) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["地點|大阪", "地點|關西|京都", "待整理"], photos: ["a.png": ["地點|關西|京都"]])
        try await app.add(folder)
    }

    @Test(arguments: [Surroundings.Device.iPhone, .iPad])
    func TAGMANAGER_1_1_goesThroughAllTagsLevelByLevel(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await addPlaces(to: app)

        app.openAllTags()
        let top = try app.page()
        #expect(app.model.main == .allTags)
        #expect(top.title == "所有標籤" && top.path == nil && top.photos == nil && top.sameNames == nil)
        #expect(top.categories.title == "分類" && top.categories.rows.lines == ["地點 1"])
        #expect(top.categories.rows.first?.place == .category("地點"))
        #expect(top.tags.title == "不在分類裡的標籤" && top.tags.rows.lines == ["待整理 0"])

        app.model.enter(.category("地點"))
        let places = try app.page()
        #expect(app.model.main == .allTags)
        #expect(places.title == "地點" && places.path == nil && places.emptyText == nil)
        #expect(places.categories.title == "子分類" && places.categories.rows.lines == ["關西 1"])
        #expect(places.tags.title == "標籤" && places.tags.rows.lines == ["大阪 0"])

        app.model.enter(.category("地點|關西"))
        let kansai = try app.page()
        #expect(kansai.title == "關西" && kansai.path == "地點")
        #expect(kansai.photos.map { [$0].lines } == ["看照片 1"] && kansai.photos?.place == .tag("地點|關西"))
        #expect(kansai.categories.rows.isEmpty && kansai.tags.rows.lines == ["京都 1"])

        app.model.enter(try #require(kansai.tags.rows.first?.place))
        #expect(app.photos == ["a.png"])
        for title in ["關西", "地點", "所有標籤"] {
            app.model.perform(.back)
            #expect(try app.page().title == title)
        }
        // In a narrow window the page of `選集` is below All Tags (BROWSE-60.1).
        #expect(app.model.state(of: .back).isEnabled == (device == .iPhone))
    }

    @Test func TAGMANAGER_1_1_replacesTheOpenCategoryOnAMac() async throws {
        let app = try TestApp(.mac)
        try await addPlaces(to: app)

        app.openAllTags("地點", "地點|關西")

        #expect(try app.page().title == "關西")
        #expect(app.model.places == [.allTags, .category("地點|關西")])
        let top = try #require(app.model.tagPage(at: .allTags))
        #expect(outline(top.categories.rows) == ["地點 1", "  關西 1"])
        app.model.perform(.back)
        #expect(app.model.places == [.allTags])
    }

    @Test(arguments: [("地點|關西", "地點"), ("地點", "所有標籤")] as [(TagPath, String)])
    func TAGMANAGER_1_1_leavesACategoryThatIsGone(renamed: TagPath, shown: String) async throws {
        try await addPlaces(to: app)
        app.openAllTags("地點", "地點|關西")
        #expect(try app.page().title == "關西")

        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.rename(renamed, to: "其他") }
        await app.refresh()

        #expect(try app.page().title == shown)
    }

    @Test func TAGMANAGER_1_1_saysThatNothingIsThere() async throws {
        try folder.makeLibrary()
        try await app.add(folder)

        app.openAllTags()
        #expect(try app.page().emptyText?.contains("還沒有標籤") == true)
        try await app.add(.addCategory, "地點")
        app.openAllTags("地點")

        #expect(try app.page().title == "地點")
        #expect(try app.page().emptyText?.contains("這個分類還沒有標籤") == true)
    }

    // MARK: - What a Mac shows of a category

    @Test func TAGMANAGER_18_1_showsTheNumbersOfTheOpenCategory() async throws {
        let app = try TestApp(.mac)
        try folder.images("a.png", "b.png", "c.png", "d.png")
        try folder.makeLibrary(
            tags: ["地點|關西|京都", "地點|關西|大阪", "地點|關西|奈良|公園"], categories: ["作品"],
            photos: [
                "a.png": ["地點|關西|京都", "地點|關西|大阪"], "b.png": ["地點|關西|大阪"], "c.png": ["地點|關西|奈良|公園"],
            ])
        try await app.add(folder)

        app.openAllTags("地點", "地點|關西")
        #expect(try app.page().numbers == "地點 · 2 個標籤 · 1 個子分類 · 3 張照片")
        app.openAllTags("地點")
        #expect(try app.page().numbers == "0 個標籤 · 1 個子分類 · 3 張照片")
        app.openAllTags("作品")
        #expect(try app.page().numbers == "0 個標籤 · 0 張照片")
        app.openAllTags("地點", "地點|關西", "地點|關西|奈良")
        #expect(try app.page().numbers == "地點 › 關西 · 1 個標籤 · 1 張照片")
        app.openAllTags()
        #expect(try app.page().numbers == nil)
    }

    @Test func TAGMANAGER_18_1_countsNothingThatIsHidden() async throws {
        let app = try TestApp(.mac)
        try folder.images("a.png", "b.png")
        let restricted: [TagPath] = ["分級|限制級", "分級|私人"]
        try folder.makeLibrary(
            tags: ["分級|普遍級", "分級|限制級"], categories: ["分級|私人"], restricted: restricted,
            photos: ["a.png": ["分級|普遍級"], "b.png": ["分級|限制級"]])
        try await app.add(folder)
        app.openAllTags("分級")
        #expect(try app.page().numbers == "2 個標籤 · 1 個子分類 · 2 張照片")

        await app.perform(.hideRestricted)

        #expect(try app.page().numbers == "1 個標籤 · 1 張照片")
    }

    @Test func TAGMANAGER_19_1_marksATagWhoseNameIsUsedElsewhere() async throws {
        let app = try TestApp(.mac)
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華", "朋友|小明", "Cosplay"], categories: ["類型|cosplay"])
        try await app.add(folder)

        app.openAllTags("人物")
        let people = try app.page().tags.rows
        #expect(people.map(\.title) == ["小明", "小華"])
        #expect(people.map(\.namesakes) == ["其他地方也有「小明」：朋友 › 小明", nil])
        app.openAllTags()
        #expect(try app.page().tags.rows.map(\.namesakes) == ["其他地方也有「Cosplay」：類型 › cosplay"])

        try await app.rename("朋友|小明", to: "小美")
        app.openAllTags("人物")
        #expect(try app.page().tags.rows.map(\.namesakes) == [nil, nil])
    }

    @Test func TAGMANAGER_19_1_namesThreeAndNothingHidden() async throws {
        let app = try TestApp(.mac)
        try folder.images("a.png")
        // `私人` is restricted, and so is what is in it. Only a hidden photo has `家教|小美`, which the tag list lacks.
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|小華", "人物|小美", "朋友|小明", "同學|小明", "家人|小明", "鄰居|小明", "私人|小華"],
            restricted: ["私人"], photos: ["a.png": ["私人|小華", "家教|小美"]])
        try await app.add(folder)
        app.openAllTags("人物")
        let first = "其他地方也有「小明」：朋友 › 小明、同學 › 小明、家人 › 小明"
        #expect(
            try app.page().tags.rows.map(\.namesakes) == [
                first, "其他地方也有「小華」：私人 › 小華", "其他地方也有「小美」：家教 › 小美",
            ])

        await app.perform(.hideRestricted)

        #expect(try app.page().tags.rows.map(\.namesakes) == [first, nil, nil])
    }

    // MARK: - What can be done

    @Test func TAGMANAGER_2_1_offersWhatFitsTheItem() async throws {
        try folder.images("旅行/a.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "朋友|小明", "作品|原神"], categories: ["角色|原神"], pins: ["人物"])
        try await app.add(folder)

        #expect(
            app.menu(on: "人物") == [
                "看照片", "新增標籤…", "新增子分類…", "從側邊欄移除", "外觀", "重新命名", "移到…", "刪除…",
            ])
        #expect(
            app.menu(on: "人物|小明") == [
                "看照片", "釘選到側邊欄", "重新命名", "移到…", "合併到「朋友 › 小明」", "刪除…",
            ])
        #expect(
            app.menu(on: "角色|原神") == [
                "看照片", "新增標籤…", "新增子分類…", "釘選到側邊欄", "重新命名", "移到…", "刪除…",
            ])
        #expect(app.model.tagMenu(on: .category("人物")) == app.model.tagMenu(on: .tag("人物")))
        for place in [Place.folder("旅行"), .allPhotos, .allTags, .tag("沒有這個")] {
            #expect(app.model.tagMenu(on: place).isEmpty)
        }
    }

    // MARK: - Adding

    @Test func TAGMANAGER_3_1_addsATagToTheCategoryThatIsChosen() async throws {
        try folder.makeLibrary(categories: ["地點|關西"])
        try await app.add(folder)
        app.openAllTags("地點")

        app.model.perform(.addTag)
        let form = try #require(app.model.tagForm)
        #expect(form.kind == .addTag && form.name.isEmpty && !form.canSave)
        #expect(form.categories.map(\.title) == ["不放在分類裡", "地點", "地點 › 關西"])
        #expect(form.categories.map(\.value) == [nil, "地點", "地點|關西"])
        #expect(form.category == "地點")
        #expect(form.text == "標籤會標在照片上。要分得更細，可以先新增子分類，再把標籤放進去。")
        try await app.save(" 京都 ", in: "地點|關西")

        #expect(app.model.tagForm == nil && app.model.question == nil)
        #expect(try folder.tagList().tags == ["地點|關西|京都"])
        #expect(app.model.places.last == .category("地點|關西"))
        #expect(try app.page().tags.rows.lines == ["京都 0"])
    }

    static let commands: [Command: (title: String, key: String)] = [
        .addTag: ("新增標籤…", "⌘N"), .addCategory: ("新增分類…", "⇧⌘N"),
    ]

    @Test func TAGMANAGER_3_1_addsACategoryFromThePhotos() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await app.add(folder)
        for (command, expected) in Self.commands {
            let state = app.model.state(of: command)
            #expect(state.title == expected.title && state.key == expected.key && state.isEnabled)
            #expect(
                state.help.contains(expected.key) && state.help.count > expected.title.count + expected.key.count)
        }

        app.model.perform(.addCategory)
        let form = try #require(app.model.tagForm)
        #expect(form.categories.map(\.title) == ["最上層", "地點"] && form.category == nil)
        #expect(form.text == "分類像資料夾，裡面放標籤，也可以再放子分類。分類本身不會標在照片上。")
        try await app.save("作品")
        #expect(app.model.places == [.allTags])
        #expect(try app.page().categories.rows.map(\.title) == ["地點", "作品"])

        // The category whose photos are shown, and that of a menu.
        app.model.show(.tag("地點"))
        app.model.perform(.addTag)
        #expect(app.model.tagForm?.category == "地點")
        app.model.closeTagForm()
        #expect(app.model.tagForm == nil)
        try await app.choose("新增子分類…", on: "作品")
        #expect(app.model.tagForm?.category == "作品" && app.model.tagForm?.kind == .addCategory)
    }

    @Test func TAGMANAGER_3_1_putsATagThatOnlyPhotosHaveIntoTheTagList() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(photos: ["a.png": ["海邊"]])
        try await app.add(folder)

        try await app.add(.addTag, "海邊", in: .some(nil))

        #expect(try folder.tagList().tags == ["海邊"])
        #expect(app.allTags == ["海邊 1"])
    }

    // MARK: - Names

    struct Refusal: Sendable {
        var command: Command
        var category: TagPath
        var name: String
        var hides = false
        /// What the text says. Empty where there is none.
        var says: [String]
    }

    @Test(arguments: [
        Refusal(command: .addTag, category: "地點", name: " ", says: []),
        Refusal(command: .addTag, category: "地點", name: "關西|京都", says: ["名稱不能有「|」"]),
        Refusal(command: .addTag, category: "地點", name: "京都", says: ["已經有「地點 › 京都」了"]),
        Refusal(command: .addCategory, category: "地點", name: "京都", says: ["已經有叫「京都」的標籤", "不能在同一層同名"]),
        Refusal(command: .addTag, category: "分級", name: "限制級", says: ["已經有「分級 › 限制級」了"]),
        Refusal(
            command: .addTag, category: "分級", name: "限制級", hides: true,
            says: ["已經有「分級 › 限制級」了", "私密", "隱藏私密照片"]),
    ])
    func TAGMANAGER_4_1_refusesANameThatCannotBe(refusal: Refusal) async throws {
        try folder.makeLibrary(tags: ["地點|京都", "分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        if refusal.hides { await app.perform(.hideRestricted) }
        let tagList = folder.data(tagListFile)

        app.model.perform(refusal.command)
        try #require(app.model.tagForm != nil)
        app.model.enterTag(category: refusal.category)
        app.model.enterTag(name: refusal.name)

        #expect(app.model.tagForm?.canSave == false)
        #expect((app.model.tagForm?.problem == nil) == refusal.says.isEmpty)
        #expect(refusal.says.filter { app.model.tagForm?.problem?.contains($0) != true } == [])
        try await app.save()
        #expect(app.model.tagForm?.name == refusal.name && app.model.question == nil)
        #expect(folder.data(tagListFile) == tagList)

        // The name can be used elsewhere.
        app.model.enterTag(category: "分級")
        app.model.enterTag(name: "京都")
        #expect(app.model.tagForm?.canSave == (refusal.command == .addTag || refusal.category == "地點"))
        #expect(app.model.tagForm?.problem == nil)
    }

    @Test func TAGMANAGER_4_1_refusesTheNameOfTheOtherKind() async throws {
        try folder.makeLibrary(tags: ["作品|原神", "角色|胡桃"], categories: ["角色|原神"])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        func isRefused(_ text: String?) -> Bool {
            text?.contains("已經有叫") == true && text?.contains("不能在同一層同名") == true
        }

        try await app.choose("移到…", on: "作品|原神")
        app.model.enterTag(category: "角色")
        #expect(isRefused(app.model.tagForm?.problem) && app.model.tagForm?.canSave == false)
        app.model.closeTagForm()
        try await app.choose("重新命名", on: "角色|原神")
        app.model.enterTag(name: "胡桃")
        #expect(isRefused(app.model.tagForm?.problem) && app.model.tagForm?.canSave == false)
        app.model.closeTagForm()
        #expect(app.model.notice == nil)

        app.model.drop("作品|原神", on: "角色")
        await app.model.finishWork()
        #expect(isRefused(app.model.notice?.text))
        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_5_1_tellsWhereANameIsUsedAlready(adds: Bool) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["作品|原神"], categories: ["角色|崩壞"], photos: ["a.png": ["作品|原神"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        func ask() async throws {
            if adds {
                try await app.add(.addCategory, "原神", in: "角色")
            } else {
                try await app.rename("角色|崩壞", to: "原神")
            }
        }

        try await ask()
        let asked = try app.asked()
        #expect(["原神", "作品 › 原神", "標籤", "1 張", "Finder"].filter { !asked.contains($0) } == [])
        #expect(app.model.question?.agree == (adds ? "仍要新增" : "仍要改名"))
        #expect(folder.data(tagListFile) == tagList)
        try await app.answer(agree: false)
        #expect(app.model.tagForm?.name == "原神" && folder.data(tagListFile) == tagList)

        try await app.save()
        try await app.answer(agree: true)
        #expect(app.model.tagForm == nil)
        #expect(try folder.tagList().tags == ["作品|原神"])
        #expect(Set(try folder.tagList().categories) == Set(["作品", "角色", "角色|原神"] + (adds ? ["角色|崩壞"] : [])))
    }

    @Test func TAGMANAGER_5_1_namesSixOfManyPlaces() async throws {
        let categories = (1...8).map { TagPath(names: ["分類\($0)"]) }
        try folder.makeLibrary(tags: categories.map { TagPath(names: $0.names + ["其他"]) }, categories: ["新的"])
        try await app.add(folder)

        try await app.add(.addTag, "其他", in: "新的")

        let asked = try app.asked()
        #expect(categories.count { asked.contains("\($0.text) › 其他") } == 6)
        #expect(asked.contains("還有 2 個"))
    }

    @Test func TAGMANAGER_5_1_doesNotAskAboutTheSameNameWrittenAnotherWay() async throws {
        try folder.makeLibrary(tags: ["类型|cosplay", "作品|Cosplay"])
        try await app.add(folder)

        try await app.rename("类型|cosplay", to: "Cosplay")

        #expect(app.model.question == nil && app.model.tagForm == nil)
        #expect(try folder.tagList().tags == ["类型|Cosplay", "作品|Cosplay"])
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_5_1_asksToMergeWhereTheNameIsThereAlready(renames: Bool) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "人物|阿明", "朋友|小明"], photos: ["a.png": ["人物|小明"], "b.png": ["人物|小明"]])
        try await app.add(folder)

        if renames {
            try await app.rename("人物|小明", to: "阿明")
        } else {
            try await app.move("人物|小明", to: "朋友")
        }
        let asked = try app.asked()
        #expect(asked.contains(renames ? "人物 › 阿明" : "朋友 › 小明") && asked.contains("合併"))
        #expect(asked.contains("2 張") && asked.contains("在 App 裡不能還原"))
        try await app.answer(agree: true)

        let kept: TagPath = renames ? "人物|阿明" : "朋友|小明"
        #expect(Set(try folder.tagList().tags) == ["人物|阿明", "朋友|小明"])
        #expect(try folder.tags(of: "a.png") == [kept] && folder.tags(of: "b.png") == [kept])
    }

    // MARK: - Renaming and moving

    @Test func TAGMANAGER_6_1_renamesACategoryWithWhatOnlyPhotosHave() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["角色|原神|胡桃"], pins: ["角色|原神"],
            photos: ["a.png": ["角色|原神|胡桃"], "b.png": ["角色|原神|新角色"]])
        try await app.add(folder)
        app.openAllTags("角色", "角色|原神")

        try await app.rename("角色|原神", to: "Genshin")

        #expect(app.model.places == [.allTags, .category("角色"), .category("角色|Genshin")])
        #expect(try app.page().title == "Genshin")
        #expect(try app.page().tags.rows.lines == ["胡桃 1", "新角色 1"])
        #expect(app.lines(.pins) == ["Genshin 2"])
        #expect(app.allTags == ["角色 2", "  Genshin 2", "    胡桃 1", "    新角色 1"])
        #expect(try folder.tags(of: "a.png") == ["角色|Genshin|胡桃"])
        #expect(try folder.tags(of: "b.png") == ["角色|Genshin|新角色"])
    }

    @Test func TAGMANAGER_6_1_movesATagWhosePhotosAreShown() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["地點|京都"], categories: ["地點|關西", "作品"], photos: ["a.png": ["地點|京都"]])
        try await app.add(folder)
        app.model.show(.tag("地點|京都"))

        try await app.choose("移到…", on: "地點|京都")
        #expect(app.model.tagForm?.categories.map(\.title) == ["不放在分類裡", "地點 › 關西", "作品"])
        #expect(app.model.tagForm?.text?.contains("1 張") == true)
        try await app.save(in: "地點|關西")

        #expect(app.photos == ["a.png"])
        #expect(app.model.places == [.tag("地點|關西|京都")] && app.model.grid.path == "地點 › 關西")
        #expect(try folder.tags(of: "a.png") == ["地點|關西|京都"])
        // A category is not offered itself, what is in it, or where it is.
        try await app.choose("移到…", on: "地點")
        #expect(app.model.tagForm?.categories.map(\.title) == ["作品"])
    }

    @Test func TAGMANAGER_6_1_movesWhatIsDragged() async throws {
        let app = try TestApp(.mac)
        try folder.makeLibrary(tags: ["待整理"], categories: ["地點|關西"])
        try await app.add(folder)

        #expect(app.model.canDrop("待整理", on: "地點") && app.model.canDrop("地點|關西", on: nil))
        for (item, target) in [("地點", "地點|關西"), ("地點", "地點"), ("地點|關西", "地點"), ("地點", "待整理")]
            as [(TagPath, TagPath)]
        {
            #expect(!app.model.canDrop(item, on: target))
        }
        #expect(!app.model.canDrop("待整理", on: nil))
        app.model.drop("待整理", on: "地點")
        #expect(try await app.wait { app.allTags == ["地點 0", "  關西 0", "  待整理 0"] })
        await app.model.finishWork()
        #expect(try folder.tagList().tags == ["地點|待整理"])
        app.model.drop("地點|待整理", on: nil)
        await app.model.finishWork()
        #expect(try folder.tagList().tags == ["待整理"])

        let tagList = folder.data(tagListFile)
        for target in ["地點|關西", "地點"] as [TagPath] {
            app.model.drop("地點", on: target)
            await app.model.finishWork()
            #expect(app.model.question == nil && app.model.notice == nil)
            #expect(folder.data(tagListFile) == tagList)
        }
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_6_1_changesATagThatOnlyPhotosHave(renames: Bool) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(photos: ["a.png": ["海邊"]])
        try await app.add(folder)

        if renames {
            try await app.rename("海邊", to: "沙灘")
        } else {
            try await app.choose("刪除…", on: "海邊")
            try await app.answer(agree: true)
        }

        #expect(try folder.tags(of: "a.png") == (renames ? ["沙灘"] : []))
        #expect(try folder.tagList().tags == (renames ? ["沙灘"] : []))
        #expect(app.allTags == (renames ? ["沙灘 1"] : []))
    }

    /// The core leaves a tag alone that the tag list lacks (RECORDS-26.1).
    @Test func TAGMANAGER_6_1_deletesACategoryWithWhatOnlyPhotosHave() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["角色|原神|胡桃"], photos: ["a.png": ["角色|原神|胡桃"], "b.png": ["角色|原神|新角色"]])
        try await app.add(folder)

        try await app.choose("刪除…", on: "角色|原神")
        #expect(try app.asked().contains("2 個標籤") && app.asked().contains("2 張"))
        try await app.answer(agree: true)

        #expect(app.allTags == ["角色 0"])
        #expect(try folder.tags(of: "a.png") == [] && folder.tags(of: "b.png") == [])
    }

    @Test func TAGMANAGER_6_1_pinsATagThatOnlyPhotosHave() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(categories: ["地點"], photos: ["a.png": ["海邊"]])
        try await app.add(folder)

        try await app.choose("釘選到側邊欄", on: "海邊")

        #expect(app.lines(.pins).last == "海邊 1")
        #expect(try folder.tagList().tags == ["海邊"])
    }

    // MARK: - Names from a file

    @Test func TAGMANAGER_21_1_showsANameInOneLine() async throws {
        let written = "京\n\u{202E}都"
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["作品|\(written)", "地點|\(written)"].map { TagPath($0) }, photos: [:])
        var library = try folder.library(as: macBook)
        let tag = TagPath("地點|\(written)")
        try library.set("a.png", at: at("09:00")) { $0.tags = [tag] }
        try await app.add(folder)
        app.openAllTags("地點")
        func expectOneLine(_ text: String?, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(text?.contains("京 都") == true, sourceLocation: sourceLocation)
            #expect(
                text?.contains("\u{202E}") == false && text?.contains("京\n") == false, sourceLocation: sourceLocation)
        }

        let row = try #require(try app.page().tags.rows.first)
        #expect(row.title == "京 都" && row.count == 1)
        expectOneLine(row.help)
        expectOneLine(row.namesakes)
        #expect(app.sameNames.first?.map { $0.prefix(8) } == ["作品 › 京 都", "地點 › 京 都"])
        try await app.choose("刪除…", on: tag)
        expectOneLine(try app.asked())
        try await app.answer(agree: false)
        try await app.choose("移到…", on: tag)
        expectOneLine(app.model.tagForm?.title)
        app.model.closeTagForm()
        #expect(menuOfNamesake(tag) == ["合併到「作品 › 京 都」"])
        #expect(try folder.tagList().tags.contains(tag) && folder.tags(of: "a.png") == [tag])

        try await app.choose("重新命名", on: tag)
        #expect(app.model.tagForm?.name == "京 都")
        expectOneLine(app.model.tagForm?.title)
        app.model.saveTagForm()
        await app.model.finishWork()
        if app.model.question != nil { try await app.answer(agree: true) }
        #expect(try folder.tags(of: "a.png") == ["地點|京 都"])
        #expect(try folder.tagList().tags.contains("地點|京 都"))
    }

    @Test(arguments: ["א\u{200F}-ב", "می\u{200C}خواهم", "👩\u{200D}👧"])
    func TAGMANAGER_21_1_leavesARealNameAsItIs(name: String) async throws {
        let tag = TagPath(name)
        try folder.images("a.png")
        try folder.makeLibrary(tags: [tag], photos: ["a.png": [tag]])
        try await app.add(folder)
        app.openAllTags()
        let before = folder.data(tagListFile)
        func same(_ shown: String?) -> Bool { shown.map { Array($0.unicodeScalars) } == Array(name.unicodeScalars) }

        #expect(same(try app.page().tags.rows.first?.title))
        try await app.choose("重新命名", on: tag)
        #expect(same(app.model.tagForm?.name))
        app.model.saveTagForm()
        await app.model.finishWork()
        #expect(app.model.tagForm == nil && app.model.question == nil && folder.data(tagListFile) == before)
    }

    private func menuOfNamesake(_ tag: TagPath) -> [String] { app.menu(on: tag).filter { $0.hasPrefix("合併到") } }
}
