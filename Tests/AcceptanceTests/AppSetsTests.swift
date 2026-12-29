import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Folders that a person makes sets in the app: the menu, what the folder then looks like, and how that is saved.
@Suite @MainActor struct AppSetsTests {
    let folder: TestFolder
    let one = Place.folder("漫畫/第一話")
    let two = Place.folder("漫畫/第二話")
    let comics = Place.folder("漫畫")

    init() throws {
        folder = try TestFolder(named: "書櫃")
    }

    // MARK: - The menu, and what a set looks like

    @Test func BROWSE_66_1_offersItOnlyOnAFolderWithPhotosOfItsOwn() async throws {
        try folder.image("海邊.png", width: 60)
        let app = try await TestApp.withComics(in: folder, tags: ["地點|京都"], photos: ["海邊.png": ["地點|京都"]])

        #expect(app.setLines(of: one) == ["設為套圖"])
        #expect(app.setLines(of: comics) == [makeSetsInside])
        for place in [Place.allPhotos, .unfiled, .category("地點"), .tag("地點|京都"), .folder("不在")] {
            #expect(app.setLines(of: place) == [], "\(place)")
        }
    }

    @Test func BROWSE_66_1_showsItOnACard() async throws {
        try folder.photo("旅行/a.png", taken: "2026:08:14 09:00:00")
        try folder.makeLibrary()
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        app.model.choose(.collections)
        func card() -> PlaceRow? { app.model.collections.first { $0.kind == .folders }?.rows.first }
        #expect(card()?.symbol == "folder" && card()?.hasMark == false)

        app.model.choose(.makeSet, on: .folder("旅行"))
        for moment in ["at once", "once it is saved"] {
            #expect(card()?.symbol == PlaceRow.symbolOfSet && card()?.hasMark == true, "\(moment)")
            #expect(card()?.help.contains("套圖") == true && card()?.cardText == "1", "\(moment)")
            await app.model.finishWork()
        }
        app.model.choose(.endSet, on: .folder("旅行"))
        #expect(card()?.symbol == "folder" && card()?.hasMark == false && card()?.help.contains("套圖") == false)
        await app.model.finishWork()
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
        #expect(app.setLines(of: place) == ["取消套圖", makeSetsInside])
        let log = ScreenLog(app.model)

        app.model.perform(.hideRestricted)
        #expect(app.row(place)?.symbol == "folder" && app.setLines(of: place) == [makeSetsInside])
        await app.model.finishWork()

        #expect(app.row(place)?.count == 1 && app.setLines(of: place) == [makeSetsInside])
        let hidden = log.screens.filter { $0.count == 1 }
        #expect(!hidden.isEmpty && !hidden.contains { $0.names("套圖") })
        app.model.perform(.hideRestricted)
        await app.model.finishWork()
        #expect(app.row(place)?.symbol != "folder" && app.setLines(of: place) == ["取消套圖", makeSetsInside])
    }

    // MARK: - All folders in a folder

    @Test func BROWSE_65_1_isOfferedWhereFoldersInsideHavePhotos() async throws {
        try folder.image("漫畫/封面.png", width: 60)
        try folder.image("漫畫/特典/海報/1.png", width: 50)
        let app = try await TestApp.withComics(in: folder, tags: ["地點|京都"], photos: ["漫畫/封面.png": ["地點|京都"]])

        #expect(app.setLines(of: comics) == ["設為套圖", makeSetsInside])
        #expect(app.setLines(of: .folder("漫畫/特典")) == [makeSetsInside])
        for place in [one, two, .folder("漫畫/特典/海報")] {
            #expect(app.setLines(of: place) == ["設為套圖"], "\(place)")
        }
        for place in [Place.allPhotos, .unfiled, .category("地點"), .tag("地點|京都")] {
            #expect(app.setLines(of: place) == [], "\(place)")
        }
    }

    @Test(arguments: [true, false])
    func BROWSE_65_1_leavesAHiddenFolderAsItIs(isSet: Bool) async throws {
        try folder.image("漫畫/私人/1.png", width: 60)
        try folder.image("漫畫/私人/2.png", .blue, width: 60)
        let app = try TestApp()
        try folder.image("漫畫/第一話/1.png")
        try folder.image("漫畫/第二話/1.png", .blue)
        try folder.makeLibrary(
            restricted: ["分級|限制級"], photos: ["漫畫/私人/1.png": ["分級|限制級"], "漫畫/私人/2.png": ["分級|限制級"]])
        if isSet { try folder.mark(["漫畫/私人"], at: at("09:00")) }
        try await app.add(folder)
        app.model.show(comics)
        app.model.perform(.hideRestricted)
        await app.model.finishWork()
        let log = ScreenLog(app.model)
        let hidden: Set = isSet ? ["漫畫/私人"] : []

        try app.choose(makeSetsInside, on: comics)
        #expect(app.setLines(of: comics) == [endSetsInside])
        await app.model.finishWork()
        #expect(app.setLines(of: comics) == [endSetsInside])
        #expect(folder.markedFolders == hidden.union(["漫畫/第一話", "漫畫/第二話"]))

        try app.choose(endSetsInside, on: comics)
        await app.model.finishWork()
        #expect(app.setLines(of: comics) == [makeSetsInside])
        #expect(folder.markedFolders == hidden)
        #expect(folder.mark(of: "漫畫/私人") == (isSet ? Mark(true, "漫畫/私人", at("09:00")) : nil))
        #expect(!log.screens.contains { $0.names("私人") })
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

    @Test func EDITING_25_1_savesASetBeforeTheAppQuits() async throws {
        let app = try await TestApp.withComics(in: folder)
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
        #expect(atTheEnd.sets == ["漫畫/第一話"])
        #expect(atTheEnd.lines == lines + 1)
    }

    /// One question, also where a photo's change is not saved either.
    @Test(arguments: [true, false], [true, false])
    func EDITING_25_1_asksBeforeTheAppQuitsWhereASetCannotBeSaved(hasPhoto: Bool, agrees: Bool) async throws {
        let app = try await TestApp.withComics(in: folder)
        try folder.setWritable("漫畫/第一話", false)
        defer { try? folder.setWritable("漫畫/第一話", true) }
        let lines = try folder.logLines(ofApp: app).count
        if hasPhoto {
            app.model.show(.allPhotos)
            try app.view("漫畫/第一話/1.png")
            app.model.rate(4)
        }
        app.model.choose(.makeSet, on: one)

        app.model.quit()

        #expect(try await app.wait(passing: .zero) { app.model.question != nil })
        let text = try #require(app.model.question?.text)
        #expect(text.contains("還沒有存好") && text.contains("1 個資料夾") && text.contains("1 張照片") == hasPhoto)
        #expect(!app.model.quits)
        // It is in the log, so it was tried.
        #expect(try folder.logLines(ofApp: app).dropFirst(lines).contains { !marks($0).isEmpty })
        app.model.answer(agree: agrees)
        #expect(try await app.wait(seconds: agrees ? 30 : 0.5, passing: .zero) { app.model.quits } == agrees)
        #expect(app.model.question == nil && app.row(one)?.symbol == PlaceRow.symbolOfSet)
    }

    @Test func EDITING_25_1_saysWhatIsLostWithALibrary() async throws {
        let app = try await TestApp.withComics(in: folder)
        try folder.setWritable("漫畫/第一話", false)
        defer { try? folder.setWritable("漫畫/第一話", true) }
        app.model.choose(.makeSet, on: one)

        app.model.remove(try app.entry("書櫃").id)

        #expect(try await app.wait { app.model.question != nil })
        let text = try #require(app.model.question?.text)
        #expect(text.contains("1 個資料夾") && text.contains("還沒有存好"))
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.model.libraries == [] && app.model.notice == nil)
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

    @Test(arguments: [1, 2, 3])
    func EDITING_25_1_savesTheOthersWhereSomeAreGone(count: Int) async throws {
        try folder.image("漫畫/第三話/1.png", width: 60)
        let app = try await TestApp.withComics(in: folder)
        let lines = try folder.logLines(ofApp: app).count
        let all = ["漫畫/第二話", "漫畫/第一話", "漫畫/第三話"]
        let (gone, others) = (all.prefix(count), Set(all.dropFirst(count)))
        for place in gone { try folder.move(place, to: place + " 舊") }

        try app.choose(makeSetsInside, on: comics)
        #expect(try await app.wait { app.model.notice != nil })
        await app.model.finishWork()

        let text = "\(try #require(app.model.notice))"
        #expect(text.contains(count == 1 ? "第二話" : "\(count) 個資料夾"))
        #expect(folder.markedFolders == others)
        let new = try folder.logLines(ofApp: app).dropFirst(lines).map { Set(marks($0).compactMap(\.new?.folder)) }
        #expect(new == (others.isEmpty ? [] : [others]))
        #expect(gone.allSatisfy { !folder.contents.contains($0 + "/") })
    }

    @Test(arguments: [true, false])
    func EDITING_25_1_keepsSetsOfWhichOneCannotBeSaved(isRefreshed: Bool) async throws {
        try folder.image("漫畫/第三話/1.png", width: 60)
        let app = try await TestApp.withComics(in: folder)
        let lines = try folder.logLines(ofApp: app).count
        let all: Set = ["漫畫/第一話", "漫畫/第二話", "漫畫/第三話"]
        try folder.setWritable("漫畫/第二話", false)
        defer { try? folder.setWritable("漫畫/第二話", true) }

        try app.choose(makeSetsInside, on: comics)
        #expect(try await app.wait { app.model.notice != nil })
        await app.model.finishWork()
        if isRefreshed { await app.refresh() }

        #expect("\(String(describing: app.model.notice))".contains("還沒有存好"))
        #expect(app.sets() == all && folder.mark(of: "漫畫/第二話") == nil)

        try folder.setWritable("漫畫/第二話", true)
        app.model.tryAgain()
        await app.model.finishWork()

        #expect(folder.markedFolders == all && app.sets() == all)
        #expect(app.model.notice == nil)
        #expect(try folder.logLines(ofApp: app).count == lines + 1)
    }
}
