import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Changes of the categories and tags that do not end as they were begun.
@Suite @MainActor struct AppTagChangesTests {
    let app: TestApp
    let folder: TestFolder
    let tagFile = "旅行/_photocase.json"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// `a.png` and `旅行/b.png` have the tag `人物|家人`.
    private func addFamily(restricted: [TagPath] = []) async throws {
        try folder.images("a.png", "旅行/b.png")
        try folder.makeLibrary(
            tags: ["人物|家人"], restricted: restricted, photos: ["a.png": ["人物|家人"], "旅行/b.png": ["人物|家人"]])
        try await app.add(folder)
    }

    // MARK: - What was not changed

    @Test func TAGMANAGER_12_1_triesAgainWhatCouldNotBeSaved() async throws {
        try await addFamily()
        try folder.setReplaceable(tagFile, false)
        defer { try? folder.setReplaceable(tagFile, true) }

        try await app.rename("人物|家人", to: "親人")

        let notice = try #require(app.model.notice)
        #expect(notice.text.contains("標籤還沒有改好") && notice.text.contains("旅遊"))
        #expect(notice.offersToTryAgain)
        #expect(try folder.tags(of: "旅行/b.png") == ["人物|家人"])
        try folder.setReplaceable(tagFile, true)
        app.model.tryAgain()
        await app.model.finishWork()

        #expect(app.model.notice == nil)
        #expect(try folder.tags(of: "a.png") == ["人物|親人"] && folder.tags(of: "旅行/b.png") == ["人物|親人"])
        #expect(app.allTags == ["人物 2", "  親人 2"])
    }

    @Test func TAGMANAGER_12_1_savesAPhotosChangeWithTheSameTry() async throws {
        try await addFamily()
        try folder.setReplaceable(tagFile, false)
        defer { try? folder.setReplaceable(tagFile, true) }
        try await app.rename("人物|家人", to: "親人")
        #expect(app.model.notice?.text.contains("標籤還沒有改好") == true)

        app.model.show(.allPhotos)
        try app.view("旅行/b.png")
        app.model.rate(4)

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(app.model.notice?.text.contains("b.png") == true && app.model.notice?.offersToTryAgain == true)
        try folder.setReplaceable(tagFile, true)
        app.model.tryAgain()
        #expect(try await app.wait { app.model.notice == nil })
        await app.model.finishWork()
        #expect(app.model.notice == nil)
        #expect(try folder.library().values(of: "旅行/b.png") == RecordValues(tags: ["人物|親人"], rating: 4))
    }

    /// A refresh finishes the photos (TAGMANAGER-13.1), so nothing is left to try again.
    @Test func TAGMANAGER_12_1_saysNothingMoreOnceARefreshHasFinishedTheChange() async throws {
        try await addFamily()
        try folder.setReplaceable(tagFile, false)
        defer { try? folder.setReplaceable(tagFile, true) }
        try await app.rename("人物|家人", to: "親人")
        // It is told before a refresh that fails, and stays where the person goes.
        let settings = try #require(folder.text(settingsFile))
        try folder.write("not json", to: settingsFile)
        await app.refresh()
        app.model.show(.allPhotos)
        #expect(app.model.notice?.text.contains("標籤還沒有改好") == true)

        try folder.write(settings, to: settingsFile)
        try folder.setReplaceable(tagFile, true)
        await app.refresh()

        #expect(try folder.tags(of: "旅行/b.png") == ["人物|親人"])
        #expect(app.model.notice == nil)
    }

    @Test func TAGMANAGER_12_1_namesNoFolderThatIsHiddenLater() async throws {
        let file = "秘密/_photocase.json"
        try folder.images("a.png", "秘密/b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "私人"], restricted: ["私人"],
            photos: ["a.png": ["地點|京都"], "秘密/b.png": ["地點|京都", "私人"]])
        try await app.add(folder)
        try folder.setReplaceable(file, false)
        defer { try? folder.setReplaceable(file, true) }
        try await app.rename("地點|京都", to: "Kyoto")
        #expect(app.model.notice?.text.contains(file) == true)

        await app.perform(.hideRestricted)

        let text = try #require(app.model.notice?.text)
        #expect(text.contains("標籤還沒有改好") && !text.contains("秘密"))
    }

    @Test func TAGMANAGER_12_1_takesAwayATextOnceThePersonGoesOn() async throws {
        try folder.makeLibrary(tags: ["作品|原神"], categories: ["角色|原神"])
        try await app.add(folder)
        app.model.drop("作品|原神", on: "角色")
        await app.model.finishWork()
        #expect(app.model.notice?.text.contains("不能在同一層同名") == true)

        app.model.show(.allPhotos)

        #expect(app.model.notice == nil)
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_12_1_namesATagFileThatCannotBeRead(hides: Bool) async throws {
        try await addFamily(restricted: ["分級|限制級"])
        if hides { await app.perform(.hideRestricted) }
        try folder.write("not json", to: tagFile)

        try await app.rename("人物|家人", to: "親人")

        #expect(try folder.tags(of: "a.png") == ["人物|親人"])
        #expect(folder.text(tagFile) == "not json")
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("沒有改到"))
        // While restricted photos are hidden, the photos there are not shown, nor is their folder.
        #expect(text.contains(tagFile) == !hides)
    }

    @Test func TAGMANAGER_12_1_savesAgainAfterAnotherProgramHeldAFile() async throws {
        try await addFamily()
        app.drive.fail(tagListFile, CocoaError(.fileLocking))
        let log = ScreenLog(app.model)

        try await app.rename("人物|家人", to: "親人")
        #expect(try folder.tags(of: "a.png") == ["人物|家人"])
        app.drive.stopFailing()

        #expect(try await app.wait { app.allTags == ["人物 2", "  親人 2"] })
        await app.model.finishWork()
        #expect(try folder.tags(of: "旅行/b.png") == ["人物|親人"])
        #expect(app.model.tagForm == nil && log.screens.allSatisfy { $0.notice == nil })
    }

    // MARK: - A photo that waits for its tag

    /// `b.jpg` is not downloaded, and gets the tag `地點|京都`, which `a.png` has. The photo is closed then.
    private func addAWaitingPhoto(tags: [TagPath] = [], categories: [TagPath] = [], restricted: [TagPath] = [])
        async throws
    {
        try folder.images("a.png", "c.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary(
            tags: ["地點|京都"] + tags, categories: categories, restricted: restricted,
            photos: ["a.png": ["地點|京都"]])
        app.drive.setNotDownloaded(["b.jpg"])
        try await app.add(folder)
        try app.view("b.jpg")
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        app.model.add("地點|京都")
        try #require(try app.details()[.tags]?.places.map(\.place) == [.tag("地點|京都")])
        app.model.perform(.back)
    }

    enum Becomes: CaseIterable, Sendable {
        case renamed, moved, merged, deleted, inARenamedCategory

        var tag: TagPath? {
            switch self {
            case .renamed: "地點|Kyoto"
            case .moved: "作品|京都"
            case .merged: "城市|京都"
            case .deleted: nil
            case .inARenamedCategory: "Places|京都"
            }
        }
    }

    @Test(arguments: Becomes.allCases)
    func TAGMANAGER_11_1_givesAWaitingPhotoWhatBecameOfItsTag(becomes: Becomes) async throws {
        try await addAWaitingPhoto(tags: becomes == .merged ? ["城市|京都"] : [], categories: ["作品"])

        switch becomes {
        case .renamed: try await app.rename("地點|京都", to: "Kyoto")
        case .moved: try await app.move("地點|京都", to: "作品")
        case .merged:
            try await app.choose("合併到「城市 › 京都」", on: "地點|京都")
            try await app.answer(agree: true)
        case .deleted:
            try await app.choose("刪除…", on: "地點|京都")
            try await app.answer(agree: true)
        case .inARenamedCategory: try await app.rename("地點", to: "Places")
        }

        let new = [becomes.tag].compactMap { $0 }
        #expect(try folder.tags(of: "a.png") == new && folder.writtenRecord("b.jpg") == nil)
        app.model.show(.allPhotos)
        try app.view("b.jpg")
        #expect(try app.details()[.tags]?.places.map(\.place) == new.map(Place.tag))
        app.downloads.arrive()

        // The file carries the first two.
        #expect(try await app.wait { (try? folder.tags(of: "b.jpg"))?.contains("海邊") == true })
        await app.model.finishWork()
        #expect(try folder.tags(of: "b.jpg") == ["角色|原神|雷電將軍", "海邊"] + new)
        #expect(try !folder.tagList().tags.contains("地點|京都"))
        #expect(app.model.notice == nil)
    }

    @Test func TAGMANAGER_11_1_hidesAWaitingPhotoWhoseTagBecamePrivate() async throws {
        try await addAWaitingPhoto(categories: ["私人"], restricted: ["私人"])
        try await app.move("地點|京都", to: "私人")
        try await app.answer(agree: true)
        app.model.show(.allPhotos)
        #expect(Set(app.photos) == ["a.png", "b.jpg", "c.png"])

        await app.perform(.hideRestricted)

        #expect(app.photos == ["c.png"])
        let log = ScreenLog(app.model)
        app.downloads.arrive()
        #expect(try await app.wait { (try? folder.tags(of: "b.jpg"))?.contains("私人|京都") == true })
        await app.model.finishWork()
        #expect(!log.screens.contains { $0.names("b.jpg") || $0.count == 2 })
    }

    // MARK: - Cut off

    @Test func TAGMANAGER_13_1_finishesThePhotosOnceTheAppIsStartedAgain() async throws {
        try await addFamily()
        try folder.setReplaceable(tagFile, false)
        defer { try? folder.setReplaceable(tagFile, true) }
        try await app.rename("人物|家人", to: "親人")
        #expect(try folder.tagList().tags == ["人物|親人"])

        try folder.setReplaceable(tagFile, true)
        await app.restart()

        #expect(try folder.tags(of: "a.png") == ["人物|親人"] && folder.tags(of: "旅行/b.png") == ["人物|親人"])
        #expect(app.allTags == ["人物 2", "  親人 2"])
        #expect(app.model.notice == nil)
    }

    @Test func TAGMANAGER_13_1_endsWhenTheSameChangeIsMadeAgain() async throws {
        try await addFamily()
        try folder.setReplaceable(tagListFile, false)
        defer { try? folder.setReplaceable(tagListFile, true) }
        try await app.rename("人物|家人", to: "親人")
        #expect(app.model.notice?.text.contains("標籤還沒有改好") == true)
        #expect(try folder.tagList().tags == ["人物|家人"])

        try folder.setReplaceable(tagListFile, true)
        await app.restart()

        #expect(app.allTags == ["人物 2", "  家人 0", "  親人 2"])
        #expect(try folder.tags(of: "a.png") == ["人物|親人"] && folder.tags(of: "旅行/b.png") == ["人物|親人"])
        try await app.rename("人物|家人", to: "親人")
        try await app.answer(agree: true)
        #expect(app.allTags == ["人物 2", "  親人 2"])
        #expect(try folder.tagList().tags == ["人物|親人"])
    }

    // MARK: - Another device

    @Test func TAGMANAGER_13_1_saysThatAnItemIsThereAgain() async throws {
        try await addFamily()
        try await app.rename("人物|家人", to: "親人")
        #expect(app.model.notice == nil)

        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) { try $0.addTag("家人", in: "人物") }
        await app.refresh()

        #expect(app.allTags == ["人物 2", "  親人 2", "  家人 0"])
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("人物 › 家人") && text.contains("又出現了"))
    }

    @Test func TAGMANAGER_13_1_saysNothingOfAHiddenItemThatIsThereAgain() async throws {
        try await addFamily(restricted: ["人物|家人"])
        try await app.choose("刪除…", on: "人物|家人")
        try await app.answer(agree: true)
        await app.perform(.hideRestricted)

        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("23:00")) { try $0.addTag("家人", in: "人物") }
        await app.refresh()

        #expect(app.allTags == ["人物 0"] && app.model.notice == nil)
        await app.perform(.hideRestricted)
        #expect(app.allTags == ["人物 0", "  家人 0"])
    }

    @Test func TAGMANAGER_13_1_saysNothingOfAnItemThatThePersonAddedAgain() async throws {
        try await addFamily()
        try await app.rename("人物|家人", to: "親人")

        try await app.add(.addTag, "家人", in: "人物")
        await app.refresh()

        #expect(app.allTags == ["人物 2", "  親人 2", "  家人 0"])
        #expect(app.model.notice == nil)
    }

    /// A change that photos follow goes another way through the core than one that none does.
    @Test(arguments: [settingsFile, tagListFile], ["add", "rename", "delete"])
    func TAGMANAGER_13_1_keepsPrivatePhotosHiddenWithoutTheFile(file: String, change: String) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"],
            photos: ["a.png": ["人物|家人"], "b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        try folder.remove(file)
        await app.restart()
        #expect(app.model.canOpenWithoutFile)
        app.model.openWithoutFile()
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
        let log = ScreenLog(app.model)

        switch change {
        case "add": try await app.add(.addCategory, "地點", in: .some(nil))
        case "rename": try await app.rename("人物|家人", to: "親人")
        default:
            try await app.choose("刪除…", on: "人物|家人")
            try await app.answer(agree: true)
        }
        app.model.show(.allPhotos)
        await app.refresh()

        #expect(app.photos == ["a.png"] && app.model.tagForm == nil)
        #expect(!log.screens.contains { $0.names("b.png") || $0.count == 2 })
        let tags = try folder.tagList()
        #expect(tags.categories.contains("地點") == (change == "add"))
        #expect(tags.tags.contains("人物|親人") == (change == "rename"))
        #expect(try folder.tags(of: "a.png") == ["add": ["人物|家人"], "rename": ["人物|親人"]][change] ?? [])
        await app.restart()
        // Only the person makes settings again (BROWSE-38.2).
        #expect(app.model.canOpenWithoutFile == (file == settingsFile))
        #expect(app.photos == (file == settingsFile ? [] : ["a.png"]))
    }
}
