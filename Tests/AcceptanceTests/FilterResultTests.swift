import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the grid has while a search text is entered or a condition is set, and how long they stay.
@Suite @MainActor struct FilterResultTests {
    let app: TestApp
    let folder: TestFolder
    let kyoto: TagPath = "地點|京都"
    let osaka: TagPath = "地點|大阪"
    let night: TagPath = "主題|夜景"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "甲")
    }

    // MARK: - In each place

    @Test func FILTERBAR_1_1_narrowsEachPlaceDown() async throws {
        for photo in ["旅行/a.png", "旅行/京都/b.png", "旅行/c.png", "d.png"] { try folder.image(photo) }
        try folder.makeLibrary(records: [
            "旅行/a.png": RecordValues(tags: [kyoto], title: "海邊", rating: 5),
            "旅行/京都/b.png": RecordValues(title: "海邊", rating: 1),
            "旅行/c.png": RecordValues(title: "山", rating: 5), "d.png": RecordValues(title: "海邊", rating: 5),
        ])
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        let (sidebar, allTags) = (app.model.sidebar, app.model.allTags)
        #expect(app.model.grid.inside.map(\.title) == ["京都"])

        await app.search("海邊")
        #expect(app.model.searchText == "海邊")
        #expect(Set(app.photos) == ["旅行/a.png", "旅行/京都/b.png"])
        #expect(app.model.grid.inside.isEmpty && app.model.grid.insideTitle == nil)
        await app.toggle(.minimumRating(3))
        #expect(app.photos == ["旅行/a.png"])

        app.model.show(.allPhotos)
        #expect(Set(app.photos) == ["旅行/a.png", "d.png"])
        for ascending in [true, false] {
            app.model.sort(by: .filename)
            app.model.sort(ascending: ascending)
            await app.model.finishWork()
            #expect(app.photos == (ascending ? ["旅行/a.png", "d.png"] : ["d.png", "旅行/a.png"]))
        }
        app.model.enter(.folder("旅行"))
        #expect(app.photos == ["旅行/a.png"])
        // A swipe back shows the one below.
        #expect(app.model.grids.map { $0.sections.flatMap(\.items).count } == [2, 1])
        #expect(app.model.sidebar == sidebar)
        #expect(app.model.allTags == allTags)

        await app.search("")
        await app.toggle(.minimumRating(3))
        #expect(Set(app.photos) == ["旅行/a.png", "旅行/京都/b.png", "旅行/c.png"])
        #expect(app.model.grid.inside.map(\.title) == ["京都"])
    }

    @Test(arguments: [false, true]) func FILTERBAR_1_1_forgetsThem(byARestart: Bool) async throws {
        let other = try TestFolder(named: "乙")
        for library in [folder, other] {
            for photo in ["a.png", "b.png"] { try library.image(photo) }
            try library.makeLibrary(
                tags: [kyoto], records: ["a.png": RecordValues(tags: [kyoto], title: "海邊")])
        }
        try await app.add(other)
        try await app.add(folder)
        let files = folder.filesOutsideCache
        await app.search("海")
        await app.choose(kyoto)
        #expect(app.photos == ["a.png"])
        #expect(app.model.searchText == "海")
        #expect(app.capsules == ["種類", "星等", "*京都", "其他"])

        if byARestart { await app.restart() } else { try await app.open("乙") }

        #expect(app.model.searchText.isEmpty)
        #expect(app.capsules == unsetCapsules)
        #expect(Set(app.photos) == ["a.png", "b.png"])
        #expect(app.own.files(holding: "乙").contains("app.json"))
        for text in ["海", "京都"] {
            let files = app.own.files(holding: text)
            #expect(files.allSatisfy { $0.hasPrefix("library-files/") }, "\(text) is in \(files)")
        }
        #expect(folder.filesOutsideCache == files)
    }

    /// Space would open a photo that is not on the screen.
    @Test func FILTERBAR_1_1_selectsNoPhotoThatIsNotFound() async throws {
        let app = try TestApp(.mac)
        for photo in ["山.png", "海邊.png"] { try folder.image(photo) }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.press("山.png")
        #expect(app.model.selected == "山.png")

        await app.search("海邊")

        #expect(app.photos == ["海邊.png"])
        #expect(app.model.selected == nil)
        #expect(!app.model.press(.space))
        #expect(app.viewed == nil)
    }

    // MARK: - Nothing is found

    @Test func FILTERBAR_13_1_saysWhatFoundNothing() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await app.add(folder)

        await app.search("海邊")
        #expect(app.photos.isEmpty)
        #expect(app.model.grid.emptyText?.contains("海邊") == true)
        #expect(app.model.grid.emptyText?.contains("星") == false)
        await app.toggle(.minimumRating(5))
        let text = app.model.grid.emptyText ?? ""
        #expect(["沒有符合條件的照片", "海邊", "5 星"].filter { !text.contains($0) } == [], "\(text)")

        app.model.show(.unfiled)
        #expect(app.model.grid.emptyText?.contains("沒有未歸檔的照片") == true)
        #expect(app.model.grid.emptyText?.contains("沒有符合條件的照片") == false)
    }

    // MARK: - A tag that is gone

    @Test func FILTERBAR_8_1_takesOffTheConditionOnATagThatIsRenamed() async throws {
        for photo in ["a.png", "b.png", "c.png"] { try folder.image(photo) }
        try folder.makeLibrary(
            tags: [kyoto, osaka, night],
            photos: ["a.png": [kyoto, night], "b.png": [night], "c.png": [osaka]])
        try await app.add(folder)
        await app.choose(kyoto)
        await app.choose(night)
        #expect(app.photos == ["a.png"])

        var library = try folder.library()
        try library.editTagList(at: at("09:00")) { try $0.rename(kyoto, to: "京阪") }
        await app.refresh()

        #expect(try await app.chosenTags() == ["✓主題|夜景"])
        #expect(app.capsules == ["種類", "星等", "*夜景", "其他"])
        #expect(Set(app.photos) == ["a.png", "b.png"])

        // It does not come back with the name.
        try library.editTagList(at: at("09:10")) { try $0.rename("地點|京阪", to: "京都") }
        await app.refresh()
        #expect(try await app.chosenTags() == ["✓主題|夜景"])
    }

    @Test func FILTERBAR_8_1_keepsTheConditionOnATagWithoutPhotos() async throws {
        for photo in ["a.png", "c.png"] { try folder.image(photo) }
        try folder.makeLibrary(tags: [osaka], photos: ["c.png": [osaka]])
        try await app.add(folder)
        await app.choose(osaka)
        #expect(app.photos == ["c.png"])

        try folder.library().set("c.png", at: at("09:00")) { $0.tags = [] }
        await app.refresh()

        #expect(try await app.chosenTags() == ["✓地點|大阪"])
        #expect(app.photos.isEmpty)
    }

    // MARK: - While a result is worked out

    /// Whether a screen has only photos of its place, and their number.
    private func isRight(_ screen: Screen) -> Bool {
        let isInPlace = screen.places.last != .folder("旅行") || screen.photos.allSatisfy { $0.hasPrefix("旅行/") }
        return isInPlace && screen.filters.bar?.count.map { $0 == "\(screen.photos.count) 張" } ?? true
    }

    @Test func FILTERBAR_14_1_doesNotWaitForATextThatTakesLong() async throws {
        // Of each word, every photo is asked to its end.
        let words = (0..<300).map { "字\($0)" }
        let long = String(repeating: "很長的說明，", count: 250) + words.joined(separator: "，")
        var records: [PhotoPath: RecordValues] = [:]
        for number in 0..<40 {
            let photo = "\(number.isMultiple(of: 2) ? "旅行/" : "")\(number).png"
            try folder.image(photo)
            records[PhotoPath(photo)] = RecordValues(
                title: number < 4 ? "海邊" : "山", description: number < 4 ? "" : long)
        }
        try folder.makeLibrary(records: records)
        try await app.add(folder)
        await app.toggle(.kind(.photo))
        #expect(app.model.filterBar?.count == "40 張")
        let clock = ContinuousClock()

        var call = Duration.zero
        let whole = await clock.measure {
            call = clock.measure { app.model.search(words.joined(separator: " ")) }
            await app.model.finishWork()
        }
        #expect(app.photos.count == 36)
        #expect(call * 4 < whole, "\(call) of \(whole)")
        await app.search("")
        #expect(app.photos.count == 40)

        let log = ScreenLog(app.model)
        let calls = clock.measure {
            app.model.search(words.joined(separator: " "))
            app.model.search("海邊")
            app.model.show(.folder("旅行"))
        }
        #expect(app.model.searchText == "海邊")
        #expect(calls * 4 < whole, "\(calls) of \(whole)")
        let result: Set = ["旅行/0.png", "旅行/2.png"]
        // The first search is given up, and not finished before the second.
        var isThere = false
        let wait = try await clock.measure { isThere = try await app.wait { Set(app.photos) == result } }
        #expect(isThere)
        #expect(wait * 2 < whole, "\(wait) of \(whole)")
        await app.model.finishWork()

        #expect(Set(app.photos) == result)
        #expect(log.screens.allSatisfy(isRight))
        let after = log.screens.drop { Set($0.photos) != result }
        #expect(after.allSatisfy { Set($0.photos) == result })
    }

    @Test func FILTERBAR_14_1_keepsTheSearchTextAndThePanelInARefresh() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        await app.search("海邊")
        try await app.open(.rating)

        try folder.image("b.png", .blue)
        try folder.image("c.png")
        try folder.library().set("b.png", at: at("09:00")) { $0.title = "海邊" }
        let log = ScreenLog(app.model)
        await app.refresh()

        #expect(app.model.searchText == "海邊")
        #expect(app.model.filterPanel?.facet == .rating)
        #expect(app.photos == ["b.png"])
        #expect(!log.screens.contains { $0.photos.contains("c.png") })
    }
}

extension HeldLibraryTests {
    /// Looking for photos needs none of the library's files.
    @Test func FILTERBAR_14_1_looksForPhotosDuringARefresh() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try folder.image("海邊.png")
        try await app.add(folder)

        try folder.image("海邊二.png", .blue)
        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.search("海邊")
        app.model.openPanel(.kind)
        app.model.toggle(.kind(.photo))

        #expect(try await app.wait { app.photos == ["海邊.png"] && app.model.filterBar?.count == "1 張" })
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(Set(app.photos) == ["海邊.png", "海邊二.png"])
        #expect(app.capsules == ["*照片", "星等", "標籤", "其他"])
        #expect(app.model.filterPanel?.facet == .kind)
    }
}
