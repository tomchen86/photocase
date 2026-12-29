import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The row of capsules and the tab `搜尋` of a narrow window.
@Suite @MainActor struct SearchTabTests {
    let folder: TestFolder
    let trips: Place = .folder("旅行")

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// Opens a library with `海邊` in the titles of a photo of `旅行` and of one in no folder, and another photo of `旅行`.
    private func open(_ device: Surroundings.Device = .iPhone) async throws -> TestApp {
        for photo in ["旅行/a.png", "b.png", "旅行/c.png"] { try folder.image(photo) }
        try folder.makeLibrary(records: [
            "旅行/a.png": RecordValues(title: "海邊"), "b.png": RecordValues(title: "海邊"),
            "旅行/c.png": RecordValues(title: "山"),
        ])
        let app = try TestApp(device)
        try await app.add(folder)
        return app
    }

    // MARK: - The row

    @Test func FILTERBAR_25_1_hasTheRowWhileItIsOfUse() async throws {
        for photo in ["a.png", "旅行/b.png"] { try folder.image(photo) }
        try folder.fixture("phone.mov", to: "旅行/c.mov")
        try folder.makeLibrary()
        let app = try TestApp(.iPhone)
        try await app.add(folder)
        func expectNoRow(_ comment: Comment, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(app.model.filterBar == nil, comment, sourceLocation: sourceLocation)
            let state = app.model.state(of: .filter)
            #expect(state.isOn == false && state.isEnabled, comment, sourceLocation: sourceLocation)
        }
        expectNoRow("at first")

        await app.perform(.filter)
        #expect(app.capsules == unsetCapsules)
        #expect(app.model.state(of: .filter).isOn == true && app.model.state(of: .filter).isEnabled)
        await app.toggle(.kind(.video))
        #expect(app.photos == ["旅行/c.mov"])
        for place in [Place.allPhotos, trips] {
            app.model.show(place)
            #expect(app.capsules == ["*影片", "星等", "標籤", "其他"] && app.photos == ["旅行/c.mov"])
            #expect(app.model.state(of: .filter).isOn == true && !app.model.state(of: .filter).isEnabled)
        }
        app.model.clearFilters()
        await app.model.finishWork()
        expectNoRow("after 清除")
        #expect(app.photos.count == 2)

        await app.perform(.filter)
        #expect(app.model.filterBar != nil)
        await app.perform(.filter)
        expectNoRow("chosen twice")
        await app.perform(.filter)
        await app.toggle(.kind(.video))
        app.model.clearFilters()
        await app.model.finishWork()
        expectNoRow("after 清除 in the same place")
        await app.perform(.filter)
        app.model.choose(.library)
        expectNoRow("in another place")
    }

    /// Without the row its panel, which is a sheet there, would go under the finger.
    @Test func FILTERBAR_25_1_keepsTheOpenPanelWithoutACondition() async throws {
        let app = try await open()
        await app.toggle(.kind(.photo))
        app.model.show(trips)

        _ = try await app.open(.kind)
        app.model.toggle(.kind(.photo))
        #expect(!app.model.isFiltered && app.model.filterPanel?.facet == .kind)
        app.model.closePanel()
        #expect(app.capsules == unsetCapsules && app.model.state(of: .filter).isEnabled)
        await app.perform(.filter)
        #expect(app.model.filterBar == nil)
    }

    /// The row of a wide window is hidden and shown apart from that.
    @Test func FILTERBAR_25_1_leavesTheRowOfAWideWindow() async throws {
        let app = try await open(.iPad)
        #expect(app.model.filterBar != nil)
        app.setNarrow(true)
        #expect(app.model.filterBar == nil)
        await app.perform(.filter)
        await app.perform(.filter)
        #expect(app.model.filterBar == nil)
        app.setNarrow(false)
        #expect(app.model.filterBar != nil && app.model.state(of: .filter).isOn == true)
    }

    @Test func FILTERBAR_25_1_explainsASearchTextWithSigns() async throws {
        let app = try await open()
        await app.perform(.search)
        await app.search("海邊 OR 山")
        #expect(app.photos.count == 3 && app.model.filterBar?.expression != nil)
        #expect(app.model.state(of: .filter).isOn == true && !app.model.state(of: .filter).isEnabled)

        app.model.choose(.library)
        #expect(app.model.filterBar == nil && app.model.state(of: .filter).isEnabled)
    }

    // MARK: - Where it looks

    @Test func FILTERBAR_26_1_looksInThePlaceThatThePersonCameFrom() async throws {
        let app = try await open()
        app.model.show(trips)
        app.model.choose(.search)
        #expect(app.model.tab == .search && app.model.places == [trips])
        #expect(app.model.searchPrompt == "在「旅行」中搜尋")
        #expect(app.model.searchExamples == SearchFieldTests.examples)
        #expect(app.photos.isEmpty && !app.model.state(of: .selectAll).isEnabled && app.model.filterBar == nil)

        let log = ScreenLog(app.model)
        await app.search("海邊")
        #expect(app.photos == ["旅行/a.png"] && app.model.searchExamples.isEmpty)
        #expect(!log.screens.contains { $0.photos.contains("旅行/c.png") })
        #expect(app.model.grid.title == "搜尋")
        #expect(app.model.grid.subtitle(at: "旅行/a.png", isScrolled: false) == "1 張 · 旅行")

        app.model.choose(.collections)
        #expect(app.model.places == [trips] && Set(app.photos) == ["旅行/a.png", "旅行/c.png"])
        #expect(app.model.searchExamples.isEmpty && app.model.suggestions.isEmpty)
        app.model.choose(.library)
        #expect(app.photos.count == 3)

        app.model.choose(.search)
        #expect(app.model.places == [.allPhotos] && app.model.searchPrompt == "搜尋")
        #expect(app.model.searchText == "海邊" && Set(app.photos) == ["旅行/a.png", "b.png"])
        #expect(app.model.grid.subtitle(at: "b.png", isScrolled: false) == "2 張")
    }

    @Test func FILTERBAR_26_1_looksInAllPhotosWhereThereWereNone() async throws {
        let app = try await open()
        app.model.choose(.collections)
        app.model.choose(.search)
        #expect(app.model.places == [.allPhotos])

        app.model.show(trips)
        app.model.show(.allTags)
        app.model.choose(.search)
        #expect(app.model.places == [.allPhotos])
        await app.search("海邊")
        #expect(Set(app.photos) == ["旅行/a.png", "b.png"])
    }

    /// The examples stand in the place of the photos only while there is nothing to look for.
    @Test func FILTERBAR_26_1_hasThePhotosOfAConditionWithoutAText() async throws {
        try folder.fixture("phone.mov", to: "旅行/d.mov")
        let app = try await open()
        app.model.show(trips)
        await app.toggle(.kind(.video))
        app.model.choose(.search)
        #expect(app.model.searchText.isEmpty && app.model.searchExamples.isEmpty)
        #expect(app.photos == ["旅行/d.mov"] && app.model.grid.title == "搜尋")

        app.model.clearFilters()
        await app.model.finishWork()
        #expect(app.photos.isEmpty && app.model.searchExamples == SearchFieldTests.examples)
    }

    @Test func FILTERBAR_26_1_showsAPlaceFromTheResultWithAllOfItsPhotos() async throws {
        let app = try await open()
        app.model.choose(.search)
        await app.search("海邊")

        app.model.showInFolder("旅行/a.png")
        #expect(app.model.tab == .search && app.model.places == [.allPhotos, trips])
        #expect(Set(app.photos) == ["旅行/a.png", "旅行/c.png"])
        #expect(app.model.grid.title == "旅行" && app.model.inView?.photo == "旅行/a.png")

        app.model.perform(.back)
        #expect(app.model.searchText == "海邊" && Set(app.photos) == ["旅行/a.png", "b.png"])
        app.model.showInFolder("旅行/a.png")
        app.model.choose(.search)
        #expect(app.model.places == [.allPhotos] && Set(app.photos) == ["旅行/a.png", "b.png"])
    }

    @Test func FILTERBAR_26_1_goesToTheFieldByTheCommand() async throws {
        let app = try await open()
        app.model.choose(.collections)
        var request = app.model.searchRequest
        #expect(app.model.state(of: .search).isEnabled)

        app.model.perform(.search)
        #expect(app.model.tab == .search && app.model.places == [.allPhotos])
        #expect(app.model.searchRequest != request)

        for again in [{ app.model.perform(.search) }, { app.model.choose(.search) }] {
            request = app.model.searchRequest
            again()
            #expect(app.model.tab == .search && app.model.searchRequest != request)
        }
    }

    @Test func FILTERBAR_26_1_keepsTheResultInAnotherWidth() async throws {
        let app = try await open(.iPad)
        app.model.show(trips)
        await app.search("海邊")
        #expect(app.photos == ["旅行/a.png"])

        for isNarrow in [true, false, true] {
            app.setNarrow(isNarrow)
            await app.model.finishWork()
            #expect(app.model.tab == (isNarrow ? .search : nil) && app.model.places == [trips])
            #expect(app.model.searchText == "海邊" && app.photos == ["旅行/a.png"])
        }
        app.model.choose(.library)
        app.setNarrow(false)
        await app.model.finishWork()
        #expect(app.model.searchText.isEmpty && app.photos.count == 3)

        // All Tags has no field, and leaves the text as it is.
        await app.search("海邊")
        app.model.show(.allTags)
        app.setNarrow(true)
        await app.model.finishWork()
        #expect(app.model.tab == .search && app.model.places == [.allPhotos])
        #expect(app.model.searchText == "海邊" && Set(app.photos) == ["旅行/a.png", "b.png"])
        app.model.choose(.collections)
        #expect(app.model.places == [.allTags])
    }
}
