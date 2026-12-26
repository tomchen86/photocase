import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The row of capsules above the grid, and the button that hides it.
@Suite @MainActor struct FilterBarTests {
    let app: TestApp
    let folder: TestFolder
    let kyoto: TagPath = "地點|京都"
    let night: TagPath = "主題|夜景"
    let comic: TagPath = "類型|漫畫"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - What the capsules say

    /// What a person sets, and what the capsule then says.
    struct Row {
        var facet: FilterFacet
        var options: [FilterOption] = []
        var tags: [(TagPath, TagChoices.State)] = []
        var requirement = PhotoFilter.TagRequirement.all
        var title: String
    }

    @Test func FILTERBAR_2_1_saysWhatIsSet() async throws {
        try folder.image("a.png")
        try folder.image("b.jpg", .blue)
        try folder.image("c.gif", frames: 2)
        try folder.fixture("phone.mov", to: "d.mov")
        try folder.makeLibrary(
            tags: [kyoto, night, comic],
            records: ["a.png": RecordValues(tags: [kyoto, night, comic], rating: 5), "b.jpg": RecordValues(rating: 3)])
        try await app.add(folder)
        #expect(app.capsules == unsetCapsules)
        #expect(app.model.filterBar?.capsules.map(\.facet) == [.kind, .rating, .tags, .other])

        let rows = [
            Row(facet: .kind, options: [.kind(.video)], title: "影片"),
            Row(
                facet: .kind, options: [.format("png"), .kind(.animated), .format("jpg"), .kind(.photo)],
                title: "照片或動圖或JPG或PNG"),
            Row(facet: .rating, options: [.minimumRating(3)], title: "3 星以上"),
            Row(facet: .rating, options: [.minimumRating(5)], title: "5 星"),
            Row(facet: .tags, tags: [(kyoto, .required)], title: "京都"),
            Row(facet: .tags, tags: [(kyoto, .required), (night, .required)], title: "京都和夜景"),
            Row(facet: .tags, tags: [(kyoto, .required), (night, .required)], requirement: .any, title: "京都或夜景"),
            Row(facet: .tags, tags: [(comic, .excluded)], title: "不含漫畫"),
            Row(facet: .tags, tags: [(comic, .excluded), (night, .excluded)], title: "不含漫畫、夜景"),
            Row(facet: .tags, tags: [(comic, .excluded), (kyoto, .required)], title: "京都，不含漫畫"),
            Row(
                facet: .tags, tags: [(kyoto, .required), (night, .required), (comic, .excluded)], title: "3 個標籤"),
            Row(facet: .other, options: [.untagged], title: "沒有標籤的"),
        ]
        for row in rows {
            await app.toggle(row.options)
            for (tag, state) in row.tags { await app.choose(tag, state) }
            if row.requirement == .any {
                app.model.openPanel(.tags)
                app.model.require(.any)
                app.model.closePanel()
                await app.model.finishWork()
            }

            var titles = unsetCapsules
            titles[row.facet == .kind ? 0 : row.facet == .rating ? 1 : row.facet == .tags ? 2 : 3] = "*" + row.title
            #expect(app.capsules == titles, "\(row.title)")
            #expect(app.model.filterBar?.count == "\(app.photos.count) 張", "\(row.title)")

            app.model.clearFilters()
            await app.model.finishWork()
            #expect(app.capsules == unsetCapsules, "after \(row.title)")
        }
    }

    @Test func FILTERBAR_2_1_clearsEverythingButTheSearchText() async throws {
        for photo in ["a.png", "b.png", "c.png"] { try folder.image(photo) }
        try folder.makeLibrary(
            tags: [kyoto],
            records: ["a.png": RecordValues(tags: [kyoto], title: "海邊"), "b.png": RecordValues(title: "海邊")])
        try await app.add(folder)

        await app.search("海邊")
        #expect(app.model.filterBar?.count == nil)
        await app.choose(kyoto)
        #expect(app.model.filterBar?.count == "1 張")

        app.model.clearFilters()
        await app.model.finishWork()

        #expect(app.model.filterBar?.count == nil)
        #expect(app.capsules == unsetCapsules)
        #expect(Set(app.photos) == ["a.png", "b.png"])
        #expect(app.model.searchText == "海邊")
    }

    // MARK: - The row

    @Test func FILTERBAR_3_1_hidesTheRowAndKeepsTheConditions() async throws {
        try folder.image("a.png")
        try folder.fixture("phone.mov", to: "b.mov")
        try folder.makeLibrary()
        try await app.add(folder)
        #expect(app.model.filterBar != nil)
        #expect(app.model.state(of: .filter).isOn == true)
        #expect(!app.model.isFiltered)
        #expect(!app.model.state(of: .filter).help.contains("影片"))

        await app.toggle(.kind(.video))
        #expect(app.model.isFiltered)
        await app.perform(.filter)

        #expect(app.model.filterBar == nil)
        #expect(app.model.state(of: .filter).isOn == false)
        #expect(app.photos == ["b.mov"])
        #expect(app.model.isFiltered)
        #expect(app.model.state(of: .filter).help.contains("影片"))

        await app.perform(.filter)
        #expect(app.capsules == ["*影片", "星等", "標籤", "其他"])
    }

    @Test func FILTERBAR_3_1_putsTheCursorIntoTheField() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        let first = app.model.searchRequest

        await app.perform(.search)
        let second = app.model.searchRequest
        #expect(second != first)
        // The cursor can have left the field again.
        await app.perform(.search)
        #expect(app.model.searchRequest != second)
    }

    @Test func FILTERBAR_3_1_hasNoRowWithoutAGrid() async throws {
        #expect(app.model.filterBar == nil)
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        let commands: [Command] = [.filter, .search]
        #expect(commands.map { app.model.state(of: $0).isEnabled } == [true, true])
        await app.toggle(.kind(.photo))
        try await app.open(.kind)

        await app.perform(.showAllTags)

        #expect(app.model.filterBar == nil)
        #expect(app.model.filterPanel == nil)
        #expect(commands.map { app.model.state(of: $0).isEnabled } == [false, false])
        await app.perform(.showAllPhotos)
        #expect(app.capsules == ["*照片", "星等", "標籤", "其他"])
        #expect(commands.map { app.model.state(of: $0).isEnabled } == [true, true])
    }

    @Test func FILTERBAR_3_1_leavesTheRowBehindAnOpenPhoto() async throws {
        for photo in ["a.png", "b.png"] { try folder.image(photo) }
        try folder.makeLibrary()
        try await app.add(folder)
        await app.search("a")
        await app.toggle(.kind(.photo))
        try await app.open(.kind)
        let bar = try #require(app.model.filterBar)

        try app.view("a.png")

        #expect(app.model.filterPanel == nil)
        #expect(app.model.filterBar == bar)
        let request = app.model.searchRequest
        for command in [Command.filter, .search] {
            #expect(!app.model.state(of: command).isEnabled)
            await app.perform(command)
        }
        #expect(app.viewed == "a.png")
        #expect(app.model.searchRequest == request)

        await app.perform(.back)
        #expect(app.viewed == nil)
        #expect(app.model.filterBar == bar)
        #expect(app.model.filterPanel == nil)
        #expect(app.model.searchText == "a")
        #expect(app.photos == ["a.png"])
        #expect(app.model.state(of: .filter).isEnabled && app.model.state(of: .search).isEnabled)
    }
}
