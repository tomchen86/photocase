import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The photos of a place: their order, sections, thumbnails, menus, and the one that is selected.
@Suite @MainActor struct AppGridTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - The order

    @Test func BROWSE_16_1_sortsThePhotosAsChosen() async throws {
        try folder.photo("b.png", taken: "2024:01:01 10:00:00")
        try folder.photo("a.png", taken: "2026:01:01 10:00:00")
        try folder.photo("c.png", taken: "2025:01:01 10:00:00")
        try folder.makeLibrary()
        let library = try folder.library()
        for (photo, title, rating) in [("a.png", "丙", 1), ("b.png", "甲", 5), ("c.png", "乙", 3)] {
            try library.set(PhotoPath(photo), at: at("08:30")) {
                $0.title = title
                $0.rating = rating
            }
        }
        try await app.add(folder)
        #expect(app.model.sortMenu.keys.map(\.title) == ["拍攝日期", "檔名", "標題", "星等"])

        let rows: [(PhotoOrder.Key, first: Bool, titles: [String], photos: [String])] = [
            (.filename, true, ["A 到 Z", "Z 到 A"], ["a.png", "b.png", "c.png"]),
            (.title, true, ["A 到 Z", "Z 到 A"], ["c.png", "a.png", "b.png"]),
            (.rating, false, ["高的在前", "低的在前"], ["b.png", "c.png", "a.png"]),
            (.taken, false, ["新的在前", "舊的在前"], ["a.png", "c.png", "b.png"]),
        ]
        #expect(app.model.sortMenu.keys.map(\.value) == [.taken, .filename, .title, .rating])
        for row in rows {
            app.model.sort(by: row.0)
            await app.model.finishWork()
            #expect(app.model.sortMenu.order == PhotoOrder(row.0, ascending: row.first))
            #expect(app.model.sortMenu.directions.map(\.title) == row.titles)
            #expect(app.model.sortMenu.directions.map(\.value) == [row.first, !row.first])
            #expect(app.photos == row.photos, "by \(row.0)")

            app.model.sort(ascending: !row.first)
            await app.model.finishWork()
            #expect(app.model.sortMenu.order == PhotoOrder(row.0, ascending: !row.first))
            #expect(app.photos == row.photos.reversed(), "by \(row.0), the other way round")
        }
    }

    // MARK: - Sections

    @Test func BROWSE_17_2_dividesThePhotosByDate() async throws {
        try folder.photo("a.png", taken: "2026:08:14 09:00:00")
        try folder.photo("b.png", taken: "2026:08:14 23:30:05")
        try folder.photo("c.png", taken: "2026:08:02 09:00:00")
        try folder.photo("d.png", taken: "2025:08:14 09:00:00")
        try folder.image("e.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["e.png"])
        try await app.add(folder)

        let years = ["2026年 3 張", "2025年 1 張", "沒有拍攝時間 1 張"]
        let months = ["2026年8月 3 張", "2025年8月 1 張", "沒有拍攝時間 1 張"]
        let days = ["2026年8月14日 2 張", "2026年8月2日 1 張", "2025年8月14日 1 張", "沒有拍攝時間 1 張"]
        for (size, labels) in [years, years, months, months, days].enumerated() {
            app.setSize(size)
            #expect(app.labels == labels, "at size \(size)")
            #expect(app.photos == ["b.png", "a.png", "c.png", "d.png", "e.png"], "at size \(size)")
        }

        app.model.sort(ascending: true)
        await app.model.finishWork()
        #expect(app.labels == [days[2], days[1], days[0], days[3]])
        app.model.sort(by: .filename)
        await app.model.finishWork()
        #expect(app.labels == [nil])
        #expect(app.photos == ["a.png", "b.png", "c.png", "d.png", "e.png"])
    }

    @Test func BROWSE_17_2_saysTheDateOfThePhotosAtTheTop() async throws {
        let (first, second): (PhotoPath, PhotoPath) = ("旅行/京都/a.png", "旅行/京都/b.png")
        try folder.photo(first.path, taken: "2026:08:14 09:00:00")
        try folder.photo(second.path, taken: "2025:08:02 09:00:00")
        try folder.photo("旅行/京都/夜/c.png", taken: "2025:08:01 09:00:00")
        try folder.makeLibrary(restricted: ["私人"], photos: [first: ["私人"]])
        try await app.add(folder)
        app.model.show(.folder("旅行/京都"))
        app.setSize(2)
        #expect(app.model.grid.inside.map(\.title) == ["夜"])

        #expect(app.model.grid.subtitle(at: nil) == "旅行")
        #expect(app.model.grid.subtitle(at: first) == "2026年8月 · 旅行")
        #expect(app.model.grid.subtitle(at: second) == "2025年8月 · 旅行")
        app.setSize(0)
        #expect(app.model.grid.subtitle(at: second) == "2025年 · 旅行")
        app.setSize(2)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        #expect(app.model.grid.subtitle(at: second) == "旅行")
        app.model.sort(by: .taken)
        await app.model.finishWork()

        app.model.perform(.hideRestricted)
        #expect(app.model.grid.subtitle(at: first) == "旅行")
        await app.model.finishWork()
        #expect(app.model.grid.subtitle(at: first) == "旅行")
        #expect(app.model.grid.subtitle(at: second) == "2025年8月 · 旅行")

        await app.perform(.hideRestricted)
        app.model.show(.allPhotos)
        #expect(app.model.grid.subtitle(at: first) == "2026年8月")
    }

    // MARK: - Thumbnails

    @Test func BROWSE_18_2_showsEachKindOfPhoto() async throws {
        try folder.image("a.png")
        try folder.image("b.gif", frames: 3)
        try folder.image("c.png", frames: 3)
        try folder.fixture("phone.mov", to: "d.mov")
        try folder.image("e.gif", frames: 3)
        try folder.fixture("phone.mov", to: "f.mov")
        try folder.makeLibrary()
        let library = try folder.library()
        try library.set("a.png", at: at("08:30")) { $0.title = "清水寺" }
        app.drive.setNotDownloaded(["e.gif", "f.mov"])
        try await app.add(folder)
        app.model.see(["a.png", "b.gif", "c.png", "d.mov", "e.gif", "f.mov"])

        let rows: [(photo: PhotoPath, hasThumbnail: Bool, badge: Cell.Badge?, moves: Bool, name: String)] = [
            ("a.png", true, nil, false, "清水寺"),
            ("b.gif", true, .animated("GIF"), true, "b.gif"),
            ("c.png", true, .animated("動圖"), true, "c.png"),
            ("d.mov", true, .video, false, "d.mov"),
            ("e.gif", false, .animated("GIF"), false, "e.gif"),
            ("f.mov", false, .video, false, "f.mov"),
        ]
        for row in rows {
            let cell = try #require(app.model.cell(of: row.photo))
            #expect((Thumbnail(cell.thumbnail) != nil) == row.hasThumbnail, "\(row.photo)")
            #expect(!cell.placeholder.isEmpty)
            #expect(cell.badge == row.badge, "\(row.photo)")
            let file = folder.url.appendingPathComponent(row.photo.path)
            #expect(cell.moving?.standardizedFileURL.path == (row.moves ? file.standardizedFileURL.path : nil))
            #expect(cell.name == row.name)
            #expect(cell.isSquare)
        }
        #expect(app.model.cell(of: "a.png")?.placeholder != app.model.cell(of: "f.mov")?.placeholder)

        app.model.reducesMotion = true
        #expect(app.model.cell(of: "b.gif")?.moving == nil)
        #expect(app.model.cell(of: "b.gif")?.badge == .animated("GIF"))
        app.model.reducesMotion = false
        #expect(app.model.cell(of: "b.gif")?.moving != nil)
        app.model.savesPower = true
        #expect(app.model.cell(of: "b.gif")?.moving == nil)
        app.model.savesPower = false
        for size in 0...4 {
            app.setSize(size)
            app.model.see(["b.gif"])
            #expect((app.model.cell(of: "b.gif")?.moving != nil) == (size > 1), "at size \(size)")
        }

        app.model.perform(.square)
        #expect(rows.allSatisfy { app.model.cell(of: $0.photo)?.isSquare == false })
    }

    /// It was read while it was there, so the list knows all of it, and playing it would download it.
    @Test func BROWSE_18_2_playsNoImageThatIsNotDownloadedAnyMore() async throws {
        try folder.image("b.gif", frames: 3)
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.see(["b.gif"])
        #expect(app.model.cell(of: "b.gif")?.moving != nil)
        app.drive.setNotDownloaded(["b.gif"])

        await app.refresh()

        #expect(app.model.cell(of: "b.gif")?.moving == nil)
        #expect(app.model.cell(of: "b.gif")?.badge == .animated("GIF"))
    }

    @Test func BROWSE_18_2_playsOnlyTheSixNearestTheMiddle() async throws {
        let photos = (0..<20).map { PhotoPath(String(format: "p%02d.gif", $0)) }
        for photo in photos { try folder.image(photo.path, frames: 2) }
        try folder.image("still.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["p02.gif"])
        try await app.add(folder)
        func moving() -> [PhotoPath] { photos.filter { app.model.cell(of: $0)?.moving != nil } }
        #expect(moving() == [])
        let drawn = DrawnCell(app.model, "p00.gif")

        app.model.see(["still.png"] + photos[..<10])
        #expect(moving() == [0, 1, 3, 4, 5, 6].map { photos[$0] })
        #expect(try await app.wait { drawn.cell?.moving != nil })

        app.model.see(Array(photos[10...]))
        #expect(moving() == Array(photos[10..<16]))
        #expect(try await app.wait { drawn.cell?.moving == nil })
    }

    /// The list has the tags of the image that was there.
    @Test func BROWSE_18_2_playsNoOtherFileInThePlaceOfAnImage() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.image("a.gif", frames: 3)
        try folder.image("b.gif", .blue, frames: 3, bytes: 9000)
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["b.gif": [restricted]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        app.model.see(["a.gif"])
        #expect(try await app.wait { app.model.cell(of: "a.gif")?.moving != nil })
        let thumbnail = app.model.cell(of: "a.gif")?.thumbnail

        app.model.see([])
        try folder.remove("a.gif")
        try folder.move("b.gif", to: "a.gif")
        app.model.see(["a.gif"])

        #expect(try await !app.wait(seconds: 0.5) { app.model.cell(of: "a.gif")?.moving != nil })
        #expect(app.model.cell(of: "a.gif")?.thumbnail == thumbnail)
        await app.refresh()
        #expect(app.photos == [])
    }

    // MARK: - The selected photo

    /// Three columns, with sections of five, two, and four photos.
    private func showThreeSections(on device: Surroundings.Device) async throws -> TestApp {
        let app = try TestApp(device)
        for (section, year, count) in [("a", 2026, 5), ("b", 2025, 2), ("c", 2024, 4)] {
            for number in 1...count {
                // The newest comes first.
                try folder.photo("\(section)\(number).png", taken: "\(year):01:01 10:00:\(60 - number)")
            }
        }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.fit(width: 300, isCompact: false)
        app.setSize(0)
        try #require(app.model.layout.columns == 3)
        try #require(app.model.grid.sections.map(\.items.count) == [5, 2, 4])
        return app
    }

    @Test func BROWSE_19_1_movesTheSelectionWithTheArrowKeys() async throws {
        let app = try await showThreeSections(on: .mac)
        #expect(app.model.selected == nil)

        let steps: [(from: String, key: AppModel.Direction, to: String)] = [
            ("a1", .left, "a1"), ("a1", .up, "a1"), ("a1", .right, "a2"), ("a5", .right, "b1"), ("b1", .left, "a5"),
            ("c4", .right, "c4"), ("c4", .down, "c4"), ("a2", .down, "a5"), ("a3", .down, "a5"), ("a5", .down, "b2"),
            ("b2", .down, "c2"), ("c3", .up, "b2"), ("b1", .up, "a4"), ("a4", .up, "a1"),
        ]
        for step in steps {
            app.model.press(PhotoPath(step.from + ".png"))
            #expect(app.model.selected == PhotoPath(step.from + ".png"))
            app.model.moveSelection(step.key)
            #expect(app.model.selected == PhotoPath(step.to + ".png"), "\(step.from) \(step.key)")
            #expect(app.model.inView?.photo == PhotoPath(step.to + ".png"), "\(step.from) \(step.key)")
        }

        // The person scrolled away from the last one.
        app.model.press("c4.png")
        app.model.moveSelection(.right)
        let inView = app.model.inView
        app.model.moveSelection(.right)
        #expect(app.model.inView?.photo == "c4.png")
        #expect(app.model.inView != inView)
    }

    @Test(arguments: AppModel.Direction.allCases)
    func BROWSE_19_1_beginsWithTheFirstPhoto(key: AppModel.Direction) async throws {
        let app = try await showThreeSections(on: .iPad)
        // A tap selects nothing.
        app.model.press("a3.png")
        #expect(app.model.selected == nil)

        app.model.moveSelection(key)

        #expect(app.model.selected == "a1.png")
    }

    // MARK: - Menus

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func BROWSE_20_5_offersWhatCanBeDoneWithAPhoto(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        let isMac = device == .mac
        let file = folder.url.appendingPathComponent("旅行/a.png").standardizedFileURL.path

        let menu = app.model.menu(on: PhotoPath("旅行/a.png"))
        let titles = ["打開", "拷貝", "分享…", "喜好", "用其他 App 打開"] + (isMac ? ["在 Finder 中顯示"] : [])
        #expect(menu.map(\.title) == titles + ["在資料夾中顯示", "設為私密"])
        #expect(
            menu.map(\.action)
                == [.open, .copy, .share, .favorite, .openElsewhere] + (isMac ? [.showInFinder] : []) + [
                    .showInFolder, .makePrivate,
                ])
        #expect(menu.allSatisfy { $0.file.standardizedFileURL.path == file })
        #expect(app.model.menu(on: Place.folder("旅行")).map(\.title) == (isMac ? ["在 Finder 中顯示"] : []))
        #expect(app.model.menu(on: Place.allPhotos).isEmpty)

        app.model.show(.folder("旅行"))
        #expect(app.model.menu(on: PhotoPath("旅行/a.png")).map(\.title) == titles + ["設為私密"])
    }

    @Test func BROWSE_20_5_showsAPhotoInItsFolder() async throws {
        let app = try TestApp(.mac)
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.image("z.png")
        try folder.makeLibrary()
        try await app.add(folder)

        for (photo, place) in [(PhotoPath("旅行/a.png"), Place.folder("旅行")), ("z.png", .unfiled)] {
            app.model.show(.allPhotos)
            app.model.showInFolder(photo)
            #expect(app.model.places == [.allPhotos, place])
            #expect(app.photos.contains(photo.path))
            #expect(app.model.selected == photo)
            #expect(app.model.inView?.photo == photo)
            app.model.perform(.back)
            #expect(app.model.places == [.allPhotos])
        }
    }

    // MARK: - Nothing to show

    @Test func BROWSE_21_1_saysWhyAPlaceIsEmpty() async throws {
        try folder.image("旅行/京都/a.png")
        try folder.makeLibrary(tags: ["地點|大阪"], photos: ["旅行/京都/a.png": ["海邊"]])
        try await app.add(folder)
        #expect(app.model.grid.emptyText == nil)
        // The switch can be used only in a folder (BROWSE-9.1).
        app.model.show(.folder("旅行"))
        app.model.perform(.includeSubfolders)

        let rows: [(Place, String)] = [
            (.unfiled, "沒有未歸檔的照片"), (.untagged, "每一張都有標籤了"), (.folder("旅行"), "子資料夾"),
            (.tag("地點|大阪"), "沒有照片"),
        ]
        for (place, text) in rows {
            app.model.show(place)
            #expect(app.photos.isEmpty)
            #expect(app.model.grid.emptyText?.contains(text) == true, "\(place): \(app.model.grid.emptyText ?? "")")
        }
    }

    @Test func BROWSE_21_1_saysThatALibraryHasNoPhotos() async throws {
        try folder.makeLibrary()

        try await app.add(folder)

        #expect(app.model.grid.emptyText?.contains("沒有照片") == true)
    }
}
