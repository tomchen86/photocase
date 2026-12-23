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

    @Test func BROWSE_26_1_keepsThePhotosWhenARefreshFails() async throws {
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

    @Test func BROWSE_26_1_namesATagFileThatCannotBeRead() async throws {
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

    @Test func BROWSE_26_1_startsAgainAfterAnotherProgramHeldAFile() async throws {
        let app = try TestApp()
        try await app.add(folder)
        try #require(app.photos == ["a.png"])
        try folder.image("new.png", .blue)
        app.drive.fail(tagListFile, CocoaError(.fileLocking))
        let log = ScreenLog(app.model)

        await app.refresh()
        app.clock.advance(by: .milliseconds(900))
        try await Task.sleep(for: .milliseconds(200))
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])

        #expect(try await app.wait { Set(app.photos) == ["a.png", "new.png"] })
        #expect(log.screens.allSatisfy { $0.notice == nil })
    }

    @Test func BROWSE_26_1_saysThatAnotherProgramGoesOnHoldingAFile() async throws {
        let app = try TestApp()
        try await app.add(folder)
        try folder.image("new.png", .blue)
        app.drive.fail(tagListFile, CocoaError(.fileLocking), times: 3)

        await app.refresh()
        #expect(app.model.notice == nil)
        app.clock.advance(by: .seconds(1))
        try await Task.sleep(for: .milliseconds(200))
        await app.model.finishWork()
        #expect(app.model.notice == nil)

        #expect(try await app.wait { app.model.notice != nil })
        #expect(app.photos == ["a.png"])
        // No fourth one by itself.
        #expect(try await !app.wait(seconds: 1) { app.model.notice == nil })
        #expect(app.photos == ["a.png"])
        await app.refresh()
        #expect(app.model.notice == nil)
        #expect(Set(app.photos) == ["a.png", "new.png"])
    }
}
