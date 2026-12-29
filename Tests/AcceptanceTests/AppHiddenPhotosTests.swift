import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The switch that hides restricted photos. What shows while the library does not answer is in `HeldLibraryTests`.
@Suite @MainActor struct AppHiddenPhotosTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - A device that cannot keep it

    private static let showsAgain = "下次打開時，私密照片會顯示出來"

    private func openAPrivatePhoto() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["b.png": ["分級|限制級"]])
        try await app.add(folder)
        try app.view("b.png")
    }

    /// - Parameter tries: Whether the person tries again, or does something else that the app keeps.
    @Test(arguments: [true, false])
    func BROWSE_45_1_saysThatTheDeviceCannotKeepTheSwitch(tries: Bool) async throws {
        try await openAPrivatePhoto()
        try app.own.setRights(0o555, of: "")
        defer { try? app.own.setRights(0o755, of: "") }
        func expectNotice(sourceLocation: SourceLocation = #_sourceLocation) {
            let notice = app.model.notice
            #expect(notice?.text.contains(Self.showsAgain) == true, sourceLocation: sourceLocation)
            #expect(notice?.text.contains("隱藏私密照片") == true, sourceLocation: sourceLocation)
            #expect(notice?.offersToTryAgain == true, sourceLocation: sourceLocation)
        }

        await app.perform(.hideRestricted)
        expectNotice()
        #expect(app.viewed != "b.png")
        app.model.show(.allPhotos)
        expectNotice()
        #expect(app.photos == ["a.png"])
        app.model.tryAgain()
        await app.model.finishWork()
        expectNotice()

        try app.own.setRights(0o755, of: "")
        if tries { app.model.tryAgain() } else { app.model.perform(.larger) }
        await app.model.finishWork()
        #expect(app.model.notice == nil)
        await app.restart()
        #expect(app.model.state(of: .hideRestricted).isOn == true && app.photos == ["a.png"])
    }

    /// The next start then hides more than the person asked for, and nothing shows.
    @Test func BROWSE_45_1_saysNothingOnceTheSwitchIsOff() async throws {
        try await openAPrivatePhoto()
        app.model.show(.allPhotos)
        try app.own.setRights(0o555, of: "")
        await app.perform(.hideRestricted)
        #expect(app.model.notice?.text.contains(Self.showsAgain) == true)
        await app.perform(.hideRestricted)
        #expect(app.model.notice == nil)

        try app.own.setRights(0o755, of: "")
        await app.perform(.hideRestricted)
        await app.restart()
        try app.own.setRights(0o555, of: "")
        defer { try? app.own.setRights(0o755, of: "") }
        await app.perform(.hideRestricted)
        #expect(app.model.state(of: .hideRestricted).isOn == false && app.model.notice == nil)
    }

    // MARK: - The switch

    @Test func BROWSE_28_2_countsAndNamesNothingThatIsHidden() async throws {
        try folder.photo("a.png", taken: "2026:01:01 10:00:00")
        try folder.photo("旅行/b.png", taken: "2025:01:01 10:00:00")
        try folder.photo("秘密/c.png", taken: "2024:01:01 10:00:00")
        try folder.photo("旅行/d.png", taken: "2023:01:01 10:00:00")
        try folder.makeLibrary(
            tags: ["分級|限制級", "分級|全年齡", "地點|京都"], restricted: ["分級|限制級"],
            pins: ["分級", "分級|限制級"],
            photos: [
                "a.png": ["地點|京都"], "旅行/b.png": ["分級|限制級", "海邊"], "秘密/c.png": ["分級|限制級"],
            ])
        try await app.add(folder)
        app.setSize(0)
        let before = (app.photos, app.labels, app.model.sidebar, app.model.allTags)
        #expect(app.photos == ["a.png", "旅行/b.png", "秘密/c.png", "旅行/d.png"])
        #expect(app.lines(.pins) == ["分級 2", "限制級 2"])

        await app.perform(.hideRestricted)

        #expect(app.model.state(of: .hideRestricted).isOn == true)
        #expect(app.photos == ["a.png", "旅行/d.png"])
        #expect(app.labels == ["2026年 1 張", "2023年 1 張"])
        #expect(app.lines(.library) == ["全部照片 2", "未歸檔 1", "未標籤 1", "所有標籤"])
        #expect(app.lines(.pins) == ["分級 0"])
        #expect(app.lines(.folders) == ["旅行 1"])
        app.model.show(.allTags)
        #expect(outline(app.model.allTags) == ["分級 0", "  全年齡 0", "地點 1", "  京都 1"])

        app.model.show(.allPhotos)
        await app.perform(.hideRestricted)
        #expect(app.photos == before.0)
        #expect(app.labels == before.1)
        #expect(app.model.sidebar == before.2)
        app.model.show(.allTags)
        #expect(outline(app.model.allTags) == outline(before.3))
    }

    @Test func BROWSE_28_2_showsNoHiddenPhotoAsACover() async throws {
        try folder.photo("相簿/旅行/b.png", taken: "2025:01:01 10:00:00")
        try folder.photo("相簿/旅行/d.png", taken: "2023:01:01 10:00:00")
        try folder.photo("相簿/秘密/c.png", taken: "2024:01:01 10:00:00")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級"],
            photos: ["相簿/旅行/b.png": ["分級|限制級"], "相簿/秘密/c.png": ["分級|限制級"]])
        try await app.add(folder)
        app.model.show(.folder("相簿"))
        #expect(app.model.grid.inside.map(\.cover?.photo).contains("相簿/旅行/b.png"))

        await app.perform(.hideRestricted)

        #expect(app.model.grid.inside.map(\.place) == [.folder("相簿/旅行")])
        #expect(app.model.grid.inside.map(\.cover?.photo) == ["相簿/旅行/d.png"])
        #expect(!Screen(app.model).names("b.png"))
    }

    @Test func BROWSE_28_2_leavesAPlaceThatIsHidden() async throws {
        try folder.image("a.png")
        try folder.image("秘密/b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)

        for (place, shown) in [(Place.folder("秘密"), Place.allPhotos), (.tag("分級|限制級"), .tag("分級"))] {
            app.model.show(place)
            app.model.moveSelection(.right)
            #expect(app.photos == ["秘密/b.png"])
            await app.perform(.hideRestricted)
            #expect(app.model.places == [shown])
            #expect(app.model.selected == nil)
            #expect(!app.photos.contains("秘密/b.png"))
            await app.perform(.hideRestricted)
        }
    }

    @Test func BROWSE_28_2_hidesAPhotoWhoseTagsAreNotKnown() async throws {
        try folder.image("a.png")
        try folder.image("旅行/b.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
        try await app.add(folder)
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])

        await app.perform(.hideRestricted)

        #expect(app.photos == ["a.png"])
        #expect(app.lines(.folders).isEmpty)
    }

    @Test func BROWSE_28_2_hidesAtTheMomentOfTheSwitch() async throws {
        try folder.image("a.png")
        try folder.image("秘密/b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)
        #expect(Set(app.photos) == ["a.png", "秘密/b.png"])

        app.model.perform(.hideRestricted)

        #expect(app.photos == ["a.png"])
        #expect(Screen(app.model).count == 1)
        #expect(!Screen(app.model).names("秘密"))
    }

    @Test func BROWSE_28_2_goesBackToNoHiddenPlace() async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/秘密/b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["旅行/秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)
        app.model.show(.tag("分級"))
        app.model.enter(.tag("分級|限制級"))
        app.model.enter(.folder("旅行/秘密"))
        app.model.enter(.folder("旅行"))

        await app.perform(.hideRestricted)

        #expect(app.model.places == [.tag("分級"), .folder("旅行")])
        #expect(app.photos == ["旅行/a.png"])
    }

    /// While a finger swipes back, the place below is on the screen too.
    @Test func BROWSE_28_2_hidesInThePlacesOnTheWayBackToo() async throws {
        try folder.image("a.png")
        try folder.image("旅行/b.png")
        try folder.image("旅行/京都/c.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["旅行/b.png": ["分級|限制級"]])
        try await app.add(folder)
        app.model.show(.folder("旅行"))
        app.model.enter(.folder("旅行/京都"))
        #expect(app.model.grids.map(\.title) == ["旅行", "京都"])
        #expect(app.model.grids.first?.sections.flatMap(\.items).count == 2)

        await app.perform(.hideRestricted)

        #expect(app.model.places == [.folder("旅行"), .folder("旅行/京都")])
        #expect(app.model.grids.count == 2)
        #expect(app.photos == ["旅行/京都/c.png"])
        #expect(!Screen(app.model).names("b.png"))
    }

    enum NotKnown: CaseIterable {
        case sidecarNotDownloaded, recordGone
    }

    @Test(arguments: NotKnown.allCases)
    func BROWSE_28_2_saysThatPhotosAreNotShownWhoseRecordIsNotKnown(why: NotKnown) async throws {
        try folder.image("a.png")
        let size = try folder.image("旅行/b.png", .blue, bytes: 3000)
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        if why == .recordGone {
            try folder.writeTagFile(in: "旅行", [written("b.png", size: size, changed: at("09:00"), ["rating": 3])])
        }
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        #expect(app.model.notice == nil)

        switch why {
        case .sidecarNotDownloaded:
            try folder.write(exiftoolXMP(Carried(rating: "3")), to: "旅行/b.xmp")
            app.drive.setNotDownloaded(["旅行/b.xmp"])
            try folder.setReadable("旅行/b.xmp", false)
        case .recordGone: try folder.remove("旅行/_photocase.json")
        }
        await app.refresh()

        #expect(app.photos == ["a.png"])
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("先不顯示") && text.contains("隱藏私密照片"))
        #expect(!text.contains("旅行") && !text.contains("b.png"))
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "旅行/b.png"])
        #expect(app.model.notice == nil)
    }

    /// Nothing is left out there.
    @Test func BROWSE_28_2_saysNothingWhereTheLibraryRestrictsNothing() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try folder.write(exiftoolXMP(Carried(rating: "3")), to: "a.xmp")
        app.drive.setNotDownloaded(["a.xmp"])
        try folder.setReadable("a.xmp", false)
        try await app.add(folder)

        await app.perform(.hideRestricted)

        #expect(app.photos == ["a.png"])
        #expect(app.model.notice?.text.contains("先不顯示") != true)
    }

    enum Over: CaseIterable { case anotherPlace, switchOff, madePrivate }

    @Test(arguments: [Surroundings.Device.mac, .iPhone], Over.allCases)
    func BROWSE_47_1_saysHowAPhotoBecomesPrivate(device: Surroundings.Device, over: Over) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: device)
        #expect(app.model.notice == nil)

        await app.perform(.hideRestricted)

        #expect(app.photos == ["a.png", "b.png"])
        let text = app.model.notice?.text
        for part in ["還沒有私密照片", "設為私密", device == .mac ? "按右鍵" : "長按"] {
            #expect(text?.contains(part) == true, "\(part)")
        }
        await app.refresh()
        #expect(app.model.notice?.text == text)
        switch over {
        case .anotherPlace: app.model.show(.untagged)
        case .switchOff: app.model.perform(.hideRestricted)
        case .madePrivate:
            app.model.choose(.makePrivate, on: "a.png")
            await app.model.finishWork()
            #expect(app.photos == ["b.png"])
        }
        #expect(app.model.notice?.text.contains("還沒有私密照片") != true)

        guard over == .anotherPlace else { return }
        await app.restart()
        #expect(app.photos == ["a.png", "b.png"])
        #expect(app.model.notice == nil)
    }

    /// A tag that no photo has is enough, since a person knows by then how a photo becomes private.
    @Test func BROWSE_47_1_saysNothingWhereTheLibraryRestrictsATag() async throws {
        let app = try await TestApp.withPhotos("a", in: folder, restricted: ["分級|限制級"])

        await app.perform(.hideRestricted)

        #expect(app.photos == ["a.png"])
        #expect(app.model.notice == nil)
    }

    /// The first one names the file with which a person can do something.
    @Test func BROWSE_26_2_namesTheFileBeforeThePhotosThatAreLeftOut() async throws {
        try folder.image("a.png")
        try folder.image("旅行/b.png", .blue, bytes: 3000)
        try folder.image("旅行/c.png", .blue, bytes: 4000)
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try folder.write(exiftoolXMP(Carried(rating: "3")), to: "旅行/c.xmp")
        app.drive.setNotDownloaded(["旅行/c.xmp"])
        try folder.setReadable("旅行/c.xmp", false)
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.model.notice?.text.contains("先不顯示") == true)
        try folder.write(#"{"records": ["#, to: "_photocase.json")

        await app.refresh()

        #expect(app.photos == ["旅行/b.png"])
        #expect(app.model.notice?.text.contains("_photocase.json") == true)
    }

    /// A tag file that cannot be read, and a new one that is not downloaded, in a folder whose photos are all hidden.
    @Test(arguments: [true, false])
    func BROWSE_28_2_namesNoHiddenFolderInAText(isDownloaded: Bool) async throws {
        try folder.image("a.png")
        // Of another size than `a.png`, or that one gets the record while nobody can tell where this one is.
        try folder.image("秘密/b.png", bytes: 3000)
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.model.notice == nil)
        let file = "秘密/_photocase.json"
        if isDownloaded {
            try folder.write(#"{"records": ["#, to: file)
        } else {
            try folder.write(#"{"records": []}"#, to: file)
            try folder.setReadable(file, false)
            app.drive.setNotDownloaded([file])
        }
        defer { try? folder.setReadable(file, true) }
        let log = ScreenLog(app.model)

        await app.refresh()
        if isDownloaded {
            #expect(app.model.notice?.text.isEmpty == false)
            #expect(app.photos == ["a.png"])
        } else if case .unavailable = app.model.main {
            // The library cannot be brought up to date (BROWSE-29.2).
        } else {
            Issue.record("the app shows \(app.model.main)")
        }
        await app.restart()

        for screen in log.screens + [Screen(app.model)] {
            #expect(!"\((screen.main, screen.notice))".contains("秘密"))
        }
    }

    @Test func BROWSE_28_2_saysThatWhatHasJustArrivedCanShow() {
        #expect(app.model.state(of: .hideRestricted).help.contains("可能會短暫出現"))
    }

    // MARK: - No moment

    /// An iPad hears of no change by itself, nor does a Mac on a share, so it looks when the switch is turned on.
    @Test(arguments: [Surroundings.Device.iPad, .mac])
    func BROWSE_22_1_refreshesWhenHidingIsTurnedOn(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        if device == .mac { app.access.share(folder) }
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["b.png": ["地點|京都"]])
        try await app.add(folder)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["地點|京都"]))
            ])
        #expect(Set(app.photos) == ["a.png", "b.png"])

        await app.perform(.hideRestricted)

        #expect(app.photos == ["a.png"])
    }

    @Test func BROWSE_23_1_hidesAPhotoUnderTheFingers() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(Set(app.photos) == ["a.png", "b.png"])
        app.model.pinch(to: 1.1, around: "b.png")
        try folder.library().set("b.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        try folder.image("new.png", .blue)

        await app.refresh()
        #expect(app.photos == ["a.png"])
        #expect(!Screen(app.model).names("b.png"))

        app.model.endPinch()
        #expect(Set(app.photos) == ["a.png", "new.png"])
    }

    /// The update has run, and the list cannot be written: the library's files restrict what the app does not know of.
    @Test(arguments: [Surroundings.Device.iPad, .mac], [true, false])
    func BROWSE_26_2_hidesWhatTheFilesRestrictWhenARefreshFails(
        device: Surroundings.Device, hidesBefore: Bool
    ) async throws {
        let app = try TestApp(device)
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.image("c.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"], photos: ["b.png": ["地點|京都"]])
        try await app.add(folder)
        if hidesBefore { await app.perform(.hideRestricted) }
        #expect(Set(app.photos) == ["a.png", "b.png", "c.png"])

        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["地點|京都"]))
            ])
        let library = try folder.library()
        try library.set("c.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        try folder.image("new.png", .blue)
        let cache = folder.url.appendingPathComponent("_photocase/cache").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cache)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cache) }
        await app.refresh()

        #expect(app.model.notice != nil)
        if !hidesBefore { app.model.perform(.hideRestricted) }
        #expect(app.photos == ["a.png"])
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
    }

    enum Before: CaseIterable {
        case nothing, restrictedElsewhere, taggedElsewhere, copiedAndTagged, renamedElsewhere, oneOfTwoFiles
        case taggedAndRenamed, sidecarNotDownloaded, recordGone
    }

    /// A narrow window has the cards of `選集` too.
    @Test(arguments: Before.allCases, [false, true])
    func BROWSE_29_2_showsAHiddenPhotoAtNoMoment(before: Before, isNarrow: Bool) async throws {
        app.setNarrow(isNarrow)
        let restricted: TagPath = "分級|限制級"
        try folder.image("a.png")
        let size = try folder.image("秘密/b.png", .blue, bytes: 3000, modified: at("07:00"))
        let tags: [TagPath] =
            switch before {
            case .nothing, .renamedElsewhere, .oneOfTwoFiles: [restricted]
            case .restrictedElsewhere: ["地點|京都"]
            case .taggedElsewhere, .copiedAndTagged, .taggedAndRenamed, .sidecarNotDownloaded, .recordGone: []
            }
        try folder.makeLibrary(
            tags: [restricted, "地點|京都"], restricted: [restricted], photos: ["秘密/b.png": tags])
        if before == .recordGone {
            try folder.writeTagFile(
                in: "秘密", [written("b.png", size: size, changed: at("09:00"), ["tags": ["地點|京都"]])])
        }
        if before == .copiedAndTagged { try folder.copy("秘密/b.png", to: "秘密/c.png") }
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos.contains("a.png"))

        switch before {
        case .nothing:
            break
        case .restrictedElsewhere:
            try folder.writeLog(
                iPhone,
                [
                    logLine(
                        id: "1", time: at("09:00"), [],
                        restrictedTags: loggedRestricted(changed: at("09:00"), added: ["地點|京都"]))
                ])
        case .taggedElsewhere, .copiedAndTagged:
            try folder.writeTagFile(
                in: "秘密", [written("b.png", size: size, changed: at("09:00"), ["tags": [restricted.text]])])
        case .renamedElsewhere:
            var library = try folder.library()
            try library.editTagList(at: at("09:00")) { try $0.rename(restricted, to: "R18") }
            try library.restrict(["分級|R18"], at: at("09:10"))
        case .oneOfTwoFiles:
            try folder.move("秘密/b.png", to: "秘密/c.png")
            try folder.image("秘密/d.png", .red, bytes: 3000, modified: at("07:00"))
        case .taggedAndRenamed:
            // The record goes with the file, and the last list still has the old name, with its thumbnail.
            try folder.writeTagFile(
                in: "秘密", [written("b.png", size: size, changed: at("09:00"), ["tags": [restricted.text]])])
            try folder.move("秘密/b.png", to: "秘密/c.png")
        case .sidecarNotDownloaded:
            try folder.write(exiftoolXMP(Carried(hierarchical: [restricted.text])), to: "秘密/b.xmp")
            app.drive.setNotDownloaded(["秘密/b.xmp"])
            try folder.setReadable("秘密/b.xmp", false)
        case .recordGone:
            try folder.remove("秘密/_photocase.json")
        }
        app.startAgain()
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(app.photos == ["a.png"])
        #expect(app.lines(.library).first == "全部照片 1")
        #expect(app.model.collections.isEmpty != isNarrow)
        #expect(!log.screens.contains { $0.names("秘密") || ($0.count ?? 0) > 1 })
    }

    @Test func BROWSE_29_2_showsNothingOfALibraryThatCannotBeBroughtUpToDate() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        // As a drive has it that cannot be reached.
        try folder.setReadable(folder.logFile(iPhone), false)
        app.drive.setNotDownloaded([folder.logFile(iPhone)])

        app.startAgain()
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        #expect(!log.screens.contains { $0.names("a.png") })
        guard case .unavailable(let text) = app.model.main else {
            Issue.record("the app shows \(app.model.main)")
            return
        }
        #expect(text.contains("旅遊") && text.contains("還沒下載"))
        #expect(text.contains("連上網路") && text.contains("隱藏私密照片"))
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        await app.perform(.hideRestricted)
        #expect(app.photos.isEmpty)

        try folder.setReadable(folder.logFile(iPhone), true)
        app.drive.setNotDownloaded([])
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
    }

    /// The core refuses to bring such a library up to date, so nobody can tell what other devices have restricted.
    @Test(arguments: [Surroundings.Device.iPad, .mac], ["_photocase", settingsFile, tagListFile, "every photo"])
    func BROWSE_29_2_showsNothingOnceTheLibrarysFilesOrPhotosAreGone(
        device: Surroundings.Device, gone: String
    ) async throws {
        let app = try TestApp(device)
        try await addHiddenPhoto(to: app)
        let away = try TestFolder()
        let parts = gone == "every photo" ? ["a.png", "秘密/b.png"] : [gone]
        for part in parts { try folder.move(part, away: away) }
        let files = folder.contents
        let log = ScreenLog(app.model)

        await app.refresh()

        #expect(app.photos.isEmpty)
        if case .unavailable(let text) = app.model.main {
            #expect(text.contains("旅遊") && text.contains("隱藏私密照片"))
            #expect(text.contains(gone == "every photo" ? "找不到" : gone.split(separator: "/").last ?? ""))
        } else {
            Issue.record("the app shows \(app.model.main)")
        }
        #expect(!app.model.canOpenWithoutFile)
        #expect(!log.screens.contains { $0.names("b.png") || $0.names("秘密") })
        #expect(!log.screens.contains { $0.main == .photos && $0.photos.isEmpty })
        #expect(folder.contents == files)
        for part in parts { try away.move(part, away: folder) }
        await app.refresh()
        #expect(app.photos == ["a.png"])
    }

    /// A Mac refreshes nothing when the switch is turned on (BROWSE-22.1).
    @Test(arguments: [Surroundings.Device.iPad, .mac], ["_photocase", "every photo"])
    func BROWSE_29_2_showsNothingWhereTheSwitchIsTurnedOnLater(
        device: Surroundings.Device, gone: String
    ) async throws {
        let app = try TestApp(device)
        try await addHiddenPhoto(to: app)
        await app.perform(.hideRestricted)
        let away = try TestFolder()
        for part in gone == "every photo" ? ["a.png", "秘密"] : [gone] { try folder.move(part, away: away) }
        await app.refresh()
        #expect(app.photos.count == 2)

        app.model.perform(.hideRestricted)

        #expect(app.photos.isEmpty)
        await app.model.finishWork()
        #expect(app.photos.isEmpty)
    }

    @Test func BROWSE_29_2_showsNothingOnceAShareListsNothing() async throws {
        try await addHiddenPhoto(to: app)
        app.access.share(folder)
        let away = try TestFolder()
        let parts = ["_photocase", "_photocase.json", "a.png", "秘密"]
        for part in parts { try folder.move(part, away: away) }

        await app.refresh()

        #expect(app.photos.isEmpty)
        switch app.model.main {
        case .reading(let text), .unavailable(let text):
            #expect(text.contains("旅遊") && text.contains("隱藏私密照片"))
        default: Issue.record("the app shows \(app.model.main)")
        }
        #expect(folder.contents.isEmpty)
        for part in parts { try away.move(part, away: folder) }
        #expect(try await app.wait { app.photos == ["a.png"] })
    }

    @Test func BROWSE_29_2_showsNothingAtTheStartWhereThePhotosAreGone() async throws {
        try await addHiddenPhoto(to: app)
        await app.model.finishWork()
        let away = try TestFolder()
        for part in ["a.png", "秘密"] { try folder.move(part, away: away) }

        app.startAgain()
        let log = ScreenLog(app.model)
        await app.model.finishWork()

        if case .unavailable(let text) = app.model.main {
            #expect(text.contains("找不到") && text.contains("隱藏私密照片"))
        } else {
            Issue.record("the app shows \(app.model.main)")
        }
        #expect(!log.screens.contains { $0.names("a.png") || $0.names("b.png") || $0.main == .photos })
    }

    /// `a.png` without a tag and `秘密/b.png` with a restricted one, in the app, which hides restricted photos.
    private func addHiddenPhoto(to app: TestApp) async throws {
        try folder.image("a.png")
        try folder.image("秘密/b.png", .blue, bytes: 3000)
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["秘密/b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        try #require(app.photos == ["a.png"])
    }

    /// The log can restrict any tag, also in a library that was brought up to date before.
    @Test(arguments: [Surroundings.Device.iPad, .mac], [true, false])
    func BROWSE_29_2_showsNothingOnceALogArrivesThatIsNotDownloaded(
        device: Surroundings.Device, hidesBefore: Bool
    ) async throws {
        let app = try TestApp(device)
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"], photos: ["b.png": ["地點|京都"]])
        try await app.add(folder)
        if hidesBefore { await app.perform(.hideRestricted) }
        #expect(Set(app.photos) == ["a.png", "b.png"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["地點|京都"]))
            ])
        // As a drive has it that cannot be reached.
        try folder.setReadable(folder.logFile(iPhone), false)
        defer { try? folder.setReadable(folder.logFile(iPhone), true) }
        app.drive.setNotDownloaded([folder.logFile(iPhone)])

        await app.refresh()
        if !hidesBefore {
            #expect(Set(app.photos) == ["a.png", "b.png"])
            app.model.perform(.hideRestricted)
            #expect(app.photos.isEmpty)
            await app.model.finishWork()
        }

        #expect(!Screen(app.model).names("b.png"))
        if case .unavailable(let text) = app.model.main {
            #expect(text.contains("還沒下載") && text.contains("連上網路") && text.contains("隱藏私密照片"))
        } else {
            Issue.record("the app shows \(app.model.main)")
        }
        try folder.setReadable(folder.logFile(iPhone), true)
        app.drive.setNotDownloaded([])
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
    }

    @Test func BROWSE_29_2_hidesWhatAnotherLibraryRestricts() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["地點|京都"], photos: ["a.png": ["地點|京都"]])
        let other = try TestFolder(named: "乙")
        try other.image("秘密/b.png")
        try other.makeLibrary(tags: ["地點|京都"], restricted: ["地點|京都"], photos: ["秘密/b.png": ["地點|京都"]])
        try await app.add(other)
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])

        let log = ScreenLog(app.model)
        try await app.open("乙")

        #expect(app.libraries == ["*乙", "旅遊"])
        #expect(app.photos.isEmpty)
        #expect(!log.screens.contains { $0.names("秘密") })
    }
}
