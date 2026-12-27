import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// While restricted photos are hidden, none of them is selected, counted, or taken along, whatever was begun before.
@Suite @MainActor struct SelectionHidingTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// The app with `a`, `b`, and `c`, of which `b` is restricted, while restricted photos are shown.
    private func open(_ device: Surroundings.Device = .iPad) async throws -> TestApp {
        try await TestApp.withPhotos(
            "a b c", in: folder, on: device, tags: ["b": [restricted]], restricted: [restricted])
    }

    /// Whether `b.png`, or a number that counts it, was on the screen or among the files at one of these moments.
    private func tellsOfB(_ log: ScreenLog) -> Bool {
        log.screens.contains {
            $0.names("b.png") || $0.selectionText == "已選取 3 張" || $0.selection.contains("b.png")
                || $0.handover?.files.contains { $0.lastPathComponent == "b.png" } == true
        }
    }

    // MARK: - The selection

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func SELECTION_10_1_takesAPhotoOutWithTheSwitch(device: Surroundings.Device) async throws {
        let app = try await open(device)
        try app.select("a c b")
        #expect(app.model.selectionText == "已選取 3 張")

        app.model.perform(.hideRestricted)
        #expect(app.marked == "a c")
        #expect(app.model.selectionText == "已選取 2 張")
        #expect(app.model.photosToDrag(from: "a.png").photos == ["a.png", "c.png"])
        let log = ScreenLog(app.model)
        // ⇧ keeps what was selected before, but not this one.
        app.model.press("a.png", with: .shift)
        #expect(app.marked == "a c")

        // A view can still have it for a moment.
        for keys in [.command, .shift] as [SelectionKeys] {
            app.model.press("b.png", with: keys)
            #expect(app.marked == "a c")
        }
        app.model.choose(.copy, on: "b.png")
        #expect(await app.handedOver() == nil)
        app.frame("a b c")
        #expect(app.marked == "a c")
        app.model.endFrame()
        #expect(app.model.photosToDrag(from: "b.png").photos == [])
        #expect(app.model.menu(on: PhotoPath("b.png")) == [])
        await app.model.finishWork()
        #expect(!tellsOfB(log))

        app.model.perform(.hideRestricted)
        #expect(app.photos.count == 3)
        #expect(app.marked == "a c")
    }

    /// A finger that came down on the photo itself counts from the next one. The photo can also have been selected before.
    @Test(arguments: [("", "a c", "a c"), ("", "b c", "c"), ("b", "c", "c")])
    func SELECTION_10_1_takesAPhotoOutUnderAFingerAndAFrame(
        before: String, way: String, expected: String
    ) async throws {
        let pad = try await open()
        try pad.select(before)
        pad.slide(way)
        #expect(pad.model.selection.contains("b.png"))
        pad.model.perform(.hideRestricted)
        #expect(pad.marked == expected)
        let log = ScreenLog(pad.model)
        for photo in ["b", "c"] {
            pad.slide(photo)
            #expect(pad.marked == expected)
        }
        pad.model.endSlide()
        await pad.model.finishWork()
        #expect(pad.marked == expected)
        #expect(!tellsOfB(log))

        await pad.perform(.hideRestricted)
        let mac = try TestApp(.mac)
        try await mac.addSorted(folder)
        try mac.select(before)
        let (touched, keys): (String, SelectionKeys) = before.isEmpty ? ("a b c", []) : ("a c", .command)
        mac.frame(touched, with: keys)
        #expect(mac.marked == "a b c")
        mac.model.perform(.hideRestricted)
        #expect(mac.marked == "a c")
        mac.frame(touched, with: keys)
        #expect(mac.marked == "a c")
        mac.model.endFrame()
        await mac.model.finishWork()
    }

    @Test func SELECTION_10_1_takesAPhotoOutThatAnotherDeviceRestricts() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPad, restricted: [restricted])
        await app.perform(.hideRestricted)
        try app.select("a b")
        try folder.library(as: iPhone).set("b.png", at: at("09:00")) { $0.tags = [restricted] }

        await app.refresh()

        #expect(app.marked == "a")
        #expect(app.model.selectionText == "已選取 1 張")
        #expect(!Screen(app.model).names("b.png"))
    }

    /// The person gives the open photo the tag, while the system still takes the photos that were copied.
    @Test func SELECTION_10_1_takesAPhotoOutThatThePersonMakesPrivate() async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad, restricted: [restricted])
        await app.perform(.hideRestricted)
        try app.select("a b")
        app.model.perform(.copy)
        #expect(await app.handedOver() == "a b")
        app.model.choose(.open, on: "b.png")
        #expect(app.viewed == "b.png")

        app.model.typeTag("限制級")
        app.model.addTypedTag()

        #expect(app.marked == "a")
        #expect(app.model.selectionText == "已選取 1 張")
        #expect(app.model.handover?.files.map(\.lastPathComponent) == ["a.png"])
        let log = ScreenLog(app.model)
        await app.model.finishWork()
        #expect(app.marked == "a")
        #expect(!tellsOfB(log))
    }

    /// The library has lost its own files, so that nobody knows what is restricted (BROWSE-29.2).
    @Test func SELECTION_10_1_selectsNothingWhereNoPhotoMayBeShown() async throws {
        let app = try await open(.mac)
        try app.select("a c")
        app.model.perform(.share)
        #expect(await app.handedOver() == "a c")
        try folder.move("_photocase", to: "weg")
        await app.refresh()
        #expect(app.marked == "a c")

        app.model.perform(.hideRestricted)

        #expect(app.model.selection.isEmpty)
        #expect(app.model.selected == nil)
        #expect(app.model.selectionText == nil)
        #expect(app.model.handover == nil)
        await app.perform(.hideRestricted)
        #expect(app.photos.count == 3)
        #expect(app.marked == "")
    }

    // MARK: - What is taken along

    /// - Parameter waitsFor: The photo that is being downloaded when the switch is turned on.
    @Test(arguments: ["b.png", "c.png"])
    func SELECTION_10_1_copiesOnlyTheOthersOnceTheSwitchIsOn(waitsFor: String) async throws {
        let app = try await open()
        app.drive.setNotDownloaded(["/" + waitsFor])
        await app.refresh()
        try app.select("a b c")
        app.model.perform(.copy)
        try #require(try await app.wait { app.downloads.underWay == [waitsFor] }, "nothing is downloaded")

        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        #expect(waitsFor != "b.png" || app.model.activity?.text.contains("1") != true)
        // The restricted one is not waited for.
        if waitsFor == "c.png" { app.downloads.arrive() }

        #expect(try await app.wait { app.model.handover != nil })
        #expect(await app.handedOver() == "a c")
        #expect(app.model.notice == nil)
        #expect(!tellsOfB(log))
    }

    /// Four are downloaded at a time.
    @Test func SELECTION_10_1_downloadsNoPhotoThatIsHiddenBeforeItsTurn() async throws {
        let app = try await TestApp.withPhotos(
            "a b c d e f", in: folder, on: .iPad, tags: ["e": [restricted]], restricted: [restricted])
        app.drive.setNotDownloaded(["/a.png", "/b.png", "/c.png", "/d.png", "/e.png", "/f.png"])
        await app.refresh()
        app.model.perform(.selectAll)
        app.model.perform(.copy)
        #expect(try await app.wait { app.downloads.underWay == ["a.png", "b.png", "c.png", "d.png"] })

        app.model.perform(.hideRestricted)

        #expect(try await app.handedOverWithDownloads() == "a b c d f")
        #expect(!app.downloads.asked.contains("e.png"))
        #expect(app.model.notice == nil)
    }

    /// ⇧ keeps what was selected before it, but for what is hidden since.
    @Test func SELECTION_10_1_bringsNoPhotoBackWithTheShiftKey() async throws {
        let app = try await open(.mac)
        app.model.press("b.png")
        app.model.press("c.png", with: .command)
        #expect(app.marked == "b c")

        app.model.perform(.hideRestricted)
        app.model.press("a.png", with: .shift)

        #expect(app.marked == "a c")
    }

    @Test func SELECTION_10_1_closesTheSharing() async throws {
        let app = try await open()
        try app.select("a c")
        app.model.perform(.share)
        #expect(await app.handedOver() == "a c")
        app.model.perform(.hideRestricted)
        #expect(app.model.handover != nil)
        await app.perform(.hideRestricted)
        app.model.endHandover()

        try app.select("a b c")
        app.model.perform(.share)
        #expect(await app.handedOver() == "a b c")
        app.model.perform(.hideRestricted)

        #expect(app.model.handover == nil)
        await app.model.finishWork()
        #expect(app.model.handover == nil)
        #expect(app.model.notice == nil)
    }

    /// An iPad takes the files of a copy one after another, so some of them can still be on their way.
    @Test func SELECTION_10_1_copiesAnewWithoutAPhotoThatIsHidden() async throws {
        let app = try await open()
        try app.select("a b c")
        app.model.perform(.copy)
        #expect(await app.handedOver() == "a b c")
        let first = try #require(app.model.handover)

        app.model.perform(.hideRestricted)

        let second = try #require(app.model.handover)
        #expect(second.files.map(\.lastPathComponent) == ["a.png", "c.png"])
        #expect(second.use == .copy && second.request != first.request)
        #expect(app.model.notice == nil)
        app.model.endHandover()
        #expect(app.model.handover == nil)
    }

    /// - Parameter isDropped: Whether the switch is turned on after the drop, while the file is still on its way.
    @Test(arguments: [true, false])
    func SELECTION_10_1_givesNoRestrictedPhotoToADrop(isDropped: Bool) async throws {
        let app = try await open()
        if isDropped { app.drive.setNotDownloaded(["/b.png"]) }
        await app.refresh()
        try app.select("a b c")
        let dragged = app.model.photosToDrag(from: "b.png")
        #expect(dragged.photos == ["a.png", "b.png", "c.png"])

        async let dropped = isDropped ? app.drop(dragged) : ""
        if isDropped { try #require(try await app.wait { app.downloads.underWay == ["b.png"] }) }
        app.model.perform(.hideRestricted)
        let log = ScreenLog(app.model)
        app.downloads.arrive()

        let given = await dropped
        #expect(isDropped ? given == "a c" : given == "")
        if !isDropped { #expect(await app.drop(dragged) == "a c") }
        #expect(app.model.notice == nil)
        #expect(!tellsOfB(log))
    }

    /// A few photos are copied at a time, so that the last ones of many wait for minutes after the app looked at them.
    @Test func SELECTION_10_1_copiesNoPhotoThatIsHiddenBeforeItsTurn() async throws {
        let app = try await TestApp.withPhotos(
            "a b c d e", in: folder, on: .iPad, tags: ["b": [restricted]], restricted: [restricted])
        try app.select("a b c d e")
        let (dragged, copies) = (app.model.photosToDrag(from: "a.png"), HeldCopies())
        func copy(_ photo: PhotoPath) -> Task<Void, any Error> {
            Task { try await app.model.copyDropped(photo, of: dragged) { copies.make(of: $0) } }
        }
        let first = (["a.png", "c.png", "d.png", "e.png"] as [PhotoPath]).map(copy)
        #expect(try await app.wait { copies.names.count == 4 })
        let last = copy("b.png")
        try await Task.sleep(for: .milliseconds(300))
        #expect(copies.names.count == 4)

        app.model.perform(.hideRestricted)
        copies.letGo()

        for copy in first { try await copy.value }
        await #expect(throws: (any Error).self) { try await last.value }
        #expect(copies.names.sorted() == ["a.png", "c.png", "d.png", "e.png"])
        #expect(app.model.notice == nil)
    }

    /// Copies of the photo go with it, but for one of which the person has said that it is not private (SEARCH-16.2).
    @Test func SELECTION_10_1_takesOutWhatLooksLikeAPhotoThatIsMadePrivate() async throws {
        for name in ["a.png", "d.png"] { try folder.image(name) }
        for name in ["b.png", "c.png"] { try folder.copy("a.png", to: name) }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        let app = try TestApp(.iPad)
        try await app.addSorted(folder)
        await app.perform(.hideRestricted)
        try app.select("a b c d")
        let dragged = app.model.photosToDrag(from: "b.png")
        app.model.perform(.copy)
        #expect(await app.handedOver() == "a b c d")
        app.model.choose(.open, on: "a.png")

        app.model.typeTag("限制級")
        app.model.addTypedTag()

        #expect(app.marked == "d")
        #expect(app.model.handover?.files.map(\.lastPathComponent) == ["d.png"])
        await app.model.finishWork()
        #expect(app.marked == "d")
        #expect(await app.drop(dragged) == "d")
        app.model.perform(.back)

        await app.perform(.hideRestricted)
        try app.view("c.png")
        _ = try app.details()
        #expect(app.model.viewer?.restrictedLook != nil)
        app.model.sayThatItIsNotRestricted()
        await app.model.finishWork()
        app.model.perform(.back)
        try app.select("a b c d")
        app.model.perform(.hideRestricted)
        #expect(app.marked == "c d")
        app.model.perform(.copy)
        #expect(await app.handedOver() == "c d")
    }

    /// What the app said of the photo goes with it, whether it was copied alone or with others.
    @Test(arguments: [true, false])
    func SELECTION_10_1_takesBackWhatItSaidOfAPhoto(isAlone: Bool) async throws {
        let app = try await open()
        if !isAlone { app.model.perform(.selectAll) }
        try folder.remove("b.png")
        app.model.choose(.copy, on: "b.png")
        #expect(await app.handedOver() == (isAlone ? nil : "a c"))
        #expect(app.model.notice?.text.contains("找不到") == true)

        app.model.perform(.hideRestricted)

        #expect(app.model.notice == nil)
        await app.model.finishWork()
        #expect(app.model.notice == nil)
    }

    /// Only the last list still knows that it was private.
    @Test func SELECTION_10_1_takesBackWhatItSaidOfAPhotoThatIsNotInTheListAnyMore() async throws {
        let app = try await open()
        try folder.remove("b.png")
        app.model.choose(.copy, on: "b.png")
        #expect(await app.handedOver() == nil)
        await app.refresh()
        #expect(app.photos == ["a.png", "c.png"])
        #expect(app.model.notice?.text.contains("找不到") == true)

        app.model.perform(.hideRestricted)

        #expect(app.model.notice == nil)
    }

    // MARK: - Files that are not those of the last list

    enum Moment: CaseIterable { case beforeCopying, fromTheMenu, whileOpen, whileDownloading, beforeDropping }

    /// Another program puts the restricted photo in the place of a selected one, and nobody has refreshed since.
    @Test(arguments: Moment.allCases)
    func SELECTION_10_1_givesNoOtherFileInThePlaceOfAPhoto(moment: Moment) async throws {
        try folder.image("a.png")
        try folder.image("b.png", .blue, bytes: 9000)
        try folder.image("c.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["b.png": [restricted]])
        let app = try TestApp(.iPad)
        try await app.addSorted(folder)
        if moment == .whileDownloading { app.drive.setNotDownloaded(["/c.png"]) }
        await app.perform(.hideRestricted)
        await app.refresh()
        try app.select("a c")
        func replace() throws {
            try folder.remove("a.png")
            try folder.move("b.png", to: "a.png")
        }

        switch moment {
        case .beforeCopying:
            try replace()
            app.model.perform(.copy)
            #expect(try await app.wait { app.model.handover != nil })
            #expect(await app.handedOver() == "c")
        case .fromTheMenu:
            try app.select("c")
            try replace()
            app.model.choose(.copy, on: "a.png")
            #expect(await app.handedOver() == nil)
        case .whileOpen:
            try app.view("a.png")
            _ = try await app.drawing()
            await app.model.finishWork()
            try replace()
            app.model.perform(.copy)
            #expect(await app.handedOver() == nil)
            #expect(app.viewed == "c.png")
            app.model.perform(.back)
        case .whileDownloading:
            app.model.perform(.copy)
            try #require(try await app.wait { app.downloads.underWay == ["c.png"] }, "nothing is downloaded")
            await app.model.finishWork()
            try replace()
            #expect(try await app.handedOverWithDownloads() == "c")
        case .beforeDropping:
            let dragged = app.model.photosToDrag(from: "a.png")
            try replace()
            #expect(await app.drop(dragged) == "c")
        }

        await app.model.finishWork()
        #expect(app.photos == ["c.png"])
        #expect(app.model.notice == nil)
    }

    /// Only a refresh after the download finds out what the file carries.
    @Test(arguments: [("tagged.jpg", "a"), ("plain.jpg", "a b")])
    func SELECTION_10_1_readsAPhotoBeforeItIsGiven(fixture: String, given: String) async throws {
        try folder.image("a.png")
        try folder.fixture(fixture, to: "b.jpg")
        try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
        let app = try TestApp(.iPad)
        app.drive.setNotDownloaded(["b.jpg"])
        try await app.addSorted(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png", "b.jpg"])
        app.model.perform(.selectAll)
        app.model.perform(.copy)
        try #require(try await app.wait { app.downloads.underWay == ["b.jpg"] }, "nothing is downloaded")
        let log = ScreenLog(app.model)

        #expect(try await app.handedOverWithDownloads() == given)

        let handovers = log.screens.compactMap(\.handover)
        #expect(handovers.allSatisfy { $0.files.count == given.split(separator: " ").count })
        #expect(app.model.notice == nil)
        #expect(app.model.activity == nil)
    }
}
