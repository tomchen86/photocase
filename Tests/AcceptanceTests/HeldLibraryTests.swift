import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the app shows while a library does not answer, and what happens meanwhile. One at a time, since each of them
/// keeps a thread waiting.
@Suite(.serialized) @MainActor struct HeldLibraryTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "甲")
    }

    /// Adds a library. Without its photos on the screen, a test would wait for nothing.
    private func add(_ folder: TestFolder, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await app.add(folder)
        try #require(app.model.main == .photos, "the app does not show the library", sourceLocation: sourceLocation)
    }

    // MARK: - A library that is removed

    /// Nobody knows when the drive answers, and the app can be ended before.
    @Test func BROWSE_42_1_keepsNothingOfALibraryThatIsRemovedWhileItIsOpened() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["私人|日記"])
        try await app.hold(settingsFile) { app.model.choose(folder.url) }
        try #require(!app.own.files(holding: "日記").isEmpty)

        app.model.remove(try app.entry("甲").id)
        app.model.answer(agree: true)

        #expect(try await app.wait { app.own.files(holding: "日記").isEmpty })
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(app.own.files(holding: "日記") == [])
    }

    // MARK: - The app goes on

    @Test func BROWSE_27_1_goesOnWhileALibraryIsOpened() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try folder.image("旅行/b.png")

        try await app.hold(duringTheUpdate) { app.model.choose(folder.url) }

        app.model.perform(.larger)
        #expect(app.model.layout.size == 3)
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    @Test func BROWSE_27_1_goesOnDuringARefresh() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try folder.image("旅行/b.png")
        try await add(folder)

        for moment in [duringTheUpdate, endOfTheRefresh] {
            app.model.show(.allPhotos)
            try await app.hold(moment) { app.model.perform(.refresh) }
            app.model.show(.folder("旅行"))
            #expect(app.photos == ["旅行/b.png"])
            app.model.sort(by: .filename)
            #expect(try await app.wait { app.labels == [nil] })
            #expect(app.drive.isHolding)
            await app.letGo()
            #expect(app.photos == ["旅行/b.png"])
        }
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    @Test func BROWSE_27_1_savesDuringARefresh() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try await app.openSettings()

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        app.model.saveSettings()

        #expect(try await app.wait { folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}" })
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(app.model.settings == nil)
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    // MARK: - The list of the last refresh

    @Test func BROWSE_23_1_showsTheLastListUntilTheNewOneIsThere() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try folder.image("b.png", .blue)

        try await app.hold(duringTheUpdate) { app.startAgain() }

        #expect(try await app.wait { app.photos == ["a.png"] })
        #expect(app.lines(.library).first == "全部照片 1")
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(Set(app.photos) == ["a.png", "b.png"])
    }

    /// The list says the same of the photo before and after, so only `cell(of:)` tells.
    @Test func BROWSE_23_1_showsAThumbnailThatIsMade() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try folder.remove("_photocase/cache/thumbnails")

        try await app.hold(duringTheUpdate) { app.startAgain() }
        #expect(try await app.wait { app.photos == ["a.png"] })
        let items = app.model.grid.sections.flatMap(\.items)
        let drawn = DrawnCell(app.model, "a.png")
        #expect(drawn.cell?.thumbnail == nil && drawn.cell?.placeholder.isEmpty == false)
        await app.letGo()

        #expect(try await app.wait(seconds: 5) { drawn.cell?.thumbnail != nil })
        #expect(app.model.grid.sections.flatMap(\.items) == items)
    }

    /// As after a download or a copy. What the photo says of itself is the same, and its thumbnail has another name.
    @Test func BROWSE_23_1_showsTheThumbnailOfAFileWithAnotherTime() async throws {
        try folder.makeLibrary()
        try folder.photo("a.png", taken: "2026:01:01 10:00:00")
        try await add(folder)
        try folder.setModified("a.png", Date(timeIntervalSince1970: 1_700_000_000))

        await app.refresh()

        let thumbnail = try #require(app.model.cell(of: "a.png")?.thumbnail)
        #expect(FileManager.default.fileExists(atPath: thumbnail.path))
    }

    // MARK: - What takes long

    @Test func BROWSE_24_3_showsHowFarARefreshIs() async throws {
        try folder.makeLibrary()
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try await add(folder)
        #expect(app.model.activity == nil)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.clock.advance(by: .milliseconds(1900))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.model.activity == nil)

        #expect(try await app.wait { app.model.activity != nil })
        let activity = try #require(app.model.activity)
        #expect(activity.text.contains("正在更新照片清單") && activity.text.contains("再核對標籤，共 3"))
        #expect(activity.progress?.total == 3)
        await app.letGo()
        #expect(app.model.activity == nil)
    }

    /// The app does not hear of each of many photos.
    @Test func BROWSE_24_3_saysThatItChecksTheTagsOfManyPhotosToo() async throws {
        try folder.makeLibrary()
        try folder.image("1.png")
        for number in 2...201 { try folder.copy("1.png", to: "\(number).png") }
        try await add(folder)
        try #require(app.photos.count == 201)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        #expect(try await app.wait(seconds: 10) { activityHas("再核對標籤，共 201") }, "\(app.model.activity?.text ?? "-")")
        await app.letGo()
    }

    /// The refresh stands still at a new photo, which it does not open before that, since it has a record.
    @Test func BROWSE_24_3_countsThePhotosInBetween() async throws {
        try folder.makeLibrary()
        for name in ["a.png", "b.png"] { try folder.image(name) }
        try await add(folder)
        try folder.image("新的.png")
        try folder.writeTagFile([written("新的.png", ["rating": 3])])
        app.drive.hold(reading: "/新的.png")
        app.model.perform(.refresh)

        #expect(try await app.wait(seconds: 10) { activityHas("正在更新照片清單：2／3") }, "\(app.model.activity?.text ?? "-")")
        await app.letGo()
    }

    /// The refresh stands still at a new photo that it opens for its tags, before it counts the first one.
    @Test func BROWSE_24_3_saysThatItReadsTheTagsBeforeItCounts() async throws {
        try folder.makeLibrary()
        for name in ["a.png", "b.png"] { try folder.image(name) }
        try await add(folder)
        try folder.image("新的.png")
        app.drive.hold(reading: "/新的.png")
        app.model.perform(.refresh)

        #expect(try await app.wait { app.drive.isHolding && app.model.activity?.progress?.done == 0 })
        let text = try #require(app.model.activity?.text)
        #expect(text.contains("正在更新照片清單") && text.contains("先讀標籤，共 3") && !text.contains("0"))
        await app.letGo()
        #expect(app.model.activity == nil && app.photos.count == 3)
    }

    @Test func BROWSE_24_3_countsNoHiddenPhoto() async throws {
        try await addHiddenPhoto()
        await app.perform(.hideRestricted)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        #expect(try await app.wait { app.model.activity != nil })

        let activity = try #require(app.model.activity)
        #expect(activity.text.contains("正在更新照片清單"))
        #expect(!activity.text.contains(/[0-9]/))
        #expect(activity.progress == nil)
        await app.letGo()
    }

    /// The first refresh of a library stands still at the tag file of its second folder, where it has found three files.
    @Test(arguments: [false, true])
    func BROWSE_24_3_countsTheFilesUntilItKnowsThePhotos(hides: Bool) async throws {
        try folder.makeLibrary()
        for name in ["a.png", "b.png", "旅行/c.png"] { try folder.image(name) }
        try folder.write("清水寺", to: "筆記.txt")
        try folder.writeTagFile(in: "旅行", [])
        if hides { await app.perform(.hideRestricted) }
        let held = await HeldFile(folder.url.appendingPathComponent(folder.tagFile(in: "旅行")))
        defer { held.letGo() }

        app.model.choose(folder.url)
        #expect(try await app.wait(seconds: 10) { activityHas("正在找照片", hides ? "" : "3") })
        let finding = try #require(app.model.activity)
        #expect(finding.text.contains("第一次會比較久"))
        #expect(finding.text.contains(/[0-9]/) == !hides)
        #expect(finding.progress == nil)
        // The number goes at once when hiding is turned on, and is there again after that.
        app.model.perform(.hideRestricted)
        #expect(activityHas("正在找照片") && app.model.activity?.text.contains(/[0-9]/) == hides)
        app.model.perform(.hideRestricted)
        #expect(app.model.activity == finding)
        app.drive.hold(endOfTheRefresh)
        held.letGo()

        #expect(try await app.wait { app.drive.isHolding && activityHas("正在更新照片清單", hides ? "" : "3") })
        let updating = try #require(app.model.activity)
        #expect(updating.text.contains("第一次會比較久") && !updating.text.contains("正在找照片"))
        #expect(updating.text.contains(/[0-9]/) == !hides)
        await app.letGo()
        #expect(app.model.activity == nil && app.photos.count == 3)

        // It is no first time any more.
        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        #expect(try await app.wait { activityHas("正在更新照片清單") })
        #expect(app.model.activity?.text.contains("第一次") == false)
        await app.letGo()
    }

    @Test func BROWSE_24_3_saysNothingOfAFirstTimeWhereAnotherDeviceHasRefreshed() async throws {
        try folder.makeLibrary()
        for name in ["a.png", "旅行/c.png"] { try folder.image(name) }
        try folder.writeTagFile(in: "旅行", [])
        try await folder.refresh(as: macBook)
        let held = await HeldFile(folder.url.appendingPathComponent(folder.tagFile(in: "旅行")))
        defer { held.letGo() }

        app.model.choose(folder.url)
        #expect(try await app.wait(seconds: 10) { activityHas("正在找照片") })
        #expect(app.model.activity?.text.contains("第一次") == false)
        held.letGo()
        await app.model.finishWork()
        #expect(app.photos.count == 2)
    }

    private func activityHas(_ texts: String...) -> Bool {
        texts.allSatisfy { $0.isEmpty || app.model.activity?.text.contains($0) == true }
    }

    @Test func BROWSE_24_3_showsThatASaveRuns() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }

        app.model.saveSettings()
        try await Task.sleep(for: .milliseconds(200))
        app.clock.advance(by: .milliseconds(400))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.model.activity == nil)

        #expect(try await app.wait(seconds: 10) { app.model.activity?.text.contains("正在儲存") == true })
        #expect(app.model.settings?.canSave == false)
        #expect(folder.json(settingsFile)?["folderRule"] == nil)
        held.letGo()
        await app.model.finishWork()
        #expect(app.model.activity == nil)
        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
    }

    // MARK: - Asked during a refresh

    @Test func BROWSE_22_1_refreshesOnceMoreWhenItWasAskedMeanwhile() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        // The refresh has listed the folder already.
        try folder.image("b.png", .blue)
        for _ in 0..<3 { app.model.perform(.refresh) }
        let before = app.drive.count(of: "/" + tagListFile)
        await app.letGo()

        #expect(Set(app.photos) == ["a.png", "b.png"])
        // As often as one refresh asks for it.
        let once = app.drive.count(of: "/" + tagListFile) - before
        await app.refresh()
        #expect(app.drive.count(of: "/" + tagListFile) - before == 2 * once)
    }

    // MARK: - A result that is out of date

    @Test func BROWSE_25_2_showsNothingOfALibraryThatIsNoLongerOpen() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try other.image("b.png")
        try folder.makeLibrary()
        for name in ["旅行/a.png", "旅行/a2.png", "旅行/a3.png"] { try folder.image(name) }
        try await add(other)
        try await add(folder)

        try await app.hold("/甲" + endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.open(try app.entry("乙").id)
        let log = ScreenLog(app.model)
        #expect(try await app.wait { app.photos == ["b.png"] })
        #expect(app.drive.isHolding)
        app.clock.advance(by: .seconds(5))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.model.activity == nil)
        await app.letGo()

        #expect(app.photos == ["b.png"])
        #expect(app.libraries == ["*乙", "甲"])
        #expect(!log.screens.contains { $0.names("旅行") || $0.count == 3 || $0.activity?.progress?.total == 3 })
    }

    /// The library is opened again while an older refresh of it is still held.
    @Test func BROWSE_25_2_doesNotTakeAnOlderRefreshOfTheSameLibrary() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try other.image("旅行/b.png")
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(other)
        try await add(folder)

        try await app.hold("/甲" + endOfTheRefresh) { app.model.perform(.refresh) }
        app.drive.holdNoOther()
        app.model.open(try app.entry("乙").id)
        #expect(try await app.wait { app.photos == ["旅行/b.png"] })
        try folder.image("new.png", .blue)
        app.model.open(try app.entry("甲").id)
        #expect(try await app.wait { Set(app.photos) == ["a.png", "new.png"] })
        #expect(app.drive.isHolding)
        let log = ScreenLog(app.model)
        await app.letGo()
        try await Task.sleep(for: .milliseconds(300))

        #expect(Set(app.photos) == ["a.png", "new.png"])
        #expect(log.screens.allSatisfy { $0.count == 2 })
    }

    @Test func BROWSE_25_2_doesNotTakeRulesFromBeforeASave() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "b.png"])

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        // This refresh has listed the folder already, and the one after the save finds it.
        try folder.image("c.png", .blue)
        app.model.perform(.settings)
        #expect(try await app.wait { app.model.settings != nil })
        app.model.restrict("地點|京都")
        app.model.saveSettings()
        #expect(try await app.wait { app.model.settings == nil })
        #expect(app.drive.isHolding)
        let log = ScreenLog(app.model)
        await app.letGo()

        #expect(Set(app.photos) == ["b.png", "c.png"])
        #expect(!log.screens.contains { $0.names("a.png") })
    }

    /// The change is in the device's log by then, and the refresh that runs has read the logs before.
    @Test func BROWSE_25_2_doesNotTakeRulesFromBeforeASaveThatFailed() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "b.png"])

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.perform(.settings)
        #expect(try await app.wait { app.model.settings != nil })
        app.model.restrict("地點|京都")
        try setWritable(false)
        defer { try? setWritable(true) }
        app.model.saveSettings()
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        try setWritable(true)
        #expect(app.drive.isHolding)
        #expect(app.photos == ["b.png"])
        let log = ScreenLog(app.model)
        await app.letGo()

        #expect(app.photos == ["b.png"])
        #expect(!log.screens.contains { $0.names("a.png") })
        #expect(app.model.notice?.offersToTryAgain == true)
    }

    @Test func BROWSE_25_2_takesTheListOfARefreshDuringWhichAPhotoWasRated() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary()
        try await add(folder)
        var before = app.drive.count(of: endOfTheRefresh)
        await app.refresh()
        let ofOneRefresh = app.drive.count(of: endOfTheRefresh) - before
        try folder.image("c.png", .blue)
        try app.view("a.png")
        before = app.drive.count(of: endOfTheRefresh)

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.rate(4)
        #expect(try await app.wait { folder.writtenRecord("a.png")?["rating"] as? Int == 4 })
        #expect(app.drive.isHolding)
        await app.letGo()

        #expect(Set(app.photos) == ["a.png", "b.png", "c.png"])
        #expect(try app.details()[.rating]?.text == "4")
        #expect(app.drive.count(of: endOfTheRefresh) - before == ofOneRefresh)
    }

    @Test func BROWSE_25_2_hidesAPhotoThatWasRestrictedDuringARefresh() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await add(folder)
        await app.perform(.hideRestricted)
        try app.view("b.png")

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        app.model.add("分級|限制級")
        #expect(app.viewed == "a.png")
        #expect(try await app.wait { app.photos == ["a.png"] })
        #expect(app.drive.isHolding)
        let log = ScreenLog(app.model)
        await app.letGo()

        #expect(app.photos == ["a.png"])
        #expect(!log.screens.contains { $0.names("b.png") })
    }

    /// The refresh reads the record of `z/b.png` only after another device has changed what the app wrote.
    @Test func BROWSE_25_2_hidesWhatAnotherDeviceRestrictedAfterASave() async throws {
        let restricted: TagPath = "分級|限制級"
        for name in ["a/a.png", "z/b.png", "z/c.png"] { try folder.image(name) }
        try folder.makeLibrary(
            tags: [restricted, "海邊"], restricted: [restricted],
            photos: ["a/a.png": ["海邊"], "z/b.png": ["海邊"], "z/c.png": ["海邊"]])
        try await add(folder)
        app.model.sort(by: .filename)
        await app.perform(.hideRestricted)
        try app.view("z/b.png")
        try await app.hold("/a/_photocase.json") { app.model.perform(.refresh) }
        app.model.rate(4)
        #expect(try await app.wait { folder.writtenRecord("z/b.png")?["rating"] as? Int == 4 })
        try folder.library(as: iPhone).set("z/b.png", at: at("23:00")) { $0.tags = [restricted] }

        await app.letGo()

        #expect(app.photos == ["a/a.png", "z/c.png"])
        #expect(app.viewed == "z/c.png")
    }

    @Test func BROWSE_25_2_keepsATagThatWasMadeDuringARefresh() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"])
        try await add(folder)
        try app.view("a.png")
        _ = try app.details()
        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

        app.model.typeTag("奈良")
        app.model.addTypedTag(in: "地點")
        #expect(try await app.wait { (try? folder.library(as: nil).tagList.tags.contains("地點|奈良")) == true })
        app.model.takeOff("地點|奈良")
        await app.letGo()

        #expect(outline(app.model.allTags) == ["地點 0", "  京都 0", "  奈良 0"])
    }

    // MARK: - A library that is moved during a refresh

    @Test(arguments: [true, false])
    func BROWSE_5_1_looksWhereTheFolderIsAfterARefresh(systemCanTell: Bool) async throws {
        try folder.makeLibrary()
        try folder.image("旅行/a.png")
        try await add(folder)
        app.model.show(.folder("旅行"))

        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
        let moved = try TestFolder(moving: folder, to: "遊記")
        if systemCanTell { app.access.follow(folder, to: moved) }
        let log = ScreenLog(app.model)
        await app.letGo()

        if systemCanTell {
            #expect(app.photos == ["旅行/a.png"])
            #expect(app.libraries == ["*遊記"])
            #expect(app.model.places == [.folder("旅行")])
        } else {
            guard case .unavailable(let text) = app.model.main else {
                Issue.record("the app shows \(app.model.main)")
                return
            }
            #expect(text.contains("甲") && text.contains("找不到"))
            #expect(app.libraries == ["*甲?"])
        }
        #expect(!log.screens.contains { $0.count == 0 || ($0.main == .photos && $0.photos.isEmpty) })
        #expect(moved.contents.contains("旅行/a.png"))
    }

    // MARK: - Hidden photos

    /// `a.png` without a tag and `秘密/b.png` with a restricted one, in the app, which hides restricted photos.
    private func addHiddenPhoto() async throws {
        try folder.image("a.png")
        try folder.image("秘密/b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try await add(folder)
    }

    private func showsTheHiddenPhoto(_ log: ScreenLog) -> Bool {
        log.screens.contains { $0.names("b.png") || $0.names("秘密") || $0.count == 2 }
    }

    @Test func BROWSE_29_2_showsNothingBeforeTheLibraryIsUpToDate() async throws {
        try await addHiddenPhoto()
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])

        try await app.hold(duringTheUpdate) { app.startAgain() }
        let log = ScreenLog(app.model)
        try await Task.sleep(for: .milliseconds(500))
        guard case .reading(let text) = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(!text.isEmpty)
        #expect(!Screen(app.model).names("a.png"))
        #expect(app.model.sidebar.flatMap(\.rows).allSatisfy { ($0.count ?? 0) == 0 })

        // Up to date, and the refresh still runs.
        app.drive.hold(endOfTheRefresh)
        #expect(try await app.wait { app.drive.isHolding && app.photos == ["a.png"] })
        #expect(app.drive.isHolding)
        await app.letGo()
        #expect(app.photos == ["a.png"])
        #expect(!showsTheHiddenPhoto(log))
    }

    @Test func BROWSE_29_2_showsNothingWhenTheSwitchIsTurnedOnBeforeTheLibraryIsUpToDate() async throws {
        try await addHiddenPhoto()

        try await app.hold(duringTheUpdate) { app.startAgain() }
        #expect(try await app.wait { app.photos.count == 2 })
        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        #expect(app.photos.isEmpty)
        #expect(app.drive.isHolding)
        await app.letGo()

        #expect(app.photos == ["a.png"])
        #expect(!showsTheHiddenPhoto(log))
    }

    // MARK: - Settings that go while the app is at work

    /// `a.png` without a tag and `秘密/b.png` with one that only the settings restrict, as after a library was made from a
    /// template. The app hides restricted photos.
    private func addPhotoThatOnlyTheSettingsHide() async throws {
        try folder.image("a.png")
        try folder.image("秘密/b.png", .blue, bytes: 3000)
        try folder.makeLibrary(tags: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try folder.write(#"{"restrictedTags": ["分級|限制級"]}"#, to: settingsFile)
        try await add(folder)
        await app.perform(.hideRestricted)
        try #require(app.photos == ["a.png"])
    }

    /// Does something for which the app reads the settings, and moves them away once it waits for them.
    private func moveSettings(away: TestFolder, during start: () -> Void) async throws {
        let held = await HeldFile(folder.url.appendingPathComponent(settingsFile))
        defer { held.letGo() }
        start()
        try await Task.sleep(for: .milliseconds(500))
        try folder.move(settingsFile, away: away)
        held.letGo()
        await app.model.finishWork()
    }

    @Test func BROWSE_4_2_makesNoSettingsWhereTheyGoDuringASave() async throws {
        try await addPhotoThatOnlyTheSettingsHide()
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        let away = try TestFolder()

        try await moveSettings(away: away) { app.model.saveSettings() }

        #expect(!folder.has(settingsFile))
        #expect(app.model.notice?.text.contains("settings.json") == true)
        try away.move(settingsFile, away: folder)
        app.model.tryAgain()
        await app.model.finishWork()
        let rules = try folder.library(as: nil).rules
        #expect(rules.folderRule == "{yyyy}" && rules.restrictedTags == ["分級|限制級"])
        #expect(app.photos == ["a.png"])
    }

    @Test func BROWSE_29_2_showsNothingWhereTheSettingsGoWhileTheLibraryIsOpened() async throws {
        try await addPhotoThatOnlyTheSettingsHide()
        let away = try TestFolder()
        app.startAgain()
        await app.model.finishWork()
        var log: ScreenLog?

        try await moveSettings(away: away) {
            app.startAgain()
            log = ScreenLog(app.model)
        }

        #expect(app.photos.isEmpty)
        #expect(log.map(showsTheHiddenPhoto) == false)
        #expect(!folder.has(settingsFile))
    }

    // MARK: - A save that fails

    /// Lets nothing be written directly in `_photocase`, or lets it again.
    private func setWritable(_ writable: Bool) throws {
        for (path, permissions) in [(settingsFile, writable ? 0o644 : 0o444), ("_photocase", writable ? 0o755 : 0o555)]
        {
            try FileManager.default.setAttributes(
                [.posixPermissions: permissions], ofItemAtPath: folder.url.appendingPathComponent(path).path)
        }
    }

    @Test func BROWSE_32_1_offersToTryAgainOnceTheRefreshHasEnded() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try setWritable(false)
        defer { try? setWritable(true) }

        try await app.hold(endOfTheRefresh) { app.model.saveSettings() }
        let notice = try #require(app.model.notice)
        #expect(!notice.text.isEmpty)
        #expect(!notice.offersToTryAgain)
        #expect(app.model.settings?.canSave == false)
        #expect(app.model.settings?.rules.folderRule == "{yyyy}")
        #expect(app.photos == ["a.png"])
        await app.letGo()
        #expect(app.model.notice?.offersToTryAgain == true)
        #expect(app.model.settings?.canSave == true)
        #expect(app.model.settings?.rules.folderRule == "{yyyy}")
        #expect(app.photos == ["a.png"])
        #expect(folder.json(settingsFile)?["folderRule"] == nil)

        try setWritable(true)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(app.model.settings == nil)
        #expect(app.model.notice == nil)
    }

    /// The change is in the device's log, so every other device hides the photo from then on.
    @Test func BROWSE_32_1_hidesWhatASaveRestrictsThatFailed() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "b.png"])
        try await app.openSettings()
        app.model.restrict("地點|京都")
        try setWritable(false)
        defer { try? setWritable(true) }

        try await app.hold(tagListFile) { app.model.saveSettings() }
        #expect(app.model.notice != nil)
        #expect(app.photos == ["b.png"])
        try setWritable(true)
        await app.letGo()

        #expect(app.model.notice != nil)
        #expect(app.model.settings != nil)
        #expect(app.photos == ["b.png"])
    }

    /// The library shows no photo then, but is still the one that the settings belong to.
    @Test func BROWSE_32_1_keepsWhatWasEnteredWhereNoPhotoIsShown() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        try await app.openSettings()
        app.model.restrict("地點|京都")
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        // As a drive has it that cannot be reached.
        try folder.setReadable(folder.logFile(iPhone), false)
        defer { try? folder.setReadable(folder.logFile(iPhone), true) }
        app.drive.setNotDownloaded([folder.logFile(iPhone)])

        await app.saveSettings()
        #expect(app.photos.isEmpty)
        await app.comeToFront()
        #expect(app.model.settings?.rules.folderRule == "{yyyy}")
        #expect(app.model.settings?.restrictedTags.count == 1)

        try folder.setReadable(folder.logFile(iPhone), true)
        app.drive.setNotDownloaded([])
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["b.png"])
        #expect(app.model.settings == nil)
        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
    }

    /// Nothing of the save got into a file, not even into the log.
    @Test func BROWSE_32_1_showsAgainWhatNoFileRestricts() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        try await app.openSettings()
        app.model.restrict("地點|京都")
        let logs = folder.url.appendingPathComponent("_photocase/logs").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: logs)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: logs) }

        try await app.hold(endOfTheRefresh) { app.model.saveSettings() }
        #expect(app.photos.isEmpty)
        await app.letGo()

        #expect(app.photos == ["a.png"])
        #expect(app.model.notice?.offersToTryAgain == true)
        #expect(app.model.settings?.restrictedTags.count == 1)
    }

    /// The log has the save, the settings do not, and then the person wants it as it was.
    @Test func BROWSE_32_1_savesWhatIsAsItWasBeforeASaveThatFailed() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], restricted: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        try await add(folder)
        await app.perform(.hideRestricted)
        try await app.openSettings()
        app.model.takeOffRestriction(of: "地點|京都")
        try setWritable(false)
        defer { try? setWritable(true) }
        try await app.hold(tagListFile) { app.model.saveSettings() }
        try setWritable(true)
        await app.letGo()
        #expect(app.model.notice != nil)

        app.model.restrict("地點|京都")
        await app.saveSettings()

        #expect(app.model.settings == nil)
        #expect(app.photos == ["b.png"])
        #expect(try folder.library(as: nil).rules.restrictedTags == ["地點|京都"])
    }

    /// The person goes on to type after they pressed the button.
    @Test func BROWSE_32_1_savesWhatWasEnteredWhenThePersonTriedAgain() async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try setWritable(false)
        try folder.setReadable(tagListFile, false)
        defer {
            try? setWritable(true)
            try? folder.setReadable(tagListFile, true)
        }
        await app.saveSettings()
        try setWritable(true)
        try folder.setReadable(tagListFile, true)

        try await app.hold(endOfTheRefresh) { app.model.tryAgain() }
        app.model.enterSettings { $0.folderRule = "{yyyy}/{mm" }
        await app.letGo()

        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(app.model.settings?.rules.folderRule == "{yyyy}/{mm")
    }

    @Test func BROWSE_32_1_tellsOfTheSaveBeforeOtherProblems() async throws {
        let file = "旅行/_photocase.json"
        try folder.makeLibrary()
        try folder.image("旅行/a.png")
        try await add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try folder.write(#"{"records": ["#, to: file)
        try setWritable(false)
        defer { try? setWritable(true) }

        // The save has failed, and the refresh after it succeeds.
        try await app.hold(duringTheUpdate) { app.model.saveSettings() }
        try setWritable(true)
        let text = try #require(app.model.notice?.text)
        await app.letGo()
        #expect(app.model.notice == Notice(text: text, offersToTryAgain: true))
        #expect(!text.contains(file))

        app.model.closeSettings()
        #expect(app.model.notice?.text.contains(file) == true)
        try folder.write(#"{"folderRule": "#, to: settingsFile)
        await app.refresh()
        #expect(app.model.notice?.text.contains("settings.json") == true)
        #expect(app.model.notice?.text.contains(file) == false)
    }

    @Test(arguments: [true, false])
    func BROWSE_32_1_refreshesBeforeItSavesAgainWhereTheRefreshFailedToo(pressesSave: Bool) async throws {
        try folder.makeLibrary()
        try folder.image("a.png")
        try await add(folder)
        try await app.openSettings()
        app.model.enterSettings { $0.folderRule = "{yyyy}" }
        try setWritable(false)
        try folder.setReadable(tagListFile, false)
        defer {
            try? setWritable(true)
            try? folder.setReadable(tagListFile, true)
        }
        await app.saveSettings()
        #expect(app.model.notice?.offersToTryAgain == true)
        #expect(app.photos == ["a.png"])

        try setWritable(true)
        try folder.setReadable(tagListFile, true)
        try await app.hold(endOfTheRefresh) {
            if pressesSave { app.model.saveSettings() } else { app.model.tryAgain() }
        }
        #expect(folder.json(settingsFile)?["folderRule"] == nil)
        await app.letGo()

        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(app.model.settings == nil)
        #expect(app.model.notice == nil)
    }
}
