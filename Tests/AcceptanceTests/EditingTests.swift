import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Changing an open photo in its details.
@Suite @MainActor struct EditingTests {
    let app: TestApp
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// Opens the library, its photos by filename, and then one of them with its details.
    private func open(_ photo: PhotoPath, hiding: Bool = false) async throws {
        try await app.add(folder)
        app.model.sort(by: .filename)
        if hiding { app.model.perform(.hideRestricted) }
        await app.model.finishWork()
        try app.view(photo)
        _ = try app.details()
    }

    /// Types a text into a field that shows another one, and stays in it.
    private func type(_ text: String, in field: EditedText) {
        app.model.beginTyping(field)
        app.model.type(text)
    }

    private func recorded(_ photo: PhotoPath) throws -> RecordValues? {
        try folder.library(as: nil).values(of: photo)
    }

    // MARK: - Saving

    @Test func EDITING_1_1_savesEachKindOfChange() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["旅行/a.png": ["海邊"]])
        try await open("旅行/a.png")
        #expect(app.model.viewer?.canChange == true)

        app.model.rate(4)
        app.model.add("地點|京都")
        app.model.takeOff("海邊")
        for (field, text) in [
            (EditedText.title, "清水寺"), (.description, "雨後"), (.source, "https://example.com/1"),
        ] {
            type(text, in: field)
            app.model.endTyping()
        }

        let details = try app.details()
        #expect(details[.rating]?.text == "4")
        #expect(details[.tags]?.places.map(\.place) == [.tag("地點|京都")])
        #expect(details[.title]?.text == "清水寺")
        #expect(details[.description]?.text == "雨後")
        #expect(details[.source]?.address?.absoluteString == "https://example.com/1")
        await app.model.finishWork()
        let expected = RecordValues(
            tags: ["地點|京都"], title: "清水寺", description: "雨後", rating: 4, source: "https://example.com/1")
        #expect(try recorded("旅行/a.png") == expected)
        let logs = folder.contents.filter { $0.hasPrefix("_photocase/logs/") }.compactMap(folder.text)
        #expect(logs.contains { $0.contains("清水寺") })
        #expect(app.model.notice == nil)
    }

    enum Moment: CaseIterable {
        case leavesTheField, goesOn, closes, goesToAPlace, opensAnotherLibrary, leavesTheApp, waits
    }

    @Test(arguments: Moment.allCases)
    func EDITING_1_1_savesATextThatIsBeingTyped(moment: Moment) async throws {
        let other = try TestFolder(named: "別的")
        try other.image("z.png")
        try other.makeLibrary()
        try await app.add(other)
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary()
        try await open("a.png")
        type("清水寺", in: .title)
        #expect(try app.details()[.title]?.text == "清水寺")
        await app.model.finishWork()
        #expect(try recorded("a.png") == nil)

        switch moment {
        case .leavesTheField: app.model.endTyping()
        // With a swipe, or a press in the row: the keys are for the text.
        case .goesOn: app.model.jump(to: "b.png")
        case .closes: app.model.perform(.back)
        case .goesToAPlace: app.model.show(.untagged)
        case .opensAnotherLibrary: app.model.open(try app.entry("別的").id)
        case .leavesTheApp: app.model.leaveFront()
        case .waits:
            app.clock.advance(by: .milliseconds(1900))
            try await Task.sleep(for: .milliseconds(200))
            await app.model.finishWork()
            #expect(try recorded("a.png") == nil)
            #expect(try await app.wait { folder.writtenRecord("a.png") != nil })
            #expect(app.model.viewer?.typing == .title)
        }

        await app.model.finishWork()
        #expect(try recorded("a.png")?.title == "清水寺")
        #expect(try recorded("b.png") == nil)
    }

    enum Going: CaseIterable { case hiddenByTheSwitch, restrictedElsewhere, deleted }

    /// Nobody left the field, and the two seconds are not over.
    @Test(arguments: Going.allCases)
    func EDITING_1_1_savesATextWhosePhotoGoes(going: Going) async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        let isRestricted = going == .hiddenByTheSwitch
        try folder.makeLibrary(
            tags: [restricted], restricted: [restricted], photos: isRestricted ? ["a.png": [restricted]] : [:])
        try await open("a.png", hiding: going == .restrictedElsewhere)
        type("清水寺", in: .title)

        switch going {
        case .hiddenByTheSwitch: app.model.perform(.hideRestricted)
        case .restrictedElsewhere:
            try folder.library(as: iPhone).set("a.png", at: at("09:00")) { $0.tags = [restricted] }
            await app.refresh()
        case .deleted:
            try folder.remove("a.png")
            await app.refresh()
        }

        #expect(app.viewed == "b.png")
        #expect(app.model.viewer?.typing == nil)
        await app.model.finishWork()
        if going == .deleted {
            #expect(app.model.notice?.text.contains("清水寺") == true)
        } else {
            #expect(try recorded("a.png") == RecordValues(tags: [restricted], title: "清水寺"))
        }
        #expect(try recorded("b.png") == nil)
    }

    @Test func EDITING_1_1_hasAllOfTheSourceInItsField() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try folder.library().set("a.png", at: at("08:30")) { $0.source = "https://example.com/works/1" }
        try await open("a.png")
        #expect(try app.details()[.source]?.text == "example.com")

        app.model.beginTyping(.source)
        #expect(try app.details()[.source]?.text == "https://example.com/works/1")
        app.model.type("https://example.com/works/2")
        #expect(try app.details()[.source]?.text == "https://example.com/works/2")
        app.model.endTyping()

        #expect(try app.details()[.source]?.text == "example.com")
        await app.model.finishWork()
        #expect(try recorded("a.png")?.source == "https://example.com/works/2")
    }

    @Test func EDITING_2_1_writesOnlyWhatWasTouched() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["海邊"]])
        try folder.library().set("a.png", at: at("08:30")) { $0.title = "甲" }
        try await open("a.png")
        #expect(try app.details()[.title]?.text == "甲")
        try folder.library(as: iPhone).set("a.png", at: at("09:00")) {
            $0.tags = ["夜景"]
            $0.title = "乙"
        }

        app.model.add("地點|京都")
        await app.model.finishWork()

        #expect(try recorded("a.png") == RecordValues(tags: ["夜景", "地點|京都"], title: "乙"))
        #expect(try app.details()[.title]?.text == "乙")
        #expect(try app.details()[.tags]?.places.map(\.title) == ["夜景", "京都"])
    }

    /// What the library's own files hold, but for its cache.
    private func texts() -> [String: String] {
        folder.contents.filter { !$0.contains("/cache/") }.reduce(into: [:]) { $0[$1] = folder.text($1) }
    }

    @Test func EDITING_2_1_writesNothingWhereNothingWasChanged() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(photos: ["a.png": ["海邊"]])
        try await open("a.png")
        #expect(app.model.viewer?.canChange == true)
        let before = texts()

        app.model.beginTyping(.title)
        #expect(app.model.viewer?.typing == .title)
        app.model.endTyping()
        type("甲", in: .title)
        app.model.type("")
        app.model.endTyping()
        app.model.add("海邊")
        app.model.takeOff("夜景")
        app.model.rate(0)
        await app.model.finishWork()

        #expect(texts() == before)
    }

    @Test func EDITING_2_1_keepsWhatIsBeingTyped() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await open("a.png")
        type("雨", in: .description)
        try folder.library(as: iPhone).set("a.png", at: at("09:00")) {
            $0.rating = 5
            $0.description = "晴"
        }

        await app.refresh()

        #expect(try app.details()[.description]?.text == "雨")
        #expect(try app.details()[.rating]?.text == "5")
        app.model.type("雨後")
        app.model.endTyping()
        await app.model.finishWork()
        #expect(try recorded("a.png") == RecordValues(description: "雨後", rating: 5))
    }

    // MARK: - Tags

    private func openWithTokyo() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(
            tags: ["作品|新東京", "東京名勝|塔", "地點|京都", "地點|東京"], photos: ["a.png": ["地點|京都"]])
        try await open("a.png")
    }

    @Test func EDITING_4_1_offersTagsForAName() async throws {
        try await openWithTokyo()
        let rows: [(text: String, tags: [TagPath], isNew: Bool)] = [
            ("東", ["地點|東京", "作品|新東京", "東京名勝|塔"], true),
            ("东京", ["地點|東京", "作品|新東京", "東京名勝|塔"], false),
            ("新", ["作品|新東京"], true), ("京都", [], false), ("海邊", [], true), ("", [], false), ("  ", [], false),
        ]
        for row in rows {
            app.model.typeTag(row.text)
            let entry = try #require(app.model.viewer?.tagEntry)
            #expect(entry.text == row.text)
            #expect(entry.offered.map(\.place) == row.tags.map { .tag($0) }, "\(row.text)")
            #expect(entry.new == (row.isNew ? "新增「\(row.text)」" : nil))
        }
        app.model.typeTag("東")
        #expect(app.model.viewer?.tagEntry.offered.map(\.detail) == ["地點", "作品", "東京名勝"])
    }

    @Test func EDITING_4_1_offersEightTagsAtMost() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: (1...20).map { TagPath("地點|車站\($0)") })
        try await open("a.png")

        app.model.typeTag("車站")

        #expect(app.model.viewer?.tagEntry.offered.map(\.title) == (1...8).map { "車站\($0)" })
    }

    @Test func EDITING_4_1_addsATagWithReturn() async throws {
        try await openWithTokyo()

        for text in ["东京", "海邊"] {
            app.model.typeTag(text)
            app.model.addTypedTag()
            #expect(app.model.viewer?.tagEntry == TagEntry())
        }
        await app.model.finishWork()

        #expect(try recorded("a.png")?.tags == ["地點|京都", "地點|東京", "海邊"])
        #expect(try !folder.library(as: nil).tagList.tags.contains("海邊"))
        app.model.typeTag("a|b")
        app.model.addTypedTag()
        #expect(app.model.viewer?.tagEntry.text == "a|b")
        #expect(app.model.viewer?.tagEntry.problem?.contains("|") == true)
        await app.model.finishWork()
        #expect(try recorded("a.png")?.tags.count == 3)
    }

    /// The photo goes with a swipe, or by itself, just before Return is pressed.
    @Test func EDITING_4_1_givesNoOtherPhotoATagThatWasBeingTyped() async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try folder.makeLibrary(categories: ["地點"])
        try await open("a.png")
        app.model.beginTyping(.tag)
        app.model.typeTag("京都")
        app.model.jump(to: "b.png")
        #expect(app.model.viewer?.tagEntry.text == "")
        app.model.addTypedTag()

        app.model.beginTyping(.tag)
        app.model.typeTag("奈良")
        try folder.remove("b.png")
        await app.refresh()
        #expect(app.viewed == "c.png")
        #expect(app.model.viewer?.tagEntry.text == "")
        app.model.addTypedTag()
        app.model.addTypedTag(in: "地點")
        await app.model.finishWork()

        #expect(try recorded("b.png") == nil)
        #expect(try recorded("c.png") == nil)
    }

    @Test func EDITING_5_1_picksTagsByCategory() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都", "地點|大阪"], photos: ["a.png": ["地點|京都"]])
        try await open("a.png")
        func places() throws -> [Place]? { try app.details()[.tags]?.places.map(\.place) }
        #expect(outline(app.model.allTags) == ["地點 1", "  京都 1", "  大阪 0"])

        app.model.pick("地點", for: "a.png")
        #expect(try places() == [.tag("地點|京都")])
        app.model.pick("地點|大阪", for: "a.png")
        #expect(try places() == [.tag("地點|京都"), .tag("地點|大阪")])
        app.model.pick("地點|京都", for: "a.png")
        #expect(try places() == [.tag("地點|大阪")])
        await app.model.finishWork()
        #expect(try recorded("a.png")?.tags == ["地點|大阪"])
    }

    /// The tree can still be on the screen for a moment, and cover the photo that is open now.
    @Test func EDITING_5_1_picksNothingForAPhotoThatWent() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"])
        try await open("a.png")
        try folder.remove("a.png")
        await app.refresh()
        #expect(app.viewed == "b.png")

        app.model.pick("地點|京都", for: "a.png")
        await app.model.finishWork()

        #expect(try recorded("b.png") == nil)
        #expect(try app.details()[.tags]?.places == [])
        app.model.pick("地點|京都", for: "b.png")
        await app.model.finishWork()
        #expect(try recorded("b.png")?.tags == ["地點|京都"])
    }

    @Test(arguments: ["奈良", "京都"])
    func EDITING_5_1_makesATagInACategory(name: String) async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"])
        try await open("a.png")
        app.model.typeTag(name)

        app.model.addTypedTag(in: "地點")
        await app.model.finishWork()

        let tag = TagPath(names: ["地點", name])
        #expect(try recorded("a.png")?.tags == [tag])
        let tags = try folder.library(as: nil).tagList.tags
        #expect(tags == (name == "京都" ? ["地點|京都"] : ["地點|京都", tag]))
        #expect(app.model.viewer?.tagEntry == TagEntry())
    }

    @Test func EDITING_5_1_offersTheCategoriesThatCanTakeAName() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(
            tags: ["地點|京都", "角色|原神|雷電將軍", "分級|限制級|血腥"], restricted: ["分級|限制級"])
        try await open("a.png", hiding: true)

        app.model.typeTag("原神")

        #expect(app.model.viewer?.tagEntry.categories.map(\.place) == [.tag("地點"), .tag("角色|原神"), .tag("分級")])
        app.model.typeTag("")
        #expect(app.model.viewer?.tagEntry == TagEntry())
    }

    // MARK: - Restricted tags

    @Test func EDITING_6_1_offersNoRestrictedTagWhileHiding() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: [restricted, "分級|全年齡"], restricted: [restricted])
        try await open("a.png")
        app.model.typeTag("限")
        #expect(app.model.viewer?.tagEntry.offered.map(\.place) == [.tag(restricted)])

        await app.perform(.hideRestricted)

        for text in ["限", "限制級"] {
            app.model.typeTag(text)
            #expect(app.model.viewer?.tagEntry.offered == [])
            #expect(app.model.viewer?.tagEntry.new == "新增「\(text)」")
        }
        #expect(!outline(app.model.allTags).contains { $0.contains("限制級") })
        app.model.addTypedTag()
        await app.model.finishWork()
        #expect(try recorded("a.png")?.tags == [restricted])
    }

    @Test func EDITING_6_1_addsTheTagThatIsNotRestrictedFirst() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["分級|秘密", "作品|秘密"], restricted: ["分級|秘密"])
        try await open("a.png", hiding: true)

        app.model.typeTag("秘密")
        #expect(app.model.viewer?.tagEntry.offered.map(\.place) == [.tag("作品|秘密")])
        app.model.addTypedTag()
        await app.model.finishWork()

        #expect(app.viewed == "a.png")
        #expect(try recorded("a.png")?.tags == ["作品|秘密"])
    }

    /// The save finds what another device did, and that it is restricted.
    @Test func EDITING_13_1_hidesWhatASaveFindsRestricted() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.image("c.png")
        try folder.makeLibrary(tags: [restricted, "海邊"], restricted: [restricted], photos: ["c.png": ["海邊"]])
        try await open("a.png", hiding: true)
        app.model.perform(.back)
        #expect(!outline(app.model.allTags).contains("限制級 0"))
        var other = try folder.library(as: iPhone)
        try other.restrict([restricted, "海邊"], at: at("09:00"))
        try other.set("a.png", at: at("09:01")) { $0.tags = ["海邊"] }
        try app.view("a.png")
        _ = try app.details()
        let log = ScreenLog(app.model)

        app.model.rate(4)
        await app.model.finishWork()

        #expect(app.viewed == "b.png")
        #expect(app.photos == ["b.png"])
        #expect(app.model.notice?.text == "「隱藏私密照片」是打開的，所以不再顯示剛才那張照片。")
        #expect(!log.screens.contains { $0.viewer?.details?.contains { $0.text.contains("海邊") } ?? false })
        #expect(try recorded("a.png") == RecordValues(tags: ["海邊"], rating: 4))
    }

    /// The other copy still has the tag, so this one looks like a private photo (PHOTOLIST-39.2).
    @Test func BROWSE_29_2_hidesACopyThatThePersonTookTheTagOff() async throws {
        try folder.image("a.png")
        try folder.copy("a.png", to: "b.png")
        try folder.image("c.png")
        try folder.makeLibrary(
            tags: [restricted], restricted: [restricted], photos: ["a.png": [restricted], "b.png": [restricted]])
        try await open("b.png")
        #expect(app.model.viewer?.restrictedLook == nil)

        app.model.takeOff(restricted)
        await app.model.finishWork()

        #expect(try recorded("b.png")?.tags != [restricted])
        #expect(app.model.viewer?.restrictedLook?.text.contains("「a.png」") == true)
        await app.perform(.hideRestricted)
        #expect(app.viewed == "c.png")
        app.model.perform(.back)
        #expect(app.photos == ["c.png"])
    }

    /// The library was not refreshed since the photo got the tag.
    @Test func BROWSE_29_2_hidesACopyOfAPhotoThatThePersonHadMadePrivate() async throws {
        try folder.image("a.png")
        try folder.copy("a.png", to: "b.png")
        try folder.image("c.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await open("b.png")
        #expect(app.model.viewer?.restrictedLook == nil)
        app.model.jump(to: "a.png")

        app.model.typeTag("限制級")
        app.model.addTypedTag()
        await app.model.finishWork()

        #expect(try recorded("a.png")?.tags == [restricted])
        app.model.jump(to: "b.png")
        #expect(app.model.viewer?.restrictedLook?.text.contains("「a.png」") == true)
        await app.perform(.hideRestricted)
        #expect(app.viewed == "c.png")
        app.model.perform(.back)
        #expect(app.photos == ["c.png"])
    }

    // MARK: - Keys

    static let commands: [Command: (title: String, key: String)] = [
        .rate0: ("清除星等", "⌥0"), .rate1: ("評 1 顆星", "⌥1"), .rate2: ("評 2 顆星", "⌥2"), .rate3: ("評 3 顆星", "⌥3"),
        .rate4: ("評 4 顆星", "⌥4"), .rate5: ("評 5 顆星", "⌥5"), .fewerStars: ("少一顆星", "⌥["),
        .moreStars: ("多一顆星", "⌥]"),
    ]

    @Test func EDITING_8_1_ratesWithTheKeys() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        for (command, expected) in Self.commands {
            let state = app.model.state(of: command)
            #expect(state.title == expected.title)
            #expect(state.key == expected.key)
            #expect(state.help != state.title && state.help.contains(expected.key))
            #expect(!state.isEnabled)
        }
        try app.view("a.png")

        let steps: [(Command, String)] = [
            (.rate3, "3"), (.moreStars, "4"), (.moreStars, "5"), (.moreStars, "5"), (.fewerStars, "4"),
            (.rate0, "沒有評分"),
        ]
        for (command, text) in steps {
            #expect(app.model.state(of: command).isEnabled)
            app.model.perform(command)
            #expect(try app.details()[.rating]?.text == text)
            app.model.perform(.details)
        }
        await app.model.finishWork()
        #expect(try recorded("a.png")?.rating == 0)
    }

    @Test(arguments: [EditedText.title, .tag])
    func EDITING_8_1_leavesTheKeysToTheText(field: EditedText) async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.image("c.png")
        try folder.makeLibrary()
        try await open("b.png")
        app.model.fit(
            "b.png", picture: CGSize(width: 4000, height: 3000), window: CGSize(width: 1000, height: 750),
            screenScale: 2)
        app.model.beginTyping(field)
        if field == .tag { app.model.typeTag("清水寺") } else { app.model.type("清水寺") }
        #expect(app.model.viewer?.typing == field)

        #expect(!app.model.press(.space) && !app.model.press(.up))
        for command in [Command.previous, .next, .actualSize, .rate3] {
            #expect(!app.model.state(of: command).isEnabled)
            app.model.perform(command)
        }
        #expect(app.model.state(of: .details).isEnabled && app.model.state(of: .back).isEnabled)
        #expect(app.viewed == "b.png")
        #expect(app.model.zoom?.scale == 0.25)
        #expect(app.model.press(.escape))
        #expect(app.viewed == "b.png")
        #expect(app.model.viewer?.typing == nil)
        await app.model.finishWork()
        #expect(try recorded("b.png") == (field == .title ? RecordValues(title: "清水寺") : nil))
        #expect(app.model.press(.escape))
        #expect(app.viewed == nil)
    }
}
