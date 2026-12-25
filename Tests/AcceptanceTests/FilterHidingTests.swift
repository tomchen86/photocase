import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the row, the panels, and the search tell while restricted photos are hidden.
@Suite @MainActor struct FilterHidingTests {
    let app: TestApp
    let folder: TestFolder
    let kyoto: TagPath = "地點|京都"
    let restricted: TagPath = "分級|限制級"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// `a.png` has the tag 京都, and `b.png` that one, the restricted one, and one that no other photo has.
    private func addLibrary() async throws {
        for photo in ["a.png", "b.png"] { try folder.image(photo) }
        try folder.makeLibrary(
            tags: [kyoto, restricted, "角色|胡桃"], restricted: [restricted],
            photos: ["a.png": [kyoto], "b.png": [kyoto, restricted, "角色|胡桃"]])
        try await app.add(folder)
    }

    /// Whether a screen has the hidden photo, its number, or the name of the restricted tag.
    private func tells(_ screen: Screen) -> Bool {
        screen.photos.contains("b.png") || screen.names("限制級") || (screen.count ?? 0) > 1
            || screen.filters.bar?.count == "2 張" || numbers(screen).contains { $0 > 1 }
    }

    /// Those in the panel.
    private func numbers(_ screen: Screen) -> [Int] {
        guard let panel = screen.filters.panel else { return [] }
        return panel.allLines.compactMap(\.count) + panel.groups.flatMap(\.options).compactMap(\.count)
    }

    @Test(arguments: [TagChoices.State.required, .excluded], [true, false])
    func FILTERBAR_9_1_tellsNothingFromTheFirstMomentOn(state: TagChoices.State, hasRow: Bool) async throws {
        try await addLibrary()
        await app.choose(kyoto)
        await app.choose(restricted, state)
        await app.search("限")
        if hasRow { try await app.open(.tags) } else { await app.perform(.filter) }
        #expect(Screen(app.model).filters.help.contains("限制級"))
        #expect(app.photos == (state == .required ? ["b.png"] : []))
        #expect(!hasRow || numbers(Screen(app.model)).contains(1))

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(!log.screens.contains(where: tells))
        // Only the hidden photo has what was entered.
        #expect(log.screens.allSatisfy { numbers($0).allSatisfy { $0 == 0 } })
        #expect(app.photos.isEmpty)
        await app.search("")
        #expect(app.photos == ["a.png"])
        #expect(app.model.state(of: .filter).help.contains("京都"))
        #expect(hasRow == (app.model.filterBar?.count == "1 張"))
        #expect(!log.screens.contains(where: tells))
    }

    /// Only the hidden photo is animated, has a rating, and has a tag that the tag list lacks (BROWSE-28.2).
    @Test(arguments: [TagChoices.State.required, .excluded], [FilterFacet.kind, .rating, .tags])
    func FILTERBAR_9_1_tellsInNoPanelWhatOnlyAHiddenPhotoHas(state: TagChoices.State, facet: FilterFacet) async throws {
        let unlisted: TagPath = "收藏|秘密"
        try folder.image("a.png")
        try folder.image("b.gif", frames: 2)
        try folder.makeLibrary(
            tags: [kyoto, restricted], restricted: [restricted],
            records: [
                "a.png": RecordValues(tags: [kyoto]), "b.gif": RecordValues(tags: [restricted, unlisted], rating: 5),
            ])
        try await app.add(folder)
        await app.choose(unlisted, state)
        try await app.open(facet)
        #expect(Screen(app.model).names("秘密"))
        #expect(facet != .kind || Screen(app.model).names("GIF"))

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        for name in ["秘密", "收藏", "GIF", "動圖"] { #expect(!log.screens.contains { $0.names(name) }, "\(name)") }
        let most = facet == .rating ? 0 : 1
        #expect(log.screens.flatMap(numbers).allSatisfy { $0 <= most })
        #expect(app.photos == ["a.png"])
        #expect(app.capsules == unsetCapsules)
        #expect(app.model.filterPanel?.facet == facet)
    }

    @Test func FILTERBAR_8_1_takesOffTheConditionOnAHiddenTag() async throws {
        try await addLibrary()
        await app.toggle(.kind(.photo))
        await app.choose(restricted)
        #expect(app.capsules == ["*照片", "星等", "*限制級", "其他"])

        app.model.perform(.hideRestricted)
        #expect(app.capsules == ["*照片", "星等", "標籤", "其他"])
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])

        await app.perform(.hideRestricted)
        #expect(app.capsules == ["*照片", "星等", "標籤", "其他"])
        #expect(Set(app.photos) == ["a.png", "b.png"])
        #expect(try await app.chosenTags().isEmpty)
    }

    @Test func FILTERBAR_9_1_forgetsATagThatAnotherDeviceRestricts() async throws {
        for photo in ["a.png", "b.png"] { try folder.image(photo) }
        try folder.makeLibrary(tags: [kyoto], photos: ["a.png": [kyoto]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        await app.choose(kyoto)
        try await app.open(.tags)
        #expect(app.photos == ["a.png"])

        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["地點|京都"]))
            ])
        let log = ScreenLog(app.model)
        await app.refresh()

        // The name goes with the photo.
        #expect(!log.screens.contains { !$0.photos.contains("a.png") && $0.names("京都") })
        #expect(app.photos == ["b.png"])
        #expect(try app.panel(.tags).lines.isEmpty)
        #expect(app.capsules == unsetCapsules)
        #expect(!Screen(app.model).names("京都"))
    }

    /// Where the library cannot be brought up to date, nobody can tell what other devices have restricted: it could be
    /// 京都 as well.
    @Test func FILTERBAR_9_1_namesNoConditionWhereNothingMayBeShown() async throws {
        try await addLibrary()
        await app.choose(kyoto)
        await app.choose(restricted)
        let help = app.model.state(of: .filter).help
        #expect(help.contains("限制級") && help.contains("京都"))
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        try folder.setReadable(folder.logFile(iPhone), false)
        app.drive.setNotDownloaded([folder.logFile(iPhone)])
        await app.refresh()

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        await app.model.finishWork()
        #expect(app.photos.isEmpty)
        #expect(app.model.filterBar == nil)
        #expect(!log.screens.contains { $0.names("京都") })

        try folder.setReadable(folder.logFile(iPhone), true)
        app.drive.setNotDownloaded([])
        await app.refresh()
        #expect(app.photos == ["a.png"])
        #expect(app.capsules == ["種類", "星等", "*京都", "其他"])
        #expect(!log.screens.contains(where: tells))
    }

    /// What the app makes of a text and of Return, with `〇` in the place of a name.
    private func answer(to text: String, _ name: String) async -> String {
        await app.search(text.replacing("〇", with: name))
        let typed = "\((Screen(app.model).filters, app.model.grid, app.model.searchText))"
        app.model.submitSearch()
        await app.model.finishWork()
        return (typed + "\((Screen(app.model).filters, app.model.grid, app.model.searchText))")
            .replacing(name, with: "〇")
    }

    @Test(arguments: ["〇", "-〇", "#tag:〇"])
    func FILTERBAR_9_1_takesAHiddenNameForNone(text: String) async throws {
        try await addLibrary()
        await app.search(text.replacing("〇", with: "限制級"))
        #expect(app.photos == (text.hasPrefix("-") ? ["a.png"] : ["b.png"]))

        await app.perform(.hideRestricted)

        #expect(await answer(to: text, "限制級") == answer(to: text, "不存在"))
        #expect(app.photos == (text.hasPrefix("-") ? ["a.png"] : []))
    }

    /// The tag itself is in All Tags, but only a hidden photo has it.
    @Test func FILTERBAR_9_1_suggestsNoTagThatOnlyAHiddenPhotoHas() async throws {
        try await addLibrary()
        await app.search("胡")
        #expect(app.model.suggestions.map(\.title) == ["角色 › 胡桃"])

        app.model.perform(.hideRestricted)

        #expect(app.model.suggestions.isEmpty)
        #expect(try await app.open(.tags).line("角色|胡桃") == nil)
    }
}
