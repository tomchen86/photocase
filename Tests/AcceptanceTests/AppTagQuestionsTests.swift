import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the app asks and says before it changes the categories and tags.
@Suite @MainActor struct AppTagQuestionsTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// Expects that the app asks with each of these texts and has not changed the tag list.
    private func expectQuestion(
        _ texts: [String], since tagList: Data?, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let asked = try app.asked(sourceLocation: sourceLocation)
        #expect(texts.filter { !asked.contains($0) } == [], sourceLocation: sourceLocation)
        #expect(folder.data(tagListFile) == tagList, sourceLocation: sourceLocation)
    }

    // MARK: - Deleting and merging

    @Test func TAGMANAGER_7_1_asksBeforeATagIsDeleted() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "作品|原神"],
            photos: ["a.png": ["地點|京都", "作品|原神"], "b.png": ["地點|京都"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        try await app.choose("刪除…", on: "地點|京都")
        try expectQuestion(["京都", "2 張", "照片本身不會被刪除", "在 App 裡不能還原"], since: tagList)
        try await app.answer(agree: false)
        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        #expect(try folder.tags(of: "b.png") == ["地點|京都"])

        try await app.choose("刪除…", on: "地點|京都")
        try await app.answer(agree: true)
        #expect(try folder.tagList().tags == ["作品|原神"])
        #expect(try folder.tags(of: "a.png") == ["作品|原神"] && folder.tags(of: "b.png") == [])
        #expect(app.row(.tag("地點|京都")) == nil)
        #expect(Set(app.photos) == ["a.png", "b.png"])
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_7_1_asksBeforeACategoryIsDeleted(isUsed: Bool) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["地點|大阪", "地點|關西|京都", "地點|關西|奈良"],
            photos: ["a.png": isUsed ? ["地點|關西|京都", "地點|大阪"] : []])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        try await app.choose("刪除…", on: "地點")

        try expectQuestion(
            ["地點", "3 個標籤", "1 個子分類", isUsed ? "1 張" : "目前沒有照片用到", "在 App 裡不能還原"], since: tagList)
        try await app.answer(agree: true)
        #expect(try folder.tagList().categories.isEmpty && folder.tags(of: "a.png") == [])
    }

    @Test func TAGMANAGER_7_1_asksBeforeATagIsMerged() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "朋友|小明"],
            photos: ["a.png": ["人物|小明"], "b.png": ["人物|小明", "朋友|小明"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        try await app.choose("合併到「朋友 › 小明」", on: "人物|小明")

        try expectQuestion(["人物 › 小明", "朋友 › 小明", "2 張", "在 App 裡不能還原"], since: tagList)
        try await app.answer(agree: true)
        #expect(try folder.tagList().tags == ["朋友|小明"])
        #expect(try folder.tags(of: "a.png") == ["朋友|小明"] && folder.tags(of: "b.png") == ["朋友|小明"])
    }

    @Test func TAGMANAGER_7_1_refusesToMergeATagWithACategory() async throws {
        try folder.makeLibrary(tags: ["角色|原神|胡桃"], categories: ["作品|原神|胡桃"])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        try await app.choose("合併到「作品 › 原神」", on: "角色|原神")

        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("胡桃") && text.contains("不能在同一層同名"))
    }

    // MARK: - Private photos

    /// `分級|限制級`, `分級|夜景`, and `私人` are restricted.
    private func addPrivatePhotos() async throws {
        try folder.images("a.png", "b.png", "c.png", "d.png", "e.png", "f.png", "g.png", "h.png", "i.png", "j.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "分級|夜景", "分級|普遍級", "私人|日記", "地點|夜景", "人物|家人"],
            restricted: ["分級|限制級", "分級|夜景", "私人"],
            photos: [
                "a.png": ["分級|限制級"], "b.png": ["分級|限制級"], "c.png": ["分級|限制級", "私人|日記"],
                "d.png": ["地點|夜景"], "e.png": ["地點|夜景"], "f.png": ["地點|夜景"], "g.png": ["地點|夜景"],
                "h.png": ["人物|家人"], "i.png": ["人物|家人"], "j.png": ["分級|夜景"],
            ])
        try await app.add(folder)
        try #require(app.photos.count == 10)
    }

    enum Change: CaseIterable, Sendable {
        case deleteTag, deleteCategory, merge, moveIn, moveOut, add, rename

        var says: [String] {
            switch self {
            case .deleteTag: ["2 張照片不再是私密照片"]
            case .deleteCategory: ["3 張照片不再是私密照片"]
            case .merge: ["4 張照片會變成私密照片", "地點 › 夜景"]
            case .moveIn: ["2 張照片會變成私密照片"]
            case .moveOut: ["仍然是私密的", "設定"]
            case .add, .rename: ["分級 › 限制級", "是私密的名稱"]
            }
        }
    }

    @Test(arguments: Change.allCases)
    func TAGMANAGER_8_1_saysWhatAChangeDoesToPrivatePhotos(change: Change) async throws {
        try await addPrivatePhotos()
        if [.add, .rename].contains(change) {
            try await app.choose("刪除…", on: "分級|限制級")
            try await app.answer(agree: true)
        }
        let tagList = folder.data(tagListFile)

        switch change {
        case .deleteTag: try await app.choose("刪除…", on: "分級|限制級")
        case .deleteCategory: try await app.choose("刪除…", on: "分級")
        case .merge: try await app.choose("合併到「地點 › 夜景」", on: "分級|夜景")
        case .moveIn: try await app.move("人物|家人", to: "私人")
        case .moveOut: try await app.move("私人|日記", to: "人物")
        case .add: try await app.add(.addTag, "限制級", in: "分級")
        case .rename: try await app.rename("分級|普遍級", to: "限制級")
        }

        try expectQuestion(change.says, since: tagList)
        try await app.answer(agree: true)
        #expect(app.model.question == nil && folder.data(tagListFile) != tagList)
        app.model.show(.allPhotos)
        await app.perform(.hideRestricted)
        let hidden: Set<String> =
            switch change {
            case .deleteTag: ["c.png", "j.png"]
            case .deleteCategory: ["c.png"]
            case .merge: ["a.png", "b.png", "c.png", "d.png", "e.png", "f.png", "g.png", "j.png"]
            case .moveIn: ["a.png", "b.png", "c.png", "h.png", "i.png", "j.png"]
            case .moveOut: ["a.png", "b.png", "c.png", "j.png"]
            case .add, .rename: ["c.png", "j.png"]
            }
        #expect(Set(app.photos) == Set("abcdefghij".map { "\($0).png" }).subtracting(hidden))
    }

    /// Without a question where nothing becomes private or stops being so.
    @Test func TAGMANAGER_8_1_renamesAPrivateTagThatStaysPrivate() async throws {
        try await addPrivatePhotos()

        try await app.rename("分級|限制級", to: "R18")

        #expect(app.model.question == nil && app.model.tagForm == nil)
        #expect(try folder.tags(of: "a.png") == ["分級|R18"])
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["d.png", "e.png", "f.png", "g.png", "h.png", "i.png"])
    }

    // MARK: - While restricted photos are hidden

    @Test(arguments: ["重新命名", "移到…", "合併到「作品 › 分級」", "合併到「分級」", "刪除…", ""], [true, false])
    func TAGMANAGER_9_1_changesNoCategoryWithSomethingHiddenInIt(line: String, isInTagList: Bool) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: isInTagList ? ["分級|普遍級", "分級|限制級"] : ["分級|普遍級"], categories: ["作品|分級", "私人"],
            restricted: isInTagList ? ["分級|限制級"] : ["私人"],
            photos: ["b.png": isInTagList ? ["分級|限制級"] : ["分級|限制級", "私人"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        let tagList = folder.data(tagListFile)

        if line.isEmpty {
            app.model.drop("分級", on: "作品")
            await app.model.finishWork()
        } else {
            try await app.choose(line, on: line == "合併到「分級」" ? "作品|分級" : "分級")
        }

        #expect(app.model.question == nil && app.model.tagForm == nil)
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("分級") && text.contains("隱藏私密照片"))
        #expect(!text.contains("限制級") && !text.contains(/[0-9]/))
        #expect(folder.data(tagListFile) == tagList)
        #expect(try folder.tags(of: "b.png").first == "分級|限制級")
        try await app.add(.addTag, "輔導級", in: "分級")
        try await app.choose("釘選到側邊欄", on: "分級")
        #expect(try folder.tagList().tags.contains("分級|輔導級"))
        #expect(app.lines(.pins) == ["分級 0"])
    }

    @Test func TAGMANAGER_9_1_namesNoHiddenItem() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["私人|小明", "朋友|小明"], categories: ["人物"], restricted: ["私人"])
        try await app.add(folder)
        await app.perform(.hideRestricted)

        try await app.add(.addTag, "小明", in: "人物")
        let asked = try app.asked()
        #expect(asked.contains("朋友 › 小明") && !asked.contains("私人"))
        try await app.answer(agree: true)

        #expect(
            app.sameNames == [["人物 › 小明 標籤 0", "朋友 › 小明 標籤 0"]] || app.sameNames == [["朋友 › 小明 標籤 0", "人物 › 小明 標籤 0"]])
        #expect(app.menu(on: "人物|小明").filter { $0.contains("合併") } == ["合併到「朋友 › 小明」"])
        try await app.choose("移到…", on: "人物|小明")
        #expect(app.model.tagForm?.categories.map(\.title) == ["不放在分類裡", "朋友"])
        #expect(app.model.tagMenu(on: .tag("私人|小明")).isEmpty)
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_9_1_saysThatPhotosThatAreNotShownChangeToo(isOnAHiddenOne: Bool) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "私人"], restricted: ["私人"],
            photos: ["a.png": ["地點|京都"], "b.png": isOnAHiddenOne ? ["地點|京都", "私人"] : ["私人"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        let tagList = folder.data(tagListFile)

        try await app.choose("刪除…", on: "地點|京都")

        try expectQuestion(["1 張", "沒有顯示的照片也會一起改"], since: tagList)
        #expect(try !app.asked().contains("2 張"))
        try await app.answer(agree: true)
        #expect(try folder.tags(of: "a.png") == [] && folder.tags(of: "b.png") == ["私人"])
        #expect(app.photos == ["a.png"])
    }

    /// Nothing is asked about most new names, so the form says it.
    @Test(arguments: ["重新命名", "移到…"], [true, false])
    func TAGMANAGER_9_1_saysInTheFormThatPhotosThatAreNotShownChangeToo(line: String, hides: Bool) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "私人"], restricted: ["私人"],
            photos: ["a.png": ["地點|京都"], "b.png": ["地點|京都", "私人"]])
        try await app.add(folder)
        if hides { await app.perform(.hideRestricted) }

        try await app.choose(line, on: "地點|京都")

        let text = try #require(app.model.tagForm?.text)
        #expect(text.contains(hides ? "1 張" : "2 張") && text.contains("沒有顯示的照片也會一起改") == hides)
    }

    @Test(arguments: ["重新命名", "移到…", ""])
    func TAGMANAGER_4_1_mergesNothingIntoWhatIsHidden(line: String) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["分級|普遍級", "分級|限制級", "作品|限制級"], restricted: ["分級|限制級"],
            photos: ["a.png": ["分級|普遍級", "作品|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        let tagList = folder.data(tagListFile)

        switch line {
        case "":
            app.model.drop("作品|限制級", on: "分級")
            await app.model.finishWork()
        case "移到…":
            try await app.choose(line, on: "作品|限制級")
            app.model.enterTag(category: "分級")
        default:
            try await app.choose(line, on: "分級|普遍級")
            app.model.enterTag(name: "限制級")
        }

        #expect(app.model.question == nil && app.model.tagForm?.canSave != true)
        let text = try #require(line.isEmpty ? app.model.notice?.text : app.model.tagForm?.problem)
        #expect(text.contains("已經有「分級 › 限制級」了") && text.contains("隱藏私密照片"))
        #expect(folder.data(tagListFile) == tagList)
        #expect(try folder.tags(of: "a.png") == ["分級|普遍級", "作品|限制級"])
    }

    @Test func TAGMANAGER_9_1_asksBeforeANameTurnsOutToBePrivate() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["分級|普遍級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        let tagList = folder.data(tagListFile)

        try await app.add(.addTag, "限制級", in: "分級")

        try expectQuestion(["分級 › 限制級", "是私密的名稱"], since: tagList)
        try await app.answer(agree: true)
        #expect(Set(try folder.tagList().tags) == ["分級|普遍級", "分級|限制級"])
        #expect(app.allTags == ["分級 0", "  普遍級 0"])
    }

    // MARK: - Between the question and the change

    @Test func TAGMANAGER_10_1_asksAgainWhereMorePhotosHaveTheTagByThen() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        try await app.choose("刪除…", on: "地點|京都")
        try expectQuestion(["1 張"], since: tagList)

        try folder.library(as: iPhone).set("b.png", at: at("10:00")) { $0.tags = ["地點|京都"] }
        try await app.answer(agree: true)

        try expectQuestion(["2 張"], since: tagList)
        #expect(try folder.tags(of: "a.png") == ["地點|京都"])
        try await app.answer(agree: true)
        #expect(app.model.question == nil)
        #expect(try folder.tagList().tags.isEmpty && folder.tags(of: "a.png") == [] && folder.tags(of: "b.png") == [])
    }

    /// Deletes a category or a tag as the iPhone does.
    private func deleteElsewhere(_ item: TagPath) throws -> Data? {
        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.delete(item) }
        return folder.data(tagListFile)
    }

    @Test func TAGMANAGER_10_1_keepsTheNameOfATagThatIsGone() async throws {
        try folder.images("a.png")
        try folder.makeLibrary(tags: ["人物|家人", "人物|朋友"], photos: ["a.png": ["人物|家人"]])
        try await app.add(folder)
        try await app.choose("重新命名", on: "人物|家人")
        app.model.enterTag(name: "親人")

        let tagList = try deleteElsewhere("人物|家人")
        try await app.save()

        let problem = try #require(app.model.tagForm?.problem)
        #expect(problem.contains("家人") && problem.contains("已經不在標籤清單裡"))
        #expect(app.model.tagForm?.name == "親人" && app.model.question == nil)
        #expect(folder.data(tagListFile) == tagList)
        #expect(try folder.tags(of: "a.png") == [])
    }

    @Test func TAGMANAGER_10_1_asksForAnotherCategoryWhereItIsGone() async throws {
        try folder.makeLibrary(categories: ["地點", "作品"])
        try await app.add(folder)
        app.openAllTags("地點")
        app.model.perform(.addTag)
        app.model.enterTag(name: "京都")

        let tagList = try deleteElsewhere("地點")
        try await app.save()

        let problem = try #require(app.model.tagForm?.problem)
        #expect(problem.contains("地點") && problem.contains("已經不在標籤清單裡"))
        #expect(app.model.tagForm?.name == "京都" && folder.data(tagListFile) == tagList)
        try await app.save(in: "作品")
        #expect(app.model.tagForm == nil)
        #expect(try folder.tagList().tags == ["作品|京都"])
    }

    @Test func TAGMANAGER_10_1_saysThatATagToDeleteIsGone() async throws {
        try folder.makeLibrary(tags: ["人物|家人"])
        try await app.add(folder)
        try await app.choose("刪除…", on: "人物|家人")

        let tagList = try deleteElsewhere("人物|家人")
        try await app.answer(agree: true)

        #expect(app.model.question == nil && folder.data(tagListFile) == tagList)
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("家人") && text.contains("已經不在標籤清單裡"))
    }

    @Test func TAGMANAGER_10_1_dropsATextThatNamesWhatIsHidden() async throws {
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        try await app.choose("刪除…", on: "分級|限制級")
        _ = try deleteElsewhere("分級|限制級")
        try await app.answer(agree: true)
        #expect(app.model.notice?.text.contains("限制級") == true)

        await app.perform(.hideRestricted)

        #expect(app.model.notice?.text.contains("限制級") != true)
    }

    enum Open: CaseIterable, Sendable {
        case namesake, category, addToAHidden, add, rename
    }

    /// Each of them can have the name of something private in it, or a number of private photos, also where it is about
    /// something that stays in the lists.
    @Test(arguments: Open.allCases)
    func TAGMANAGER_10_1_dropsWhateverIsOpenOncePhotosAreHidden(open: Open) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["私人|小明", "分級|限制級"], categories: ["人物"], restricted: ["私人", "分級|限制級"],
            photos: ["a.png": ["私人|小明", "分級|限制級"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        switch open {
        case .namesake:
            try await app.add(.addTag, "小明", in: "人物")
            #expect(try app.asked().contains("私人 › 小明"))
        case .category: try await app.choose("刪除…", on: "分級")
        case .addToAHidden: try await app.choose("新增標籤…", on: "私人")
        case .add: try await app.choose("新增標籤…", on: "人物")
        case .rename: try await app.choose("重新命名", on: "人物")
        }
        #expect(app.model.question != nil || app.model.tagForm != nil)

        await app.perform(.hideRestricted)

        #expect(app.model.question == nil && app.model.tagForm == nil && app.model.notice == nil)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(folder.data(tagListFile) == tagList)
    }

    @Test func TAGMANAGER_10_1_keepsWhatIsTypedWhenARefreshEnds() async throws {
        try folder.makeLibrary(categories: ["地點"])
        try await app.add(folder)
        app.openAllTags("地點")
        app.model.perform(.addTag)
        app.model.enterTag(name: "京都")

        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.addCategory("作品", in: nil) }
        await app.refresh()

        #expect(app.model.tagForm?.name == "京都" && app.model.tagForm?.category == "地點")
        #expect(app.model.tagForm?.categories.map(\.title) == ["不放在分類裡", "地點", "作品"])
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_10_1_changesNothingWhereTheLibraryCannotBeBroughtUpToDate(isALog: Bool) async throws {
        try folder.images("a.png", "旅行/b.png")
        try folder.makeLibrary(categories: ["地點"], photos: ["旅行/b.png": ["海邊"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)
        let file = isALog ? folder.logFile(iPhone) : "旅行/_photocase.json"
        if isALog {
            try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        } else {
            // The app knows what the one before held (LIBRARY-36.1), but not what this one does.
            try folder.write(try #require(folder.text(file)) + "\n", to: file)
        }
        // As a drive has it that cannot be reached.
        try folder.setReadable(file, false)
        app.drive.setNotDownloaded([file])

        try await app.add(.addTag, "京都", in: "地點")

        let problem = try #require(app.model.tagForm?.problem)
        #expect(problem.contains(file) && problem.contains("還沒下載") && problem.contains("連上網路"))
        #expect(app.model.tagForm?.name == "京都" && folder.data(tagListFile) == tagList)
        try folder.setReadable(file, true)
        app.drive.setNotDownloaded([])
        try await app.save()
        #expect(app.model.tagForm == nil)
        #expect(try folder.tagList().tags == ["地點|京都"])
    }

    @Test(arguments: [true, false], [true, false])
    func TAGMANAGER_10_1_dropsAQuestionAboutWhatIsHidden(asks: Bool, hides: Bool) async throws {
        try folder.images("a.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["a.png": ["分級|限制級"]])
        try await app.add(folder)
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        if !hides {
            try await app.add(other)
            try await app.open("旅遊")
        }
        let tagList = folder.data(tagListFile)
        if asks {
            try await app.choose("刪除…", on: "分級|限制級")
            #expect(app.model.question != nil)
        } else {
            try await app.choose("重新命名", on: "分級|限制級")
            app.model.enterTag(name: "R18")
            #expect(app.model.tagForm?.name == "R18")
        }

        if hides { await app.perform(.hideRestricted) } else { try await app.open("乙") }

        #expect(app.model.question == nil && app.model.tagForm == nil)
        app.model.answer(agree: true)
        app.model.saveTagForm()
        await app.model.finishWork()
        #expect(folder.data(tagListFile) == tagList)
    }
}
