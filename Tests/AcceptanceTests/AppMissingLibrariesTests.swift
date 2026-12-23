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

    @Test func BROWSE_4_1_saysThatItCannotFindTheFolder() async throws {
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
    func BROWSE_4_1_triesAgainWhenItComesToTheFront(device: Surroundings.Device) async throws {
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

    @Test func BROWSE_4_1_namesTheSettingsThatAreDamaged() async throws {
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

    @Test func BROWSE_4_1_namesTheTagListThatIsNotDownloaded() async throws {
        try await app.add(folder)
        // As a drive has it that cannot be reached: the file is there, and reading it fails.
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

    @Test func BROWSE_4_1_opensTheFolderThatAPersonLocates() async throws {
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

    @Test func BROWSE_4_1_leavesTheOtherLibrariesAlone() async throws {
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

    @Test func BROWSE_4_1_makesNoLibraryWhereAPersonLocatesAnotherFolder() async throws {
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
    @Test func BROWSE_4_1_opensNoLibraryWhoseOwnFilesAreGone() async throws {
        try await app.add(folder)
        try folder.move("_photocase", to: "away")
        let files = folder.contents

        await app.restart()

        #expect(try #require(reason).contains("旅遊"))
        #expect(app.libraries == ["*旅遊?"])
        #expect(folder.contents == files)
        try folder.move("away", to: "_photocase")
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["旅行/a.png"])
    }

    @Test(arguments: [Surroundings.Device.iPad, .mac])
    func BROWSE_4_1_keepsHidingWhenTheLibrarysOwnFilesGo(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let secret = try TestFolder(named: "乙")
        try secret.image("a.png")
        try secret.image("b.png")
        try secret.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["b.png": ["分級|限制級"]])
        try await app.add(secret)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        try secret.move("_photocase", to: "away")
        let files = secret.contents
        let log = ScreenLog(app.model)

        await app.refresh()
        #expect(app.model.notice != nil)
        await app.restart()

        #expect(!log.screens.contains { $0.names("b.png") || ($0.count ?? 0) > 1 })
        #expect(!Screen(app.model).names("b.png"))
        // On a Mac the core's watch may have written its cache by then.
        #expect(device == .mac || secret.contents == files)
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

    @Test func BROWSE_6_1_waitsForALibraryThatListsNothing() async throws {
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

    @Test func BROWSE_6_1_keepsThePhotosWhenAShareListsNothing() async throws {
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

    @Test func BROWSE_6_1_asksAboutAChosenFolderOnlyOnceItListsSomething() async throws {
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
    func BROWSE_6_1_stopsLookingAtAChosenFolderOnceAPersonGoesOn(isLibraryOpened: Bool) async throws {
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

    @Test func BROWSE_6_1_takesAnEmptyFolderOnTheDeviceAsItIs() async throws {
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
