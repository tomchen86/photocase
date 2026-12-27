import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Which photos are selected, by the pointer, the keys, and the fingers.
@Suite @MainActor struct SelectionTests {
    let folder: TestFolder
    let ten = "a b c d e f g h i j"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - The pointer and the keys

    @Test func SELECTION_1_1_selectsWithCommandAndShift() async throws {
        let app = try await TestApp.withPhotos(ten, in: folder)
        let steps: [(what: String, does: () -> Void, selected: String)] = [
            ("⇧ c", { app.model.press("c.png", with: .shift) }, "c"),
            ("⌘ e", { app.model.press("e.png", with: .command) }, "c e"),
            ("⌘ g", { app.model.press("g.png", with: .command) }, "c e g"),
            ("⇧ i", { app.model.press("i.png", with: .shift) }, "c e g h i"),
            ("⇧ e", { app.model.press("e.png", with: .shift) }, "c e f g"),
            ("⌘ f", { app.model.press("f.png", with: .command) }, "c e g"),
            ("⇧ j", { app.model.press("j.png", with: .shift) }, "c e g h i j"),
            ("e", { app.model.press("e.png") }, "e"),
            ("→", { app.model.moveSelection(.right) }, "f"),
            ("⇧→", { app.model.moveSelection(.right, extends: true) }, "f g"),
            ("⇧→", { app.model.moveSelection(.right, extends: true) }, "f g h"),
            ("⇧←", { app.model.moveSelection(.left, extends: true) }, "f g"),
            ("→", { app.model.moveSelection(.right) }, "h"),
        ]
        for step in steps {
            step.does()
            #expect(app.marked == step.selected, "\(step.what)")
        }
        #expect(app.model.inView?.photo == "h.png")
    }

    /// The photo from which ⇧ counts was taken out, and there is none after it.
    @Test func SELECTION_1_1_countsFromTheOneBeforeWhereNoneIsAfter() async throws {
        let app = try await TestApp.withPhotos(ten, in: folder)
        try app.select("b d f")
        app.model.press("f.png", with: .command)
        #expect(app.marked == "b d")

        app.model.press("e.png", with: .shift)
        #expect(app.marked == "b d e")
        app.model.press("f.png", with: .command)
        app.model.press("f.png", with: .command)
        app.model.moveSelection(.right)
        #expect(app.marked == "f")
    }

    /// It counts from the first photo that is selected, and not from the one that was pressed before the frame.
    @Test func SELECTION_1_1_countsFromTheFirstOneAfterAFrame() async throws {
        let app = try await TestApp.withPhotos(ten, in: folder)
        app.model.press("f.png")
        app.frame("a c", with: .command)
        app.model.endFrame()
        #expect(app.marked == "a c f")

        app.model.press("b.png", with: .shift)
        #expect(app.marked == "a b c f")
    }

    @Test func SELECTION_1_1_countsInTheOrderOfTheGrid() async throws {
        try folder.photo("d.png", taken: "2026:08:14 10:00:00")
        try folder.photo("b.png", taken: "2026:08:13 10:00:00")
        try folder.photo("c.png", taken: "2025:08:14 10:00:00")
        try folder.photo("a.png", taken: "2025:08:13 10:00:00")
        try folder.makeLibrary()
        let app = try TestApp(.mac)
        try await app.add(folder)
        try #require(app.photos == ["d.png", "b.png", "c.png", "a.png"])

        app.model.press("b.png")
        app.model.press("a.png", with: .shift)
        #expect(app.marked == "b c a")

        app.model.sort(by: .filename)
        app.model.press("d.png", with: .shift)
        #expect(app.marked == "b c d")
    }

    @Test(arguments: [[], .command, .shift] as [SelectionKeys])
    func SELECTION_2_1_selectsWhatAFrameTouches(keys: SelectionKeys) async throws {
        let app = try await TestApp.withPhotos(ten, in: folder)
        app.model.press("a.png")
        let before = keys.isEmpty ? "" : "a "

        for touched in ["c", "c d f g", "c d"] {
            app.frame(touched, with: keys)
            #expect(app.marked == before + touched)
        }
        app.model.endFrame()
        #expect(app.marked == before + "c d")

        if keys.isEmpty {
            app.model.press("f.png", with: .shift)
            #expect(app.marked == "c d e f")
        }
        app.frame("", with: .command)
        app.model.endFrame()
        #expect(app.marked == (keys.isEmpty ? "c d e f" : "a c d"))
        app.frame("")
        app.model.endFrame()
        #expect(app.marked == "")
        #expect(app.model.selected == nil)
    }

    // MARK: - 選取

    @Test func SELECTION_3_1_selectsWithTaps() async throws {
        let app = try await TestApp.withPhotos("a b c d", in: folder, on: .iPhone)
        app.setSize(0)

        app.model.perform(.select)
        for photo in ["a.png", "c.png", "a.png"] as [PhotoPath] { app.model.press(photo) }
        #expect(app.model.isSelecting)
        #expect(app.marked == "c")
        #expect(app.model.layout.size == 0)
        for _ in 0..<2 { app.model.perform(.larger) }
        app.model.press("d.png")
        #expect(app.marked == "c d")
        #expect(app.viewed == nil)
        #expect(app.model.layout.size == 2)

        app.model.perform(.select)
        #expect(!app.model.isSelecting)
        #expect(app.marked == "")
        app.model.press("d.png")
        #expect(app.viewed == "d.png")
    }

    enum WithKeys: CaseIterable { case all, command, arrow, shift, button }

    @Test(arguments: WithKeys.allCases)
    func SELECTION_3_1_beginsWithAKeyboard(way: WithKeys) async throws {
        let app = try await TestApp.withPhotos("a b c d e", in: folder, on: .iPad)
        if way != .all, way != .command {
            for _ in 0..<2 { app.model.moveSelection(.right) }
            #expect(app.model.selected == "b.png")
            #expect(!app.model.isSelecting)
        }

        switch way {
        case .all: app.model.perform(.selectAll)
        case .command: app.model.press("b.png", with: .command)
        case .arrow: app.model.moveSelection(.right, extends: true)
        case .shift: app.model.press("d.png", with: .shift)
        case .button: app.model.perform(.select)
        }

        #expect(app.model.isSelecting)
        #expect(app.viewed == nil)
        let expected: [WithKeys: String] = [
            .all: "a b c d e", .command: "b", .arrow: "b c", .shift: "b c d", .button: "b",
        ]
        #expect(app.marked == expected[way])
        app.model.press("e.png")
        #expect(app.marked == (way == .all ? "a b c d" : expected[way]! + " e"))
    }

    @Test func SELECTION_3_1_endsWithThePlace() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPad)
        for leave in [
            { app.model.show(.allPhotos) }, { app.model.perform(.showAllTags) }, { app.model.perform(.back) },
        ] {
            app.model.show(.allPhotos)
            app.model.enter(.unfiled)
            try app.select("a b")
            leave()
            #expect(!app.model.isSelecting)
            #expect(app.model.selection.isEmpty)
        }
        // All Photos of another library, with a photo of the same name.
        app.model.show(.allPhotos)
        try app.select("a b")
        let other = try TestFolder(named: "乙")
        try other.image("a.png")
        try other.makeLibrary()
        try await app.add(other)
        try #require(app.photos == ["a.png"])
        #expect(!app.model.isSelecting)
        #expect(app.model.selection.isEmpty)

        let mac = try await TestApp.withPhotos("a b", in: try TestFolder(named: "甲"))
        mac.model.perform(.selectAll)
        #expect(mac.marked == "a b")
        #expect(!mac.model.isSelecting)
    }

    // MARK: - The finger

    @Test(arguments: [
        ("d e f", "b d e f h"), ("d g i e", "b d e h"), ("d c a", "a b c d h"), ("h e a g", "b"),
    ])
    func SELECTION_4_1_selectsUnderTheFinger(way: String, selected: String) async throws {
        let app = try await TestApp.withPhotos(ten, in: folder, on: .iPhone)
        try app.select("b h")

        app.slide(way)
        #expect(app.marked == selected)
        app.model.endSlide()
        #expect(app.marked == selected)

        // Another finger counts anew.
        app.slide("j")
        #expect(app.marked == selected + " j")
        #expect(app.model.isSelecting)
        #expect(app.viewed == nil)
    }

    @Test func SELECTION_4_1_countsInAListThatHasChanged() async throws {
        let app = try await TestApp.withPhotos("a b c d e", in: folder, on: .iPad)
        try app.select("a")
        app.slide("b c d")
        #expect(app.marked == "a b c d")
        try folder.image("c2.png")
        try folder.remove("b.png")

        await app.refresh()
        try #require(app.photos == ["a.png", "c.png", "c2.png", "d.png", "e.png"])
        #expect(app.marked == "a c d")
        app.slide("e")

        #expect(app.marked == "a c c2 d e")
    }

    // MARK: - What stays

    enum Change: CaseIterable { case order, search, deletion, place, opening }

    @Test(arguments: Change.allCases)
    func SELECTION_5_1_keepsWhatTheGridHas(change: Change) async throws {
        for name in ["a", "b", "c", "d"] { try folder.image("旅行/\(name).png") }
        let title = RecordValues(title: "海邊")
        try folder.makeLibrary(records: ["旅行/a.png": title, "旅行/b.png": title])
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        app.model.show(.folder("旅行"))
        for name in ["a", "b", "c"] { app.model.press(PhotoPath("旅行/\(name).png"), with: .command) }
        try #require(app.marked == "a b c")

        switch change {
        case .order:
            app.model.sort(ascending: false)
            app.model.perform(.larger)
            try folder.image("旅行/e.png")
            await app.refresh()
            #expect(app.photos.count == 5)
            #expect(app.marked == "c b a")
        case .search:
            await app.search("海邊")
            #expect(app.marked == "a b")
            await app.search("")
            #expect(app.photos.count == 4)
            #expect(app.marked == "a b")
        case .deletion:
            try folder.remove("旅行/b.png")
            await app.refresh()
            #expect(app.marked == "a c")
        case .place:
            app.model.show(.allPhotos)
            #expect(app.marked == "")
            app.model.show(.folder("旅行"))
            #expect(app.marked == "")
        case .opening:
            app.model.choose(.open, on: "旅行/d.png")
            #expect(app.viewed == "旅行/d.png")
            app.model.perform(.back)
            #expect(app.viewed == nil)
            #expect(app.model.inView?.photo == "旅行/d.png")
            #expect(app.marked == "a b c")
        }
    }

    @Test func SELECTION_5_1_keepsThePhotosOfATagThatIsRenamed() async throws {
        try folder.images("a.png", "b.png", "c.png")
        let tags: [TagPath] = ["地點|京都"]
        try folder.makeLibrary(tags: tags, photos: ["a.png": tags, "b.png": tags, "c.png": tags])
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        app.model.show(.tag("地點|京都"))
        try app.select("a b")

        try await app.rename("地點|京都", to: "Kyoto")
        #expect(app.model.places == [.tag("地點|Kyoto")])
        #expect(app.marked == "a b")

        try await app.choose("刪除…", on: "地點|Kyoto")
        try await app.answer(agree: true)
        #expect(app.model.places != [.tag("地點|Kyoto")])
        #expect(app.model.selection.isEmpty)
    }

    @Test func SELECTION_5_1_leavesOnePhotoOfTheSelectingAsItIs() async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        try app.select("a")
        app.model.press(.space)
        app.model.perform(.next)
        #expect(app.viewed == "b.png")

        app.model.press(.space)

        #expect(app.viewed == nil)
        #expect(app.marked == "a")
        #expect(app.model.isSelecting)
    }

    @Test func SELECTION_6_1_saysHowManyAreSelected() async throws {
        let pad = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        pad.model.moveSelection(.right)
        #expect(pad.model.selectionText == nil)
        pad.model.perform(.select)
        pad.model.perform(.selectNone)
        #expect(pad.model.selectionText == "已選取 0 張")
        for photo in ["a.png", "b.png", "c.png"] as [PhotoPath] { pad.model.press(photo) }
        #expect(pad.model.selectionText == "已選取 3 張")
        pad.model.perform(.select)
        #expect(pad.model.selectionText == nil)

        let mac = try await TestApp.withPhotos("a b", in: try TestFolder(named: "甲"))
        mac.model.press("a.png")
        #expect(mac.model.selectionText == nil)
        mac.model.press("b.png", with: .command)
        #expect(mac.model.selectionText == "已選取 2 張")
    }

    // MARK: - Commands

    static let commands: [Command: (title: String, key: String?)] = [
        .select: ("選取", nil), .selectAll: ("全選", "⌘A"), .selectNone: ("取消全選", "⇧⌘A"), .copy: ("拷貝", "⌘C"),
        .share: ("分享…", nil),
    ]

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func SELECTION_7_1_namesItsCommands(device: Surroundings.Device) async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try folder.makeLibrary()
        let app = try TestApp(device)
        func enabled() -> Set<Command> { Set(Self.commands.keys.filter { app.model.state(of: $0).isEnabled }) }
        let select: Set<Command> = device == .mac ? [] : [.select]
        #expect(enabled() == [])

        try await app.addSorted(folder)
        #expect(enabled() == select.union([.selectAll]))
        for (command, expected) in Self.commands {
            let state = app.model.state(of: command)
            #expect(state.title == expected.title)
            #expect(state.key == expected.key)
            #expect(!state.help.isEmpty && state.help != state.title, "\(command)")
            #expect(expected.key.map(state.help.contains) ?? true, "\(command): \(state.help)")
        }
        try app.select("a b")
        #expect(enabled() == select.union([.selectAll, .selectNone, .copy, .share]))
        #expect(app.model.state(of: .select).title == (device == .mac ? "選取" : "完成"))
        #expect(!app.model.state(of: .openPhoto).isEnabled)
        #expect(!app.model.press(.space))
        #expect(app.viewed == nil)

        app.model.choose(.open, on: "c.png")
        #expect(enabled() == [.copy, .share])
        app.model.perform(.back)
        app.model.show(.allTags)
        #expect(enabled() == [])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func SELECTION_7_1_selectsAllThatTheGridHas(device: Surroundings.Device) async throws {
        for path in ["旅行/海邊1.png", "旅行/山.png", "旅行/京都/海邊2.png", "海邊3.png"] { try folder.image(path) }
        try folder.makeLibrary()
        let app = try TestApp(device)
        try await app.addSorted(folder)
        app.model.show(.folder("旅行"))
        await app.search("海邊")
        let found = Set(app.photos.map { PhotoPath($0) })
        #expect(found.count >= 1 && !found.contains("海邊3.png") && !found.contains("旅行/山.png"))

        app.model.perform(.selectAll)
        #expect(app.model.selection == found)

        app.model.perform(.selectNone)
        #expect(app.model.selection.isEmpty)
        #expect(app.model.isSelecting == (device == .iPad))
    }
}
