import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The sidebar, All Tags, and going from place to place.
@Suite @MainActor struct AppSidebarTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - The sidebar

    @Test func BROWSE_7_2_listsTheLibraryThePinsAndTheFolders() async throws {
        for path in ["a.png", "2025/b.png", "2026/c.png", "2026/夏/d.png", "旅行/e.png"] {
            try folder.image(path)
        }
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|東京", "作品|原神", "角色|原神"], pins: ["地點", "作品|原神", "角色|原神"],
            photos: [
                "2025/b.png": ["地點|京都"], "2026/c.png": ["地點|京都", "地點|東京"], "旅行/e.png": ["作品|原神"],
            ])

        try await app.add(folder)

        #expect(app.model.sidebar.map(\.kind) == [.library, .pins, .folders])
        #expect(app.model.sidebar.map(\.title) == ["旅遊", "釘選", "資料夾"])
        #expect(app.lines(.library) == ["全部照片 5", "未歸檔 1", "未標籤 2", "所有標籤"])
        #expect(app.lines(.pins) == ["地點 2", "原神 (作品) 1", "原神 (角色) 0"])
        #expect(app.lines(.folders) == ["2026 2", "  夏 1", "2025 1", "旅行 1"])
        #expect(
            app.model.sidebar.first?.rows.map(\.place) == [.allPhotos, .unfiled, .untagged, .allTags])
        #expect(app.row(.folder("2026/夏"))?.title == "夏")
        #expect(app.model.sidebar.flatMap(\.rows).allSatisfy { !$0.symbol.isEmpty && !$0.help.isEmpty })
    }

    @Test func BROWSE_7_2_saysThatTheLibraryIsBeingRead() async throws {
        let app = try TestApp(.iPhone)
        try folder.image("a.png")
        try folder.makeLibrary()

        try await app.hold(endOfTheRefresh) { app.model.choose(folder.url) }

        #expect(app.model.sidebar.isEmpty)
        #expect(app.model.sidebarText?.contains("正在讀取") == true)
        #expect(app.model.sidebarText?.contains("旅遊") == true)
        await app.letGo()
        #expect(app.lines(.library).first == "全部照片 1")
        #expect(app.model.sidebarText == nil)
    }

    @Test func BROWSE_7_2_leavesOutWhatHasNothing() async throws {
        try folder.image("旅行/e.png")
        try folder.makeLibrary(photos: ["旅行/e.png": ["海邊"]])

        try await app.add(folder)

        #expect(app.model.sidebar.map(\.kind) == [.library, .folders])
        #expect(app.lines(.library) == ["全部照片 1", "所有標籤"])
    }

    @Test func BROWSE_7_2_sortsFoldersAsTheFinderDoes() async throws {
        for path in ["10 月", "9 月", "b", "A", "旅行/2", "旅行/10", "旅行/夏"] {
            try folder.image(path + "/a.png")
        }
        try folder.makeLibrary()

        try await app.add(folder)

        #expect(
            app.lines(.folders) == ["10 月 1", "9 月 1", "旅行 3", "  10 1", "  2 1", "  夏 1", "A 1", "b 1"])
    }

    @Test func BROWSE_7_2_showsTheIconAndTheColourOfACategory() async throws {
        try folder.write("{}", to: settingsFile)
        try folder.write(
            #"{"categories": [{"name": "地點", "color": "red", "icon": "mappin.and.ellipse", "tags": ["京都"]}], "#
                + #""pinned": ["地點", "地點|京都"]}"#, to: tagListFile)
        try folder.image("a.png")

        try await app.add(folder)

        let pins = try #require(app.model.sidebar.first { $0.kind == .pins }).rows
        #expect(pins.map(\.place) == [.tag("地點"), .tag("地點|京都")])
        #expect(pins.first?.symbol == "mappin.and.ellipse")
        #expect(pins.map(\.color) == ["red", "red"])
    }

    @Test func BROWSE_7_2_foldsASection() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        #expect(app.model.sidebar.map(\.isFolded) == [false, false])

        app.model.fold(.folders, true)
        #expect(app.model.sidebar.map(\.isFolded) == [false, true])
        app.model.fold(.folders, false)
        #expect(app.model.sidebar.map(\.isFolded) == [false, false])
    }

    // MARK: - All Tags

    @Test func BROWSE_8_1_listsTheTagsAsATree() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["地點|大阪", "地點|關西|京都", "待整理"],
            photos: ["a.png": ["地點|關西|京都", "地點|奈良", "10 月"], "b.png": ["海邊", "9 月"]])
        try await app.add(folder)
        let tagList = folder.data(tagListFile)

        app.model.show(.allTags)

        #expect(app.model.main == .allTags)
        #expect(
            outline(app.model.allTags) == [
                "地點 1", "  關西 1", "    京都 1", "  大阪 0", "  奈良 1", "待整理 0", "9 月 1", "10 月 1",
                "海邊 1",
            ])
        app.model.enter(.tag("地點|關西"))
        #expect(app.photos == ["a.png"])
        #expect(app.model.grid.title == "關西")
        app.model.perform(.back)
        #expect(app.model.main == .allTags)
        app.model.enter(.tag("海邊"))
        #expect(app.photos == ["b.png"])
        await app.model.finishWork()
        #expect(folder.data(tagListFile) == tagList)
    }

    // MARK: - Folders in folders

    @Test func BROWSE_9_1_showsAFolderWithOrWithoutItsSubfolders() async throws {
        for path in ["旅行/a.png", "旅行/京都/b.png", "旅行/京都/夜/c.png", "旅行記/d.png"] {
            try folder.image(path)
        }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.sort(by: .filename)
        #expect(!app.model.state(of: .includeSubfolders).isEnabled)
        app.model.perform(.includeSubfolders)

        app.model.show(.folder("旅行"))
        #expect(app.photos == ["旅行/a.png", "旅行/京都/b.png", "旅行/京都/夜/c.png"])
        #expect(app.model.state(of: .includeSubfolders).title == "顯示子資料夾中的照片")
        #expect(app.model.state(of: .includeSubfolders).isEnabled)

        app.model.perform(.includeSubfolders)
        #expect(app.model.state(of: .includeSubfolders).isOn == false)
        #expect(app.photos == ["旅行/a.png"])
        app.model.perform(.includeSubfolders)
        #expect(app.photos == ["旅行/a.png", "旅行/京都/b.png", "旅行/京都/夜/c.png"])
    }

    @Test func BROWSE_10_1_opensAFolderAboveThePhotosAndGoesBack() async throws {
        try folder.image("旅行/c.png")
        try folder.photo("旅行/京都/old.png", taken: "2025:01:01 10:00:00")
        try folder.photo("旅行/京都/new.png", taken: "2026:01:01 10:00:00")
        try folder.write("筆記", to: "旅行/大阪/筆記.txt")
        try folder.makeLibrary()
        try await app.add(folder)

        app.model.show(.folder("旅行"))
        #expect(outline(app.model.grid.inside) == ["京都 2"])
        #expect(app.model.grid.inside.first?.cover?.photo == "旅行/京都/new.png")
        #expect(app.model.grid.path == nil)
        #expect(app.model.grid.insideTitle == "資料夾")
        #expect(app.model.grid.photosTitle == "照片（含子資料夾）")
        app.model.perform(.includeSubfolders)
        #expect(app.model.grid.photosTitle == "照片")
        app.model.perform(.includeSubfolders)
        #expect(!app.model.state(of: .back).isEnabled)

        app.model.enter(.folder("旅行/京都"))
        #expect(app.model.places == [.folder("旅行"), .folder("旅行/京都")])
        #expect(app.model.grid.title == "京都")
        #expect(app.model.grid.path == "旅行")
        #expect(app.model.grid.inside.isEmpty)
        #expect(app.model.grid.insideTitle == nil && app.model.grid.photosTitle == nil)
        #expect(app.model.state(of: .back).isEnabled)

        app.model.perform(.back)
        #expect(app.model.places == [.folder("旅行")])
        #expect(app.model.grid.title == "旅行")
        #expect(!app.model.state(of: .back).isEnabled)

        app.model.enter(.folder("旅行/京都"))
        app.model.show(.allPhotos)
        #expect(!app.model.state(of: .back).isEnabled)
    }

    @Test func BROWSE_10_1_showsTheTagsOfACategoryAboveItsPhotos() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|大阪", "地點|關西|神戶"], photos: ["a.png": ["地點|京都"]])
        try await app.add(folder)

        app.model.show(.tag("地點"))

        #expect(app.photos == ["a.png"])
        #expect(outline(app.model.grid.inside) == ["京都 1"])
        #expect(app.model.grid.inside.first?.place == .tag("地點|京都"))
        #expect(app.model.grid.insideTitle == "分類與標籤")
        #expect(app.model.grid.photosTitle == "照片")
        app.model.enter(.tag("地點|關西|神戶"))
        #expect(app.model.grid.title == "神戶")
        #expect(app.model.grid.path == "地點 › 關西")
    }

    // MARK: - A place that is gone

    @Test(arguments: [("旅行/京都", "旅行/京阪"), ("旅行/京都", "旅行/a")])
    func BROWSE_11_1_showsTheFolderAboveOneThatIsGone(from: String, to: String) async throws {
        try folder.image("旅行/京都/b.png")
        try folder.image("旅行/c.png")
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        app.model.enter(.folder("旅行/京都"))
        #expect(app.photos == ["旅行/京都/b.png"])

        if to.hasSuffix("a") {
            try folder.move("旅行/京都/b.png", to: "旅行/b.png")
        } else {
            try folder.move(from, to: to)
        }
        await app.refresh()

        #expect(app.model.places == [.folder("旅行")])
        #expect(app.model.grid.title == "旅行")
        #expect(app.photos.count == 2)
        #expect(!app.model.state(of: .back).isEnabled)
    }

    @Test func BROWSE_11_1_showsAllPhotosWhenNothingAboveIsLeft() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        #expect(app.model.grid.title == "旅行")

        try folder.move("旅行", to: "遊記")
        await app.refresh()

        #expect(app.model.places == [.allPhotos])
        #expect(app.photos == ["遊記/a.png"])
    }

    @Test func BROWSE_11_1_leavesATagThatIsGoneAndKeepsOneWithoutPhotos() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都", "地點|奈良"]])
        try await app.add(folder)
        app.model.show(.tag("地點|奈良"))
        #expect(app.photos == ["a.png"])

        var library = try folder.library()
        try library.set("a.png", at: at("09:00")) { $0.tags = [] }
        await app.refresh()
        // The tag list lacks it, and no photo has it any more.
        #expect(app.model.places == [.tag("地點")])

        app.model.show(.tag("地點|京都"))
        await app.refresh()
        #expect(app.model.places == [.tag("地點|京都")])
        #expect(app.model.grid.emptyText != nil)
        try library.editTagList(at: at("09:10")) { try $0.delete("地點") }
        await app.refresh()
        #expect(app.model.places == [.allPhotos])
    }

    @Test func BROWSE_11_1_staysInUnfiledWhenItIsEmptied() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.unfiled)
        #expect(app.photos == ["a.png"])

        try folder.move("a.png", to: "旅行/a.png")
        await app.refresh()

        #expect(app.model.places == [.unfiled])
        #expect(app.photos.isEmpty)
        #expect(app.model.grid.emptyText?.contains("沒有未歸檔的照片") == true)
        #expect(app.lines(.library) == ["全部照片 1", "未標籤 1", "所有標籤"])
    }
}
