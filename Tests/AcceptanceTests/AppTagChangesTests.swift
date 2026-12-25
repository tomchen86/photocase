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

    @Test func TAGMANAGER_13_1_saysNothingOfAnItemThatThePersonAddedAgain() async throws {
        try await addFamily()
        try await app.rename("人物|家人", to: "親人")

        try await app.add(.addTag, "家人", in: "人物")
        await app.refresh()

        #expect(app.allTags == ["人物 2", "  親人 2", "  家人 0"])
        #expect(app.model.notice == nil)
    }

    @Test(arguments: [settingsFile, tagListFile])
    func TAGMANAGER_13_1_keepsPrivatePhotosHiddenWithoutTheFile(file: String) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["b.png": ["分級|限制級"]])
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

        try await app.add(.addCategory, "地點", in: .some(nil))
        app.model.show(.allPhotos)
        await app.refresh()

        #expect(app.photos == ["a.png"] && app.model.tagForm == nil)
        #expect(!log.screens.contains { $0.names("b.png") || $0.count == 2 })
        #expect(try folder.tagList().categories.contains("地點"))
        await app.restart()
        // Only the person makes settings again (BROWSE-38.1).
        #expect(app.model.canOpenWithoutFile == (file == settingsFile))
        #expect(app.photos == (file == settingsFile ? [] : ["a.png"]))
    }
}
