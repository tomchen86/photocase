import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Folding what stands above the photos of a folder or a category.
@Suite @MainActor struct FoldedFoldersTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    private var grid: Grid { app.model.grid }

    /// `旅行` with a photo of its own and two folders, of which one has another in it, `作品` with one folder and no photo of
    /// its own, and the categories `地點` with two tags that photos have and `人物` with one.
    private func openALibrary() async throws {
        for path in ["旅行/c.png", "旅行/京都/a.png", "旅行/京都/夜/e.png", "旅行/大阪/b.png", "作品/原神/d.png"] {
            try folder.image(path)
        }
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|大阪", "地點|奈良", "人物|小明"],
            photos: ["旅行/京都/a.png": ["地點|京都"], "旅行/大阪/b.png": ["地點|大阪", "人物|小明"]])
        try await app.add(folder)
        app.model.sort(by: .filename)
    }

    @Test func BROWSE_70_1_foldsTheFoldersAboveThePhotos() async throws {
        try await openALibrary()
        app.model.show(.folder("旅行"))
        let photos = ["旅行/京都/a.png", "旅行/大阪/b.png", "旅行/c.png", "旅行/京都/夜/e.png"]
        #expect(app.photos == photos)
        #expect(grid.insideCount == "2 個")
        #expect(!grid.isInsideFolded)
        let (sidebar, inside) = (app.model.sidebar, outline(grid.inside))
        #expect(inside.sorted() == ["京都 2", "大阪 1"].sorted())

        app.model.foldInside(true)

        #expect(grid.isInsideFolded)
        #expect(grid.insideTitle == "資料夾")
        #expect(grid.insideCount == "2 個")
        #expect(grid.photosTitle == "照片（含子資料夾）")
        #expect(app.photos == photos)
        // The section of the sidebar with the same name is another one.
        #expect(app.model.sidebar == sidebar)

        app.model.foldInside(false)
        #expect(!grid.isInsideFolded)
        #expect(outline(grid.inside) == inside)
    }

    @Test func BROWSE_70_1_isTheSameForEveryFolderAndNotForACategory() async throws {
        try await openALibrary()
        app.model.show(.folder("旅行"))
        app.model.foldInside(true)

        app.model.show(.tag("地點"))
        #expect(grid.insideTitle == "分類與標籤")
        #expect(grid.insideCount == "2 個")
        #expect(!grid.isInsideFolded)
        app.model.show(.folder("作品"))
        #expect(grid.insideCount == "1 個")
        #expect(grid.isInsideFolded)

        app.model.show(.tag("地點"))
        app.model.foldInside(true)
        #expect(grid.isInsideFolded)
        #expect(app.photos == ["旅行/京都/a.png", "旅行/大阪/b.png"])
        app.model.show(.tag("人物"))
        #expect(grid.insideCount == "1 個")
        #expect(grid.isInsideFolded)
        app.model.show(.folder("旅行"))
        app.model.foldInside(false)
        #expect(!grid.isInsideFolded)
        app.model.show(.tag("地點"))
        #expect(grid.isInsideFolded)
    }

    /// A swipe back shows the place below while the finger moves.
    @Test func BROWSE_70_1_isFoldedOnTheWayBackToo() async throws {
        try await openALibrary()
        app.model.show(.folder("旅行"))
        app.model.enter(.folder("旅行/京都"))
        #expect(app.model.grids.map(\.isInsideFolded) == [false, false])

        app.model.foldInside(true)

        #expect(app.model.grids.map(\.isInsideFolded) == [true, true])
        #expect(app.model.places == [.folder("旅行"), .folder("旅行/京都")])
    }

    @Test func BROWSE_70_1_staysAfterARestartAndInAnotherLibrary() async throws {
        try await openALibrary()
        app.model.show(.folder("旅行"))
        app.model.foldInside(true)
        #expect(app.model.sidebar.allSatisfy { !$0.isFolded })

        await app.restart()

        app.model.show(.folder("旅行"))
        #expect(grid.isInsideFolded)
        app.model.show(.tag("地點"))
        #expect(!grid.isInsideFolded)
        #expect(app.model.sidebar.allSatisfy { !$0.isFolded })

        let other = try TestFolder(named: "乙")
        try other.image("繪畫/2026/a.png")
        try other.makeLibrary()
        try await app.add(other)
        app.model.show(.folder("繪畫"))
        #expect(grid.insideCount == "1 個")
        #expect(grid.isInsideFolded)
    }

    @Test func BROWSE_70_1_stillSaysWhyThereIsNoPhoto() async throws {
        try await openALibrary()
        app.model.show(.folder("作品"))
        app.model.perform(.includeSubfolders)
        #expect(app.photos.isEmpty)

        app.model.foldInside(true)

        #expect(grid.isInsideFolded)
        #expect(grid.insideTitle == "資料夾")
        #expect(grid.emptyText?.contains("子資料夾") == true)
    }

    /// What is looked for is among the photos, and nothing stands above them then (FILTERBAR-1.1).
    @Test func BROWSE_70_1_hasNoTitleWhereNothingStandsAboveThePhotos() async throws {
        try await openALibrary()
        app.model.show(.folder("旅行"))
        app.model.foldInside(true)

        await app.search("b.png")
        #expect(app.photos == ["旅行/大阪/b.png"])
        #expect(grid.insideTitle == nil && grid.insideCount == nil)
        await app.search("")
        #expect(grid.insideCount == "2 個")
        #expect(grid.isInsideFolded)

        app.model.show(.folder("旅行/大阪"))
        #expect(grid.insideTitle == nil && grid.insideCount == nil)
    }

    @Test func BROWSE_70_1_writesALargeNumberWithAComma() async throws {
        // Nothing reads a photo that is not downloaded, so that this takes no time.
        app.drive.setNotDownloaded(["a.png"])
        for number in 1...1_002 { try folder.write("", to: "漫畫/\(number)/a.png") }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.folder("漫畫"))
        #expect(grid.insideCount == "1,002 個")
        app.model.foldInside(true)
        #expect(grid.insideCount == "1,002 個")
        #expect(grid.isInsideFolded)
    }

    /// The number would tell that there is a folder that is not shown.
    @Test func BROWSE_70_1_countsOnlyTheFoldersThatAreShown() async throws {
        for path in ["旅行/甲/1.png", "旅行/乙/1.png", "旅行/秘密/1.png"] { try folder.image(path) }
        let secret: [TagPath] = ["分級|限制級"]
        try folder.makeLibrary(tags: secret, restricted: secret, photos: ["旅行/秘密/1.png": secret])
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        app.model.foldInside(true)
        #expect(grid.insideCount == "3 個")

        // At once, before the refresh that the switch begins, and at every moment after it.
        app.model.perform(.hideRestricted)
        #expect(grid.insideCount == "2 個")
        let log = ScreenLog(app.model)
        await app.model.finishWork()
        #expect(grid.insideCount == "2 個")
        #expect(log.screens.allSatisfy { $0.grids.allSatisfy { $0.insideCount != "3 個" } })
        #expect(grid.isInsideFolded)
        #expect(!Screen(app.model).names("秘密"))
    }
}
