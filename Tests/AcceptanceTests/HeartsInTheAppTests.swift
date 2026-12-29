import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Giving photos a heart in the app, and where they are found then. What shows while the save is held is in
/// `HeldHeartsTests`.
@Suite @MainActor struct HeartsInTheAppTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// Whether the record of a photo has a heart.
    private func isSaved(_ photo: PhotoPath) -> Bool {
        (try? folder.library(as: nil).values(of: photo))?.isFavorite == true
    }

    /// The photos of each change in the logs that changed a record.
    private func changes() throws -> [Set<PhotoPath>] {
        try folder.library(as: nil).loggedChanges().map { Set($0.records.map(\.photo)) }.filter { !$0.isEmpty }
    }

    /// Gives photos a heart, or takes it away, as another device does.
    private func give(_ photos: [PhotoPath], _ hasOne: Bool = true) throws {
        try folder.library(as: iPhone).change(photos, at: Date()) { $1.isFavorite = hasOne }
    }

    /// The line of the menu on a photo that is about the heart.
    private func line(on photo: PhotoPath, in app: TestApp) -> FileMenuItem? {
        app.model.menu(on: photo).first { [.favorite, .unfavorite].contains($0.action) }
    }

    /// Presses the key of the command, as the views do where it is of use, and waits for the save.
    private func press(_ app: TestApp) async throws {
        try #require(app.model.state(of: .favorite).isEnabled, "it is of no use now")
        await app.perform(.favorite)
    }

    /// The photos of the grid whose thumbnails have a heart.
    private func hearts(_ app: TestApp) -> [String] {
        app.photos.filter { app.model.cell(of: PhotoPath($0))?.isFavorite == true }
    }

    // MARK: - The command

    static let commands: [Command: (title: String, key: String?)] = [.favorite: ("加入喜好項目", ".")]

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func EDITING_19_1_hasACommand(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        #expect(!app.model.state(of: .favorite).isEnabled)
        try folder.images("a.png", "b.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)

        let state = app.model.state(of: .favorite)
        #expect(state.title == "加入喜好項目" && state.key == ".")
        #expect(state.help.count > state.title.count && state.help.contains("."))
        #expect(!state.isEnabled && state.isOn != true)
        try app.select("a")
        #expect(app.model.state(of: .favorite).isEnabled)
        app.model.choose(.open, on: "b.png")
        #expect(app.model.state(of: .favorite).isEnabled)
        app.model.perform(.back)
        app.model.show(.allTags)
        #expect(!app.model.state(of: .favorite).isEnabled)
    }

    enum Way: CaseIterable { case menuOnASelected, command, menuOnAnother, menuOfTheOpen, commandForTheOpen }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone], Way.allCases)
    func EDITING_19_1_givesPhotosAHeartInOneStep(device: Surroundings.Device, way: Way) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: device)
        try app.select("a b")
        let isOpen = way == .menuOfTheOpen || way == .commandForTheOpen
        if isOpen { app.model.choose(.open, on: "c.png") }

        switch way {
        case .menuOnASelected: app.model.choose(.favorite, on: "b.png")
        case .menuOnAnother, .menuOfTheOpen: app.model.choose(.favorite, on: "c.png")
        case .command, .commandForTheOpen: app.model.perform(.favorite)
        }

        #expect(app.model.question == nil && app.model.notice == nil)
        await app.model.finishWork()
        #expect(app.model.question == nil && app.model.notice == nil)
        #expect(app.viewed == (isOpen ? "c.png" : nil))
        let given: Set<PhotoPath> = way == .menuOnASelected || way == .command ? ["a.png", "b.png"] : ["c.png"]
        for photo: PhotoPath in ["a.png", "b.png", "c.png"] {
            #expect(isSaved(photo) == given.contains(photo), "\(photo)")
        }
        #expect(try changes() == [given])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func EDITING_19_1_givesOneToThoseWithoutAndTakesItFromAll(device: Surroundings.Device) async throws {
        try folder.images("a.png", "b.png")
        try folder.makeLibrary(records: ["a.png": RecordValues(rating: 4)])
        try give(["a.png"])
        let app = try TestApp(device)
        try await app.addSorted(folder)
        try app.select("a b")
        /// Expects what the command and the menu on each of the two are.
        func expect(_ title: String, isOn: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
            let state = app.model.state(of: .favorite)
            #expect(state.title == title && (state.isOn == true) == isOn, sourceLocation: sourceLocation)
            for photo: PhotoPath in ["a.png", "b.png"] {
                let line = line(on: photo, in: app)
                #expect(line?.title == title, sourceLocation: sourceLocation)
                #expect(line?.action == (isOn ? .unfavorite : .favorite), sourceLocation: sourceLocation)
            }
        }
        let before = try changes().count
        expect("加入喜好項目", isOn: false)

        try await press(app)
        expect("從喜好項目中移除", isOn: true)
        #expect(isSaved("a.png") && isSaved("b.png"))
        #expect(try changes().dropFirst(before) == [["b.png"]])

        try await press(app)
        expect("加入喜好項目", isOn: false)
        #expect(!isSaved("a.png") && !isSaved("b.png"))

        app.model.choose(.favorite, on: "b.png")
        await app.model.finishWork()
        expect("從喜好項目中移除", isOn: true)
        #expect(isSaved("a.png") && isSaved("b.png"))
        #expect(
            try folder.library().values(of: "a.png")?.rating == 4 && folder.library().values(of: "b.png")?.rating == 0)
        #expect(app.marked == "a b")
    }

    /// The menu on a photo that is not selected is about this one.
    @Test func EDITING_19_1_saysInTheMenuWhatItDoesWithThisPhoto() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        app.model.choose(.favorite, on: "a.png")
        await app.model.finishWork()

        #expect(line(on: "a.png", in: app)?.action == .unfavorite && line(on: "b.png", in: app)?.action == .favorite)
        app.model.choose(.unfavorite, on: "a.png")
        await app.model.finishWork()
        #expect(line(on: "a.png", in: app)?.action == .favorite)
        #expect(try !isSaved("a.png") && changes() == [["a.png"], ["a.png"]])
    }

    // MARK: - Photos that cannot have one at once

    @Test func EDITING_19_1_treatsPhotosOfEveryKindTogether() async throws {
        let app = try TestApp()
        try folder.image("a.png")
        let size = try folder.image("旅行/d.png")
        try folder.fixture("tagged.jpg", to: "e.jpg")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try folder.writeTagFile(
            in: "旅行", [written("d.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        app.drive.setNotDownloaded(["e.jpg"])
        try await app.addSorted(folder)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        app.model.perform(.selectAll)
        try #require(app.model.selection.count == 3)

        app.model.perform(.favorite)

        #expect(try await app.wait { isSaved("a.png") })
        #expect(try folder.library(as: nil).values(of: "a.png")?.tags == ["地點|京都"])
        #expect(try await app.wait { app.downloads.underWay == ["e.jpg"] })
        #expect(folder.writtenRecord("e.jpg") == nil && folder.writtenRecord("旅行/d.png") == nil)
        let text = app.model.notice?.text
        #expect(text?.contains("1 張") == true && text?.contains("讀不到") == true)
        app.downloads.arrive()
        #expect(try await app.wait { isSaved("e.jpg") })
        #expect(try folder.library(as: nil).values(of: "e.jpg")?.title == carriedByTaggedFiles.title)
        await app.model.finishWork()
        #expect(folder.writtenRecord("旅行/d.png") == nil)
    }

    @Test func EDITING_19_1_saysHowManyAreNotSaved() async throws {
        let app = try TestApp()
        try folder.images("旅行/a.png", "旅行/b.png", "c.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)
        try folder.setWritable("旅行", false)
        defer { try? folder.setWritable("旅行", true) }
        app.model.perform(.selectAll)

        app.model.perform(.favorite)

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()
        #expect(isSaved("c.png") && !isSaved("旅行/a.png") && !isSaved("旅行/b.png"))
        #expect(app.model.notice?.text.contains("2 張") == true && app.model.notice?.offersToTryAgain == true)
        #expect(hearts(app).sorted() == ["c.png", "旅行/a.png", "旅行/b.png"])
        try folder.setWritable("旅行", true)
        app.model.tryAgain()
        #expect(try await app.wait { isSaved("旅行/a.png") && isSaved("旅行/b.png") })
        await app.model.finishWork()
        #expect(app.model.notice == nil)
        #expect(hearts(app).sorted() == ["c.png", "旅行/a.png", "旅行/b.png"])
    }

    /// A person says that a photo is one that is missing (VIEWER-30.1).
    @Test func EDITING_19_1_comesWithTheRecordThatWaits() async throws {
        let stated = Stated(original: "2026:08:14 15:30:05")
        try folder.image("旅行/a.jpg", stating: stated)
        try folder.makeLibrary(
            tags: [restricted], restricted: [restricted],
            records: ["旅行/a.jpg": RecordValues(tags: [restricted], title: "清水寺", favorite: true)])
        let app = try TestApp()
        try await app.addSorted(folder)
        try folder.image("旅行/a.jpg", width: 40, stating: stated)
        try folder.move("旅行/a.jpg", to: "龍/b.jpg")
        await app.refresh()
        try app.view("龍/b.jpg")
        _ = try app.details()
        try #require(app.model.viewer?.restrictedLook?.other == "這就是那張照片")
        try #require(!isSaved("龍/b.jpg"))

        app.model.sayThatItIsThatPhoto()
        await app.model.finishWork()

        #expect(isSaved("龍/b.jpg") && app.model.state(of: .favorite).isOn == true)
        #expect(try folder.library(as: nil).values(of: "龍/b.jpg")?.title == "清水寺")
    }

    // MARK: - The place

    @Test func BROWSE_57_1_isThereFromTheFirstHeartToTheLast() async throws {
        let app = try TestApp(.mac)
        for path in ["a.png", "旅行/b.png", "c.png"] { try folder.image(path) }
        try folder.makeLibrary()
        try await app.addSorted(folder)
        #expect(app.lines(.library) == ["全部照片 3", "未歸檔 2", "未標籤 3", "所有標籤"])

        for photo: PhotoPath in ["a.png", "旅行/b.png"] { app.model.press(photo, with: .command) }
        try await press(app)
        #expect(app.lines(.library) == ["全部照片 3", "喜好項目 2", "未歸檔 2", "未標籤 3", "所有標籤"])
        let row = app.row(.favorites)
        #expect(row?.symbol.isEmpty == false && row?.help.isEmpty == false)
        app.model.show(.favorites)
        #expect(app.photos == ["a.png", "旅行/b.png"])
        #expect(app.model.grid.emptyText == nil)

        app.model.press("a.png")
        try await press(app)
        #expect(app.lines(.library)[1] == "喜好項目 1" && app.photos == ["旅行/b.png"])
        app.model.press("旅行/b.png")
        try await press(app)
        #expect(app.lines(.library) == ["全部照片 3", "未歸檔 2", "未標籤 3", "所有標籤"])
        #expect(app.model.places.last == .favorites && app.photos.isEmpty)
        #expect(app.model.grid.emptyText?.contains("還沒有喜好項目") == true)
        await app.refresh()
        #expect(app.model.places.last == .favorites)
    }

    @Test func BROWSE_57_1_goesOnFromAPhotoThatIsOpenedThere() async throws {
        let app = try TestApp()
        for path in ["a.png", "旅行/b.png", "c.png"] { try folder.image(path) }
        try folder.makeLibrary()
        try give(["a.png", "旅行/b.png"])
        try await app.addSorted(folder)
        app.model.show(.favorites)
        try app.view("a.png")

        try await press(app)

        #expect(app.viewed == "a.png" && app.model.state(of: .favorite).title == "加入喜好項目")
        app.model.perform(.next)
        #expect(app.viewed == "旅行/b.png")
        app.model.perform(.back)
        #expect(app.photos == ["旅行/b.png"])
    }

    @Test func BROWSE_57_1_hearsOfAnotherDevice() async throws {
        let app = try TestApp()
        try folder.images("a.png", "c.png")
        try folder.makeLibrary()
        try give(["a.png"])
        try await app.addSorted(folder)
        app.model.show(.favorites)
        #expect(app.photos == ["a.png"])

        try give(["c.png"])
        await app.refresh()
        #expect(app.photos == ["a.png", "c.png"] && app.row(.favorites)?.count == 2)

        try give(["a.png", "c.png"], false)
        await app.refresh()
        #expect(app.photos.isEmpty && app.row(.favorites) == nil)
    }

    @Test func BROWSE_57_1_saysNothingOfAPrivatePhoto() async throws {
        let app = try await TestApp.withPhotos(
            "a b", in: folder, tags: ["b": [restricted]], restricted: [restricted])
        app.model.perform(.selectAll)
        try await press(app)
        app.model.show(.favorites)
        try #require(app.photos == ["a.png", "b.png"])
        let log = ScreenLog(app.model)

        await app.perform(.hideRestricted)

        // The first screen is the one before.
        #expect(log.screens.dropFirst().count > 0)
        #expect(!log.screens.dropFirst().contains { $0.names("b.png") })
        #expect(app.lines(.library)[1] == "喜好項目 1" && app.photos == ["a.png"])

        app.model.press("a.png")
        try await press(app)
        #expect(app.row(.favorites) == nil && app.photos.isEmpty)
        let text = app.model.grid.emptyText
        #expect(!Screen(app.model).names("b.png"))
        try give(["b.png"], false)
        await app.refresh()
        #expect(text != nil && app.model.grid.emptyText == text)
    }

    /// The page of `選集` stays under an open photo, and is asked for its cards at every moment.
    @Test func BROWSE_61_2_hasACardForThePhotosWithAHeart() async throws {
        let app = try TestApp(.iPhone)
        try folder.photo("a.png", taken: "2026:08:14 09:00:00")
        try folder.photo("b.png", taken: "2025:08:14 09:00:00", .blue)
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await app.add(folder)
        app.model.choose(.collections)
        #expect(!app.model.collections.contains { $0.kind == .pins })

        /// What the card says before the save has begun, and what it says after that.
        func afterAHeart(for photo: PhotoPath) async throws -> [[String]] {
            app.model.choose(.library)
            try app.view(photo)
            app.model.perform(.favorite)
            app.model.perform(.back)
            app.model.choose(.collections)
            let atOnce = app.cards(.pins)
            await app.model.finishWork()
            return [atOnce, app.cards(.pins)]
        }
        #expect(try await afterAHeart(for: "b.png") == [["喜好項目 1 : b.png"], ["喜好項目 1 : b.png"]])
        #expect(try await afterAHeart(for: "a.png") == [["喜好項目 2 : a.png"], ["喜好項目 2 : a.png"]])
        let card = app.model.collections.first?.rows.first
        #expect(card?.symbol == "heart.fill" && card?.hasMark == true && card?.help.isEmpty == false)

        await app.perform(.hideRestricted)
        app.model.choose(.library)
        try app.view("b.png")
        await app.perform(.makePrivate)
        #expect(app.cards(.pins) == ["喜好項目 1 : a.png"])
        #expect(try await afterAHeart(for: "a.png") == [[], []])
        #expect(!app.model.collections.contains { $0.kind == .pins })
    }

    @Test func BROWSE_61_2_hasTheCardOfTheHeartsBeforeThePins() async throws {
        let app = try TestApp(.iPhone)
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["待整理"], pins: ["待整理"])
        try give(["a.png"])
        try await app.add(folder)
        #expect(app.cards(.pins) == ["喜好項目 1 : a.png", "待整理 0"])
    }

    /// While no photo that is shown has a heart, nothing leads to the place.
    @Test func BROWSE_57_1_hasNoLineForAPrivatePhotoAlone() async throws {
        let app = try await TestApp.withPhotos(
            "a b", in: folder, tags: ["b": [restricted]], restricted: [restricted])
        app.model.press("b.png")
        try await press(app)
        #expect(app.row(.favorites)?.count == 1)

        await app.perform(.hideRestricted)
        #expect(app.row(.favorites) == nil)
        await app.restart()
        #expect(app.row(.favorites) == nil)
    }

    // MARK: - The thumbnail

    @Test func BROWSE_58_1_saysWhichPhotosHaveAHeartInEveryPlace() async throws {
        let app = try TestApp(.mac)
        try folder.image("旅行/a.png")
        try folder.fixture("phone.mov", to: "旅行/b.mov")
        try folder.image("旅行/c.png")
        try folder.makeLibrary(tags: ["海邊"], photos: ["旅行/a.png": ["海邊"]])
        try give(["旅行/a.png", "旅行/b.mov"])
        try await app.addSorted(folder)

        for place in [Place.allPhotos, .folder("旅行"), .favorites] {
            app.model.show(place)
            #expect(hearts(app) == ["旅行/a.png", "旅行/b.mov"], "\(place)")
        }
        app.model.show(.tag("海邊"))
        #expect(hearts(app) == ["旅行/a.png"])
        app.model.show(.allPhotos)
        #expect(app.model.cell(of: "旅行/b.mov")?.badge == .video)
        await app.perform(.square)
        await app.perform(.larger)
        #expect(hearts(app) == ["旅行/a.png", "旅行/b.mov"])

        app.model.press("旅行/b.mov")
        try await press(app)
        #expect(hearts(app) == ["旅行/a.png"])
        await app.refresh()
        #expect(hearts(app) == ["旅行/a.png"])
        await app.restart()
        #expect(hearts(app) == ["旅行/a.png"])
    }

    // MARK: - The filter

    @Test func FILTERBAR_19_1_findsOnlyPhotosWithAHeart() async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png", "c.png")
        try folder.makeLibrary(tags: ["海邊"], photos: ["b.png": ["海邊"]])
        try give(["a.png", "b.png"])
        try await app.addSorted(folder)
        #expect(try await app.open(.other).options == [["只看喜好項目 2", "只看沒有標籤的 2"]])

        await app.toggle(.favorite)
        #expect(app.photos == ["a.png", "b.png"])
        #expect(app.capsules == ["種類", "星等", "標籤", "*喜好項目"])
        #expect(app.model.filterBar?.count == "2 張" && app.model.isFiltered)
        #expect(app.model.state(of: .filter).help.contains("喜好項目"))
        #expect(try await app.open(.other).options == [["*只看喜好項目 2", "只看沒有標籤的 2"]])

        await app.toggle(.untagged)
        #expect(app.photos == ["a.png"])
        #expect(app.capsules.last == "*喜好項目，沒有標籤的")

        await app.toggle(.favorite)
        #expect(app.photos == ["a.png", "c.png"])
        #expect(app.capsules.last == "*沒有標籤的")
        app.model.clearFilters()
        await app.model.finishWork()
        #expect(app.capsules == unsetCapsules && app.photos == ["a.png", "b.png", "c.png"])
    }

    /// Under a filter for hearts, one that is taken away leaves the grid at once, and one that is given comes.
    @Test func FILTERBAR_19_1_followsTheHeartsThatAPersonGives() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        app.model.choose(.favorite, on: "a.png")
        await app.model.finishWork()
        await app.toggle(.favorite)
        #expect(app.photos == ["a.png"])

        app.model.choose(.unfavorite, on: "a.png")
        await app.model.finishWork()
        #expect(app.photos.isEmpty)
    }

    @Test func FILTERBAR_19_1_countsNoHiddenPhoto() async throws {
        let app = try await TestApp.withPhotos(
            "a b", in: folder, tags: ["b": [restricted]], restricted: [restricted])
        app.model.press("b.png")
        try await press(app)
        #expect(try await app.open(.other).options.first?.first == "只看喜好項目 1")

        await app.perform(.hideRestricted)

        #expect(try await app.open(.other).options.first?.first == "只看喜好項目 0")
        await app.toggle(.favorite)
        #expect(app.photos.isEmpty)
    }
}
