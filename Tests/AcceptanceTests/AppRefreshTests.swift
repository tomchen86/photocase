import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// When the app refreshes a library, and what a refresh does to the screen. Those that have to be held are in
/// `HeldLibraryTests`.
@Suite @MainActor struct AppRefreshTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
        try folder.makeLibrary()
        try folder.image("a.png")
    }

    // MARK: - When

    @Test func BROWSE_22_1_showsWhatAnotherProgramAddsOnAMac() async throws {
        let app = try TestApp(.mac)
        try await app.add(folder)
        try #require(app.photos == ["a.png"])

        try otherProgram(in: folder.url, "cp a.png new.png")

        #expect(try await app.wait(seconds: 60) { Set(app.photos) == ["a.png", "new.png"] })
    }

    @Test(arguments: [Surroundings.Device.iPad, .iPhone])
    func BROWSE_22_1_refreshesWhenItComesToTheFront(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        try otherProgram(in: folder.url, "cp a.png new.png")
        #expect(app.photos == ["a.png"])

        await app.comeToFront()

        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    /// The test's own changes are those that the system does not tell a Mac.
    @Test func BROWSE_22_1_looksAtAShareWhenAMacComesToTheFront() async throws {
        let app = try TestApp(.mac)
        app.access.share(folder)
        try await app.add(folder)
        try folder.image("new.png", .blue)
        #expect(app.photos == ["a.png"])

        await app.comeToFront()

        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func BROWSE_22_1_refreshesWhenAPersonAsks(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        try folder.image("new.png", .blue)

        await app.refresh()

        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    @Test func BROWSE_22_1_refreshesALibraryThatIsSwitchedTo() async throws {
        let app = try TestApp()
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try await app.add(folder)
        try await app.add(other)
        try folder.image("new.png", .blue)

        try await app.open("旅遊")

        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    // MARK: - Where the person is

    @Test func BROWSE_23_1_keepsThePlaceTheOrderAndTheSelection() async throws {
        let app = try TestApp(.mac)
        try folder.image("旅行/b.png")
        try await app.add(folder)
        app.model.sort(by: .filename)
        app.model.perform(.larger)
        app.model.show(.folder("旅行"))
        app.model.press("旅行/b.png")

        try folder.image("旅行/a.png", .blue)
        await app.refresh()

        #expect(app.model.places == [.folder("旅行")])
        #expect(app.photos == ["旅行/a.png", "旅行/b.png"])
        #expect(app.model.selected == "旅行/b.png")
        #expect(app.model.layout.size == 3)

        try folder.remove("旅行/b.png")
        await app.refresh()

        #expect(app.photos == ["旅行/a.png"])
        #expect(app.model.selected == nil)
    }

    @Test func BROWSE_23_1_leavesTheGridWhileTheFingersAreOnIt() async throws {
        let app = try TestApp()
        try await app.add(folder)
        app.model.pinch(to: 1.1, around: "a.png")
        try folder.image("new.png", .blue)

        await app.refresh()
        #expect(app.photos == ["a.png"])
        app.model.pinch(to: 1.4, around: "a.png")
        #expect(app.photos == ["a.png"])

        app.model.endPinch()
        #expect(Set(app.photos) == ["a.png", "new.png"])
        #expect(app.model.layout.size == 3)
    }

    // MARK: - Problems

    @Test func BROWSE_26_2_keepsThePhotosWhenARefreshFails() async throws {
        let app = try TestApp()
        try await app.add(folder)
        #expect(app.model.notice == nil)
        try folder.write(#"{"folderRule": "#, to: settingsFile)
        try folder.image("new.png", .blue)

        await app.refresh()

        #expect(app.photos.contains("a.png"))
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("settings.json"))
        #expect(!text.contains("Error") && !text.contains("unreadable"))

        try folder.write("{}", to: settingsFile)
        await app.refresh()
        #expect(app.model.notice == nil)
        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    /// A Mac hears that another program puts them back.
    @Test(arguments: [Surroundings.Device.iPad, .mac], ["_photocase", settingsFile, tagListFile])
    func BROWSE_26_2_keepsThePhotosWhenTheLibrarysOwnFilesGo(device: Surroundings.Device, gone: String) async throws {
        let app = try TestApp(device)
        try await app.add(folder)
        #expect(app.photos == ["a.png"])
        try otherProgram(in: folder.url, #"mv "$1" ../weg"#, [gone])
        let files = folder.contents

        await app.refresh()

        #expect(app.photos == ["a.png"])
        let name = try #require(gone.split(separator: "/").last)
        #expect(app.model.notice?.text.contains(name) == true)
        #expect(folder.contents == files)
        try otherProgram(in: folder.url, #"mv ../weg "$1""#, [gone])
        if device == .mac {
            #expect(try await app.wait(seconds: 60) { app.model.notice == nil })
        } else {
            await app.refresh()
            #expect(app.model.notice == nil)
        }
        #expect(app.photos == ["a.png"])
    }

    /// As with a drive that does not list them. With them, every thumbnail would go.
    @Test(arguments: [Surroundings.Device.iPad, .mac], [true, false])
    func BROWSE_26_2_saysThatItCannotFindThePhotos(device: Surroundings.Device, restarts: Bool) async throws {
        let app = try TestApp(device)
        try folder.image("旅行/b.png", .blue)
        try await app.add(folder)
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        let away = try TestFolder()
        for part in ["a.png", "旅行"] { try folder.move(part, away: away) }

        if restarts {
            await app.model.finishWork()
            app.startAgain()
        } else {
            app.model.perform(.refresh)
        }
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("旅遊") && text.contains("找不到") && text.contains("照片"))
        #expect(!log.screens.contains { $0.main == .photos && $0.photos.isEmpty })
        try away.move("a.png", away: folder)
        await app.refresh()
        #expect(app.photos == ["a.png"])
        #expect(app.model.notice == nil)
    }

    @Test func BROWSE_26_2_namesATagFileThatCannotBeRead() async throws {
        let app = try TestApp()
        try folder.image("旅行/b.png")
        try await app.add(folder)
        #expect(app.model.notice == nil)
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")

        await app.refresh()

        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        #expect(app.model.notice?.text.contains("旅行/_photocase.json") == true)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        #expect(app.model.notice == nil)
    }

    @Test func BROWSE_26_2_startsAgainAfterAnotherProgramHeldAFile() async throws {
        let app = try TestApp()
        try await app.add(folder)
        try #require(app.photos == ["a.png"])
        // Hidden photos are no reason to clear the screen before the third time.
        await app.perform(.hideRestricted)
        try folder.image("new.png", .blue)
        app.drive.fail(tagListFile, CocoaError(.fileLocking))
        let log = ScreenLog(app.model)

        await app.refresh()
        app.drive.stopFailing()
        app.clock.advance(by: .milliseconds(900))
        try await Task.sleep(for: .milliseconds(200))
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])

        #expect(try await app.wait { Set(app.photos) == ["a.png", "new.png"] })
        #expect(log.screens.allSatisfy { $0.notice?.offersToTryAgain != true && !$0.photos.isEmpty })
    }

    @Test(arguments: [false, true])
    func BROWSE_26_2_saysThatAnotherProgramGoesOnHoldingAFile(hides: Bool) async throws {
        let app = try TestApp()
        try await app.add(folder)
        if hides { await app.perform(.hideRestricted) }
        #expect(app.photos == ["a.png"])
        try folder.image("new.png", .blue)
        app.drive.fail(tagListFile, CocoaError(.fileLocking))
        func isTold() -> Bool {
            if case .unavailable = app.model.main { true } else { app.model.notice?.offersToTryAgain == true }
        }

        await app.refresh()
        #expect(!isTold())
        app.clock.advance(by: .seconds(1))
        try await Task.sleep(for: .milliseconds(200))
        await app.model.finishWork()
        #expect(!isTold())

        #expect(try await app.wait { isTold() })
        #expect(app.photos == (hides ? [] : ["a.png"]))
        app.drive.stopFailing()
        // No fourth one by itself.
        #expect(try await !app.wait(seconds: 1) { !isTold() })
        #expect(app.photos == (hides ? [] : ["a.png"]))
        if hides { app.model.tryAgain() } else { app.model.perform(.refresh) }
        await app.model.finishWork()
        #expect(!isTold())
        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    @Test func BROWSE_26_2_tellsFirstOfALibraryThatCouldNotBeMade() async throws {
        let app = try TestApp()
        let file = "旅行/_photocase.json"
        try folder.image("旅行/b.png")
        try folder.write(#"{"records": ["#, to: file)
        try await app.add(folder)
        #expect(app.model.notice?.text.contains(file) == true)
        let other = try TestFolder(named: "唯讀")
        try other.image("c.png")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: other.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: other.url.path) }

        try await app.add(other)
        #expect(app.model.notice?.text.contains("唯讀") == true)
        #expect(app.libraries == ["*旅遊"])

        await app.refresh()
        #expect(app.model.notice?.text.contains(file) == true)
    }
}
