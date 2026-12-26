import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Changes of the categories and tags while a library does not answer.
extension HeldLibraryTests {
    /// `a.png` and `旅行/b.png` have the tag `地點|京都`.
    private func addKyoto(restricted: [TagPath] = []) async throws {
        try folder.images("a.png", "旅行/b.png")
        try folder.makeLibrary(
            tags: ["地點|京都"], restricted: restricted,
            photos: ["a.png": ["地點|京都"], "旅行/b.png": ["地點|京都"]])
        try await app.add(folder)
        try #require(app.allTags == ["地點 2", "  京都 2"])
    }

    /// Begins to rename `地點|京都`, without waiting for it.
    private func beginToRename() async throws {
        try await app.choose("重新命名", on: "地點|京都")
        app.model.enterTag(name: "Kyoto")
        app.model.saveTagForm()
    }

    /// Whether any moment had something else than the tag with its two photos under one of the two names.
    private func showedSomethingBetween(_ log: ScreenLog) -> Bool {
        !log.screens.allSatisfy { [["地點 2", "  京都 2"], ["地點 2", "  Kyoto 2"]].contains(outline($0.allTags)) }
    }

    @Test func TAGMANAGER_11_1_goesOnWhileAChangeIsSaved() async throws {
        try await addKyoto()
        app.model.show(.tag("地點|京都"))
        let log = ScreenLog(app.model)
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        try await beginToRename()
        try await Task.sleep(for: .milliseconds(200))
        app.clock.advance(by: .milliseconds(400))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.model.activity == nil)

        #expect(try await app.wait(seconds: 10) { app.model.activity?.text.contains("正在更改標籤") == true })
        #expect(app.allTags == ["地點 2", "  京都 2"])
        app.model.show(.allPhotos)
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        #expect(app.menu(on: "地點|京都") == ["看照片"])
        #expect(!app.model.state(of: .addTag).isEnabled && !app.model.state(of: .addCategory).isEnabled)
        #expect(app.model.tagForm?.canEnter != true && !app.model.canDrop("地點|京都", on: nil))
        #expect(try folder.tagList().tags == ["地點|京都"])
        held.letGo()
        await app.model.finishWork()

        #expect(app.allTags == ["地點 2", "  Kyoto 2"])
        #expect(app.model.activity == nil && app.model.state(of: .addTag).isEnabled)
        #expect(!showedSomethingBetween(log))
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    @Test func TAGMANAGER_11_1_takesNothingFromARefreshThatBeganBefore() async throws {
        try await addKyoto()
        let log = ScreenLog(app.model)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        let line = try #require(app.model.tagMenu(on: .tag("地點|京都")).first { $0.title == "重新命名" })
        app.model.perform(line.action, on: "地點|京都")
        #expect(try await app.wait(seconds: 5) { app.model.tagForm != nil })
        app.model.enterTag(name: "Kyoto")
        app.model.saveTagForm()

        #expect(try await app.wait { app.allTags == ["地點 2", "  Kyoto 2"] })
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(app.allTags == ["地點 2", "  Kyoto 2"])
        #expect(!showedSomethingBetween(log))
        let first = try #require(log.screens.firstIndex { $0.names("Kyoto") })
        #expect(!log.screens[first...].contains { $0.names("京都") })
    }

    @Test(arguments: [true, false])
    func TAGMANAGER_11_1_savesWhatAPhotoGetsMeanwhileUnderTheNewName(renames: Bool) async throws {
        try folder.images("a.png", "b.png", "c.png", "d.png")
        try folder.makeLibrary(
            tags: ["地點|京都"], photos: ["a.png": ["地點|京都"], "b.png": ["地點|京都"]])
        try await app.add(folder)
        app.model.sort(by: .filename)
        try await app.choose(renames ? "重新命名" : "刪除…", on: "地點|京都")
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }
        if renames {
            app.model.enterTag(name: "Kyoto")
            app.model.saveTagForm()
        } else {
            app.model.answer(agree: true)
        }

        app.model.show(.allPhotos)
        try app.view("a.png")
        _ = try app.details()
        app.model.takeOff("地點|京都")
        app.model.jump(to: "c.png")
        app.model.pick("地點|京都", for: "c.png")
        app.model.jump(to: "d.png")
        try #require(app.viewed == "d.png")
        #expect(try app.details()[.tags]?.places == [])
        app.model.beginTyping(.tag)
        app.model.typeTag("京都")
        #expect(try folder.tagList().tags == ["地點|京都"])
        held.letGo()

        #expect(try await app.wait { app.model.viewer?.tagEntry.text == (renames ? "Kyoto" : "") })
        app.model.addTypedTag()
        // The tree can still have the line for a moment.
        if !renames { app.model.pick("地點|京都", for: "d.png") }
        await app.model.finishWork()

        let new: [TagPath] = renames ? ["地點|Kyoto"] : []
        #expect(try folder.tags(of: "a.png") == [])
        for photo in ["b.png", "c.png", "d.png"] as [PhotoPath] {
            #expect(try folder.tags(of: photo) == new, "\(photo)")
        }
        #expect(try folder.tagList().tags == new)
        #expect(app.allTags == (renames ? ["地點 3", "  Kyoto 3"] : ["地點 0"]))
    }

    /// As if the one had been taken off `a.png` before the two became one.
    @Test func TAGMANAGER_11_1_keepsTheTagIntoWhichAnotherIsMergedThatIsTakenOff() async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(
            tags: ["人物|小明", "朋友|小明"],
            photos: ["a.png": ["人物|小明", "朋友|小明"], "b.png": ["人物|小明"]])
        try await app.add(folder)
        try await app.choose("合併到「朋友 › 小明」", on: "人物|小明")
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }
        app.model.answer(agree: true)

        app.model.show(.allPhotos)
        try app.view("a.png")
        app.model.takeOff("人物|小明")
        app.model.jump(to: "b.png")
        app.model.takeOff("人物|小明")
        held.letGo()
        await app.model.finishWork()

        #expect(try folder.tags(of: "a.png") == ["朋友|小明"] && folder.tags(of: "b.png") == [])
        #expect(app.allTags == ["人物 0", "朋友 1", "  小明 1"])
    }

    /// A new tag is shown in its category only where the person still waits for it.
    @Test func TAGMANAGER_11_1_staysWhereThePersonWentWhileATagIsAdded() async throws {
        try await addKyoto()
        app.openAllTags("地點")
        app.model.perform(.addTag)
        app.model.enterTag(name: "大阪")
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        app.model.saveTagForm()
        app.model.show(.allPhotos)
        held.letGo()
        await app.model.finishWork()

        #expect(app.model.places == [.allPhotos])
        #expect(app.allTags == ["地點 2", "  京都 2", "  大阪 0"])
    }

    @Test(arguments: [false, true])
    func TAGMANAGER_11_1_showsHowFarAChangeIs(hides: Bool) async throws {
        try await addKyoto(restricted: ["分級|限制級"])
        if hides { await app.perform(.hideRestricted) }
        try await app.choose("刪除…", on: "地點|京都")
        let held = await HeldFile(folder.url.appendingPathComponent("旅行/_photocase.json"), othersCanRead: true)
        defer { held.letGo() }

        app.model.answer(agree: true)

        #expect(try await app.wait(seconds: 10) { app.model.activity?.text.contains("正在更改標籤") == true })
        if hides {
            #expect(app.model.activity?.progress == nil)
            #expect(app.model.activity?.text.contains(/[0-9]/) == false)
        } else {
            #expect(try await app.wait(seconds: 10) { app.model.activity?.text.contains("1／2") == true })
            #expect(app.model.activity?.progress == RefreshProgress(done: 1, total: 2))
        }
        held.letGo()
        await app.model.finishWork()
        #expect(app.model.activity == nil && app.allTags == ["地點 0"])
        #expect(try folder.tags(of: "旅行/b.png") == [])
    }

    /// The app would ask again, since `旅行/b.png` has the tag by then.
    @Test func TAGMANAGER_10_1_asksNothingAboutWhatIsHiddenMeanwhile() async throws {
        try folder.images("a.png", "旅行/b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["a.png": ["分級|限制級"]])
        try await app.add(folder)
        try await app.choose("刪除…", on: "分級|限制級")
        try #require(try app.asked().contains("限制級"))
        try folder.library(as: iPhone).set("旅行/b.png", at: at("10:00")) { $0.tags = ["分級|限制級"] }
        let tagList = folder.data(tagListFile)
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        app.model.answer(agree: true)
        try await Task.sleep(for: .milliseconds(200))
        app.model.perform(.hideRestricted)
        held.letGo()
        await app.model.finishWork()

        #expect(app.model.question == nil && app.model.notice?.text.contains("限制級") != true)
        #expect(folder.data(tagListFile) == tagList && app.photos == [])
    }

    /// The app would ask again about three photos, of which two are hidden by then.
    @Test func TAGMANAGER_10_1_countsNoPhotosThatAreHiddenMeanwhile() async throws {
        try folder.images("a.png", "b.png", "旅行/c.png")
        let secret: [TagPath] = ["地點|京都", "分級|限制級"]
        try folder.makeLibrary(
            tags: secret, restricted: ["分級|限制級"], photos: ["a.png": ["地點|京都"], "b.png": secret])
        try await app.add(folder)
        try await app.choose("刪除…", on: "地點|京都")
        try #require(try app.asked().contains("2 張"))
        try folder.library(as: iPhone).set("旅行/c.png", at: at("10:00")) { $0.tags = secret }
        let tagList = folder.data(tagListFile)
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        app.model.answer(agree: true)
        try await Task.sleep(for: .milliseconds(200))
        app.model.perform(.hideRestricted)
        held.letGo()
        await app.model.finishWork()

        #expect(app.model.question == nil && app.model.notice == nil)
        #expect(folder.data(tagListFile) == tagList && app.photos == ["a.png"])
    }

    /// The app would ask, since another device has added `私人|Kyoto` by then, which is hidden once the answer is there.
    @Test func TAGMANAGER_10_1_asksNothingThatWasFoundBeforePhotosWereHidden() async throws {
        try await addKyoto(restricted: ["私人"])
        var library = try folder.library(as: iPhone)
        try library.editTagList(at: at("10:00")) {
            try $0.addCategory("私人", in: nil)
            try $0.addTag("Kyoto", in: "私人")
        }
        let tagList = folder.data(tagListFile)
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        try await beginToRename()
        try await Task.sleep(for: .milliseconds(200))
        app.model.perform(.hideRestricted)
        held.letGo()
        await app.model.finishWork()

        #expect(app.model.question == nil && app.model.tagForm == nil)
        #expect(app.model.notice?.text.contains("私人") != true && folder.data(tagListFile) == tagList)
    }

    @Test func TAGMANAGER_12_1_tellsOfAChangeThatFailsOnceAnotherLibraryIsOpen() async throws {
        try await addKyoto()
        let other = try TestFolder(named: "乙")
        try other.image("c.png")
        try other.makeLibrary()
        try await app.add(other)
        try await app.open("甲")
        let tagFile = "旅行/_photocase.json"
        try folder.setReplaceable(tagFile, false)
        defer { try? folder.setReplaceable(tagFile, true) }
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        try await beginToRename()
        app.model.open(try app.entry("乙").id)
        held.letGo()
        await app.model.finishWork()

        #expect(app.photos == ["c.png"])
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("標籤還沒有改好") && text.contains("甲"))
    }
}
