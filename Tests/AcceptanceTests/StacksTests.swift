import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Sets that stand in the grid as one: where, for which pages, how they are opened, and the switch.
@Suite @MainActor struct StacksTests {
    let folder: TestFolder
    let comic = Place.folder("漫畫")

    static let commands: [Command: (title: String, key: String?)] = [.stackSets: ("疊起套圖", nil)]

    init() throws {
        folder = try TestFolder(named: "書櫃")
    }

    // MARK: - Where a stack stands

    @Test func BROWSE_67_1_standsWhereItsCoverWould() async throws {
        let photos: [(photo: PhotoPath, taken: String, title: String, rating: Int)] = [
            ("漫畫/1.png", "2025:05:01", "乙", 3), ("漫畫/2.png", "2027:01:01", "", 5),
            ("漫畫/10.png", "2023:01:01", "", 0), ("a.png", "2026:01:01", "丙", 1), ("z.png", "2024:01:01", "甲", 5),
        ]
        for row in photos { try folder.photo(row.photo.path, taken: row.taken + " 10:00:00") }
        try folder.makeLibrary()
        for row in photos {
            try folder.library().set(row.photo, at: at("08:30")) { ($0.title, $0.rating) = (row.title, row.rating) }
        }
        try folder.mark(["漫畫"], at: at("08:45"))
        let app = try TestApp()
        try await app.add(folder)
        app.setSize(2)

        #expect(app.labels == ["2026年1月 1 張", "2025年5月 3 張", "2024年1月 1 張"])
        #expect(app.row(.allPhotos)?.count == 5 && app.row(comic)?.count == 3)
        let rows: [(PhotoOrder.Key, first: Bool, things: [String])] = [
            (.taken, false, ["a.png", "漫畫 3 頁", "z.png"]), (.filename, true, ["漫畫 3 頁", "a.png", "z.png"]),
            (.title, true, ["漫畫 3 頁", "a.png", "z.png"]), (.rating, false, ["z.png", "漫畫 3 頁", "a.png"]),
        ]
        for row in rows {
            app.model.sort(by: row.0)
            #expect(app.things == row.things, "by \(row.0)")
            #expect(app.pages(of: "漫畫/1.png") == "1 2 10")
            app.model.sort(ascending: !row.first)
            #expect(app.things == row.things.reversed(), "by \(row.0), the other way round")
            #expect(app.pages(of: "漫畫/1.png") == "1 2 10")
        }
    }

    @Test func BROWSE_67_1_standsInEachPlace() async throws {
        for page in ["第一話/1", "第一話/2", "第一話/3", "第二話/1", "第二話/2", "c"] { try folder.image("書/\(page).png") }
        for photo in ["旅行/a", "旅行/b"] { try folder.image("\(photo).png", .blue) }
        let tagged: [PhotoPath] = ["書/第一話/1.png", "書/第一話/3.png", "旅行/a.png"]
        try folder.makeLibrary(
            tags: ["原神"], photos: Dictionary(uniqueKeysWithValues: tagged.map { ($0, ["原神"] as [TagPath]) }))
        try folder.mark(["書/第一話", "書/第二話"], at: at("08:45"))
        let app = try TestApp()
        try await app.addSorted(folder)

        let rows: [(Place, [String])] = [
            (.allPhotos, ["第一話 3 頁", "第二話 2 頁", "旅行/a.png", "旅行/b.png", "書/c.png"]),
            (.folder("書"), ["第一話 3 頁", "第二話 2 頁", "書/c.png"]), (.tag("原神"), ["第一話 2／3 頁", "旅行/a.png"]),
            (.untagged, ["第二話 2 頁", "書/第一話/2.png", "旅行/b.png", "書/c.png"]),
            (.folder("旅行"), ["旅行/a.png", "旅行/b.png"]),
        ]
        for (place, things) in rows {
            app.model.show(place)
            #expect(app.things == things, "\(place)")
        }
        app.model.show(.tag("原神"))
        #expect(app.pages(of: "書/第一話/1.png") == "1 3")
        app.model.show(.folder("書"))
        app.model.perform(.includeSubfolders)
        #expect(app.things == ["書/c.png"])
        #expect(app.row(.folder("書"))?.count == 6)
    }

    @Test func BROWSE_67_1_hasAHeartWhereEachPageHasOne() async throws {
        try folder.makeLibrary(pages: 2, beside: "a")
        let app = try TestApp()
        try await app.addSorted(folder)
        let hearts = {
            app.model.grids.last.map { grid in
                grid.sections.flatMap(\.items).map {
                    app.model.cell(of: $0.photo, in: grid, size: 4)?.isFavorite
                }
            }
        }
        #expect(hearts() == [false, false])

        app.model.choose(.favorite, on: "漫畫/1.png")
        #expect(hearts() == [true, false])
        await app.model.finishWork()
        app.model.show(.favorites)
        #expect(app.things == ["漫畫 2 頁"])

        app.model.show(comic)
        app.model.choose(.unfavorite, on: "漫畫/2.png")
        app.model.show(.allPhotos)
        #expect(hearts() == [false, false])
        await app.model.finishWork()
        app.model.show(.favorites)
        #expect(app.things == ["漫畫/1.png"])
    }

    @Test func BROWSE_67_1_standsForWhatIsFound() async throws {
        for page in ["第一話/1", "第一話/2", "第一話/3", "第二話/1", "第二話/2"] { try folder.image("\(page).png") }
        try folder.makeLibrary()
        for photo in ["第一話/2.png", "第一話/3.png", "第二話/2.png"] as [PhotoPath] {
            try folder.library().set(photo, at: at("08:30")) { $0.title = "海邊" }
        }
        try folder.mark(["第一話", "第二話"], at: at("08:45"))
        let app = try TestApp()
        try await app.addSorted(folder)
        #expect(app.things == ["第一話 3 頁", "第二話 2 頁"])

        await app.search("海邊")

        #expect(app.things == ["第一話 2／3 頁", "第二話/2.png"])
        #expect(app.pages(of: "第一話/2.png") == "2 3")
        await app.toggle(.untagged)
        #expect(app.things == ["第一話 2／3 頁", "第二話/2.png"])
        #expect(app.model.filterBar?.count == "3 張")
        await app.search("")
        #expect(app.things == ["第一話 3 頁", "第二話 2 頁"])
        #expect(app.model.filterBar?.count == "5 張")
    }

    @Test func BROWSE_67_1_losesItsPages() async throws {
        try folder.makeLibrary(beside: "b")
        let app = try TestApp()
        try await app.addSorted(folder)
        #expect(app.things == ["漫畫 3 頁", "b.png"])

        for (page, things) in [
            ("1", ["漫畫 2 頁", "b.png"]), ("2", ["漫畫/3.png", "b.png"]), ("3", ["b.png"]),
        ] {
            try folder.remove("漫畫/\(page).png")
            await app.refresh()
            #expect(app.things == things)
        }
    }

    @Test(arguments: 1...3, [false, true])
    func BROWSE_67_1_tellsNothingOfPrivatePages(count: Int, isPinching: Bool) async throws {
        let tag: TagPath = "分級|限制級"
        try folder.makeLibrary(
            beside: "b", restricted: [tag],
            photos: Dictionary(uniqueKeysWithValues: (1...count).map { (PhotoPath("漫畫/\($0).png"), [tag]) }))
        let app = try TestApp()
        try await app.addSorted(folder)
        #expect(app.things == ["漫畫 3 頁", "b.png"])
        if isPinching { app.model.pinch(to: 1.1, around: "b.png") }
        let log = ScreenLog(app.model)

        app.model.perform(.hideRestricted)

        let things = [["漫畫 2 頁", "b.png"], ["漫畫/3.png", "b.png"], ["b.png"]][count - 1]
        #expect(app.things == things)
        await app.model.finishWork()
        #expect(app.things == things)
        // Nothing has the name of a hidden page, or its number, at any moment after that.
        for screen in log.screens where screen.count != 4 {
            #expect(!(1...count).contains { screen.names("漫畫/\($0).png") } && !screen.names("3 頁"))
            #expect(count == 1 || screen.grids.allSatisfy(\.stacks.isEmpty))
        }
        #expect(app.model.state(of: .stackSets).isEnabled == (count < 3))
        if isPinching { app.model.endPinch() }
        #expect(app.things == things)
        await app.perform(.hideRestricted)
        #expect(app.things == ["漫畫 3 頁", "b.png"])
    }

    // MARK: - Opening a stack

    enum Way { case doubleClick, space, command, tap, menu }

    /// A Mac has a pointer, and an iPhone has no keys.
    nonisolated static let ways: [(Surroundings.Device, Way)] = [
        (.mac, .doubleClick), (.mac, .space), (.mac, .command), (.mac, .menu), (.iPad, .space), (.iPad, .command),
        (.iPad, .tap), (.iPad, .menu), (.iPhone, .tap), (.iPhone, .menu),
    ]

    @Test(arguments: ways)
    func BROWSE_69_1_leadsIntoItsSet(device: Surroundings.Device, way: Way) async throws {
        try folder.makeLibrary(beside: "b")
        let app = try TestApp(device)
        try await app.addSorted(folder)
        if way == .tap, device == .iPhone {
            app.setSize(0)
            app.model.press("漫畫/1.png")
            #expect(app.model.places == [.allPhotos] && app.model.layout.size == 1)
            #expect(app.model.inView?.photo == "漫畫/1.png")
            app.setSize(2)
        }

        switch way {
        case .doubleClick: app.model.view("漫畫/1.png")
        case .space, .command:
            app.model.moveSelection(.right)
            #expect(app.chosen == "1 2 3")
            if way == .space { #expect(app.model.press(.space)) } else { app.model.perform(.openPhoto) }
        case .tap: app.model.press("漫畫/1.png")
        case .menu: app.model.choose(.open, on: "漫畫/1.png")
        }

        #expect(app.model.places == [.allPhotos, comic] && app.viewed == nil)
        #expect(app.things == ["漫畫/1.png", "漫畫/2.png", "漫畫/3.png"])
        app.model.perform(.back)
        #expect(app.model.places == [.allPhotos])
        #expect(app.things == ["漫畫 3 頁", "b.png"])
    }

    @Test func BROWSE_69_1_leadsToThePagesThatAreFound() async throws {
        try folder.makeLibrary(beside: "海邊")
        for page in ["漫畫/2.png", "漫畫/3.png"] as [PhotoPath] {
            try folder.library().set(page, at: at("08:50")) { $0.title = "海邊" }
        }
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        await app.search("海邊")
        #expect(app.things == ["漫畫 2／3 頁", "海邊.png"])

        app.model.view("漫畫/2.png")

        #expect(app.model.places == [.allPhotos, comic] && app.viewed == nil)
        #expect(app.things == ["漫畫/2.png", "漫畫/3.png"])
    }

    // MARK: - The pages of a set

    @Test func BROWSE_80_1_showsItsPagesByFilename() async throws {
        for (photo, taken) in [
            ("漫畫/10", "2026:03:01"), ("漫畫/2", "2026:02:01"), ("漫畫/1", "2026:01:01"), ("漫畫/附錄/0", "2026:01:15"),
            ("b", "2026:02:15"),
        ] { try folder.photo("\(photo).png", taken: taken + " 10:00:00") }
        try folder.makeLibrary()
        try folder.mark(["漫畫"], at: at("08:45"))
        let app = try TestApp()
        try await app.add(folder)
        app.setSize(2)
        let byDate = ["b.png", "漫畫/附錄/0.png", "漫畫 3 頁"]
        #expect(app.things == byDate)

        for isStacked in [true, false] {
            #expect(app.model.state(of: .stackSets).isOn == isStacked)
            app.model.show(comic)
            #expect(app.things == ["漫畫/1.png", "漫畫/2.png", "漫畫/10.png"])
            #expect(app.labels == [nil])
            #expect(app.model.grid.inside.map(\.title) == ["附錄"] && app.model.grid.photosTitle == "照片")
            #expect(app.model.sortMenu.order == PhotoOrder(.filename, ascending: true))
            #expect(app.model.sortMenu.keys.map(\.title) == ["檔名"])
            #expect(app.model.sortMenu.directions.map(\.title) == ["A 到 Z"])
            #expect(!app.model.state(of: .includeSubfolders).isEnabled)
            #expect(try await app.open(.kind).options.first == ["照片 3"])
            app.model.closePanel()
            // What the menu has can be pressed, and is about this place alone.
            app.model.sort(by: .filename)
            app.model.sort(ascending: true)
            #expect(app.things == ["漫畫/1.png", "漫畫/2.png", "漫畫/10.png"])
            app.model.show(.allPhotos)
            #expect(app.things.first == (isStacked ? "b.png" : "漫畫/10.png"))
            #expect(app.model.sortMenu.order == PhotoOrder(.taken, ascending: false))
            #expect(app.model.sortMenu.keys.count == 4 && app.model.sortMenu.directions.count == 2)
            app.model.perform(.stackSets)
        }

        app.model.show(comic)
        app.model.choose(.endSet, on: comic)
        #expect(app.things == ["漫畫/10.png", "漫畫/2.png", "漫畫/附錄/0.png", "漫畫/1.png"])
        #expect(app.model.sortMenu.keys.count == 4 && app.model.state(of: .includeSubfolders).isEnabled)
        await app.model.finishWork()
    }

    // MARK: - The switch

    @Test func BROWSE_81_1_turnsTheStacksOffAndOn() async throws {
        try folder.makeLibrary(pages: 2, beside: "a")
        let app = try TestApp()
        try await app.addSorted(folder)
        let state = app.model.state(of: .stackSets)
        #expect(state.title == "疊起套圖" && state.key == nil && state.isOn == true && state.isEnabled)
        #expect(!state.help.isEmpty && state.help != state.title)
        #expect(app.things == ["漫畫 2 頁", "a.png"])

        app.model.perform(.stackSets)
        #expect(app.model.state(of: .stackSets).isOn == false)
        #expect(app.things == ["漫畫/1.png", "漫畫/2.png", "a.png"])
        app.model.perform(.stackSets)
        #expect(app.model.state(of: .stackSets).isOn == true)
        #expect(app.things == ["漫畫 2 頁", "a.png"])
        await app.model.finishWork()
        #expect(app.things == ["漫畫 2 頁", "a.png"])
    }

    @Test func BROWSE_81_1_isOfUseOnlyWithASet() async throws {
        let app = try TestApp()
        #expect(!app.model.state(of: .stackSets).isEnabled)
        try folder.image("漫畫/1.png")
        try folder.image("漫畫/2.png", .blue)
        try folder.makeLibrary()
        try await app.add(folder)
        #expect(!app.model.state(of: .stackSets).isEnabled)

        app.model.choose(.makeSet, on: comic)
        #expect(app.model.state(of: .stackSets).isEnabled)
        #expect(app.things == ["漫畫 2 頁"])
        await app.model.finishWork()
        #expect(app.model.state(of: .stackSets).isEnabled)
    }

    // MARK: - The menu

    @Test(arguments: [Surroundings.Device.mac, .iPhone])
    func BROWSE_82_1_hasAMenu(device: Surroundings.Device) async throws {
        try folder.makeLibrary(pages: 2, beside: "a")
        let app = try TestApp(device)
        try await app.addSorted(folder)
        let several = ["拷貝", "分享…", "加入喜好項目"] + (device == .mac ? ["用其他 App 打開", "在 Finder 中顯示"] : []) + ["設為私密"]

        #expect(app.photoMenu(on: "漫畫/1.png") == ["打開"] + several + ["取消套圖"])
        for item in app.model.menu(on: "漫畫/1.png") where item.action != .open && item.action != .endSet {
            #expect(item.files.map(\.lastPathComponent) == ["1.png", "2.png"], "\(item.title)")
        }
        #expect(!app.photoMenu(on: "a.png").contains("取消套圖"))
        if device == .mac {
            app.model.press("a.png")
            app.model.press("漫畫/1.png", with: .command)
            for photo in ["漫畫/1.png", "a.png"] as [PhotoPath] {
                #expect(app.photoMenu(on: photo) == ["拷貝", "分享…", "加入喜好項目", "用其他 App 打開", "設為私密"])
                #expect(app.model.menu(on: photo).allSatisfy { $0.files.count == 3 })
            }
        }

        app.model.choose(.endSet, on: "漫畫/1.png")
        #expect(app.things == ["漫畫/1.png", "漫畫/2.png", "a.png"])
        await app.model.finishWork()
        #expect(folder.markedFolders == [] && app.things.count == 3)
    }

    // MARK: - The open folder

    @Test(arguments: [Surroundings.Device.mac, .iPhone])
    func BROWSE_83_1_makesTheOpenFolderASet(device: Surroundings.Device) async throws {
        let tag: TagPath = "分級|限制級"
        for photo in ["漫畫/1", "漫畫/2", "旅行/京都/a", "私人/b", "私人/公開/c"] {
            try folder.image("\(photo).png")
        }
        try folder.makeLibrary(tags: [tag], restricted: [tag], photos: ["私人/b.png": [tag]])
        try folder.mark(["私人"], at: at("08:45"))
        let app = try TestApp(device)
        try await app.addSorted(folder)
        #expect(app.openFolderLines == [])

        for (line, other, first) in [
            ("設為套圖", "取消套圖", "漫畫 2 頁"), ("取消套圖", "設為套圖", "漫畫/1.png"),
        ] {
            app.model.show(comic)
            #expect(app.openFolderLines == [line])
            try app.chooseInOpenFolder(line)
            #expect(app.openFolderLines == [other])
            await app.model.finishWork()
            #expect(app.openFolderLines == [other])
            app.model.show(.allPhotos)
            #expect(app.things.first == first && app.openFolderLines == [])
        }
        #expect(folder.markedFolders == ["私人"])

        let (outer, hidden) = (Place.folder("旅行"), Place.folder("私人"))
        app.model.show(outer)
        #expect(!app.openFolderLines.contains("設為套圖") && app.openFolderLines == app.setLines(of: outer))
        app.model.show(hidden)
        #expect(app.openFolderLines.first == "取消套圖")
        app.model.perform(.hideRestricted)
        #expect(Set(app.openFolderLines).isDisjoint(with: ["設為套圖", "取消套圖"]))
        #expect(app.openFolderLines == app.setLines(of: hidden))
        await app.model.finishWork()
    }
}
