import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// An open photo that goes, and restricted ones, of which nothing shows at any moment.
@Suite @MainActor struct ViewerHidesPhotosTests {
    let app: TestApp
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    private func open() async throws {
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
    }

    private func openThree(hiding: Bool = false, _ photos: [PhotoPath: [TagPath]] = [:]) async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: photos)
        try await open()
        if hiding { await app.perform(.hideRestricted) }
    }

    // MARK: - A photo that goes

    @Test(arguments: [true, false])
    func VIEWER_4_1_goesOnWhereThePhotoIsGone(isRenamed: Bool) async throws {
        try await openThree()
        try app.view("b.png")
        if isRenamed { try folder.move("b.png", to: "d.png") } else { try folder.remove("b.png") }

        await app.refresh()

        #expect(app.viewed == "c.png")
        #expect(app.model.notice?.text.contains("已經不在原來的地方") == true)
        #expect(app.model.notice?.offersToTryAgain == false)
        app.model.perform(.previous)
        #expect(app.viewed == "a.png")
        #expect(app.model.notice == nil)
    }

    @Test(arguments: [("b.png", "c.png"), ("c.png", "b.png")])
    func VIEWER_4_1_goesOnWhereThePhotoIsRestrictedElsewhere(photo: PhotoPath, next: String) async throws {
        try await openThree(hiding: true)
        try app.view(photo)
        try folder.library(as: iPhone).set(photo, at: at("09:00")) { $0.tags = [restricted] }

        await app.refresh()

        #expect(app.viewed == next)
        #expect(app.model.notice?.text == "「隱藏私密照片」是打開的，所以不再顯示剛才那張照片。")
        #expect(!Screen(app.model).names(photo.path))
    }

    @Test func VIEWER_4_1_goesBackToTheGridWhereNoPhotoIsLeft() async throws {
        try await openThree(hiding: true, ["a.png": [restricted], "c.png": [restricted]])
        #expect(app.photos == ["b.png"])
        try app.view("b.png")
        try folder.library(as: iPhone).set("b.png", at: at("09:00")) { $0.tags = [restricted] }

        await app.refresh()

        #expect(app.viewed == nil)
        #expect(app.photos == [])
        #expect(app.model.notice?.text.contains("隱藏私密照片") == true)
        app.model.show(.unfiled)
        #expect(app.model.notice == nil)
    }

    @Test func VIEWER_4_1_goesOnAtOnceWhenTheSwitchIsTurnedOn() async throws {
        try await openThree(["b.png": [restricted]])
        try app.view("b.png")

        app.model.perform(.hideRestricted)

        #expect(app.viewed == "c.png")
        #expect(app.model.notice?.text.contains("隱藏私密照片") == true)
        #expect(app.model.viewedPhotos == ["a.png", "c.png"])
        app.model.perform(.previous)
        #expect(app.viewed == "a.png")
        #expect(app.model.notice == nil)
        await app.model.finishWork()
    }

    enum Ending: CaseIterable { case closes, turnsTheSwitchOff }

    @Test(arguments: Ending.allCases)
    func VIEWER_4_1_takesTheTextAwayWithItsReason(ending: Ending) async throws {
        try await openThree(["b.png": [restricted]])
        try app.view("b.png")
        app.model.perform(.hideRestricted)
        #expect(app.model.notice != nil)

        switch ending {
        case .closes: app.model.perform(.back)
        case .turnsTheSwitchOff: app.model.perform(.hideRestricted)
        }

        #expect(app.model.notice == nil)
        await app.model.finishWork()
    }

    @Test(arguments: [true, false])
    func VIEWER_4_1_closesThePhotoOfALibraryThatIsGoneWhileHiding(isHiding: Bool) async throws {
        try await openThree(hiding: isHiding)
        try app.view("b.png")
        try folder.move("_photocase", to: "weg")

        await app.refresh()

        #expect(app.viewed == (isHiding ? nil : "b.png"))
        #expect(!isHiding || !Screen(app.model).names("b.png"))
    }

    // MARK: - At no moment

    /// - Parameter pressesBefore: How often → was pressed before the switch was turned on.
    @Test(arguments: [0, 5])
    func VIEWER_5_1_showsNoRestrictedPhotoWhileGoingOnQuickly(pressesBefore: Int) async throws {
        let names = (0..<20).map { String(format: "p%02d.png", $0) }
        let hidden = names.enumerated().filter { $0.offset % 3 == 0 }.map(\.element)
        for name in names { try folder.image(name) }
        try folder.makeLibrary(
            tags: [restricted], restricted: [restricted],
            photos: Dictionary(uniqueKeysWithValues: hidden.map { (PhotoPath($0), [restricted]) }))
        try await open()
        if pressesBefore == 0 { app.model.perform(.hideRestricted) }
        try app.view(pressesBefore == 0 ? "p01.png" : "p00.png")
        for _ in 0..<pressesBefore { app.model.perform(.next) }
        if pressesBefore > 0 { app.model.perform(.hideRestricted) }

        let log = ScreenLog(app.model)
        var screens = [Screen(app.model)]
        for _ in 0..<30 {
            app.model.perform(.next)
            screens.append(Screen(app.model))
        }
        await app.model.finishWork()

        #expect(app.viewed == "p19.png")
        #expect(app.model.viewedPhotos.count == 13)
        for screen in screens + log.screens {
            #expect(!hidden.contains(where: screen.names))
        }
    }

    private func isDrawn(_ photo: String, in screens: [Screen]) -> Bool {
        screens.flatMap(\.drawings).contains {
            if case .picture(let file) = $0.kind { file.lastPathComponent == photo } else { false }
        }
    }

    private func isRead(_ photo: PhotoPath) -> Bool {
        if case .downloading(let text) = app.model.drawing(of: photo)?.kind { text.contains("正在讀取") } else { false }
    }

    /// Another program downloaded it, and no device has read it.
    @Test func VIEWER_5_1_showsNoPhotoThatNobodyHasRead() async throws {
        try folder.image("a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.image("c.png")
        try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
        app.drive.setNotDownloaded(["b.jpg"])
        try await open()
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png", "b.jpg", "c.png"])
        app.drive.bring("b.jpg")
        let log = ScreenLog(app.model)

        try app.view("a.png")
        _ = try await app.drawing()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isDrawn("b.jpg", in: [Screen(app.model)]))
        app.model.perform(.next)

        #expect(try await app.wait { app.viewed == "c.png" })
        #expect(app.model.notice?.text.contains("隱藏私密照片") == true)
        #expect(!isDrawn("b.jpg", in: log.screens))
        #expect(app.downloads.asked == [])
    }

    /// The list has the tags of the photo that was there.
    /// - Parameter opened: The photo itself, or the one beside it.
    @Test(arguments: ["a.png", "c.png"] as [PhotoPath])
    func VIEWER_5_1_drawsNoOtherFileInThePlaceOfAPhoto(opened: PhotoPath) async throws {
        try folder.image("a.png")
        try folder.image("b.png", .blue, bytes: 9000)
        try folder.image("c.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["b.png": [restricted]])
        try await open()
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png", "c.png"])
        try folder.remove("a.png")
        try folder.move("b.png", to: "a.png")
        let log = ScreenLog(app.model)

        try app.view(opened)

        if opened == "a.png" {
            #expect(try await app.wait { isRead("a.png") || app.viewed == "c.png" })
            #expect(try await app.wait { app.viewed == "c.png" })
        } else {
            #expect(app.model.viewer?.previous == "a.png")
            guard case .picture = try await app.drawing().kind else {
                Issue.record("the open photo is not drawn")
                return
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        await app.model.finishWork()
        #expect(!isDrawn("a.png", in: log.screens))
    }

    /// The app looked at the file when the photo was open before.
    @Test func VIEWER_5_1_drawsNoOtherFileInThePlaceOfAPhotoSeenBefore() async throws {
        for name in ["a.png", "c.png", "d.png"] { try folder.image(name) }
        try folder.image("b.png", .blue, bytes: 9000)
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["b.png": [restricted]])
        try await open()
        await app.perform(.hideRestricted)
        try app.view("a.png")
        try #require(try await app.wait { isDrawn("a.png", in: [Screen(app.model)]) })
        app.model.perform(.next)
        app.model.perform(.next)
        _ = try await app.drawing()
        try folder.remove("a.png")
        try folder.move("b.png", to: "a.png")
        let log = ScreenLog(app.model)

        app.model.perform(.previous)
        #expect(!isDrawn("a.png", in: [Screen(app.model)]))
        app.model.perform(.previous)
        #expect(!isDrawn("a.png", in: [Screen(app.model)]))

        #expect(try await app.wait { app.viewed == "c.png" })
        await app.model.finishWork()
        #expect(!isDrawn("a.png", in: log.screens))
    }

    /// A refresh cannot find out what it carries, however often it runs.
    @Test func VIEWER_5_1_saysThatAPhotoCannotBeRead() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        let file = folder.url.appendingPathComponent("b.png").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file) }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await open()
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png", "b.png"])
        let log = ScreenLog(app.model)

        try app.view("b.png")

        func problem() -> PhotoDrawing.Problem? {
            if case .problem(let problem) = app.model.drawing(of: "b.png")?.kind { problem } else { nil }
        }
        #expect(try await app.wait { problem()?.text.contains("現在讀不到") == true })
        #expect(problem()?.help == .refresh)
        #expect(!isDrawn("b.png", in: log.screens))
    }

    // MARK: - What the system keeps of the screen

    @Test(arguments: [Surroundings.Device.iPhone, .iPad, .mac], [true, false])
    func BROWSE_40_1_coversTheWindowWhileTheAppIsAway(device: Surroundings.Device, restricts: Bool) async throws {
        let app = try TestApp(device)
        try folder.image("a.png")
        try folder.makeLibrary(tags: [restricted], restricted: restricts ? [restricted] : [])
        try await app.add(folder)
        #expect(!app.model.isCovered)

        app.model.leaveFront()
        #expect(app.model.isCovered == (restricts && device != .mac))
        await app.comeToFront()
        #expect(!app.model.isCovered)

        try app.view("a.png")
        app.model.leaveFront()
        #expect(app.model.isCovered == (restricts && device != .mac))
        await app.comeToFront()
        #expect(app.viewed == "a.png")
    }
}
