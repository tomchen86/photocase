import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The folders that the app offers beside the tags while a person types in the search field.
@Suite @MainActor struct FolderSuggestionsTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// An app with a library of these photos, each with its tags.
    private func app(
        on device: Surroundings.Device = .iPad, tags: [TagPath] = [], restricted: [TagPath] = [],
        photos: [PhotoPath: [TagPath]]
    ) async throws -> TestApp {
        let app = try TestApp(device)
        for photo in photos.keys.sorted(by: { $0.path < $1.path }) {
            try folder.image(photo.path, frames: photo.path.hasSuffix(".gif") ? 2 : 1)
        }
        try folder.makeLibrary(tags: tags, restricted: restricted, photos: photos.filter { !$0.value.isEmpty })
        try await app.add(folder)
        return app
    }

    /// What is suggested, with `/` before a folder.
    private func suggested(_ suggestions: [SearchSuggestion]) -> [String] {
        suggestions.map { suggestion in
            if case .folder = suggestion.place { "/" + suggestion.title } else { suggestion.title }
        }
    }

    private func suggested(by app: TestApp) -> [String] { suggested(app.model.suggestions) }

    @Test func FILTERBAR_10_4_suggestsFoldersBesideTags() async throws {
        let (kyoto, tower): (TagPath, TagPath) = ("地點|京都", "主題|京都塔")
        let app = try await app(
            tags: [kyoto, tower],
            photos: [
                "0.png": [], "2026/京都/1.png": [kyoto], "2025/京都/2.png": [tower], "2025/京都/3.png": [tower],
                "京都/夜景/4.png": [], "京都/夜景/8.png": [], "旅行/京都 夜/5.png": [], "旅行/京都 夜/6.png": [], "旅行/京都 夜/7.png": [],
            ])

        for (text, titles) in [
            ("京都", ["地點 › 京都", "/2025 › 京都", "/京都", "/2026 › 京都", "主題 › 京都塔", "/旅行 › 京都 夜"]),
            ("京", ["主題 › 京都塔", "/旅行 › 京都 夜", "地點 › 京都", "/2025 › 京都", "/京都", "/2026 › 京都"]),
            ("京都 夜", ["/旅行 › 京都 夜"]), ("-海邊 夜", ["/旅行 › 京都 夜", "/京都 › 夜景"]), ("2025", ["/2025"]), ("２０２５", ["/2025"]),
            ("海邊 -京", ["不含 主題 › 京都塔", "不含 地點 › 京都"]), ("2025/京都", []), ("旅遊", []), ("(京都)", []),
        ] {
            await app.search(text)
            #expect(suggested(by: app) == titles, "for \(text)")
        }
    }

    /// A tag and a folder can have one name and one path.
    @Test func FILTERBAR_10_4_tellsAFolderFromATag() async throws {
        let app = try await app(photos: ["京都/1.png": ["京都"]])
        await app.search("京都")

        let suggestions = app.model.suggestions
        try #require(suggestions.map(\.place) == [.tag("京都"), .folder("京都")])
        #expect(suggestions.map(\.title) == ["京都", "京都"])
        #expect(suggestions[1].symbol == app.row(.folder("京都"))?.symbol)
        #expect(suggestions[0].symbol != suggestions[1].symbol)
        #expect(suggestions.map(\.spokenTitle) == ["京都", "資料夾 京都"])
    }

    /// Those with the whole name do not stand in turn.
    @Test func FILTERBAR_10_4_suggestsEachNamedTagBeforeTheNamedFolder() async throws {
        let tags: [TagPath] = ["主題|京都", "地點|京都"]
        let app = try await app(tags: tags, photos: ["京都/1.png": tags])
        await app.search("京都")

        #expect(suggested(by: app) == ["主題 › 京都", "地點 › 京都", "/京都"])
    }

    @Test(arguments: [(9, 4, 5, 3), (9, 1, 7, 1), (2, 9, 2, 6), (0, 9, 0, 8)])
    func FILTERBAR_10_4_suggestsEightAtMost(tags: Int, folders: Int, ofTags: Int, ofFolders: Int) async throws {
        var photos: [PhotoPath: [TagPath]] = ["0.png": []]
        for number in 0..<tags { photos[PhotoPath("\(number + 1).png")] = [TagPath("主題|夜\(number + 1)")] }
        for number in 0..<folders { photos[PhotoPath("夜市\(number + 1)/a.png")] = [] }
        let app = try await app(tags: (0..<tags).map { TagPath("主題|夜\($0 + 1)") }, photos: photos)
        await app.search("夜")

        let inTurn = (0..<8).flatMap { turn in
            (turn < ofTags ? ["主題 › 夜\(turn + 1)"] : []) + (turn < ofFolders ? ["/夜市\(turn + 1)"] : [])
        }
        #expect(suggested(by: app) == inTurn)
    }

    /// The one that a person named is never among those that there is no room for.
    @Test func FILTERBAR_10_4_suggestsTheNamedFolderBeforeThoseWithMorePhotos() async throws {
        var photos: [PhotoPath: [TagPath]] = ["夜/a.png": []]
        for number in 1...9 {
            for name in ["a", "b"] { photos[PhotoPath("夜市\(number)/\(name).png")] = [] }
        }
        let app = try await app(photos: photos)
        await app.search("夜")

        #expect(suggested(by: app) == ["/夜"] + (1...7).map { "/夜市\($0)" })
    }

    @Test(arguments: [Surroundings.Device.mac, .iPhone, .iPad])
    func FILTERBAR_10_4_goesToTheFolderThatIsChosen(device: Surroundings.Device) async throws {
        let app = try await app(
            on: device,
            photos: [
                "旅行/京都/a.png": ["主題|夜景"], "旅行/京都/b.png": [], "旅行/京都/c.gif": [], "旅行/d.png": [], "e.png": [],
            ])
        app.model.show(.folder("旅行"))
        await app.toggle(.kind(.photo))
        // An iPhone has the field only there, and its text narrows down no place that is opened from the result.
        let isNarrow = device == .iPhone
        if isNarrow { app.model.choose(.search) }
        await app.search("-夜景 京")

        app.model.accept(try #require(app.model.suggestions.first { $0.place == .folder("旅行/京都") }))
        let text = isNarrow ? "-夜景 京" : "-夜景"
        #expect(app.model.searchText == text)
        await app.model.finishWork()
        #expect(app.model.places == [.folder("旅行"), .folder("旅行/京都")])
        #expect(app.model.grid.title == "京都" && app.model.grid.path == "旅行")
        #expect(app.model.searchText == text)
        #expect(Set(app.photos) == (isNarrow ? ["旅行/京都/a.png", "旅行/京都/b.png"] : ["旅行/京都/b.png"]))
        #expect(app.capsules == ["*照片", "星等", "標籤", "其他"])

        if !isNarrow { await app.search("京") }
        #expect(suggested(by: app) == [])
        await app.perform(.back)
        #expect(app.model.places == [.folder("旅行")])
        #expect(!app.model.state(of: .back).isEnabled)
        #expect(suggested(by: app) == ["/旅行 › 京都"])
        if isNarrow { #expect(app.model.searchText == text && app.photos == ["旅行/京都/b.png"]) }
    }

    // MARK: - Hidden photos

    private func addRestricted() async throws -> TestApp {
        try await app(
            tags: [restricted], restricted: [restricted],
            photos: [
                "0.png": [], "秘密/1.png": [restricted], "秘密/2.png": [restricted], "海邊/3.png": [restricted],
                "海邊/4.png": [restricted], "海邊/5.png": [], "海灘/6.png": [], "海灘/7.png": [],
            ])
    }

    @Test(arguments: [
        ("秘", ["/秘密"], []), ("海", ["/海邊", "/海灘"], ["/海灘", "/海邊"]),
    ])
    func FILTERBAR_10_4_tellsNothingOfAHiddenPhoto(text: String, before: [String], after: [String]) async throws {
        let app = try await addRestricted()
        await app.search(text)
        #expect(suggested(by: app) == before)

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        // While nothing is shown yet, nothing is suggested either.
        #expect(log.screens.map { suggested($0.filters.suggestions) }.allSatisfy { $0 == after || $0.isEmpty })
        #expect(suggested(by: app) == after)
        #expect(!log.screens.contains { $0.names("秘密") })
    }

    @Test func FILTERBAR_10_4_takesTheNameOfAHiddenFolderForNone() async throws {
        let app = try await addRestricted()
        await app.search("秘密")
        #expect(Set(app.photos) == ["秘密/1.png", "秘密/2.png"])
        await app.perform(.hideRestricted)

        var answers: [String] = []
        for name in ["秘密", "不存在"] {
            await app.search(name)
            #expect(app.photos.isEmpty)
            let screen = Screen(app.model)
            answers.append("\((screen.filters, screen.grids, app.model.searchText))".replacing(name, with: "〇"))
        }
        #expect(answers[0] == answers[1])
    }

    /// Another device could have restricted anything there.
    @Test func FILTERBAR_10_4_suggestsNoFolderWhileNothingMayBeShown() async throws {
        let app = try await addRestricted()
        await app.search("海")
        #expect(suggested(by: app) == ["/海邊", "/海灘"])
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        try folder.setReadable(folder.logFile(iPhone), false)
        app.drive.setNotDownloaded([folder.logFile(iPhone)])
        await app.refresh()

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()
        #expect(app.photos.isEmpty)
        #expect(log.screens.allSatisfy { $0.filters.suggestions.isEmpty })
        try folder.setReadable(folder.logFile(iPhone), true)
    }

    /// The system tells the field what an input method is still at work on.
    @Test func FILTERBAR_14_2_suggestsNoFolderForAWordThatIsNotFinished() async throws {
        let app = try await app(photos: ["旅行/1.png": [], "京都/2.png": []])
        await app.search("旅")
        #expect(suggested(by: app) == ["/旅行"])

        app.model.search("京", isFinished: false)
        await app.model.finishWork()
        #expect(suggested(by: app) == ["/旅行"])
        await app.search("京")
        #expect(suggested(by: app) == ["/京都"])
    }
}
