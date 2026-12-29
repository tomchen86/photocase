import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The panels under the capsules: their options, their numbers, and the tree of tags.
@Suite @MainActor struct FilterPanelTests {
    let app: TestApp
    let folder: TestFolder
    let kyoto: TagPath = "地點|京都"
    let osaka: TagPath = "地點|大阪"
    let night: TagPath = "主題|夜景"
    let comic: TagPath = "漫畫"
    let hutao: TagPath = "角色|原神|胡桃"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - Options

    @Test func FILTERBAR_4_1_countsThePhotosOfEachOption() async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png", .blue)
        try folder.fixture("phone.mov", to: "旅行/c.mov")
        try folder.image("旅行/d.gif", frames: 2)
        try folder.image("e.jpg")
        try folder.makeLibrary(records: [
            "旅行/a.png": RecordValues(title: "海邊", rating: 5),
            "旅行/b.png": RecordValues(tags: [kyoto], title: "海邊", rating: 3),
            "旅行/c.mov": RecordValues(title: "海邊"),
        ])
        try await app.add(folder)
        app.model.show(.folder("旅行"))

        let kinds = try await app.open(.kind)
        #expect(kinds.groups.map(\.title) == ["種類", "格式"])
        #expect(kinds.options == [["照片 2", "動圖 1", "影片 1"], ["PNG 2", "GIF 1", "MOV 1"]])
        #expect(kinds.footer?.contains("或") == true)
        let ratings = ["1 星以上 2", "2 星以上 2", "3 星以上 2", "4 星以上 1", "5 星 1"]
        #expect(try await app.open(.rating).options == [ratings])
        let other = try await app.open(.other)
        #expect(other.options.first?.last == "只看沒有標籤的 3")
        #expect(other.switches == [.hideRestricted])

        await app.search("海邊")
        #expect(try await app.open(.kind).options == [["照片 2", "影片 1"], ["PNG 2", "MOV 1"]])
        await app.search("")
        await app.toggle(.kind(.video))
        #expect(try await app.open(.kind).options == [["照片 2", "動圖 1", "*影片 1"], ["PNG 2", "GIF 1", "MOV 1"]])
        #expect(try await app.open(.rating).options == [ratings])
        app.model.show(.allPhotos)
        #expect(
            try await app.open(.kind).options
                == [["照片 3", "動圖 1", "*影片 1"], ["PNG 2", "GIF 1", "JPG 1", "MOV 1"]])
    }

    @Test func FILTERBAR_4_1_countsOnlyWhatThePlaceShows() async throws {
        for photo in ["旅行/a.png", "旅行/京都/b.png"] { try folder.image(photo) }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        #expect(try await app.open(.kind).options == [["照片 2"], ["PNG 2"]])

        await app.perform(.includeSubfolders)

        #expect(try app.panel(.kind).options == [["照片 1"], ["PNG 1"]])
        await app.toggle(.kind(.photo))
        #expect(app.photos == ["旅行/a.png"])
        #expect(app.model.filterBar?.count == "1 張")
    }

    @Test func FILTERBAR_4_1_setsAnOptionAndTakesItOff() async throws {
        try folder.image("a.png")
        try folder.image("b.png", .blue)
        try folder.image("c.gif", frames: 2)
        try folder.makeLibrary(records: [
            "a.png": RecordValues(title: "海邊", rating: 5), "b.png": RecordValues(title: "海邊", rating: 3),
        ])
        try await app.add(folder)

        try await app.open(.kind)
        for option in [FilterOption.kind(.animated), .format("gif")] {
            app.model.toggle(option)
            await app.model.finishWork()
        }
        #expect(app.photos == ["c.gif"])
        await app.search("海邊")
        #expect(try app.panel(.kind).options == [["照片 2", "*動圖 0"], ["PNG 2", "*GIF 0"]])
        await app.search("")
        for option in [FilterOption.kind(.animated), .format("gif")] {
            app.model.toggle(option)
            await app.model.finishWork()
        }
        #expect(app.photos.count == 3)
        #expect(app.capsules == unsetCapsules)

        try await app.open(.rating)
        for (rating, photos) in [(3, ["a.png", "b.png"]), (5, ["a.png"]), (5, ["a.png", "b.png", "c.gif"])] {
            app.model.toggle(.minimumRating(rating))
            await app.model.finishWork()
            #expect(Set(app.photos) == Set(photos))
            let chosen = try app.panel(.rating).groups.flatMap(\.options).filter(\.isChosen).map(\.option)
            #expect(chosen == (photos.count == 3 ? [] : [.minimumRating(rating)]))
        }
    }

    @Test func FILTERBAR_4_1_leavesThePanelOpen() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        try await app.open(.rating)

        app.model.toggle(.minimumRating(5))
        await app.model.finishWork()
        #expect(app.photos.isEmpty)
        #expect(try app.panel(.rating).options.first?.last == "*5 星 0")

        try folder.image("b.png", .blue)
        try folder.library().set("b.png", at: at("09:00")) { $0.rating = 5 }
        await app.refresh()
        #expect(app.photos == ["b.png"])
        #expect(try app.panel(.rating).options.first?.last == "*5 星 1")

        app.model.closePanel()
        #expect(app.model.filterPanel == nil)
        try await app.open(.kind)
        await app.perform(.filter)
        await app.perform(.filter)
        #expect(app.model.filterBar != nil)
        #expect(app.model.filterPanel == nil)
    }

    // MARK: - The tree of tags

    @Test func FILTERBAR_5_1_listsTheTagsThatHavePhotosThere() async throws {
        let (one, both, top) = ("旅行/a.png", "旅行/b.png", "c.png")
        for photo in [one, both, top] { try folder.image(photo) }
        try folder.makeLibrary(
            tags: [hutao, "角色|原神|鍾離", osaka, comic],
            photos: [PhotoPath(one): [hutao], PhotoPath(both): [hutao, comic], PhotoPath(top): [osaka]])
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        await app.choose(hutao)

        let panel = try await app.open(.tags)
        let ofCharacters = ["角色 2 (1)", "  原神 2 (1)", "    ✓胡桃 2"]
        #expect(panel.lines.sorted() == (ofCharacters + ["漫畫 1"]).sorted())
        #expect(panel.tags?.lines.map(\.tag) == app.model.allTags.compactMap(\.tag).filter { $0 != "地點" })
        #expect(panel.allLines.allSatisfy { !$0.isOpen })
        app.model.pressName(of: "角色")
        #expect(try app.panel(.tags).allLines.filter(\.isOpen).map(\.tag) == ["角色"])
        app.model.closePanel()
        #expect(try await app.open(.tags).allLines.allSatisfy { !$0.isOpen })
        await app.search("漫")
        #expect(try app.panel(.tags).lines.sorted() == ["    ✓胡桃 1", "  原神 1 (1)", "漫畫 1", "角色 1 (1)"].sorted())
        await app.search("")

        app.model.show(.allPhotos)
        await app.choose(osaka, .excluded)
        app.model.show(.folder("旅行"))
        let lines = try await app.open(.tags).lines
        #expect(lines.contains("地點 0 (1)") && lines.contains("  ✕大阪 0"), "\(lines)")
        #expect(!lines.contains { $0.contains("鍾離") })
    }

    @Test func FILTERBAR_5_1_looksForATag() async throws {
        for photo in ["a.png", "b.png"] { try folder.image(photo) }
        try folder.makeLibrary(tags: [hutao, comic], photos: ["a.png": [hutao], "b.png": [hutao, comic]])
        try await app.add(folder)
        try await app.open(.tags)

        for (text, lines) in [
            ("胡", ["角色 › 原神 › 胡桃 2"]), ("原", ["角色 › 原神 2"]), ("沒有", []), ("", ["漫畫 1", "角色 2"]),
        ] {
            app.model.findTags(text)
            await app.model.finishWork()

            let tags = try #require(try app.panel(.tags).tags)
            #expect(tags.searchText == text)
            #expect(tags.lines.map { "\($0.title) \($0.count ?? -1)" }.sorted() == lines, "for \(text)")
            #expect((tags.emptyText != nil) == lines.isEmpty, "for \(text)")
            if lines.isEmpty {
                #expect(["找不到", text].allSatisfy(tags.emptyText.map { $0.contains } ?? { _ in false }))
            }
        }

        // Nothing is inside a line that was found.
        app.model.findTags("原")
        app.model.pressName(of: "角色|原神")
        await app.model.finishWork()
        #expect(try app.panel(.tags).line("角色|原神")?.state == .required)
        app.model.closePanel()
        let tags = try #require(try await app.open(.tags).tags)
        #expect(tags.searchText.isEmpty)
        #expect(tags.lines.count == 2)
    }

    // MARK: - Choosing tags

    @Test func FILTERBAR_6_1_goesFromRequiredToExcludedToOff() async throws {
        for photo in ["a.png", "b.png", "c.png"] { try folder.image(photo) }
        try folder.makeLibrary(tags: [kyoto, osaka], photos: ["a.png": [kyoto], "b.png": [osaka]])
        try await app.add(folder)
        let footer = try await app.open(.tags).footer ?? ""
        #expect(["要有", "不要有", "分類", "張"].filter { !footer.contains($0) } == [], "\(footer)")

        let steps: [(TagChoices.State, String, in: Set<String>, ofKyoto: Set<String>)] = [
            (.required, "要有", ["a.png", "b.png"], ["a.png"]), (.excluded, "不要有", ["c.png"], ["b.png", "c.png"]),
            (.off, "不管", ["a.png", "b.png", "c.png"], ["a.png", "b.png", "c.png"]),
        ]
        var helps: Set<String> = []
        for (state, text, photos, _) in steps {
            app.model.pressBox(of: "地點")
            await app.model.finishWork()
            let line = try #require(try app.panel(.tags).line("地點"))
            #expect(line.state == state && line.stateText == text)
            #expect(Set(app.photos) == photos)
            helps.insert(line.help)
        }
        #expect(helps.count == 3 && !helps.contains(""))

        for isOpen in [true, false] {
            app.model.pressName(of: "地點")
            await app.model.finishWork()
            let line = try #require(try app.panel(.tags).line("地點"))
            #expect(line.isOpen == isOpen && line.state == .off)
            #expect(app.photos.count == 3)
        }

        app.model.pressName(of: "地點")
        for (state, text, _, photos) in steps {
            app.model.pressName(of: kyoto)
            await app.model.finishWork()
            let line = try #require(try app.panel(.tags).line(kyoto))
            #expect(line.state == state && line.stateText == text)
            #expect(Set(app.photos) == photos)
            #expect(try app.panel(.tags).line("地點")?.isOpen == true)
        }
    }

    @Test func FILTERBAR_7_1_requiresAllOrAny() async throws {
        for photo in ["a.png", "b.png", "c.png"] { try folder.image(photo) }
        try folder.makeLibrary(
            tags: [kyoto, night], photos: ["a.png": [kyoto, night], "b.png": [kyoto], "c.png": [night]])
        try await app.add(folder)
        try await app.open(.tags)

        func check(canChoose: Bool, _ requirement: PhotoFilter.TagRequirement, _ photos: Set<String>) throws {
            let tags = try #require(try app.panel(.tags).tags)
            #expect(tags.requirements.map(\.title) == ["全部都有", "有其中一個"])
            #expect(tags.requirements.map(\.value) == [.all, .any])
            #expect(tags.canChooseRequirement == canChoose)
            #expect(tags.requirement == requirement)
            #expect(Set(app.photos) == photos)
        }
        try check(canChoose: false, .all, ["a.png", "b.png", "c.png"])
        app.model.pressBox(of: kyoto)
        await app.model.finishWork()
        try check(canChoose: false, .all, ["a.png", "b.png"])
        app.model.pressBox(of: night)
        await app.model.finishWork()
        try check(canChoose: true, .all, ["a.png"])
        app.model.require(.any)
        await app.model.finishWork()
        try check(canChoose: true, .any, ["a.png", "b.png", "c.png"])
    }
}

extension PlaceRow {
    fileprivate var tag: TagPath? {
        if case .tag(let tag) = place { tag } else { nil }
    }
}
