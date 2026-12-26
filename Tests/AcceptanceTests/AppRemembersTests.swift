import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the app keeps of the libraries' own files: when it helps, and when it goes.
@Suite @MainActor struct AppRemembersTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp(.iPhone)
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - Without a network

    /// `a.png` without a tag, `c.png` with one that is public, and `秘密/b.png` with a restricted one, in the app, which
    /// hides restricted photos.
    private func addHiddenPhoto() async throws {
        try folder.image("a.png")
        try folder.image("c.png", .blue, bytes: 4000)
        try folder.image("秘密/b.png", .blue, bytes: 3000)
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"],
            photos: ["c.png": ["地點|京都"], "秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        try #require(Set(app.photos) == ["a.png", "c.png"])
    }

    @Test(arguments: [true, false]) func BROWSE_41_2_showsALibraryWithoutANetwork(isStarted: Bool) async throws {
        try await addHiddenPhoto()
        let files = folder.allFiles
        try app.throwOutAll(of: folder)

        if isStarted { app.startAgain() }
        let log = ScreenLog(app.model)
        if !isStarted { app.model.comeToFront() }
        await app.model.finishWork()

        #expect(Set(app.photos) == ["a.png", "c.png"])
        #expect(app.model.notice == nil)
        #expect(app.libraries == ["*旅遊"])
        #expect(!log.screens.contains { $0.names("秘密") || ($0.count ?? 0) > 2 })
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "c.png", "秘密/b.png"])
        try app.bringBackAll(of: folder)
        #expect(folder.allFiles == files)
    }

    /// The app knows what the file held, and not what it says now.
    @Test(arguments: [settingsFile, "_photocase.json", "_photocase/logs/\(macBookID)/2026-12-20.jsonl"])
    func BROWSE_41_2_showsNothingWhereAnotherDeviceHasChangedAFile(file: String) async throws {
        try await addHiddenPhoto()
        try #require(folder.has(file))
        switch file {
        case settingsFile:
            try folder.write(jsonText(["restrictedTags": ["分級|限制級", "地點|京都"]]), to: file)
        case "_photocase.json":
            try folder.writeTagFile([written("c.png", size: 4000, changed: at("09:00"), ["tags": ["分級|限制級"]])])
        default:
            let restricted = loggedRestricted(changed: at("09:00"), added: ["地點|京都"])
            try folder.writeLog(macBook, [logLine(id: "1", time: at("09:00"), [], restrictedTags: restricted)])
        }
        try app.throwOutAll(of: folder)

        app.startAgain()
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(!log.screens.contains { $0.main == .photos || $0.names("c.png") || $0.names("秘密") })
        if case .unavailable(let text) = app.model.main {
            #expect(text.contains("旅遊") && text.contains(file) && text.contains("還沒下載"))
        } else {
            Issue.record("the app shows \(app.model.main)")
        }
        try app.bringBackAll(of: folder)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
    }

    /// The Mac at home has listed a new photo, and the phone has only heard that there is another list.
    @Test func BROWSE_41_2_goesByItsOwnListWhereAnotherDeviceWroteTheOneOfTheLibrary() async throws {
        try await addHiddenPhoto()
        try folder.image("d.png", .red, bytes: 5000)
        var mac = try folder.library(as: macBook)
        try await mac.refresh()
        let list = folder.text(try folder.photoListFile())
        try app.throwOutAll(of: folder)

        app.startAgain()
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(app.photos == ["c.png"])
        let text = app.model.notice?.text ?? ""
        #expect(text.contains("先不顯示") && text.contains("隱藏私密照片"))
        #expect(!log.screens.contains { $0.names("秘密") || $0.names("b.png") || ($0.count ?? 0) > 1 })

        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "c.png", "d.png", "秘密/b.png"])
        #expect(app.model.notice == nil)

        await app.perform(.hideRestricted)
        #expect(app.photos == ["c.png"])
        #expect(app.model.notice?.text == text)

        try app.bringBackAll(of: folder)
        #expect(folder.text(try folder.photoListFile()) == list)
        await app.refresh()
        #expect(Set(app.photos) == ["a.png", "c.png", "d.png"])
        #expect(app.model.notice == nil)
    }

    // MARK: - A library that is removed

    enum Removed: CaseIterable {
        case open, gone, moved, neverOpened
    }

    private func addOther() async throws -> TestFolder {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try await app.add(other)
        return other
    }

    @Test(arguments: Removed.allCases)
    func BROWSE_42_1_keepsNothingOfALibraryThatIsRemoved(what: Removed) async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["私人|日記"])
        // A folder goes with its last mention.
        var folders: [TestFolder] = []
        defer { folders = [] }
        switch what {
        case .open:
            try await app.add(folder)
        case .gone:
            try await app.add(folder)
            _ = try TestFolder(moving: folder, to: "別處")
            await app.restart()
            #expect(app.libraries == ["*旅遊?"])
        case .moved:
            try await app.add(folder)
            folders.append(try await addOther())
            folders.append(try TestFolder(moving: folder, to: "別處"))
            app.access.follow(folder, to: folders[1])
        case .neverOpened:
            try folder.remove(settingsFile)
            try await app.add(folder)
            #expect(app.libraries == ["*旅遊?"])
            folders.append(try await addOther())
        }
        try #require(!app.own.files(holding: "日記").isEmpty)

        try await app.remove("旅遊")

        #expect(app.own.files(holding: "日記") == [])
    }

    // MARK: - A library that is moved

    enum Found: CaseIterable {
        case comingToTheFront, starting, located
    }

    /// Only the app can say that the old place is no library's any more.
    @Test(arguments: Found.allCases)
    func BROWSE_42_1_keepsNothingAtThePlaceThatALibraryLeft(how: Found) async throws {
        try folder.image("a.png")
        let size = try folder.image("京都/b.png", .blue, bytes: 3000)
        try folder.makeLibrary()
        try folder.writeTagFile(in: "京都", [written("b.png", size: size, changed: at("08:30"), ["title": "清水寺"])])
        try await app.add(folder)
        try #require(!app.own.files(holding: "清水寺").isEmpty)
        let moved = try TestFolder(moving: folder, to: "遊記")
        try moved.remove("京都")

        switch how {
        case .comingToTheFront:
            app.access.follow(folder, to: moved)
            await app.comeToFront()
        case .starting:
            app.access.follow(folder, to: moved)
            await app.restart()
        case .located:
            await app.restart()
            app.model.locate(try app.entry("旅遊").id, at: moved.url)
            await app.model.finishWork()
        }

        #expect(app.libraries == ["*遊記"])
        #expect(app.photos == ["a.png"])
        #expect(app.own.files(holding: "清水寺") == [])
    }

    /// A person gives a library's folder another name, and makes a new library with the old one.
    @Test(arguments: [true, false])
    func BROWSE_42_1_keepsWhatItHasOfANewLibraryAtTheOldPlace(isOldOneRemoved: Bool) async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        let old = try app.entry("旅遊").id
        let moved = try TestFolder(moving: folder, to: "遊記")
        app.access.follow(folder, to: moved)
        try folder.image("new.png")
        try folder.makeLibrary()
        try await app.add(folder)
        let new = try #require(app.model.libraries.first { $0.id != old }).id

        if isOldOneRemoved {
            try await app.remove(old)
        } else {
            app.model.open(old)
            await app.model.finishWork()
            #expect(app.libraries == ["*遊記", "旅遊"])
        }
        try app.throwOutAll(of: folder)
        app.model.open(new)
        await app.restart()

        #expect(app.photos == ["new.png"])
    }

    /// To most disks, `Trip` and `TRIP` are one place.
    @Test func BROWSE_42_1_keepsWhatItHasOfALibraryThatGetsCapitals() async throws {
        let trip = try TestFolder(named: "Trip")
        try trip.image("a.png")
        try trip.makeLibrary()
        try await app.add(trip)
        let renamed = try TestFolder(renaming: trip, to: "TRIP")
        app.access.follow(trip, to: renamed)
        await app.comeToFront()
        #expect(app.libraries == ["*TRIP"])
        try app.throwOutAll(of: renamed)

        await app.restart()

        #expect(app.photos == ["a.png"])
    }
}
