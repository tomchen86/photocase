import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Folders that a person makes sets in the app: the menu, what the folder then looks like, and how that is saved.
@Suite @MainActor struct AppSetsTests {
    let folder: TestFolder
    let one = Place.folder("漫畫/第一話")
    let two = Place.folder("漫畫/第二話")

    init() throws {
        folder = try TestFolder(named: "書櫃")
    }

    // MARK: - The menu, and what a set looks like

    @Test func BROWSE_66_1_offersItOnlyOnAFolderWithPhotosOfItsOwn() async throws {
        try folder.image("海邊.png", width: 60)
        let app = try await TestApp.withComics(in: folder, tags: ["地點|京都"], photos: ["海邊.png": ["地點|京都"]])

        #expect(app.setLines(of: one) == ["設為套圖"])
        for place in [Place.folder("漫畫"), .allPhotos, .unfiled, .category("地點"), .tag("地點|京都"), .folder("不在")] {
            #expect(app.setLines(of: place) == [], "\(place)")
        }
    }

    @Test func BROWSE_66_1_showsWhatAnotherDeviceSaid() async throws {
        let app = try await TestApp.withComics(in: folder)
        try folder.mark(["漫畫/第一話"], at: at("09:00"), as: iPhone)
        #expect(app.saysSet(one) == false)

        await app.refresh()

        #expect(app.saysSet(one) == true && app.saysSet(two) == false)
        #expect(app.setLines(of: one) == ["取消套圖"])
    }

    @Test func BROWSE_66_1_saysNothingOfASetWhosePhotosAreHidden() async throws {
        let app = try TestApp()
        try folder.image("私人/1.png")
        try folder.image("私人/2.png", .blue)
        try folder.image("私人/公開/3.png", width: 60)
        try folder.makeLibrary(
            restricted: ["分級|限制級"], photos: ["私人/1.png": ["分級|限制級"], "私人/2.png": ["分級|限制級"]])
        try folder.mark(["私人"], at: at("09:00"))
        try await app.add(folder)
        let place = Place.folder("私人")
        #expect(app.row(place)?.help.contains("套圖") == true && app.row(place)?.symbol != "folder")
        #expect(app.setLines(of: place) == ["取消套圖"])
        let log = ScreenLog(app.model)

        app.model.perform(.hideRestricted)
        #expect(app.row(place)?.symbol == "folder" && app.setLines(of: place) == [])
        await app.model.finishWork()

        #expect(app.row(place)?.count == 1 && app.setLines(of: place) == [])
        let hidden = log.screens.filter { $0.count == 1 }
        #expect(!hidden.isEmpty && !hidden.contains { $0.names("套圖") })
        app.model.perform(.hideRestricted)
        await app.model.finishWork()
        #expect(app.row(place)?.symbol != "folder" && app.setLines(of: place) == ["取消套圖"])
    }

    // MARK: - Saving

    @Test(arguments: [true, false])
    func EDITING_25_1_keepsASetThatCannotBeSaved(isRefreshed: Bool) async throws {
        let app = try await TestApp.withComics(in: folder)
        try folder.setWritable("漫畫/第一話", false)
        defer { try? folder.setWritable("漫畫/第一話", true) }

        app.model.choose(.makeSet, on: one)
        #expect(try await app.wait { app.model.notice != nil })
        await app.model.finishWork()

        let text = "\(try #require(app.model.notice))"
        #expect(text.contains("還沒有存好") && text.contains("第一話"))
        #expect(app.saysSet(one) == true && app.setLines(of: one) == ["取消套圖"])
        if isRefreshed { await app.refresh() }
        #expect(app.saysSet(one) == true)
        #expect("\(String(describing: app.model.notice))".contains("還沒有存好"))
        #expect(folder.markedFolders == [])

        try folder.setWritable("漫畫/第一話", true)
        app.model.tryAgain()
        await app.model.finishWork()

        #expect(folder.markedFolders == ["漫畫/第一話"])
        #expect(app.model.notice == nil && app.saysSet(one) == true)
    }

    /// What the files say at the moment at which the app has quit, after which nothing runs any more.
    @MainActor private final class AtTheEnd {
        var sets: Set<String>?
        var lines: Int?
    }

    @Test(arguments: [true, false])
    func EDITING_25_1_savesASetBeforeTheAppQuits(canBeSaved: Bool) async throws {
        let app = try await TestApp.withComics(in: folder)
        if !canBeSaved { try folder.setWritable("漫畫/第一話", false) }
        defer { try? folder.setWritable("漫畫/第一話", true) }
        let lines = try folder.logLines(ofApp: app).count
        let (atTheEnd, folder) = (AtTheEnd(), folder)
        withObservationTracking {
            _ = app.model.quits
        } onChange: {
            MainActor.assumeIsolated {
                atTheEnd.sets = folder.markedFolders
                atTheEnd.lines = try? folder.logLines(ofApp: app).count
            }
        }

        app.model.choose(.makeSet, on: one)
        app.model.quit()

        #expect(try await app.wait(passing: .zero) { app.model.quits })
        #expect(app.model.question == nil)
        #expect(atTheEnd.sets == (canBeSaved ? ["漫畫/第一話"] : []))
        // It is in the log where the folder does not let it be written, so it was tried.
        #expect(atTheEnd.lines == lines + 1)
    }

    @Test func EDITING_25_1_saysThatAFolderIsGone() async throws {
        let app = try await TestApp.withComics(in: folder)
        try folder.move("漫畫/第一話", to: "漫畫/01")

        app.model.choose(.makeSet, on: one)
        #expect(try await app.wait { app.model.notice != nil })

        #expect("\(try #require(app.model.notice))".contains("第一話"))
        await app.refresh()
        #expect(app.saysSet(.folder("漫畫/01")) == false)
        #expect(folder.markedFolders == [] && !folder.contents.contains("漫畫/第一話/"))
    }
}
