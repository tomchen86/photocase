import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The order of the folders, in the sidebar and above the photos.
@Suite @MainActor struct FolderOrderTests {
    static let commands: [Command: (title: String, key: String?)] = [.folderSortMenu: ("排序資料夾", nil)]

    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// The folders at the top, by their names.
    private var folders: [String] {
        app.model.sidebar.first { $0.kind == .folders }?.rows.map(\.title) ?? []
    }

    private var cards: [String] { app.model.grid.inside.map(\.title) }

    /// Photos of a day each, such as `2026:03:01`.
    private func add(_ photos: [String: String]) throws {
        for (path, day) in photos { try folder.photo(path, taken: day + " 10:00:00") }
    }

    // MARK: - The orders

    /// Four folders at the top and the same four in `漫畫`, so that one library has them at two levels.
    private func openALibrary() async throws {
        for above in ["", "漫畫/"] {
            try add([
                above + "2025/a.png": "2026:03:01",
                above + "2026/a.png": "2026:01:01", above + "2026/夏/b.png": "2026:05:01",
                above + "2026/夏/c.png": "2024:01:01",
                above + "A/a.png": "2026:04:01", above + "A/b.png": "2020:01:01",
                above + "旅行/a.png": "2026:02:01",
            ])
        }
        try folder.makeLibrary()
        try await app.add(folder)
    }

    @Test func BROWSE_71_1_sortsTheFoldersAsChosen() async throws {
        try await openALibrary()
        app.model.show(.folder("漫畫"))
        #expect(app.model.folderSortMenu.order == FolderOrder(.name, ascending: true))
        #expect(app.model.folderSortMenu.keys.map(\.value) == [.name, .count, .newest])
        #expect(app.model.folderSortMenu.keys.map(\.title) == ["名稱", "照片數量", "最新的照片"])

        let rows: [(FolderOrder.Key, first: Bool, titles: [String], one: [String], other: [String])] = [
            // With the same number, by name: `2025` and `旅行` have one photo each.
            (
                .count, false, ["多的在前", "少的在前"], ["2026", "A", "2025", "旅行"], ["2025", "旅行", "A", "2026"]
            ),
            (
                .newest, false, ["新的在前", "舊的在前"], ["2026", "A", "2025", "旅行"], ["旅行", "2025", "A", "2026"]
            ),
            (.name, true, ["A 到 Z", "Z 到 A"], ["2026", "2025", "旅行", "A"], ["A", "旅行", "2025", "2026"]),
        ]
        for row in rows {
            for (isFirst, expected) in [(true, row.one), (false, row.other)] {
                // To choose a row begins with its first direction, whatever that was before.
                if isFirst {
                    app.model.sortFolders(by: row.0)
                } else {
                    app.model.sortFolders(ascending: !row.first)
                }
                let direction = isFirst ? row.first : !row.first
                #expect(app.model.folderSortMenu.order == FolderOrder(row.0, ascending: direction))
                #expect(app.model.folderSortMenu.directions.map(\.title) == row.titles)
                #expect(app.model.folderSortMenu.directions.map(\.value) == [row.first, !row.first])
                #expect(cards == expected, "above the photos, by \(row.0), ascending \(direction)")
                #expect(
                    app.row(.folder("漫畫"))?.inside.map(\.title) == expected,
                    "in the sidebar, by \(row.0), ascending \(direction)")
                #expect(
                    folders.filter { $0 != "漫畫" } == expected, "at the top, by \(row.0), ascending \(direction)")
            }
        }
    }

    /// Nothing else that the app sorts goes by it.
    @Test func BROWSE_71_1_leavesThePhotosAndTheTagsAsTheyAre() async throws {
        try add(["b/1.png": "2024:01:01", "b/2.png": "2025:01:01", "a/3.png": "2026:01:01", "c.png": "2023:01:01"])
        try folder.makeLibrary(
            tags: ["地點|京都", "地點|大阪", "人物|小明"], pins: ["地點", "人物"],
            photos: ["b/1.png": ["地點|大阪", "人物|小明"], "b/2.png": ["地點|大阪"], "a/3.png": ["地點|京都"]])
        try await app.add(folder)
        app.model.show(.tag("地點"))
        let (order, photos, inside) = (app.model.sortMenu.order, app.photos, app.model.grid.inside)
        let (pins, tags) = (app.lines(.pins), outline(app.model.allTags))
        #expect(folders == ["a", "b"])

        app.model.sortFolders(by: .count)

        #expect(folders == ["b", "a"])
        #expect(app.model.sortMenu.order == order)
        #expect(app.photos == photos)
        #expect(app.model.grid.inside == inside)
        #expect(app.lines(.pins) == pins)
        #expect(outline(app.model.allTags) == tags)
        app.model.sort(by: .filename)
        #expect(app.model.folderSortMenu.order == FolderOrder(.count, ascending: false))
        #expect(folders == ["b", "a"])
    }

    /// A drive names a photo that is not downloaded, and not when it was taken.
    @Test func BROWSE_71_1_putsFoldersWithoutADateLast() async throws {
        try add(["乙/a.png": "2025:01:01", "丙/b.png": "2026:01:01", "丙/雲端.png": "2026:01:01"])
        for name in ["2024", "甲", "2023"] { try folder.image("\(name)/雲端.png") }
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["雲端.png"])
        try await app.add(folder)
        #expect(folders.filter { !["乙", "丙"].contains($0) } == ["2024", "2023", "甲"])

        app.model.sortFolders(by: .newest)
        #expect(folders == ["丙", "乙", "2024", "2023", "甲"])
        app.model.sortFolders(ascending: true)
        #expect(folders == ["乙", "丙", "2024", "2023", "甲"])
    }

    /// The whole time counts, and not only the day.
    @Test func BROWSE_71_1_goesByTheSecond() async throws {
        for (name, second) in [("甲", "05"), ("乙", "07"), ("丙", "06"), ("丁", "06")] {
            try folder.photo("\(name)/a.png", taken: "2026:01:01 10:00:\(second)")
        }
        try folder.makeLibrary()
        try await app.add(folder)
        let byName = folders
        let same = byName.filter { ["丙", "丁"].contains($0) }

        app.model.sortFolders(by: .newest)
        #expect(folders == ["乙"] + same + ["甲"])
        app.model.sortFolders(ascending: true)
        #expect(folders == ["甲"] + same + ["乙"])
    }

    // MARK: - What a list changes

    @Test func BROWSE_71_1_followsTheNumbersOfANewList() async throws {
        try add([
            "漫畫/甲/a.png": "2025:01:01", "漫畫/甲/b.png": "2025:01:02", "漫畫/乙/a.png": "2024:01:01",
            "漫畫/丙/a.png": "2023:01:01",
        ])
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.folder("漫畫"))
        app.model.sortFolders(by: .count)
        #expect(cards.first == "甲")

        for number in 1...3 { try add(["漫畫/丙/新 \(number).png": "2026:01:0\(number)"]) }
        await app.refresh()

        #expect(cards == ["丙", "甲", "乙"])
        #expect(app.row(.folder("漫畫"))?.inside.map(\.title) == ["丙", "甲", "乙"])
        app.model.sortFolders(by: .newest)
        #expect(cards == ["丙", "甲", "乙"])
        try folder.move("漫畫/丙", to: "丙")
        await app.refresh()
        #expect(cards == ["甲", "乙"])
        #expect(folders == ["丙", "漫畫"])
        #expect(app.model.places == [.folder("漫畫")])
    }

    /// The suggestions under the search field are those of the sidebar, in its order (FILTERBAR-10.4).
    @Test func BROWSE_71_1_sortsTheSuggestionsLikeTheSidebar() async throws {
        try add(["甲/京 1/a.png": "2024:01:01", "甲/京 2/a.png": "2026:01:01", "甲/京 3/a.png": "2025:01:01"])
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.sortFolders(by: .newest)

        await app.search("京")

        #expect(app.model.suggestions.map(\.title) == ["甲 › 京 2", "甲 › 京 3", "甲 › 京 1"])
    }

    // MARK: - The menu, and what is kept

    @Test func BROWSE_71_1_offersTheMenuWhereThereAreFolders() async throws {
        #expect(!app.model.state(of: .folderSortMenu).isEnabled)
        let without = try TestFolder(named: "乙")
        try without.image("a.png")
        try without.makeLibrary()
        try await app.add(without)
        #expect(!app.model.state(of: .folderSortMenu).isEnabled)

        try folder.image("旅行/a.png")
        let secret: [TagPath] = ["分級|限制級"]
        try folder.makeLibrary(tags: secret, restricted: secret, photos: ["旅行/a.png": secret])
        try await app.add(folder)

        let state = app.model.state(of: .folderSortMenu)
        #expect(state.isEnabled)
        #expect(state.title == "排序資料夾" && state.key == nil)
        #expect(state.help.contains("資料夾") && state.help != state.title)

        // It would tell that there is a folder that is not shown.
        await app.perform(.hideRestricted)
        #expect(folders.isEmpty)
        #expect(!app.model.state(of: .folderSortMenu).isEnabled)
    }

    // MARK: - Hidden photos

    /// The order would tell which folder has hidden photos, or newer ones than it shows.
    @Test func BROWSE_71_1_goesByThePhotosThatAreShown() async throws {
        try add([
            "甲/1.png": "2020:01:01", "甲/2.png": "2026:01:01", "甲/3.png": "2026:01:02", "乙/1.png": "2024:01:01",
            "乙/2.png": "2024:01:02", "丙/1.png": "2022:01:01", "秘密/1.png": "2026:01:03",
        ])
        let secret: [TagPath] = ["分級|限制級"]
        try folder.makeLibrary(
            tags: secret, restricted: secret, photos: ["甲/2.png": secret, "甲/3.png": secret, "秘密/1.png": secret])
        try await app.add(folder)
        app.model.sortFolders(by: .count)
        #expect(folders.prefix(2) == ["甲", "乙"])
        app.model.sortFolders(by: .newest)
        #expect(folders == ["秘密", "甲", "乙", "丙"])

        // At once, before the refresh that the switch begins.
        app.model.perform(.hideRestricted)
        #expect(folders == ["乙", "丙", "甲"])
        await app.model.finishWork()
        #expect(folders == ["乙", "丙", "甲"])
        app.model.sortFolders(by: .count)
        #expect(folders.first == "乙")
        #expect(Set(folders) == ["甲", "乙", "丙"])

        let log = ScreenLog(app.model)
        app.model.sortFolders(by: .newest)
        await app.refresh()
        #expect(log.screens.allSatisfy { !$0.names("秘密") })
        #expect(folders == ["乙", "丙", "甲"])
    }

    /// An order from before the photos were hidden would put `京 1` first, which has as many photos then as `京 2`.
    @Test func BROWSE_71_1_suggestsByThePhotosThatAreShown() async throws {
        try add([
            "京 1/a.png": "2024:01:01", "京 1/b.png": "2026:01:01", "京 2/a.png": "2025:01:01", "京 3/a.png": "2026:02:01",
        ])
        let secret: [TagPath] = ["分級|限制級"]
        try folder.makeLibrary(
            tags: secret, restricted: secret, photos: ["京 1/b.png": secret, "京 3/a.png": secret])
        try await app.add(folder)
        app.model.sortFolders(by: .newest)
        await app.search("京")
        #expect(app.model.suggestions.map(\.title) == ["京 1", "京 3", "京 2"])

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        // While nothing is shown yet, nothing is suggested either.
        let suggested = log.screens.map { $0.filters.suggestions.map(\.title) }
        #expect(suggested.allSatisfy { $0 == ["京 2", "京 1"] || $0.isEmpty })
        #expect(app.model.suggestions.map(\.title) == ["京 2", "京 1"])
    }
}
