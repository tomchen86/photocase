import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Libraries that cannot be opened, that were moved, and that are on another computer.
@Suite @MainActor struct AppMissingLibrariesTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
        try folder.makeLibrary()
        try folder.image("旅行/a.png")
    }

    /// Why the open library cannot be shown, or nil when the app does not say so.
    var reason: String? {
        if case .unavailable(let text) = app.model.main { text } else { nil }
    }

    // MARK: - What is wrong

    @Test func BROWSE_4_2_saysThatItCannotFindTheFolder() async throws {
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "別處")

        await app.restart()

        let reason = try #require(reason)
        #expect(reason.contains("旅遊") && reason.contains("找不到"))
        #expect(app.libraries == ["*旅遊?"])
        // It is back.
        try FileManager.default.moveItem(at: moved.url, to: folder.url)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
    }

    /// As with a drive that is plugged in again.
    @Test(arguments: [Surroundings.Device.iPad, .mac])
    func BROWSE_4_2_triesAgainWhenItComesToTheFront(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "別處")
        await app.restart()
        #expect(app.libraries == ["*旅遊?"])
        try FileManager.default.moveItem(at: moved.url, to: folder.url)

        await app.comeToFront()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
    }

    @Test func BROWSE_4_2_namesTheSettingsThatAreDamaged() async throws {
        try await app.add(folder)
        try folder.write(#"{"folderRule": "#, to: settingsFile)

        await app.restart()

        let reason = try #require(reason)
        #expect(reason.contains("旅遊") && reason.contains("settings.json"))
        #expect(app.libraries == ["*旅遊?"])
        #expect(folder.text(settingsFile) == #"{"folderRule": "#)
        try folder.write("{}", to: settingsFile)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
    }

    @Test func BROWSE_4_2_namesTheTagListThatIsNotDownloaded() async throws {
        try await app.add(folder)
        // Another device has changed it, and the drive cannot be reached: the file is there, and reading it fails.
        try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
        try folder.setReadable(tagListFile, false)
        app.drive.setNotDownloaded([tagListFile])

        await app.restart()

        let reason = try #require(reason)
        #expect(reason.contains("旅遊") && reason.contains("tag-list.json") && reason.contains("還沒下載"))
        #expect(app.libraries == ["*旅遊?"])
        try folder.setReadable(tagListFile, true)
        app.drive.setNotDownloaded([])
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
    }

    /// The settings can hold the only word on what is private.
    @Test(arguments: [settingsFile, tagListFile])
    func BROWSE_4_2_namesTheOneFileThatIsMissing(file: String) async throws {
        try await app.add(folder)
        try folder.move(file, to: "away")
        let files = folder.contents

        await app.restart()

        let reason = try #require(reason)
        #expect(reason.contains("旅遊") && reason.contains(file.split(separator: "/")[1]))
        #expect(reason.contains("私密照片可能會出現"))
        #expect(app.model.canOpenWithoutFile)
        #expect(app.libraries == ["*旅遊?"])
        #expect(folder.contents == files)
        try folder.move("away", to: file)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
        #expect(!app.model.canOpenWithoutFile)
    }

    @Test(arguments: [settingsFile, tagListFile], [true, false])
    func BROWSE_4_2_opensWithoutTheFileWhenAPersonSaysSo(file: String, hides: Bool) async throws {
        try await app.add(folder)
        if hides { await app.perform(.hideRestricted) }
        try folder.remove(file)
        await app.restart()
        #expect(app.photos.isEmpty)

        app.model.openWithoutFile()
        await app.model.finishWork()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
        #expect(!app.model.canOpenWithoutFile)
        #expect(app.model.notice == nil)
        await app.refresh()
        #expect(app.photos == ["旅行/a.png"])
        #expect(!folder.has(file))
        await app.restart()
        #expect(try #require(reason).contains(file.split(separator: "/")[1]))
    }

    /// `b.png` has a tag that only the settings restrict, as after a library was made from a template, and `c.png` one that
    /// the log restricts too.
    private func addPrivatePhotos(to app: TestApp) async throws -> TestFolder {
        let library = try TestFolder(named: "乙")
        try library.image("a.png")
        try library.image("b.png", .blue, bytes: 3000)
        try library.image("c.png", .blue, bytes: 4000)
        try library.makeLibrary(
            tags: ["分級|限制級", "私人"], restricted: ["私人"], photos: ["b.png": ["分級|限制級"], "c.png": ["私人"]])
        try library.write(jsonText(["restrictedTags": ["分級|限制級", "私人"]]), to: settingsFile)
        try await app.add(library)
        await app.perform(.hideRestricted)
        try #require(app.photos == ["a.png"])
        return library
    }

    /// Settings made from the log alone would look like the library's own: no device would name a missing file any more,
    /// and `b.png` would show on each of them.
    @Test(arguments: [Surroundings.Device.iPad, .mac])
    func BROWSE_38_2_makesNoSettingsFromTheLog(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let library = try await addPrivatePhotos(to: app)
        let away = try TestFolder()
        await app.model.finishWork()
        try library.move(settingsFile, away: away)
        await app.restart()

        app.model.openWithoutFile()
        await app.model.finishWork()
        await app.refresh()

        #expect(Set(app.photos) == ["a.png", "b.png"])
        #expect(!library.has(settingsFile))
        await app.restart()
        #expect(app.photos.isEmpty)
        #expect(app.model.canOpenWithoutFile)
        try away.move(settingsFile, away: library)
        await app.comeToFront()
        #expect(app.photos == ["a.png"])
    }

    /// The way out where the settings are gone for good.
    @Test(arguments: [true, false])
    func BROWSE_38_2_makesSettingsOnceAPersonSavesThem(changesARule: Bool) async throws {
        let library = try await addPrivatePhotos(to: app)
        try library.remove(settingsFile)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()

        try await app.openSettings()
        #expect(app.model.settings?.restrictedTags.map(\.tag) == ["私人"])
        let folderRule = changesARule ? "{yyyy}" : try #require(app.model.settings).rules.folderRule
        app.model.enterSettings { $0.folderRule = folderRule }
        await app.saveSettings()

        #expect(app.model.notice == nil)
        let rules = try library.library(as: nil).rules
        #expect(rules.folderRule == folderRule && rules.restrictedTags == ["私人"])
        await app.restart()
        #expect(Set(app.photos) == ["a.png", "b.png"])
        #expect(!app.model.canOpenWithoutFile)
    }

    /// More is hidden then than the settings showed, and not less.
    @Test func BROWSE_38_2_makesSettingsWithWhatALogRestrictsMeanwhile() async throws {
        let library = try await addPrivatePhotos(to: app)
        try library.remove(settingsFile)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()
        try await app.openSettings()
        #expect(app.model.settings?.restrictedTags.map(\.tag) == ["私人"])
        try library.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["分級|限制級"]))
            ])
        await app.refresh()

        await app.saveSettings()

        #expect(try Set(library.library(as: nil).rules.restrictedTags) == ["私人", "分級|限制級"])
        #expect(app.photos == ["a.png"])
    }

    /// An update that gives a record a restricted tag writes the settings first, but for these (LIBRARY-26.2).
    @Test func BROWSE_38_2_makesNoSettingsWhereARecordGetsARestrictedTag() async throws {
        let library = try await addPrivatePhotos(to: app)
        let size = try #require(library.data("a.png")).count
        try library.remove(settingsFile)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()
        try library.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"),
                    [logged("a.png", size: size, changed: at("09:00"), before: nil, after: ["tags": ["私人"]])])
            ])

        await app.refresh()

        #expect(library.writtenRecord("a.png")?["tags"] as? [String] == ["私人"])
        #expect(app.photos == ["b.png"])
        #expect(!library.has(settingsFile))
    }

    @Test func BROWSE_38_2_goesOnWithoutTheOneFileOnly() async throws {
        let library = try await addPrivatePhotos(to: app)
        try library.remove(settingsFile)
        await app.restart()
        try library.remove(tagListFile)

        app.model.openWithoutFile()
        await app.model.finishWork()

        #expect(app.photos.isEmpty)
        #expect(!app.model.canOpenWithoutFile)
    }

    /// What the person agreed to is for one opening, also where that failed.
    @Test func BROWSE_38_2_asksAgainAfterAnOpeningThatFailed() async throws {
        let library = try await addPrivatePhotos(to: app)
        try library.remove(settingsFile)
        await app.restart()
        let moved = try TestFolder(moving: library, to: "丙")
        app.model.openWithoutFile()
        await app.model.finishWork()
        #expect(try #require(reason).contains("找不到"))
        app.access.follow(library, to: moved)

        await app.comeToFront()

        #expect(app.photos.isEmpty)
        #expect(app.model.canOpenWithoutFile)
    }

    /// What the person agreed to is over once the file is there again.
    @Test func BROWSE_38_2_missesAFileThatWasThereAgain() async throws {
        let library = try await addPrivatePhotos(to: app)
        let away = try TestFolder()
        try library.move(settingsFile, away: away)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()
        try away.move(settingsFile, away: library)
        await app.refresh()
        #expect(app.photos == ["a.png"])
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try library.move(settingsFile, away: away)
        let files = library.allFiles

        await app.saveSettings()

        #expect(library.allFiles == files)
        #expect(app.model.notice?.text.contains("settings.json") == true)
        #expect(app.photos.isEmpty)
    }

    @Test(arguments: [settingsFile, tagListFile], [true, false])
    func BROWSE_4_2_changesNothingWhereAFileGoesWhileTheSettingsAreOpen(
        file: String, comesBack: Bool
    ) async throws {
        let restricted: TagPath = "分級|限制級"
        let library = try TestFolder(named: "乙")
        try library.image("a.png")
        try library.makeLibrary(tags: [restricted], restricted: [restricted])
        try await app.add(library)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        let away = try TestFolder()
        try library.move(file, away: away)
        let files = library.allFiles

        await app.saveSettings()

        #expect(library.allFiles == files)
        #expect(app.model.notice?.text.contains(file.split(separator: "/")[1]) == true)
        #expect(app.model.settings?.rules.folderRule == "{yyyy}")
        if comesBack {
            try away.move(file, away: library)
            app.model.tryAgain()
            await app.model.finishWork()
            #expect(app.model.settings == nil)
            #expect(app.model.notice == nil)
            let rules = try library.library(as: nil).rules
            #expect(rules.folderRule == "{yyyy}" && rules.restrictedTags == [restricted])
        } else {
            app.model.closeSettings()
            await app.perform(.settings)
            #expect(app.model.settings == nil)
            #expect(app.model.notice?.text.contains(file.split(separator: "/")[1]) == true)
            #expect(library.allFiles == files)
        }
    }

    @Test func BROWSE_4_2_opensTheFolderThatAPersonLocates() async throws {
        try await app.add(folder)
        app.model.sort(by: .filename)
        let moved = try TestFolder(moving: folder, to: "旅遊")
        await app.restart()
        let entry = try #require(app.model.libraries.first)
        #expect(entry.isMissing)

        app.model.locate(entry.id, at: moved.url)
        await app.model.finishWork()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*旅遊"])
        #expect(app.model.question == nil)
        #expect(app.model.sortMenu.order == PhotoOrder(.filename, ascending: true))
        await app.restart()
        #expect(app.photos == ["旅行/a.png"])
    }

    /// The app opens a library anew where its folder is now.
    @Test func BROWSE_38_2_missesAFileThatWasThereAgainAtANewPlace() async throws {
        let library = try await addPrivatePhotos(to: app)
        let away = try TestFolder()
        try library.move(settingsFile, away: away)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()
        try away.move(settingsFile, away: library)
        await app.refresh()
        #expect(app.photos == ["a.png"])
        let moved = try TestFolder(moving: library, to: "丙")
        app.access.follow(library, to: moved)
        try moved.move(settingsFile, away: away)

        await app.comeToFront()

        #expect(app.photos.isEmpty)
        #expect(try #require(reason).contains("settings.json"))
        #expect(!moved.has(settingsFile))
    }

    @Test func BROWSE_4_2_asksWhereTheLocatedFolderLacksAFile() async throws {
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "旅遊")
        try moved.remove(settingsFile)
        await app.restart()

        app.model.locate(try app.entry("旅遊").id, at: moved.url)
        await app.model.finishWork()

        #expect(app.photos.isEmpty)
        #expect(try #require(reason).contains("settings.json"))
        #expect(app.model.canOpenWithoutFile)
    }

    @Test func BROWSE_4_2_leavesTheOtherLibrariesAlone() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try other.image("b.png")
        try await app.add(other)
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "別處")

        await app.restart()
        #expect(try #require(reason).contains("旅遊"))
        #expect(app.libraries == ["*旅遊?", "乙"])
        #expect(app.model.sidebar.isEmpty)

        try await app.open("乙")
        #expect(app.photos == ["b.png"])
        #expect(app.libraries == ["*乙", "旅遊?"])
        #expect(moved.contents.contains("旅行/a.png"))
    }

    @Test func BROWSE_4_2_makesNoLibraryWhereAPersonLocatesAnotherFolder() async throws {
        try await app.add(folder)
        _ = try TestFolder(moving: folder, to: "別處")
        await app.restart()
        let entry = try #require(app.model.libraries.first)
        let photos = try TestFolder(named: "照片")
        try photos.image("b.png")

        app.model.locate(entry.id, at: photos.url)
        await app.model.finishWork()

        #expect(photos.contents == ["b.png"])
        #expect(app.photos.isEmpty)
        #expect(app.libraries == ["*旅遊?"])
        #expect(app.model.notice?.text.contains("照片") == true)
    }

    /// As with a drive that is not running, or has not listed everything yet.
    @Test func BROWSE_4_2_opensNoLibraryWhoseOwnFilesAreGone() async throws {
        try await app.add(folder)
        try folder.move("_photocase", to: "away")
        let files = folder.contents

        await app.restart()

        let reason = try #require(reason)
        #expect(reason.contains("旅遊") && reason.contains("_photocase"))
        #expect(!app.model.canOpenWithoutFile)
        #expect(app.libraries == ["*旅遊?"])
        #expect(folder.contents == files)
        try folder.move("away", to: "_photocase")
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
    }

    // MARK: - A folder that is moved

    @Test func BROWSE_5_1_goesOnAtTheNewPlace() async throws {
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        let moved = try TestFolder(moving: folder, to: "遊記")
        app.access.follow(folder, to: moved)

        await app.comeToFront()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.model.places == [.folder("旅行")])
        #expect(app.libraries == ["*遊記"])
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        await app.saveSettings()
        #expect(moved.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))
    }

    /// A Mac hears of changes by itself, so there the app only looks where the folder is.
    @Test func BROWSE_5_1_looksWhereTheFolderIsWhenAMacComesToTheFront() async throws {
        let app = try TestApp(.mac)
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "遊記")
        app.access.follow(folder, to: moved)

        await app.comeToFront()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.libraries == ["*遊記"])
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))
    }

    /// Another library is at the old place by the time the person saves.
    @Test func BROWSE_5_1_savesNothingInAnotherLibraryAtTheOldPlace() async throws {
        try await app.add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        let moved = try TestFolder(moving: folder, to: "遊記")
        app.access.follow(folder, to: moved)
        try folder.makeLibrary()
        let files = folder.allFiles

        await app.saveSettings()

        #expect(folder.allFiles == files)
        #expect(moved.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
    }

    @Test func BROWSE_5_1_saysThatTheFolderIsGoneWhenItComesToTheFront() async throws {
        try await app.add(folder)
        let moved = try TestFolder(moving: folder, to: "遊記")
        let log = ScreenLog(app.model)

        await app.comeToFront()

        #expect(try #require(reason).contains("找不到"))
        #expect(app.libraries == ["*旅遊?"])
        #expect(!log.screens.contains { $0.count == 0 })
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))
        #expect(moved.contents.contains("旅行/a.png"))
    }

    // MARK: - A folder on another computer

    @Test func BROWSE_6_2_waitsForALibraryThatListsNothing() async throws {
        try await app.add(folder)
        app.access.share(folder)
        let away = try TestFolder(moving: folder, to: "away")
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)

        await app.restart()

        guard case .reading(let text) = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(!text.isEmpty)
        #expect(app.model.question == nil)
        #expect(folder.contents.isEmpty)

        try FileManager.default.removeItem(at: folder.url)
        try FileManager.default.moveItem(at: away.url, to: folder.url)
        #expect(try await app.wait { app.photos == ["旅行/a.png"] })
    }

    /// The sidebar of an iPhone covers the text in the place of the photos.
    @Test(arguments: [Surroundings.Device.iPhone, .mac])
    func BROWSE_48_2_saysOnAnIPhoneThatAShareListsNothing(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        app.access.share(folder)
        let away = try TestFolder(moving: folder, to: "away")
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)

        await app.restart()

        guard case .reading(let text) = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(text.contains("旅遊"))
        expectTheSameInCollections(app)
        #expect(app.lines(.library) == ["全部照片", "未歸檔", "未標籤", "所有標籤"])
        #expect(app.model.sidebar.count == 1)
        #expect(away.contents.contains("旅行/a.png"))
    }

    @Test(arguments: [Surroundings.Device.iPhone, .mac])
    func BROWSE_48_2_saysOnAnIPhoneWhyALibraryCannotBeOpened(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        let away = try TestFolder(moving: folder, to: "away")

        await app.restart()

        guard case .unavailable(let text) = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(text.contains("旅遊") && text.contains("找不到") && app.model.sidebar.isEmpty)
        expectTheSameInCollections(app)
        #expect(away.contents.contains("旅行/a.png"))
    }

    /// `選集` has no card, and `main` says why.
    private func expectTheSameInCollections(_ app: TestApp, sourceLocation: SourceLocation = #_sourceLocation) {
        guard app.device == .iPhone else { return }
        let main = app.model.main
        app.model.choose(.collections)
        #expect(app.model.tab == .collections && app.model.places.isEmpty, sourceLocation: sourceLocation)
        #expect(app.model.main == main && app.model.collections.isEmpty, sourceLocation: sourceLocation)
    }

    @Test func BROWSE_6_2_keepsThePhotosWhenAShareListsNothing() async throws {
        try await app.add(folder)
        app.access.share(folder)
        let away = try TestFolder(moving: folder, to: "away")
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)

        await app.refresh()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.model.notice?.text.isEmpty == false)
        #expect(folder.contents.isEmpty)
        #expect(away.contents.contains("旅行/a.png"))
    }

    /// `旅行` has every photo.
    @Test(arguments: ["_photocase", settingsFile, tagListFile, "旅行"], [true, false])
    func BROWSE_6_2_looksAgainAtAShareThatListsOnlyAPart(part: String, restarts: Bool) async throws {
        try await app.add(folder)
        app.access.share(folder)
        let away = try TestFolder()
        try folder.move(part, away: away)

        if restarts { await app.restart() } else { await app.refresh() }

        #expect(app.model.notice != nil || reason != nil)
        #expect(app.photos == (restarts && part != "旅行" ? [] : ["旅行/a.png"]))
        try away.move(part, away: folder)
        let isOver = try await app.wait { app.photos == ["旅行/a.png"] && app.model.notice == nil }
        #expect(isOver)
        #expect(app.libraries == ["*旅遊"])
    }

    @Test func BROWSE_6_2_stopsLookingOnceAPersonOpensTheLibraryWithoutTheFile() async throws {
        try await app.add(folder)
        app.access.share(folder)
        try folder.remove(tagListFile)
        await app.restart()
        app.model.openWithoutFile()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
        let asked = app.drive.count(of: "/")

        #expect(try await !app.wait(seconds: 1) { app.drive.count(of: "/") > asked })
    }

    @Test func BROWSE_6_2_asksAboutAChosenFolderOnlyOnceItListsSomething() async throws {
        let chosen = try TestFolder(named: "分享")
        app.access.share(chosen)
        app.model.choose(chosen.url)
        await app.model.finishWork()
        guard case .reading = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(app.model.question == nil)
        #expect(chosen.contents.isEmpty)

        try chosen.image("a.png")

        #expect(try await app.wait { app.model.question != nil })
        #expect(chosen.contents == ["a.png"])
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
    }

    @Test(arguments: [true, false])
    func BROWSE_6_2_stopsLookingAtAChosenFolderOnceAPersonGoesOn(isLibraryOpened: Bool) async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try await app.add(folder)
        try await app.add(other)
        #expect(app.libraries == ["*乙", "旅遊"])
        let chosen = try TestFolder(named: "分享")
        app.access.share(chosen)
        app.model.choose(chosen.url)
        await app.model.finishWork()

        if isLibraryOpened {
            try await app.open("旅遊")
        } else {
            app.model.choose(folder.url)
            await app.model.finishWork()
        }
        try chosen.image("a.png")

        #expect(try await !app.wait(seconds: 1) { app.model.question != nil })
        #expect(app.photos == ["旅行/a.png"])
    }

    @Test func BROWSE_6_2_takesAnEmptyFolderOnTheDeviceAsItIs() async throws {
        let empty = try TestFolder(named: "新的")

        app.model.choose(empty.url)
        await app.model.finishWork()
        try #require(app.model.question != nil)
        app.model.answer(agree: true)
        await app.model.finishWork()

        #expect(app.model.main == .photos)
        #expect(app.photos.isEmpty)
        #expect(app.model.grid.emptyText?.contains("沒有照片") == true)
    }
}
