import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the app offers while a person types in the search field, what Return does, and what it says of an expression.
@Suite @MainActor struct SearchFieldTests {
    let app: TestApp
    let folder: TestFolder
    let ofWorks: TagPath = "作品|原神"
    let hutao: TagPath = "角色|原神|胡桃"
    let comic: TagPath = "類型|漫畫"
    let raiden: TagPath = "角色|雷電 將軍"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// Adds a library with a photo for each of these lists of tags, all of them in a folder, and one without.
    private func addLibrary(tags: [TagPath] = [], _ photos: [[TagPath]] = []) async throws {
        try folder.image("0.png")
        var records: [PhotoPath: [TagPath]] = [:]
        for (number, tags) in photos.enumerated() {
            try folder.image("旅行/\(number + 1).png")
            records[PhotoPath("旅行/\(number + 1).png")] = tags
        }
        try folder.makeLibrary(tags: tags, photos: records)
        try await app.add(folder)
    }

    private var suggested: [String] { app.model.suggestions.map(\.title) }

    // MARK: - Examples

    static let examples = [
        SearchExample(text: "京都 夜景", meaning: "有京都，也有夜景"),
        SearchExample(text: "京都 OR 大阪", meaning: "有京都，或有大阪"),
        SearchExample(text: "京都 -人物", meaning: "有京都、沒有人物"),
        SearchExample(text: "(京都 OR 大阪) -人物", meaning: "有京都或大阪、沒有人物"),
    ]

    @Test func FILTERBAR_18_1_offersExamplesWhileNothingIsTyped() async throws {
        try await addLibrary([[comic]])
        #expect(app.model.searchExamples == Self.examples)

        await app.search("海")
        #expect(app.model.searchExamples.isEmpty)
        await app.search("")
        #expect(app.model.searchExamples == Self.examples)
        app.model.search("ㄏ", isFinished: false)
        #expect(app.model.searchExamples.isEmpty)
        await app.search("")

        try app.view("旅行/1.png")
        #expect(app.model.searchExamples.isEmpty)
        await app.perform(.back)
        #expect(app.model.viewer == nil && app.model.searchExamples == Self.examples)
        app.model.show(.allTags)
        #expect(app.model.searchExamples.isEmpty)
    }

    /// Whoever sees them learns nothing of the tags that a library has, or that are private.
    @Test(arguments: [true, false])
    func FILTERBAR_18_1_offersTheSameExamplesInEveryLibrary(hasPhotos: Bool) async throws {
        if hasPhotos { try folder.image("a.png") }
        try folder.makeLibrary(restricted: ["地點|京都"], photos: hasPhotos ? ["a.png": ["地點|京都"]] : [:])
        try await app.add(folder)
        await app.perform(.hideRestricted)

        #expect(app.photos.isEmpty)
        #expect(app.model.searchExamples == Self.examples)
    }

    @Test func FILTERBAR_18_1_entersTheExampleThatIsChosen() async throws {
        for name in ["a", "b", "c", "d"] { try folder.image("\(name).png") }
        try folder.makeLibrary(photos: [
            "a.png": ["地點|京都", "主題|夜景"], "b.png": ["地點|京都", "人物|家人"], "c.png": ["地點|大阪"], "d.png": ["主題|夜景"],
        ])
        try await app.add(folder)

        let found: [Set<String>] = [["a.png"], ["a.png", "b.png", "c.png"], ["a.png"], ["a.png", "c.png"]]
        for (example, photos) in zip(Self.examples, found) {
            await app.search("")
            app.model.accept(example)
            #expect(app.model.searchText == example.text)
            await app.model.finishWork()
            #expect(app.model.searchText == example.text)
            #expect(app.model.searchExamples.isEmpty)
            #expect(Set(app.photos) == photos, "\(example.text)")
            #expect(app.capsules == unsetCapsules, "\(example.text)")
        }
    }

    // MARK: - Suggestions

    @Test func FILTERBAR_10_2_suggestsTags() async throws {
        try await addLibrary(
            tags: ["類型|漫遊"], [[ofWorks, hutao], [ofWorks, hutao], [ofWorks, comic], [raiden]])

        for (text, titles) in [
            ("原神", ["作品 › 原神", "角色 › 原神", "角色 › 原神 › 胡桃"]), ("胡", ["角色 › 原神 › 胡桃"]),
            ("雷電 將", ["角色 › 雷電 將軍"]), ("海邊 -漫", ["不含 類型 › 漫畫"]), ("-漫 胡", ["角色 › 原神 › 胡桃"]),
            ("海邊", []), ("-", []), ("", []),
        ] {
            await app.search(text)
            #expect(suggested == titles, "for \(text)")
            #expect(app.model.suggestions.allSatisfy { $0.isExcluded == (text == "海邊 -漫") }, "for \(text)")
        }
    }

    @Test func FILTERBAR_10_2_suggestsEightAtMostAndNoneThatIsChosen() async throws {
        try await addLibrary((1...9).map { number in [TagPath("主題|夜\(number)")] } + [["主題|夜9"]])
        await app.search("夜")
        // The one with two photos, and then as in All Tags.
        #expect(suggested == ["主題 › 夜9"] + (1...7).map { "主題 › 夜\($0)" })

        await app.choose("主題|夜9")
        await app.search("夜")
        #expect(suggested == (1...8).map { "主題 › 夜\($0)" })
    }

    @Test func FILTERBAR_10_2_makesAConditionOfASuggestion() async throws {
        try await addLibrary([[comic], [raiden], [comic, raiden]])

        await app.search("海邊 -漫")
        app.model.accept(try #require(app.model.suggestions.first))
        await app.model.finishWork()
        #expect(app.model.searchText == "海邊")
        #expect(app.capsules == ["種類", "星等", "*不含漫畫", "其他"])

        await app.search("-夜 雷電 將")
        app.model.accept(try #require(app.model.suggestions.first))
        await app.model.finishWork()
        #expect(app.model.searchText == "-夜")
        #expect(try await app.chosenTags() == ["✕類型|漫畫", "✓角色|雷電 將軍"])
        #expect(app.photos == ["旅行/2.png"])

        await app.search("-漫")
        #expect(suggested == [])
        await app.search("漫")
        #expect(suggested == ["類型 › 漫畫"])
    }

    /// The system tells the field what an input method is still at work on.
    @Test func FILTERBAR_14_2_waitsForAWordThatIsNotFinished() async throws {
        try await addLibrary([[comic], [raiden]])
        await app.search("-漫畫 ")
        #expect(Set(app.photos) == ["0.png", "旅行/2.png"])
        #expect(suggested == ["不含 類型 › 漫畫"])

        // On a Mac, the word itself can stand there before it is finished.
        for text in ["-漫畫 ㄌ", "-漫畫 ㄌㄟˊ", "-漫畫 雷"] {
            app.model.search(text, isFinished: false)
            #expect(app.model.searchText == text)
            app.model.submitSearch()
            await app.model.finishWork()
            #expect(app.model.searchText == text)
            #expect(Set(app.photos) == ["0.png", "旅行/2.png"])
            #expect(suggested == ["不含 類型 › 漫畫"])
            #expect(app.capsules == unsetCapsules)
        }

        await app.search("-漫畫 雷")
        #expect(app.photos == ["旅行/2.png"])
        #expect(suggested == ["角色 › 雷電 將軍"])
        app.model.submitSearch()
        await app.model.finishWork()
        #expect(app.model.searchText == "雷")
        #expect(app.capsules == ["種類", "星等", "*不含漫畫", "其他"])
    }

    // MARK: - Return

    @Test func FILTERBAR_11_2_excludesTheTagsThatAreNamed() async throws {
        let ofCharacters: TagPath = "角色|原神"
        try await addLibrary(tags: [comic, "主題|夜景", ofWorks, ofCharacters, raiden])

        for (text, rest, excluded) in [
            ("海邊 -漫畫", "海邊", ["類型|漫畫"]), ("-夜景 海邊 －漫画", "海邊", ["主題|夜景", "類型|漫畫"]),
            ("海邊 -不存在 -漫畫 \"a b\"", "海邊 -不存在 \"a b\"", ["類型|漫畫"]),
            ("-\"雷電 將軍\"", "", ["角色|雷電 將軍"]), ("-原神", "", ["作品|原神", "角色|原神"]),
            ("-漫", "-漫", []), ("漫畫", "漫畫", []), ("海邊", "海邊", []),
        ] {
            await app.search(text)
            app.model.submitSearch()
            #expect(app.model.searchText == rest, "after \(text)")
            await app.model.finishWork()
            #expect(try await app.chosenTags() == Set(excluded.map { "✕" + $0 }), "after \(text)")
            app.model.clearFilters()
        }

        // One that was required is excluded then.
        await app.choose(comic)
        await app.search("-漫畫")
        app.model.submitSearch()
        await app.model.finishWork()
        #expect(try await app.chosenTags() == ["✕類型|漫畫"])
        #expect(app.model.filterBar?.count == "1 張")
    }

    /// A condition on the tag alone would bring back the photo of the folder.
    @Test func FILTERBAR_11_2_leavesAWordThatIsInTheNameOfAFolder() async throws {
        try folder.image("漫畫 2026/a.png")
        try await addLibrary([[comic], [raiden]])
        await app.search("-雷電 -漫画")
        #expect(app.photos == ["0.png"])

        app.model.submitSearch()
        await app.model.finishWork()
        #expect(app.model.searchText == "-雷電 -漫画")
        #expect(app.photos == ["0.png"])
        #expect(app.capsules == unsetCapsules)
    }

    // MARK: - Expressions

    @Test func FILTERBAR_12_2_explainsAnExpression() async throws {
        try await addLibrary([[ofWorks], [comic]])

        let rows: [(String, FilterBar.Expression.State)] = [
            ("(原神 OR 崩壞) -漫畫", .marked), ("#video", .marked), ("原神 OR", .marked), ("#", .unfinished),
            ("原神 #rating>=9 @2025/13", .mistake), ("(原神", .mistake),
        ]
        for (text, state) in rows {
            await app.search(text)
            app.model.submitSearch()
            await app.model.finishWork()

            let read = SearchExpression(text)
            let said = state == .marked ? read.summary : read.problems.first?.explanation
            let capsule = try #require(app.model.filterBar?.expression)
            #expect(capsule.text == said && capsule.state == state, "for \(text)")
            let explained = Self.examples.flatMap { [$0.text, $0.meaning] }
            #expect(explained.filter { !capsule.help.contains($0) } == [], "\(capsule.help)")
            #expect(app.model.suggestions.isEmpty, "for \(text)")
            #expect(app.model.searchText == text)
            #expect(app.capsules == unsetCapsules, "for \(text)")
        }

        await app.search("原神 -漫")
        #expect(app.model.filterBar?.expression == nil)
        #expect(suggested == ["不含 類型 › 漫畫"])
    }

    @Test func FILTERBAR_12_2_showsTheRowForAnExpression() async throws {
        try await addLibrary()
        await app.perform(.filter)
        #expect(app.model.filterBar == nil)

        await app.search("#video")
        #expect(app.model.filterBar?.expression?.text == "#video")
        // The button tells what a press on it changes, though the row is there.
        #expect(app.model.state(of: .filter).isOn == false)
        #expect(app.photos.isEmpty)
        await app.search("")
        #expect(app.model.filterBar == nil)
    }
}
