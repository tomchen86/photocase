import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Making photos private, and no longer so. What shows while the save is held is in `HeldMakingPrivateTests`.
@Suite @MainActor struct MakingPrivateTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"
    let family: TagPath = "人物|家人"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    private func recorded(_ photo: PhotoPath) throws -> [TagPath]? {
        try folder.library(as: nil).values(of: photo)?.tags
    }

    /// The photos of each change in the logs that changed a record.
    private func changes() throws -> [Set<PhotoPath>] {
        try folder.library(as: nil).loggedChanges().map { Set($0.records.map(\.photo)) }.filter { !$0.isEmpty }
    }

    /// What the menu on a photo has at its end.
    private func lastLine(on photo: PhotoPath, in app: TestApp) -> FileMenuItem? { app.model.menu(on: photo).last }

    // MARK: - In one step

    static let commands: [Command: (title: String, key: String?)] = [.makePrivate: ("設為私密", nil)]

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func EDITING_15_1_hasACommand(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        #expect(!app.model.state(of: .makePrivate).isEnabled)
        try folder.images("a.png", "b.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)

        let state = app.model.state(of: .makePrivate)
        #expect(state.title == "設為私密" && state.key == nil)
        #expect(state.help.count > state.title.count)
        #expect(!state.isEnabled)
        try app.select("a")
        #expect(app.model.state(of: .makePrivate).isEnabled)
        app.model.choose(.open, on: "b.png")
        #expect(app.model.state(of: .makePrivate).isEnabled)
        app.model.perform(.back)
        app.model.show(.allTags)
        #expect(!app.model.state(of: .makePrivate).isEnabled)
    }

    enum Way: CaseIterable { case menuOnASelected, command, menuOnAnother, menuOfTheOpen, commandForTheOpen }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone], Way.allCases)
    func EDITING_15_1_makesPhotosPrivateInOneStep(device: Surroundings.Device, way: Way) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: device)
        try app.select("a b")

        switch way {
        case .menuOnASelected: app.model.choose(.makePrivate, on: "b.png")
        case .command: app.model.perform(.makePrivate)
        case .menuOnAnother: app.model.choose(.makePrivate, on: "c.png")
        case .menuOfTheOpen:
            app.model.choose(.open, on: "c.png")
            app.model.choose(.makePrivate, on: "c.png")
        case .commandForTheOpen:
            app.model.choose(.open, on: "c.png")
            app.model.perform(.makePrivate)
        }

        #expect(app.model.question == nil)
        await app.model.finishWork()
        #expect(app.model.question == nil)
        let made: Set<PhotoPath> = way == .menuOnASelected || way == .command ? ["a.png", "b.png"] : ["c.png"]
        for photo: PhotoPath in ["a.png", "b.png", "c.png"] {
            #expect(try recorded(photo) ?? [] == (made.contains(photo) ? ["私密"] : []), "\(photo)")
        }
        #expect(try changes() == [made])
    }

    @Test func EDITING_15_1_leavesOutWhatIsPrivateOrNotKnown() async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png")
        try folder.copy("b.png", to: "c.png")
        let size = try folder.image("旅行/d.png")
        try folder.makeLibrary(
            tags: [restricted, family], restricted: [restricted, family],
            photos: ["a.png": ["地點|京都"], "b.png": [family]])
        try folder.writeTagFile(
            in: "旅行", [written("d.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        try await app.addSorted(folder)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        let before = jsonText(try #require(folder.writtenRecord("b.png")))
        app.model.perform(.selectAll)
        #expect(app.model.selection.count == 4)

        app.model.choose(.makePrivate, on: "a.png")
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(try recorded("a.png") == ["地點|京都", restricted])
        #expect(try recorded("c.png") == [restricted])
        #expect(folder.writtenRecord("b.png").map(jsonText) == before)
        #expect(folder.writtenRecord("旅行/d.png") == nil)
        let text = app.model.notice?.text
        #expect(text?.contains("1 張") == true && text?.contains("讀不到標籤") == true)
        app.model.show(.untagged)
        #expect(app.model.notice?.text.contains("讀不到標籤") != true)
    }

    @Test func EDITING_15_1_savesManyPhotosAsOneChange() async throws {
        let app = try TestApp()
        for number in 0..<300 { try folder.photo("\(number % 3)/\(number).CR2", bytes: 1000 + number) }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await app.addSorted(folder)
        app.model.perform(.selectAll)
        #expect(app.model.selection.count == 300)

        app.model.perform(.makePrivate)
        await app.model.finishWork()

        #expect(try changes().map(\.count) == [300])
        for part in 0..<3 {
            let records = folder.writtenRecords(in: "\(part)")
            #expect(records.count == 100 && records.allSatisfy { tagTexts($0) == [restricted.text] })
        }
    }

    @Test func EDITING_15_1_waitsForAPhotoThatNobodyHasRead() async throws {
        let app = try TestApp(.mac)
        try folder.image("a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.image("c.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await app.addSorted(folder)
        await app.perform(.hideRestricted)
        app.model.press("a.png")
        app.model.press("b.jpg", with: .command)
        #expect(app.model.selection == ["a.png", "b.jpg"])

        app.model.choose(.makePrivate, on: "a.png")

        try #require(app.photos == ["c.png"])
        let log = ScreenLog(app.model)
        #expect(try await app.wait { (try? recorded("a.png")) == ["私密"] })
        #expect(try await app.wait { app.model.activity?.text.contains("下載完才會存好") == true })
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        #expect(folder.writtenRecord("b.jpg") == nil)
        app.downloads.arrive()
        #expect(try await app.wait { (try? recorded("b.jpg"))??.contains("私密") == true })
        #expect(try recorded("b.jpg")?.contains("海邊") == true)
        await app.model.finishWork()
        #expect(app.photos == ["c.png"])
        #expect(!log.screens.contains { $0.photos != ["c.png"] || $0.activity?.text.contains("b.jpg") == true })
    }

    @Test func EDITING_15_1_saysHowManyAreNotSaved() async throws {
        let app = try TestApp()
        try folder.images("旅行/a.png", "旅行/b.png", "c.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await app.addSorted(folder)
        await app.perform(.hideRestricted)
        try folder.setWritable("旅行", false)
        defer { try? folder.setWritable("旅行", true) }
        app.model.show(.folder("旅行"))
        app.model.perform(.selectAll)

        app.model.perform(.makePrivate)

        try #require(app.photos == ["c.png"])
        let log = ScreenLog(app.model)
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()
        let notice = app.model.notice
        #expect(notice?.text.contains("還沒有存好") == true && notice?.text.contains("2 張") == true)
        #expect(notice?.offersToTryAgain == true)
        let screens = log.screens + [Screen(app.model)]
        #expect(!screens.contains { screen in ["旅行", "a.png", "b.png"].contains { screen.names($0) } })

        try folder.setWritable("旅行", true)
        app.model.tryAgain()
        #expect(try await app.wait { (try? recorded("旅行/a.png")) == [restricted] })
        await app.model.finishWork()
        #expect(try recorded("旅行/b.png") == [restricted])
        #expect(app.model.notice?.text.contains("還沒有存好") != true)
        #expect(app.photos == ["c.png"])
    }

    // MARK: - Which tag

    struct Had: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var restricted: [TagPath] = []
        var tags: [TagPath] = []
        var categories: [TagPath] = []
        /// The tag of another photo.
        var other: TagPath?
        var expected: TagPath
    }

    @Test(arguments: [
        Had(testDescription: "nothing", expected: "私密"),
        Had(testDescription: "one", restricted: ["分級|限制級"], tags: ["分級|限制級"], expected: "分級|限制級"),
        Had(
            testDescription: "two", restricted: ["人物|家人", "分級|限制級"], tags: ["分級|限制級", "人物|家人"],
            expected: "人物|家人"),
        Had(testDescription: "a category", restricted: ["分級"], tags: ["分級|限制級"], expected: "私密"),
        Had(
            testDescription: "an old name", restricted: ["分級|限制級", "分級|R18"], tags: ["分級|R18"],
            expected: "分級|R18"),
        Had(testDescription: "a tag that no photo has", tags: ["私密"], expected: "私密"),
        Had(testDescription: "a tag of another photo", tags: ["私密"], other: "私密", expected: "私密 2"),
        Had(testDescription: "a tag that only a photo has", other: "私密", expected: "私密 2"),
        Had(testDescription: "categories", categories: ["私密", "私密 2"], expected: "私密 3"),
    ])
    func EDITING_16_1_givesTheFirstPrivateTagOrANewOne(had: Had) async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png", "c.png")
        try folder.makeLibrary(
            tags: had.tags, categories: had.categories, restricted: had.restricted,
            photos: had.other.map { ["c.png": [$0]] } ?? [:])
        try await app.addSorted(folder)

        app.model.choose(.makePrivate, on: "a.png")
        await app.model.finishWork()

        #expect(try recorded("a.png") == [had.expected])
        let library = try folder.library(as: nil)
        #expect(library.rules.restrictedTags == had.restricted + [had.expected].filter { !had.restricted.contains($0) })
        #expect(library.tagList.tags.contains(had.expected))
        await app.perform(.hideRestricted)
        #expect(app.photos == ["b.png", "c.png"])
    }

    @Test func EDITING_16_1_givesATagThatHasAnotherNameNow() async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)
        app.model.choose(.makePrivate, on: "a.png")
        await app.model.finishWork()
        app.openAllTags()
        try await app.rename("私密", to: "證件")
        app.model.show(.allPhotos)

        app.model.choose(.makePrivate, on: "b.png")
        await app.model.finishWork()

        #expect(try recorded("a.png") == ["證件"] && recorded("b.png") == ["證件"])
        #expect(try folder.tagList().tags == ["證件"])
    }

    /// The app has not heard of it, and only the log says that the tag is restricted.
    @Test func EDITING_16_1_givesTheTagOfAnotherDevice() async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)
        var other = try folder.library(as: iPhone)
        try other.editTagList(at: at("09:00")) { try $0.addTag("證件", in: nil) }
        let change = loggedRestricted(changed: at("09:01"), added: ["證件"])
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:01"), [], restrictedTags: change)])

        app.model.choose(.makePrivate, on: "a.png")
        await app.model.finishWork()

        #expect(try recorded("a.png") == ["證件"])
        #expect(try folder.tagList().tags == ["證件"])
    }

    @Test func EDITING_16_1_givesNoTagThatTheSettingsDoNotRestrict() async throws {
        let app = try TestApp()
        try folder.images("a.png", "b.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)
        // The device has a log from now on, which can be written also while `_photocase` cannot.
        try app.view("b.png")
        app.model.rate(3)
        app.model.perform(.back)
        await app.perform(.hideRestricted)
        func setWritable(_ isWritable: Bool) throws {
            try folder.setRights(isWritable ? 0o644 : 0o444, of: settingsFile)
            try folder.setRights(isWritable ? 0o755 : 0o555, of: "_photocase")
        }
        try setWritable(false)
        defer { try? setWritable(true) }

        app.model.choose(.makePrivate, on: "a.png")

        try #require(!app.photos.contains("a.png"))
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()
        #expect(!app.photos.contains("a.png"))
        #expect(app.model.notice?.text.contains("還沒有存好") == true)
        #expect(folder.writtenRecord("a.png") == nil)
        #expect(try folder.tagList().tags == [])
        try setWritable(true)
        app.model.tryAgain()
        #expect(try await app.wait { (try? recorded("a.png")) == ["私密"] })
        await app.model.finishWork()
        #expect(try folder.library(as: nil).rules.restrictedTags == ["私密"])
        #expect(app.photos == ["b.png"])
    }

    // MARK: - What the app says

    @Test func EDITING_17_1_leavesAFolderWhosePhotosAreAllPrivate() async throws {
        let app = try TestApp()
        try folder.images("證件/a.png", "證件/b.png", "c.png")
        try folder.makeLibrary()
        try await app.addSorted(folder)
        await app.perform(.hideRestricted)
        app.model.show(.folder("證件"))
        app.model.perform(.selectAll)

        app.model.perform(.makePrivate)
        for isSaved in [false, true] {
            if isSaved { await app.model.finishWork() }
            #expect(app.model.places == [.allPhotos] && app.photos == ["c.png"])
            #expect(app.model.notice?.text.contains("這 2 張照片") == true)
            #expect(!Screen(app.model).names("證件"))
        }
    }

    @Test(arguments: [Surroundings.Device.mac, .iPhone], [true, false])
    func EDITING_17_1_saysTheFirstTimeWhatHidesThePhoto(device: Surroundings.Device, hides: Bool) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: device)

        app.model.choose(.makePrivate, on: "a.png")
        await app.model.finishWork()

        #expect(app.photos == ["a.png", "b.png"])
        let notice = app.model.notice
        for part in ["已設為私密", "只有相匣會藏起來", device == .mac ? "Finder" : "檔案", "其他 App 裡還是看得到"] {
            #expect(notice?.text.contains(part) == true, "\(part)")
        }
        #expect(notice?.offersToHide == true && notice?.offersToTryAgain == false)

        guard hides else {
            app.model.choose(.makePrivate, on: "b.png")
            #expect(app.model.notice == nil)
            await app.model.finishWork()
            #expect(app.model.notice == nil)
            #expect(try recorded("b.png") == ["私密"])
            return
        }
        await app.perform(.hideRestricted)
        #expect(app.photos == ["b.png"])
        #expect(app.model.notice?.text == "這張照片現在有私密標籤，所以不再顯示。關掉「隱藏私密照片」就看得到。")
        #expect(app.model.notice?.offersToHide == false)
        app.model.show(.untagged)
        #expect(app.model.notice == nil)
    }

    // MARK: - Private no longer

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func EDITING_18_1_offersOneOfTheTwo(device: Surroundings.Device) async throws {
        try folder.images("a.png", "b.png", "d.png")
        try folder.copy("a.png", to: "c.png")
        try folder.makeLibrary(
            tags: [restricted, family], restricted: [restricted, family],
            photos: ["a.png": [restricted], "b.png": [family]])
        let app = try TestApp(device)
        try await app.addSorted(folder)

        let rows: [(selected: String, isPrivate: Bool)] = [
            ("a", true), ("b", true), ("c", false), ("d", false), ("a b", true), ("a d", false),
        ]
        for row in rows {
            try app.select(row.selected)
            let line = lastLine(on: PhotoPath("\(row.selected.prefix(1)).png"), in: app)
            #expect(line?.title == (row.isPrivate ? "取消私密" : "設為私密"), "\(row.selected)")
            #expect(line?.action == (row.isPrivate ? .endPrivate : .makePrivate), "\(row.selected)")
            #expect(app.model.state(of: .makePrivate).title == line?.title, "\(row.selected)")
        }
    }

    @Test func EDITING_18_1_takesEveryPrivateTagOffAPhotoAndTheFilesBesideIt() async throws {
        let app = try TestApp()
        try folder.image("a.jpg")
        try folder.image("b.jpg")
        try folder.photo("b.CR2", bytes: 2100)
        try folder.makeLibrary(
            tags: ["私密", family], restricted: ["私密", family],
            photos: ["a.jpg": ["地點|京都", "私密"], "b.CR2": ["相機|RAW", family]])
        try await app.addSorted(folder)
        #expect(lastLine(on: "b.jpg", in: app)?.title == "取消私密")

        app.model.choose(.endPrivate, on: "a.jpg")
        await app.model.finishWork()
        #expect(try recorded("a.jpg") == ["地點|京都"])
        #expect(app.model.notice == nil)

        app.model.choose(.endPrivate, on: "b.jpg")
        await app.model.finishWork()
        #expect(try recorded("b.CR2") == ["相機|RAW"])
        #expect(folder.writtenRecord("b.jpg") == nil)
        let text = app.model.notice?.text
        #expect(text?.contains("拿掉了私密標籤") == true && text?.contains("人物 › 家人") == true)
        #expect(lastLine(on: "b.jpg", in: app)?.title == "設為私密")

        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.jpg", "b.jpg"])
        #expect(!Screen(app.model).names("家人"))
    }

    /// A change only hides before it is saved.
    @Test func EDITING_18_1_showsNoPhotoBeforeItIsSaved() async throws {
        let app = try TestApp()
        try folder.images("旅行/a.png", "b.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["旅行/a.png": [restricted]])
        try await app.addSorted(folder)
        try #require(lastLine(on: "旅行/a.png", in: app)?.title == "取消私密")
        try folder.setWritable("旅行", false)
        defer { try? folder.setWritable("旅行", true) }

        app.model.choose(.endPrivate, on: "旅行/a.png")
        app.model.perform(.hideRestricted)

        #expect(app.photos == ["b.png"])
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()
        #expect(!app.photos.contains("旅行/a.png"))
        try folder.setWritable("旅行", true)
        app.model.tryAgain()
        #expect(try await app.wait { app.photos == ["旅行/a.png", "b.png"] })
        #expect(try recorded("旅行/a.png") == [])
    }
}
