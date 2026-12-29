import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The tabs of a narrow window, the page of `選集`, and the grid there.
@Suite @MainActor struct TabsTests {
    let folder: TestFolder
    let trips: Place = .folder("旅行")
    let kyoto: Place = .folder("旅行/京都")

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// Opens a library with a photo in no folder, one in a folder, and one in a folder in that.
    private func open(_ device: Surroundings.Device = .iPhone) async throws -> TestApp {
        try folder.image("a.png")
        try folder.image("旅行/京都/b.png", .blue)
        try folder.image("旅行/c.png", width: 100)
        try folder.makeLibrary()
        let app = try TestApp(device)
        try await app.add(folder)
        return app
    }

    // MARK: - From tab to tab

    /// An iPhone has them however it is held, also where a large one has the system's wide layout.
    @Test(arguments: [true, false]) func BROWSE_60_1_goesFromTabToTab(isUpright: Bool) async throws {
        #expect(AppTab.allCases.map(\.title) == ["圖庫", "選集", "搜尋"])
        let app = try await open()
        app.setNarrow(isUpright)
        #expect(app.model.tab == .library && app.model.places == [.allPhotos])

        app.model.choose(.collections)
        #expect(app.model.tab == .collections && app.model.places.isEmpty)
        #expect(app.photos.isEmpty && !app.model.state(of: .back).isEnabled)
        app.model.show(trips)
        app.model.enter(kyoto)
        #expect(app.model.tab == .collections && app.model.places == [trips, kyoto])
        #expect(app.photos == ["旅行/京都/b.png"])

        app.model.choose(.library)
        #expect(app.model.tab == .library && app.model.places == [.allPhotos])
        #expect(app.photos.count == 3 && !app.model.state(of: .back).isEnabled)

        app.model.choose(.collections)
        #expect(app.model.places == [trips, kyoto] && app.photos == ["旅行/京都/b.png"])
        for places in [[trips], []] {
            #expect(app.model.state(of: .back).isEnabled)
            app.model.perform(.back)
            #expect(app.model.tab == .collections && app.model.places == places)
        }
        #expect(!app.model.state(of: .back).isEnabled)
    }

    @Test func BROWSE_60_1_goesBackToWhereATabBegins() async throws {
        let app = try await open()
        app.model.show(trips)
        app.model.enter(kyoto)
        var top = app.model.topRequest

        app.model.choose(.collections)
        #expect(app.model.tab == .collections && app.model.places.isEmpty)
        #expect(app.model.topRequest == top)
        app.model.choose(.collections)
        #expect(app.model.places.isEmpty && app.model.topRequest != top)

        app.model.choose(.library)
        app.model.showInFolder("旅行/c.png")
        #expect(app.model.tab == .library && app.model.places == [.allPhotos, trips])
        top = app.model.topRequest
        app.model.choose(.library)
        #expect(app.model.places == [.allPhotos] && app.model.topRequest == top)
        app.model.choose(.library)
        #expect(app.model.places == [.allPhotos] && app.model.topRequest != top)
    }

    @Test func BROWSE_60_1_showsAPlaceThatACommandChooses() async throws {
        let app = try await open()

        app.model.perform(.showUnfiled)
        #expect(app.model.tab == .collections && app.model.places == [.unfiled])
        #expect(app.photos == ["a.png"])
        app.model.perform(.back)
        #expect(app.model.tab == .collections && app.model.places.isEmpty)

        app.model.perform(.showUntagged)
        app.model.perform(.showAllPhotos)
        #expect(app.model.tab == .library && app.model.places == [.allPhotos])
        #expect(app.photos.count == 3)
    }

    @Test func BROWSE_60_1_beginsWithThePhotosOfEachLibrary() async throws {
        let app = try await open()
        let other = try TestFolder(named: "家裡")
        try other.image("旅行/d.png")
        try other.makeLibrary()
        app.model.show(trips)

        try await app.add(other)

        #expect(app.model.tab == .library && app.photos == ["旅行/d.png"])
        app.model.choose(.collections)
        #expect(app.model.places.isEmpty)
        app.model.show(trips)
        let cards = app.cards(.folders)
        #expect(cards == ["旅行 1 : 旅行/d.png"])

        app.model.open(try app.entry("旅遊").id)
        #expect(app.model.tab == .library && app.cards(.folders) != cards, "before anything of it is there")
        await app.model.finishWork()
        #expect(app.model.tab == .library && app.photos.count == 3)
        app.model.choose(.collections)
        #expect(app.model.places.isEmpty && app.cards(.folders).count == 1 && app.cards(.folders) != cards)
    }

    /// Also where that tab was not on the screen when it went.
    @Test func BROWSE_11_1_goesBackToNoPlaceOfAnotherTabThatIsGone() async throws {
        let app = try await open()
        app.model.show(trips)
        app.model.enter(kyoto)
        app.model.choose(.library)

        try folder.move("旅行/京都/b.png", to: "b.png")
        await app.refresh()

        app.model.choose(.collections)
        #expect(app.model.places == [trips] && app.photos == ["旅行/c.png"])
    }

    // MARK: - Another width

    @Test func BROWSE_60_1_keepsThePlaceAndThePhotoInAnotherWidth() async throws {
        let app = try await open(.iPad)
        #expect(app.model.tab == nil && app.model.collections.isEmpty)
        app.model.show(trips)
        app.model.enter(kyoto)
        try app.view("旅行/京都/b.png")

        for isNarrow in [true, false, true] {
            app.setNarrow(isNarrow)
            #expect(app.model.tab == (isNarrow ? .collections : nil))
            #expect(app.model.places == [trips, kyoto])
            #expect(app.viewed == "旅行/京都/b.png")
        }
        app.model.perform(.back)
        #expect(app.viewed == nil && app.model.places == [trips, kyoto])
        app.model.perform(.back)
        app.model.perform(.back)
        #expect(app.model.tab == .collections && app.model.places.isEmpty)

        app.setNarrow(false)
        #expect(app.model.tab == nil && app.model.places == [.allPhotos] && app.photos.count == 3)
        app.setNarrow(true)
        #expect(app.model.tab == .library && app.model.places == [.allPhotos] && app.photos.count == 3)
    }

    /// The grid of the other width stands where a person stopped, and goes to no photo that they closed before.
    @Test func BROWSE_60_1_bringsNoClosedPhotoInAnotherWidth() async throws {
        let app = try await open(.iPad)
        try app.view("旅行/c.png")
        app.setNarrow(true)
        #expect(app.model.inView?.photo == "旅行/c.png")
        app.model.perform(.back)
        #expect(app.viewed == nil && app.model.inView?.photo == "旅行/c.png")

        app.setNarrow(false)
        #expect(app.model.inView == nil)
    }

    /// The window gets narrow while another device could have restricted anything that is not read yet.
    @Test func BROWSE_60_1_hasAllPhotosAfterNothingCouldBeShown() async throws {
        let restricted: TagPath = "分級|限制級"
        for photo in ["a.png", "旅行/c.png"] { try folder.image(photo) }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        let app = try TestApp(.iPad)
        try await app.add(folder)
        app.model.show(trips)
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        try folder.setReadable(folder.logFile(iPhone), false)
        app.drive.setNotDownloaded([folder.logFile(iPhone)])
        await app.refresh()
        await app.perform(.hideRestricted)
        try #require(app.photos.isEmpty)

        app.setNarrow(true)
        #expect(app.model.tab == .collections)
        app.model.choose(.library)
        await app.perform(.hideRestricted)

        #expect(app.model.tab == .library && app.model.places == [.allPhotos] && app.photos.count == 2)
        try folder.setReadable(folder.logFile(iPhone), true)
    }

    @Test func BROWSE_60_1_hasNoTabsOnAMac() async throws {
        let app = try await open(.mac)
        app.setNarrow(true)
        #expect(app.model.tab == nil && app.model.collections.isEmpty)
        app.model.choose(.collections)
        #expect(app.model.tab == nil && app.photos.count == 3)
    }

    // MARK: - What `選集` has

    @Test func BROWSE_61_1_hasACardForEachPlace() async throws {
        try folder.photo("a.png", taken: "2026:08:14 09:00:00")
        try folder.photo("旅行/b.png", taken: "2025:08:14 09:00:00", .blue)
        try folder.photo("旅行/夜/c.png", taken: "2024:08:14 09:00:00")
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|關西|大阪", "待整理"], pins: ["地點", "地點|京都"],
            photos: ["旅行/b.png": ["地點|京都"], "旅行/夜/c.png": ["地點|關西|大阪"]])
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        app.model.choose(.collections)

        #expect(app.model.collections.map(\.kind) == [.pins, .folders, .tags, .organizing])
        #expect(app.model.collections.map(\.title) == ["已釘選", "資料夾", "所有標籤", "整理"])
        #expect(app.model.collections.map(\.place) == [nil, nil, .allTags, nil])
        #expect(app.cards(.pins) == ["地點 2 個標籤 : 旅行/b.png", "京都 1 : 旅行/b.png"])
        #expect(app.cards(.folders) == ["旅行 2 : 旅行/b.png"])
        #expect(app.cards(.tags) == ["地點 2 個標籤 : 旅行/b.png", "待整理 0"])
        #expect(app.cards(.organizing) == ["未歸檔 1 : a.png", "沒有標籤 1 : a.png"])
        let cards = app.model.collections.flatMap(\.rows)
        #expect(cards.allSatisfy { !$0.symbol.isEmpty && !$0.help.isEmpty })

        // Each card leads to its photos.
        for (card, photos) in zip(cards, [2, 1, 2, 2, 0, 1, 1]) {
            app.model.show(card.place)
            #expect(app.model.tab == .collections && app.model.places == [card.place], "\(card.title)")
            #expect(app.photos.count == photos && app.model.grid.title == card.title, "\(card.title)")
        }
    }

    /// All Tags is where the first tag is made, so its section is always there.
    @Test func BROWSE_61_1_leavesOutASectionWithoutCards() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        let app = try TestApp(.iPhone)
        try await app.add(folder)

        #expect(app.model.collections.map(\.kind) == [.tags, .organizing])
        #expect(app.cards(.tags).isEmpty && app.cards(.organizing) == ["未歸檔 1 : a.png", "沒有標籤 1 : a.png"])
    }

    @Test func BROWSE_61_1_foldsASection() async throws {
        let app = try await open(.iPad)
        app.setNarrow(true)
        #expect(app.model.collections.map(\.kind) == [.folders, .tags, .organizing])
        #expect(app.model.collections.allSatisfy { !$0.isFolded })

        app.model.fold(.folders, true)
        app.model.fold(.organizing, true)
        #expect(app.model.collections.filter(\.isFolded).map(\.kind) == [.folders, .organizing])
        app.setNarrow(false)
        #expect(app.model.sidebar.filter(\.isFolded).map(\.kind) == [.folders])

        await app.restart()
        app.setNarrow(true)
        #expect(app.model.collections.filter(\.isFolded).map(\.kind) == [.folders, .organizing])
    }

    // MARK: - Hidden photos

    @Test func BROWSE_61_1_hasNoCardOfWhatIsHidden() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.photo("旅行/b.png", taken: "2026:08:14 09:00:00")
        try folder.photo("旅行/d.png", taken: "2025:08:14 09:00:00", .blue)
        try folder.photo("秘密/c.png", taken: "2024:08:14 09:00:00")
        try folder.makeLibrary(
            tags: [restricted, "分級|全年齡"], restricted: [restricted], pins: [restricted],
            photos: ["旅行/b.png": [restricted], "秘密/c.png": [restricted]])
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        #expect(app.cards(.pins) == ["限制級 2 : 旅行/b.png"])
        #expect(app.cards(.folders) == ["旅行 2 : 旅行/b.png", "秘密 1 : 秘密/c.png"])
        #expect(app.cards(.tags) == ["分級 2 個標籤 : 旅行/b.png"])

        // At once, also while the library is refreshed.
        app.model.perform(.refresh)
        app.model.perform(.hideRestricted)
        for moment in ["at once", "after the refresh"] {
            #expect(app.model.collections.map(\.kind) == [.folders, .tags, .organizing], "\(moment)")
            #expect(app.cards(.folders) == ["旅行 1 : 旅行/d.png"], "\(moment)")
            #expect(app.cards(.tags) == ["分級 1 個標籤"], "\(moment)")
            #expect(app.cards(.organizing) == ["沒有標籤 1 : 旅行/d.png"], "\(moment)")
            await app.model.finishWork()
        }
    }

    @Test func BROWSE_61_1_showsAHiddenPhotoOnNoCardAtAnyMoment() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.photo("旅行/d.png", taken: "2025:08:14 09:00:00", .blue)
        let size = try folder.image(
            "旅行/e.png", stating: Stated(original: "2027:08:14 09:00:00"), bytes: 3000, modified: at("07:00"))
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.cards(.folders) == ["旅行 2 : 旅行/e.png"])
        try folder.writeTagFile(
            in: "旅行", [written("e.png", size: size, changed: at("09:00"), ["tags": [restricted.text]])])

        app.startAgain()
        app.model.choose(.collections)
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(app.cards(.folders) == ["旅行 1 : 旅行/d.png"])
        #expect(!log.screens.contains { $0.names("e.png") })
        let counts = log.screens.flatMap(\.collections).filter { $0.kind == .folders }.flatMap(\.rows).map(\.cardText)
        #expect(!counts.isEmpty && counts.allSatisfy { $0 == "1" })
    }

    // MARK: - The grid

    @Test func BROWSE_62_1_isOneRunWithTheDateUnderTheTitle() async throws {
        let second: PhotoPath = "旅行/京都/b.png"
        try folder.photo("旅行/京都/a.png", taken: "2026:08:14 09:00:00")
        try folder.photo(second.path, taken: "2025:08:02 09:00:00", .blue)
        try folder.photo("旅行/京都/夜/c.png", taken: "2025:08:01 09:00:00")
        try folder.makeLibrary()
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        app.model.show(kyoto)
        #expect(app.model.grid.title == "京都" && app.model.grid.inside.map(\.title) == ["夜"])

        let dates = ["2025年", "2025年", "2025年8月", "2025年8月", "2025年8月2日"]
        for (size, date) in dates.enumerated() {
            app.setSize(size)
            #expect(app.labels == [nil], "at size \(size)")
            #expect(app.photos == ["旅行/京都/a.png", second.path, "旅行/京都/夜/c.png"], "at size \(size)")
            #expect(app.model.grid.subtitle(at: "旅行/京都/a.png", isScrolled: false) == "3 張 · 旅行")
            #expect(app.model.grid.subtitle(at: nil, isScrolled: true) == "3 張 · 旅行")
            #expect(app.model.grid.subtitle(at: second, isScrolled: true) == "\(date) · 旅行", "at size \(size)")
        }
        app.model.sort(by: .filename)
        await app.model.finishWork()
        #expect(app.labels == [nil] && app.photos.count == 3)
        #expect(app.model.grid.subtitle(at: second, isScrolled: true) == "3 張 · 旅行")
    }

    @Test func BROWSE_62_1_namesAllPhotosAndUntaggedAsInApplePhotos() async throws {
        let app = try await open(.iPad)
        #expect(app.model.grid.title == "全部照片" && app.labels != [nil])

        app.setNarrow(true)
        #expect(app.model.grid.title == "圖庫" && app.labels == [nil])
        #expect(app.model.grid.subtitle(at: "a.png", isScrolled: false) == "3 張")
        app.model.show(.untagged)
        #expect(app.model.grid.title == "沒有標籤")

        app.setNarrow(false)
        #expect(app.model.grid.title == "未標籤" && app.labels != [nil])
    }
}
