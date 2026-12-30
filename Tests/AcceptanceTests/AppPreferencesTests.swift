import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the app keeps on the device.
@Suite @MainActor struct AppPreferencesTests {
    /// The preferences as they show on the screen.
    struct Shown: Equatable {
        var size: Int
        var isSquare: Bool?
        var withSubfolders: Bool?
        var hidesRestricted: Bool?
        var hasRow: Bool
        var folded: [SidebarSection.Kind]
        var order: PhotoOrder

        @MainActor init(_ app: TestApp) {
            size = app.model.layout.size
            isSquare = app.model.state(of: .square).isOn
            withSubfolders = app.model.state(of: .includeSubfolders).isOn
            hidesRestricted = app.model.state(of: .hideRestricted).isOn
            hasRow = app.model.filterBar != nil
            folded = app.model.sidebar.filter(\.isFolded).map(\.kind)
            order = app.model.sortMenu.order
        }

        init(
            size: Int, isSquare: Bool, withSubfolders: Bool, hidesRestricted: Bool, hasRow: Bool,
            folded: [SidebarSection.Kind], order: PhotoOrder
        ) {
            self.size = size
            self.isSquare = isSquare
            self.withSubfolders = withSubfolders
            self.hidesRestricted = hidesRestricted
            self.hasRow = hasRow
            self.folded = folded
            self.order = order
        }
    }

    @Test func BROWSE_3_10_keepsThePreferencesAndTheOpenLibrary() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] {
            try folder.makeLibrary()
            try folder.image("旅行/a.png")
            try await app.add(folder)
        }
        try await app.open("甲")
        #expect(app.model.state(of: .playsAnimated).isOn == false)
        #expect(
            Shown(app)
                == Shown(
                    size: 2, isSquare: true, withSubfolders: true, hidesRestricted: false, hasRow: true, folded: [],
                    order: PhotoOrder(.taken, ascending: false)))

        app.model.show(.folder("旅行"))
        app.model.perform(.includeSubfolders)
        app.model.perform(.square)
        app.model.perform(.playsAnimated)
        app.model.perform(.larger)
        app.model.perform(.filter)
        app.model.fold(.folders, true)
        app.model.sort(by: .rating)
        app.model.sort(ascending: true)
        await app.perform(.hideRestricted)
        let changed = Shown(
            size: 3, isSquare: false, withSubfolders: false, hidesRestricted: true, hasRow: false, folded: [.folders],
            order: PhotoOrder(.rating, ascending: true))
        #expect(Shown(app) == changed)

        await app.restart()

        #expect(Shown(app) == changed)
        #expect(app.model.state(of: .playsAnimated).isOn == true)
        #expect(app.libraries == ["*甲", "乙"])
        #expect(app.model.places == [.allPhotos])
        #expect(app.photos == ["旅行/a.png"])
        try await app.open("乙")
        #expect(app.model.state(of: .playsAnimated).isOn == true)
    }

    @Test func BROWSE_3_10_beginsWithThreeColumnsOnAnIPhone() async throws {
        let folder = try TestFolder(named: "甲")
        try folder.makeLibrary()
        try folder.image("a.png")
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        #expect(app.model.layout.size == 3 && app.model.layout.columns == 3)
        app.model.perform(.smaller)
        await app.restart()
        #expect(app.model.layout.size == 2 && app.model.layout.columns == 4)

        // The window of an iPad can be as narrow, and has one size for each width.
        let iPad = try TestApp(.iPad)
        iPad.setNarrow(true)
        #expect(iPad.model.layout.size == 2)
    }

    /// A preference that is new must not cost the list of libraries.
    @Test func BROWSE_3_10_readsWhatAnEarlierVersionKept() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "甲")
        try folder.makeLibrary()
        try folder.image("旅行/a.png")
        try await app.add(folder)
        app.model.perform(.larger)
        app.model.perform(.square)
        app.model.perform(.playsAnimated)
        app.model.fold(.folders, true)
        app.model.sort(by: .rating)
        app.model.sortFolders(by: .count)
        await app.model.finishWork()

        let file = try #require(app.own.contents.first { app.own.json($0)?["libraries"] != nil })
        // What the version before the row of capsules wrote.
        let known: Set = ["libraries", "size", "isSquare", "withSubfolders", "hidesRestricted", "folded"]
        var kept = try #require(app.own.json(file)).filter { known.contains($0.key) }
        try #require(Set(kept.keys) == known)
        // Those of a library, before the folders had an order.
        let ofALibrary: Set = ["id", "access", "name", "above", "isMissing", "path", "sortedBy", "isAscending"]
        let libraries = try #require(kept["libraries"] as? [[String: Any]])
        kept["libraries"] = libraries.map { $0.filter { ofALibrary.contains($0.key) } }
        try JSONSerialization.data(withJSONObject: kept).write(to: app.own.url.appendingPathComponent(file))
        app.startAgain()
        await app.model.finishWork()

        #expect(app.libraries == ["*甲"])
        #expect(
            Shown(app)
                == Shown(
                    size: 3, isSquare: false, withSubfolders: true, hidesRestricted: false, hasRow: true,
                    folded: [.folders], order: PhotoOrder(.rating, ascending: false)))
        #expect(app.model.folderSortMenu.order == FolderOrder(.name, ascending: true))
        #expect(app.model.state(of: .loop).isOn == true && app.model.skipSeconds == 5)
        #expect(app.model.state(of: .playsAnimated).isOn == false)
        #expect(app.photos == ["旅行/a.png"])
    }

    @Test func BROWSE_3_10_keepsHowVideosPlay() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] {
            try folder.fixture("phone.mov", to: "a.mov")
            try folder.makeLibrary()
            try await app.add(folder)
        }
        func shown() -> (loops: Bool?, skip: Int) { (app.model.state(of: .loop).isOn, app.model.skipSeconds) }
        #expect(shown() == (true, 5))
        try app.view("a.mov")
        _ = try await app.drawing()
        app.model.perform(.loop)
        app.model.setSkipSeconds(30)

        await app.restart()
        #expect(shown() == (false, 30))
        try await app.open("甲")
        #expect(shown() == (false, 30))
    }

    /// Where a person wants the photos right below the title, they do not say so in each folder and at each start.
    @Test func BROWSE_3_10_keepsHowTheFoldersAreShown() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] {
            try folder.image("旅行/京都/a.png")
            try folder.image("旅行/京都/b.png")
            try folder.image("旅行/大阪/c.png")
            try folder.image("作品/d.png")
            try folder.makeLibrary(tags: ["地點|京都"], photos: ["作品/d.png": ["地點|京都"]])
            try await app.add(folder)
        }
        /// Whether the folders above the photos are folded, whether the tags there are, and the order of the folders.
        func shown() -> (folders: Bool, tags: Bool, order: FolderOrder) {
            app.model.show(.tag("地點"))
            let tags = app.model.grid.isInsideFolded
            app.model.show(.folder("旅行"))
            return (app.model.grid.isInsideFolded, tags, app.model.folderSortMenu.order)
        }
        #expect(shown() == (false, false, FolderOrder(.name, ascending: true)))

        try await app.open("甲")
        app.model.sortFolders(by: .count)
        app.model.show(.folder("旅行"))
        app.model.foldInside(true)

        for _ in 0..<2 {
            try await app.open("甲")
            #expect(shown() == (true, false, FolderOrder(.count, ascending: false)))
            #expect(app.model.grid.inside.map(\.title) == ["京都", "大阪"])
            #expect(app.model.sidebar.last?.rows.map(\.title) == ["旅行", "作品"])
            try await app.open("乙")
            #expect(shown() == (true, false, FolderOrder(.name, ascending: true)))
            await app.restart()
        }
        try await app.open("甲")
        app.model.sortFolders(by: .newest)
        app.model.sortFolders(ascending: true)
        app.model.show(.tag("地點"))
        app.model.foldInside(true)
        app.model.show(.folder("旅行"))
        app.model.foldInside(false)
        await app.restart()
        #expect(shown() == (false, true, FolderOrder(.newest, ascending: true)))
    }

    @Test func BROWSE_3_10_keepsAnOrderForEachLibrary() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] { try folder.makeLibrary(pages: 2, beside: "a") }
        try await app.add(first)
        app.model.sort(by: .filename)
        app.model.perform(.larger)
        app.model.perform(.stackSets)
        try await app.add(second)
        #expect(app.model.sortMenu.order == PhotoOrder(.taken, ascending: false))
        app.model.sort(by: .rating)
        // Off, and on again.
        for _ in 1...2 { app.model.perform(.stackSets) }

        for _ in 0..<2 {
            try await app.open("甲")
            #expect(app.model.sortMenu.order == PhotoOrder(.filename, ascending: true))
            #expect(app.model.layout.size == 3)
            #expect(app.model.state(of: .stackSets).isOn == false && app.things.count == 3)
            try await app.open("乙")
            #expect(app.model.sortMenu.order == PhotoOrder(.rating, ascending: false))
            #expect(app.model.layout.size == 3)
            #expect(app.model.state(of: .stackSets).isOn == true && app.things.count == 2)
            await app.restart()
        }
    }

    /// What an earlier version kept of a library says nothing of stacks.
    @Test func BROWSE_3_10_stacksSetsWhereNothingIsKeptOfThem() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "甲")
        try folder.makeLibrary(pages: 2, beside: "a")
        try await app.addSorted(folder)
        app.model.perform(.stackSets)
        await app.model.finishWork()

        let file = try #require(app.own.contents.first { app.own.json($0)?["libraries"] != nil })
        var kept = try #require(app.own.json(file))
        let known: Set = ["id", "access", "name", "above", "isMissing", "path", "sortedBy", "isAscending"]
        let libraries = try #require(kept["libraries"] as? [[String: Any]])
        #expect(libraries.contains { !Set($0.keys).isSubset(of: known) }, "the switch is not kept")
        kept["libraries"] = libraries.map { $0.filter { known.contains($0.key) } }
        kept = kept.filter {
            ["libraries", "size", "isSquare", "withSubfolders", "hidesRestricted", "folded"].contains($0.key)
        }
        try JSONSerialization.data(withJSONObject: kept).write(to: app.own.url.appendingPathComponent(file))
        app.startAgain()
        await app.model.finishWork()

        #expect(app.libraries == ["*甲"])
        #expect(app.model.sortMenu.order == PhotoOrder(.filename, ascending: true))
        #expect(app.things == ["漫畫 2 頁", "a.png"])
    }

    @Test func BROWSE_3_10_keepsOfALibraryOnlyWhatTheCoreDoes() async throws {
        let app = try TestApp(.mac)
        let folder = try TestFolder(named: "照片")
        try folder.image("旅行/IMG_4711.png")
        try folder.makeLibrary(tags: ["地點|京都"], pins: ["地點|京都"], photos: ["旅行/IMG_4711.png": ["地點|京都"]])
        var library = try folder.library()
        try library.set("旅行/IMG_4711.png", at: at("08:30")) { $0.title = "清水寺" }
        _ = try await library.refresh()
        try await app.add(folder)

        app.model.show(.folder("旅行"))
        app.model.press("旅行/IMG_4711.png")
        app.model.show(.tag("地點|京都"))
        try await app.openSettings()
        app.model.restrict("地點|京都")
        await app.saveSettings()
        try #require(app.model.settings == nil)

        let names = ["IMG_4711", "清水寺", "京都", "旅行"]
        #expect(app.own.has("app.json"))
        for name in names {
            let files = app.own.files(holding: name)
            #expect(!files.isEmpty && files.allSatisfy { $0.hasPrefix("library-files/") }, "\(name) is in \(files)")
        }
        // The save went to this device's log.
        let id = try #require(app.own.text("device-id")).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(folder.contents.contains("_photocase/logs/\(id)/"))

        try await app.remove("照片")
        for name in names { #expect(app.own.files(holding: name) == []) }
    }
}
