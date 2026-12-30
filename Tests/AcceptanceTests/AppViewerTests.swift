import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// One open photo: opening it, going on, zooming, the details, and going back.
@Suite @MainActor struct AppViewerTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// The app with the library, its photos by filename.
    private func open(_ device: Surroundings.Device = .iPad) async throws -> TestApp {
        let app = try TestApp(device)
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        return app
    }

    private func makePhotos(_ names: String...) throws {
        for name in names { try folder.image(name) }
        try folder.makeLibrary()
    }

    // MARK: - Opening and closing

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func VIEWER_1_1_opensAPhotoAlone(device: Surroundings.Device) async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(device)

        let viewer = try app.view("b.png")

        #expect(viewer.details == nil)
        _ = try app.details()
        app.model.perform(.back)
        #expect(try app.view("b.png").details == nil)
        #expect(!viewer.isAlone)
        #expect(!viewer.isFullScreen)
        #expect(app.model.places == [.allPhotos])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func VIEWER_1_1_opensTheSelectedPhotoWithAKey(device: Surroundings.Device) async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(device)
        #expect(!app.model.press(.space))
        #expect(app.viewed == nil)

        app.model.moveSelection(.right)
        app.model.moveSelection(.right)
        #expect(app.model.press(.space))
        #expect(app.viewed == "b.png")

        app.model.perform(.back)
        #expect(app.viewed == nil)
        app.model.perform(.openPhoto)
        #expect(app.viewed == "b.png")
    }

    @Test func VIEWER_1_1_opensAPhotoWithATap() async throws {
        try makePhotos("a.png", "b.png")
        let pad = try await open(.iPad)
        pad.model.press("b.png")
        #expect(pad.viewed == "b.png")

        let phone = try await open(.iPhone)
        phone.setSize(0)
        phone.model.press("b.png")
        #expect(phone.viewed == nil)
        phone.setSize(2)
        phone.model.press("b.png")
        #expect(phone.viewed == "b.png")

        let mac = try await open(.mac)
        mac.model.press("b.png")
        #expect(mac.viewed == nil)
    }

    enum WayBack: CaseIterable { case command, up, space, escape }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone], WayBack.allCases)
    func VIEWER_2_2_goesBackToThePhotoThatWasOpenLast(device: Surroundings.Device, way: WayBack) async throws {
        // An iPhone has the button alone.
        guard device != .iPhone || way == .command else { return }
        try makePhotos("旅行/a.png", "旅行/b.png", "旅行/c.png")
        let app = try await open(device)
        app.model.enter(.folder("旅行"))
        try app.view("旅行/a.png")
        app.model.perform(.next)
        #expect(app.viewed == "旅行/b.png")
        // A drag down shows the grid behind it.
        #expect(app.model.inView?.photo == "旅行/b.png")

        switch way {
        case .command: app.model.perform(.back)
        case .up: #expect(app.model.press(.up))
        case .space: #expect(app.model.press(.space))
        case .escape: #expect(app.model.press(.escape))
        }

        #expect(app.viewed == nil)
        #expect(app.model.places == [.allPhotos, .folder("旅行")])
        #expect(app.model.inView?.photo == "旅行/b.png")
        #expect(app.model.selected == (device == .mac ? "旅行/b.png" : nil))
        app.model.perform(.back)
        #expect(app.model.places == [.allPhotos])
    }

    @Test func VIEWER_2_2_selectsOnAnIPadWhereAPhotoWasSelected() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(.iPad)
        app.model.moveSelection(.right)
        app.model.press(.space)
        app.model.perform(.next)
        #expect(app.viewed == "b.png")

        app.model.press(.space)

        #expect(app.model.selected == "b.png")
    }

    @Test(arguments: [("b.png", "c.png"), ("c.png", "b.png")])
    func VIEWER_2_2_goesToTheNearestOneWhereThePlaceHasLostThePhoto(photo: PhotoPath, nearest: PhotoPath) async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try folder.makeLibrary(photos: ["a.png": ["海邊"], "b.png": ["海邊"], "c.png": ["海邊"]])
        let app = try await open()
        app.model.show(.tag("海邊"))
        try app.view(photo)
        try folder.library(as: iPhone).set(photo, at: at("09:00")) { $0.tags = [] }
        await app.refresh()
        #expect(app.viewed == photo.path)

        app.model.perform(.back)

        #expect(app.photos.count == 2 && !app.photos.contains(photo.path))
        #expect(app.model.inView?.photo == nearest)
    }

    @Test func VIEWER_2_2_goesToTheNearestOneOfTheResult() async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        let title = RecordValues(title: "海邊")
        try folder.makeLibrary(records: ["a.png": title, "b.png": title, "c.png": title])
        let app = try await open()
        await app.search("海邊")
        try app.view("b.png")
        try folder.library(as: iPhone).set("b.png", at: at("09:00")) { $0.title = "" }
        await app.refresh()
        #expect(app.viewed == "b.png")

        app.model.perform(.back)

        #expect(app.photos == ["a.png", "c.png"])
        #expect(app.model.inView?.photo == "c.png")
        #expect(app.model.searchText == "海邊")
    }

    @Test func VIEWER_2_2_leavesFullScreenFirst() async throws {
        try makePhotos("a.png")
        let app = try await open(.mac)
        try app.view("a.png")
        app.model.setFullScreen(true)
        #expect(app.model.viewer?.isFullScreen == true)

        app.model.press(.escape)
        #expect(app.viewed == "a.png")
        #expect(app.model.viewer?.isFullScreen == false)

        app.model.press(.escape)
        #expect(app.viewed == nil)
    }

    @Test func VIEWER_2_2_staysInFullScreenWhereThePhotoWasOpenedThere() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(.mac)
        app.model.setFullScreen(true)
        try app.view("a.png")
        app.model.perform(.next)
        #expect(app.viewed == "b.png")

        app.model.press(.escape)
        #expect(app.viewed == nil)
        #expect(app.model.selected == "b.png")

        try app.view("b.png")
        #expect(app.model.viewer?.isFullScreen == true)
        app.model.setFullScreen(false)
        app.model.setFullScreen(true)
        app.model.press(.escape)
        #expect(app.viewed == "b.png")
        #expect(app.model.viewer?.isFullScreen == false)
    }

    // MARK: - Going on

    @Test func VIEWER_3_1_goesFromEndToEnd() async throws {
        try makePhotos("旅行/a.png", "旅行/b.png", "旅行/c.png", "z.png")
        let app = try await open()
        app.model.show(.folder("旅行"))
        try app.view("旅行/b.png")
        #expect(app.model.viewedPhotos == ["旅行/a.png", "旅行/b.png", "旅行/c.png"])

        let forth = (0..<3).map { _ in go(.next, in: app) }
        let back = (0..<5).map { _ in go(.previous, in: app) }

        #expect(forth == ["旅行/c.png", "旅行/c.png", "旅行/c.png"])
        #expect(back == ["旅行/b.png", "旅行/a.png", "旅行/a.png", "旅行/a.png", "旅行/a.png"])
        #expect(try app.viewer().previous == nil)
        #expect(try app.viewer().next == "旅行/b.png")
    }

    /// The result, and not the whole place (FILTERBAR-1.2).
    @Test func VIEWER_3_1_goesThroughTheResult() async throws {
        try makePhotos("a.png", "海邊1.png", "山.png", "海邊2.png")
        let app = try await open()
        await app.search("海邊")
        _ = try app.view("海邊1.png")
        #expect(app.model.viewedPhotos == ["海邊1.png", "海邊2.png"])
        #expect(go(.next, in: app) == "海邊2.png")
        #expect(go(.next, in: app) == "海邊2.png")
        #expect(go(.previous, in: app) == "海邊1.png")
        #expect(go(.previous, in: app) == "海邊1.png")
    }

    private func go(_ command: Command, in app: TestApp) -> String? {
        app.model.perform(command)
        return app.viewed
    }

    @Test func VIEWER_3_1_keepsTheOrderWhenAPhotoArrives() async throws {
        try makePhotos("a.png", "c.png")
        let app = try await open()
        try app.view("a.png")
        try folder.image("b.png", .blue)
        await app.refresh()

        app.model.perform(.next)

        #expect(app.viewed == "c.png")
        app.model.perform(.back)
        #expect(app.photos == ["a.png", "b.png", "c.png"])
    }

    // MARK: - Zooming

    @Test func VIEWER_6_1_zoomsOnAnIPhone() async throws {
        try makePhotos("a.png")
        let app = try await open(.iPhone)
        try app.view("a.png")
        let rows: [(width: Double, height: Double, fits: Double, times: Double)] = [
            (3000, 4000, 0.134, 2), (3000, 3000, 0.134, 2.174), (4000, 3000, 0.1005, 2.899),
            (1000, 5000, 0.1748, 2.3), (240, 160, 1, 2),
        ]
        for row in rows {
            app.model.fit(
                "a.png", picture: CGSize(width: row.width, height: row.height), window: CGSize(width: 402, height: 874),
                screenScale: 3)
            let first = try #require(app.model.zoom)
            #expect(abs(first.scale - row.fits) < 0.0005 && first.scale == first.fitting, "\(row)")

            app.model.doubleTap()
            let second = try #require(app.model.zoom)
            #expect(abs(second.scale / first.scale - row.times) < 0.005, "\(row): \(second.scale / first.scale)")
            #expect(second.isZoomed)

            app.model.doubleTap()
            #expect(app.model.zoom == first, "\(row)")
        }
    }

    @Test func VIEWER_6_1_zoomsWithKeys() async throws {
        try makePhotos("a.png")
        let app = try await open(.mac)
        try app.view("a.png")
        app.model.fit(
            "a.png", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)
        #expect(app.model.zoom?.scale == 0.25)
        let size = app.model.layout.size

        let steps: [(Command, Double)] = [
            (.actualSize, 0.5), (.actualSize, 0.25), (.larger, 0.375), (.smaller, 0.25), (.smaller, 0.25),
        ]
        for (command, scale) in steps {
            app.model.perform(command)
            #expect(try abs(#require(app.model.zoom?.scale) - scale) < 0.0001, "\(command)")
        }
        for _ in 0..<10 { app.model.perform(.larger) }
        #expect(app.model.zoom?.scale == 2)
        #expect(app.model.layout.size == size)
    }

    /// Two fingers can go past both ends, and it glides back once they are lifted.
    @Test(arguments: [(0.1, 0.25), (0.7, 0.7), (3.5, 2)])
    func VIEWER_6_1_endsAPinchWithinTheLimits(fingers: Double, end: Double) async throws {
        try makePhotos("a.png")
        let app = try await open()
        try app.view("a.png")
        app.model.fit(
            "a.png", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)

        app.model.zoom(to: fingers)
        app.model.endZoom()

        #expect(app.model.zoom?.scale == end)
    }

    @Test func VIEWER_3_1_leavesThePhotoAsItIsWhenARefreshEnds() async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.makeLibrary()
        let app = try await open()
        try app.view("a.mov")
        _ = try await app.drawing()
        app.model.fit(
            "a.mov", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)
        app.model.tap()
        app.model.zoom(to: 1)
        app.model.endZoom()
        app.model.setPlaying(false)
        let before = (try app.viewer(), app.model.zoom)
        try folder.image("c.png")

        await app.refresh()

        #expect(try app.viewer() == before.0)
        #expect(app.model.zoom == before.1 && before.1?.isZoomed == true)
    }

    @Test func VIEWER_6_1_beginsEachPhotoAtTheScaleThatFits() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open()
        try app.view("a.png")
        func fit(_ photo: PhotoPath, _ width: Double) {
            app.model.fit(
                photo, picture: CGSize(width: 4000, height: 3000), window: CGSize(width: width, height: width * 0.75),
                screenScale: 2)
        }
        fit("a.png", 1000)
        app.model.zoom(to: 1)
        app.model.endZoom()
        #expect(app.model.zoom?.isZoomed == true)

        app.model.perform(.next)
        #expect(app.model.zoom?.isZoomed != true)
        fit("b.png", 1000)
        #expect(app.model.zoom == Zoom(scale: 0.25, fitting: 0.25))
        app.model.perform(.previous)
        fit("a.png", 1000)
        #expect(app.model.zoom == Zoom(scale: 0.25, fitting: 0.25))

        // Another window.
        fit("a.png", 2000)
        #expect(app.model.zoom == Zoom(scale: 0.5, fitting: 0.5))
        app.model.zoom(to: 0.75)
        app.model.endZoom()
        fit("a.png", 1000)
        #expect(app.model.zoom == Zoom(scale: 0.75, fitting: 0.25))
        fit("a.png", 4000)
        #expect(app.model.zoom == Zoom(scale: 1, fitting: 1))
    }

    // MARK: - Only the photo

    @Test(arguments: [Surroundings.Device.iPad, .iPhone])
    func VIEWER_7_3_hidesTheButtonsWithATap(device: Surroundings.Device) async throws {
        try makePhotos("a.png")
        let app = try await open(device)
        try app.view("a.png")
        app.model.fit(
            "a.png", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)

        app.model.tap()
        #expect(app.model.viewer?.isAlone == true)
        app.model.zoom(to: 1)
        app.model.endZoom()
        app.model.tap()
        #expect(app.model.viewer?.isAlone == false)
        app.model.tap()
        #expect(app.model.viewer?.isAlone == false)
        #expect(app.model.zoom?.scale == 1)

        app.model.doubleTap()
        app.model.tap()
        #expect(app.model.viewer?.isAlone == true)
        app.model.perform(.back)
        #expect(try !app.view("a.png").isAlone)
    }

    @Test func VIEWER_7_3_showsOnlyThePhotoInFullScreen() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(.mac)
        try app.view("a.png")
        _ = try app.details()

        app.model.setFullScreen(true)
        app.model.perform(.next)
        #expect(app.viewed == "b.png")
        #expect(app.model.viewer?.isAlone == true)
        #expect(app.model.viewer?.details == nil)
        #expect(!app.model.state(of: .details).isEnabled && !app.model.state(of: .row).isEnabled)

        app.model.setFullScreen(false)
        #expect(app.model.viewer?.isAlone == false)
        #expect(app.model.viewer?.details != nil)

        app.model.perform(.back)
        app.model.setFullScreen(true)
        let opened = try app.view("a.png")
        #expect(opened.isFullScreen && opened.isAlone)
        app.model.movePointer()
        #expect(app.model.viewer?.isAlone == true && app.model.viewer?.showsControls == false)
    }

    // MARK: - The details

    @Test func VIEWER_8_1_saysWhatIsKnown() async throws {
        let tags: [TagPath] = ["地點|京都", "海邊"]
        try folder.image("旅行/a.png", stating: Stated(original: "2026:08:14 23:30:00"), bytes: 2_000_000)
        try folder.image("b.png", modified: at("09:00"))
        try folder.fixture("phone.mov", to: "c.mov")
        try folder.image("d.png", .blue)
        try folder.makeLibrary(tags: ["地點|京都"])
        try folder.library().set("旅行/a.png", at: at("08:30")) {
            $0 = RecordValues(
                tags: tags, title: "清水寺", description: "雨後", rating: 4, source: "https://example.com/works/1")
        }
        let app = try TestApp()
        app.drive.setNotDownloaded(["d.png"])
        try await app.add(folder)

        try app.view("旅行/a.png")
        let full = try app.details()
        #expect(
            app.model.viewer?.details?.map(\.name) == [
                "標題", "描述", "日期", "星等", "標籤", "來源", "資料夾", "檔名", "大小", "尺寸",
            ])
        #expect(
            DetailRow.Kind.allCases.compactMap { full[$0]?.text }.filter { !$0.contains("年") && !$0.contains("京都") }
                == ["清水寺", "雨後", "4", "example.com", "旅行", "a.png", "2 MB", "80 × 60"])
        #expect(full[.date]?.text.contains("2026年8月14日") == true)
        // As this device writes the time, with 23 or with 11.
        #expect(full[.date]?.text.contains(":30") == true)
        #expect(full[.date]?.text.contains("檔案的修改時間") == false)
        #expect(full[.tags]?.places.map(\.title) == ["京都", "海邊"])
        #expect(full[.tags]?.places.map(\.detail) == ["地點", nil])
        #expect(full.values.allSatisfy { !$0.isEmpty })
        app.model.perform(.back)

        try app.view("b.png")
        let empty = try app.details()
        let words: [(DetailRow.Kind, String)] = [
            (.title, "沒有標題"), (.description, "沒有描述"), (.rating, "沒有評分"), (.tags, "還沒有標籤"),
            (.source, "沒有來源"),
        ]
        for (kind, text) in words {
            #expect(empty[kind]?.text == text)
            #expect(empty[kind]?.isEmpty == true)
        }
        #expect(empty[.date]?.text.contains("檔案的修改時間") == true)
        #expect(empty[.folder]?.text == "照片庫")
        app.model.perform(.back)

        try app.view("c.mov")
        #expect(try app.details()[.duration]?.text.contains(":0") == true)
        #expect(try app.details()[.camera]?.text.contains("iPhone 15 Pro") == true)
        app.model.perform(.back)

        try app.view("d.png")
        let pending = try app.details()
        #expect(pending[.size] != nil)
        #expect([DetailRow.Kind.date, .dimensions, .duration, .camera].allSatisfy { pending[$0] == nil })
    }

    @Test func VIEWER_8_1_saysThatARecordCannotBeRead() async throws {
        try makePhotos("旅行/a.png")
        try folder.write("{", to: "旅行/_photocase.json")
        let app = try await open()
        try app.view("旅行/a.png")

        let details = try app.details()

        for kind in [DetailRow.Kind.title, .description, .rating, .tags, .source] {
            #expect(details[kind]?.text.contains("現在讀不到") == true)
            #expect(details[kind]?.isEmpty == true)
        }
        #expect(details[.dimensions]?.text == "80 × 60")
    }

    @Test func VIEWER_9_1_staysOpenFromPhotoToPhoto() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open()
        try app.view("a.png")
        #expect(try app.details()[.filename]?.text == "a.png")

        app.model.perform(.next)
        #expect(app.model.viewer?.details?.first { $0.kind == .filename }?.text == "b.png")
        try folder.library(as: iPhone).set("b.png", at: at("09:00")) { $0.rating = 5 }
        await app.refresh()
        #expect(app.model.viewer?.details?.first { $0.kind == .rating }?.text == "5")

        app.model.perform(.details)
        #expect(app.viewed == "b.png")
        #expect(app.model.viewer?.details == nil)
    }

    @Test(arguments: [(DetailRow.Kind.tags, Place.tag("地點|京都")), (.folder, .folder("旅行"))])
    func VIEWER_9_1_leadsToATagAndToTheFolder(kind: DetailRow.Kind, place: Place) async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["旅行/a.png": ["地點|京都"]])
        let app = try await open()
        try app.view("旅行/a.png")
        #expect(try app.details()[kind]?.places.map(\.place) == [place])

        app.model.follow(place)

        #expect(app.viewed == nil)
        #expect(app.model.places == [.allPhotos, place])
        app.model.perform(.back)
        #expect(app.model.places == [.allPhotos])
    }

    @Test(arguments: [
        ("https://example.com/a?b=c", true), ("HTTP://example.com", true), ("example.com/a", false),
        ("file:///etc/hosts", false), ("javascript:alert(1)", false), ("向阿姨借的相簿", false),
    ])
    func VIEWER_9_1_offersToOpenAWebAddress(source: String, isOffered: Bool) async throws {
        try makePhotos("a.png")
        try folder.library().set("a.png", at: at("08:30")) { $0.source = source }
        let app = try await open()
        try app.view("a.png")

        let row = try #require(try app.details()[.source])

        #expect(row.address?.absoluteString == (isOffered ? source : nil))
        #expect(!row.isEmpty)
    }

    // MARK: - The row of small pictures

    @Test func VIEWER_15_1_jumpsToAPhotoOfTheRow() async throws {
        let names = (1...30).map { String(format: "p%02d.png", $0) }
        for name in names { try folder.image(name) }
        try folder.makeLibrary()
        let app = try await open()
        #expect(try app.view("p01.png").showsRow)
        #expect(app.model.viewedPhotos.map(\.path) == names)
        app.model.zoom(to: 1)

        app.model.jump(to: "p20.png")

        #expect(app.viewed == "p20.png")
        #expect(app.model.zoom?.isZoomed != true)
        app.model.perform(.next)
        #expect(app.viewed == "p21.png")
    }

    @Test func VIEWER_15_1_showsTheRowOnAMacWhenAsked() async throws {
        try makePhotos("a.png", "b.png")
        let app = try await open(.mac)
        #expect(try !app.view("a.png").showsRow)

        app.model.perform(.row)
        #expect(app.model.viewer?.showsRow == true)
        app.model.perform(.back)
        #expect(try app.view("b.png").showsRow)
        app.model.perform(.row)
        #expect(app.model.viewer?.showsRow == false)
    }

    // MARK: - Commands

    static let commands: [Command: (title: String, key: String)] = [
        .openPhoto: ("打開照片", "⌘↓"), .previous: ("上一張", "←"), .next: ("下一張", "→"), .details: ("資訊", "⌘I"),
        .larger: ("放大照片", "⌘+"), .smaller: ("縮小照片", "⌘−"), .actualSize: ("符合視窗／原始大小", "Z"),
        .playPause: ("播放／暫停", "⌥Space"), .row: ("顯示縮圖列", "⌥S"),
        .skipBack: ("倒轉 5 秒", "⌥←"), .skipForward: ("快轉 5 秒", "⌥→"), .loop: ("循環播放", "⌥L"),
    ]

    @Test func VIEWER_16_2_namesTheCommandsOfAnOpenPhoto() async throws {
        try folder.image("a.png")
        try folder.fixture("phone.mov", to: "b.mov")
        try folder.image("c.png")
        try folder.makeLibrary()
        let app = try await open(.mac)
        let new = Set(Self.commands.keys).subtracting([.larger, .smaller])
        func enabled() -> Set<Command> { new.filter { app.model.state(of: $0).isEnabled } }
        #expect(enabled() == [])
        app.model.press("b.mov")
        #expect(enabled() == [.openPhoto])

        try app.view("b.mov")
        _ = try await app.drawing()
        app.model.fit(
            "b.mov", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)

        #expect(enabled() == new.subtracting([.openPhoto]))
        #expect(app.model.state(of: .larger).isEnabled && !app.model.state(of: .smaller).isEnabled)
        for (command, expected) in Self.commands {
            let state = app.model.state(of: command)
            #expect(state.title == expected.title)
            #expect(state.key == expected.key)
            #expect(state.help != state.title && state.help.contains(expected.key), "\(command): \(state.help)")
        }
        app.model.perform(.next)
        for command in [Command.next, .playPause, .skipBack, .skipForward, .loop] {
            #expect(!app.model.state(of: command).isEnabled, "\(command)")
        }
    }

    @Test func VIEWER_16_2_offersTheMenuOfTheGrid() async throws {
        try makePhotos("旅行/a.png")
        let app = try await open(.mac)
        app.model.show(.folder("旅行"))
        try app.view("旅行/a.png")

        let menu = app.model.menu(on: PhotoPath("旅行/a.png"))
        #expect(
            menu.map(\.title) == [
                "拷貝", "分享…", "加入喜好項目", "用其他 App 打開", "在 Finder 中顯示", "在資料夾中顯示", "設為私密",
            ])
        #expect(menu.allSatisfy { $0.file.lastPathComponent == "a.png" })

        app.model.showInFolder("旅行/a.png")
        #expect(app.viewed == nil)
        #expect(app.model.places.last == .folder("旅行"))
        #expect(app.model.selected == "旅行/a.png")
    }
}
