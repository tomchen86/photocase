import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Copying, sharing, and dragging the selected photos.
@Suite @MainActor struct TakingAlongTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - The menu

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func BROWSE_20_7_offersWhatCanBeDoneWithSeveralPhotos(device: Surroundings.Device) async throws {
        for path in ["旅行/a.png", "旅行/b.png", "旅行/c.png", "z.png"] { try folder.image(path) }
        try folder.makeLibrary()
        let app = try TestApp(device)
        try await app.addSorted(folder)
        let isMac = device == .mac
        func press(_ photo: PhotoPath) { app.model.press(photo, with: isMac ? .command : []) }
        func menu(_ photo: PhotoPath) -> [FileMenuItem] { app.model.menu(on: photo) }
        func names(_ item: FileMenuItem) -> [String] { item.files.map(\.lastPathComponent) }
        app.model.perform(.select)
        press("旅行/b.png")
        #expect(menu("旅行/b.png").first?.title == "打開")
        press("旅行/a.png")

        let together = menu("旅行/a.png")
        #expect(
            together.map(\.title)
                == ["拷貝", "分享…", "加入喜好項目"] + (isMac ? ["用其他 App 打開", "在 Finder 中顯示"] : []) + ["設為私密"])
        #expect(together.allSatisfy { names($0) == ["a.png", "b.png"] })
        let alone = menu("z.png")
        #expect(alone.first?.title == "打開" && alone.suffix(2).map(\.title) == ["在資料夾中顯示", "設為私密"])
        #expect(alone.allSatisfy { names($0) == ["z.png"] })
        #expect(app.marked == "a b")

        press("z.png")
        #expect(
            menu("z.png").map(\.title) == ["拷貝", "分享…", "加入喜好項目"] + (isMac ? ["用其他 App 打開"] : []) + ["設為私密"])
        // The menu of an open photo is about this one, also where it is selected in the grid behind it.
        app.model.choose(.open, on: "旅行/c.png")
        #expect(menu("旅行/c.png").allSatisfy { names($0) == ["c.png"] })
        app.model.perform(.previous)
        #expect(app.viewed == "旅行/b.png")
        #expect(menu("旅行/b.png").allSatisfy { names($0) == ["b.png"] })
        #expect(menu("旅行/b.png").suffix(2).map(\.title) == ["在資料夾中顯示", "設為私密"])
        app.model.choose(.copy, on: "旅行/b.png")
        #expect(await app.handedOver() == "b")
    }

    // MARK: - Copying and sharing

    enum Way: CaseIterable { case copyKey, shareButton, copyLine, shareLine }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone], Way.allCases)
    func SELECTION_8_1_handsOverAllThatAreSelected(device: Surroundings.Device, way: Way) async throws {
        let app = try await TestApp.withPhotos("a b c d", in: folder, on: device)
        try app.select("c a b")
        func begin(on photo: PhotoPath) {
            switch way {
            case .copyKey: app.model.perform(.copy)
            case .shareButton: app.model.perform(.share)
            case .copyLine: app.model.choose(.copy, on: photo)
            case .shareLine: app.model.choose(.share, on: photo)
            }
        }

        begin(on: "b.png")
        #expect(await app.handedOver() == "a b c")
        let first = app.model.handover
        #expect(first?.use == (way == .copyKey || way == .copyLine ? .copy : .share))
        #expect(
            first?.files.first?.standardizedFileURL.path
                == folder.url.appendingPathComponent("a.png").standardizedFileURL.path)
        app.model.endHandover()
        #expect(app.model.handover == nil)
        begin(on: "b.png")
        #expect(await app.handedOver() == "a b c")
        #expect(app.model.handover?.request != first?.request)
        app.model.endHandover()

        // One that is not selected, and one that is open, go alone.
        if way == .copyKey || way == .shareButton { app.model.choose(.open, on: "d.png") }
        begin(on: "d.png")
        #expect(await app.handedOver() == "d")
        #expect(app.model.selection.count == 3)
    }

    @Test func SELECTION_8_1_handsThemToAnotherApp() async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder)
        try app.select("a c")

        app.model.choose(.openElsewhere, on: "c.png")

        #expect(await app.handedOver() == "a c")
        #expect(app.model.handover?.use == .openElsewhere)
    }

    /// The app with `a`, `b`, and `c` selected, of which the last two are in the cloud, while ⌘C downloads them.
    /// - Parameter lacksA: Whether another program has deleted `a` since the last refresh.
    private func copyFromTheCloud(lacksA: Bool = false) async throws -> TestApp {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        app.drive.setNotDownloaded(["/b.png", "/c.png"])
        await app.refresh()
        try app.select("a b c")
        if lacksA { try folder.remove("a.png") }
        app.model.perform(.copy)
        try #require(try await app.wait { !app.downloads.underWay.isEmpty }, "nothing is downloaded")
        return app
    }

    @Test func SELECTION_8_1_downloadsThemFirst() async throws {
        let app = try await copyFromTheCloud()
        let activity = try #require(app.model.activity?.text)
        #expect(activity.contains("正在下載") && activity.contains("0") && activity.contains("2"))
        #expect(app.model.handover == nil)

        #expect(try await app.handedOverWithDownloads() == "a b c")

        #expect(Set(app.downloads.asked) == ["b.png", "c.png"])
        #expect(app.model.activity == nil)
        #expect(app.model.notice == nil)
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    /// What is selected later changes nothing.
    @Test func SELECTION_8_1_takesWhatWasSelectedThen() async throws {
        let app = try await copyFromTheCloud()

        app.model.press("c.png")
        app.model.perform(.select)
        #expect(app.marked == "")

        #expect(try await app.handedOverWithDownloads() == "a b c")
    }

    /// Each reason is told with its number.
    @Test(arguments: [true, false])
    func SELECTION_8_1_leavesOutWhatCannotBeFetched(lacksA: Bool) async throws {
        let app = try await copyFromTheCloud(lacksA: lacksA)

        try await app.failEveryDownload()

        #expect(await app.handedOver() == (lacksA ? nil : "a"))
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("2") && text.contains("連上網路"))
        #expect((text.contains("1") && text.contains("找不到")) == lacksA)
        #expect(app.model.activity == nil)
        app.model.press("c.png")
        #expect(app.model.notice == nil)
    }

    enum Leaving: CaseIterable { case stopping, place, copying, library }

    @Test(arguments: Leaving.allCases)
    func SELECTION_8_1_givesUpWhatIsUnderWay(leaving: Leaving) async throws {
        let app = try await copyFromTheCloud()

        switch leaving {
        case .stopping:
            #expect(app.model.activity?.offersToStop == true)
            app.model.stopDownloading()
            #expect(app.marked == "a b c")
        case .place: app.model.show(.unfiled)
        case .copying:
            try app.select("a")
            app.model.perform(.share)
        case .library:
            let other = try TestFolder(named: "甲")
            try other.makeLibrary()
            try await app.add(other)
        }

        #expect(try await app.wait { app.downloads.underWay == [] })
        #expect(await app.handedOver() == (leaving == .copying ? "a" : nil))
        #expect(app.model.handover?.use != .copy)
        #expect(app.model.activity == nil)
        #expect(app.model.notice == nil)
    }

    @Test func SELECTION_8_1_givesUpWithTheOpenPhoto() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        app.drive.setNotDownloaded(["/a.png"])
        await app.refresh()
        try app.view("a.png")
        app.model.perform(.copy)
        #expect(try await app.wait { app.model.activity?.text.contains("正在下載") == true })

        app.model.perform(.next)

        #expect(try await app.wait { app.downloads.underWay == [] })
        #expect(await app.handedOver() == nil)
        #expect(app.model.activity == nil)
        app.model.perform(.copy)
        #expect(await app.handedOver() == "b")
    }

    /// - Parameter hasProblem: Whether the app has something else to tell all the time.
    @Test(arguments: [true, false])
    func SELECTION_8_1_leavesOutAPhotoThatIsGone(hasProblem: Bool) async throws {
        if hasProblem { try folder.write(#"{"records": ["#, to: "旅行/_photocase.json") }
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPhone)
        #expect((app.model.notice != nil) == hasProblem)
        try folder.remove("b.png")

        for (selected, given) in [("b", nil), ("a b", "a")] {
            try app.select(selected)
            app.model.perform(.share)
            #expect(await app.handedOver() == given)
            let text = try #require(app.model.notice?.text)
            #expect(text.contains("1") && text.contains("找不到"))
            app.model.endHandover()
        }

        // A refresh takes the photo out of the grid, and not the text away.
        await app.refresh()
        #expect(app.marked == "a")
        #expect(app.model.notice?.text.contains("找不到") == true)
        app.model.press("a.png")
        #expect(app.model.notice?.text.contains("找不到") != true)
    }

    @Test(arguments: [0, 2])
    func SELECTION_13_1_saysThatItIsCopying(lacking: Int) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        try app.select("a b c")
        app.model.perform(.copy)
        #expect(await app.handedOver() == "a b c")
        #expect(app.model.activity == nil)

        app.clock.advance(by: .milliseconds(600))
        #expect(try await app.wait { app.model.activity?.text.contains("正在拷貝") == true })
        app.model.endHandover(lacking: lacking)

        #expect(app.model.activity == nil)
        #expect(app.model.handover == nil)
        let text = app.model.notice?.text
        #expect(lacking == 0 ? text == nil : text?.contains("沒能拷貝") == true && text?.contains("2") == true)
        app.model.press("a.png")
        #expect(app.model.notice == nil)
    }

    @Test func SELECTION_13_1_handsOverNoMoreThanTheSystemTakes() async throws {
        let names = (1000...2000).map(String.init)
        for name in names { try folder.image(name + ".png", width: 4, height: 4) }
        try folder.makeLibrary()
        for device in [Surroundings.Device.iPhone, .iPad, .mac] {
            let app = try TestApp(device)
            app.drive.setNotDownloaded(["/1500.png"])
            try await app.addSorted(folder)
            app.model.perform(.selectAll)
            if device != .mac {
                for command in [Command.copy, .share] {
                    app.model.perform(command)
                    #expect(await app.handedOver() == nil)
                    try #require(app.model.notice?.text.contains("一次最多 1000 張") == true)
                    #expect(app.model.activity == nil)
                    #expect(app.downloads.asked == [])
                    #expect(app.model.selection.count == 1001)
                }
                app.model.press("2000.png", with: .command)
                #expect(app.model.notice == nil)
            }
            app.model.perform(.share)
            let expected = device == .mac ? names : names.dropLast()
            #expect(try await app.handedOverWithDownloads() == expected.joined(separator: " "))
            #expect(app.model.notice == nil)
            // Once, and not also before.
            #expect(app.downloads.asked == ["1500.png"])
        }
    }

    /// - Parameter isHiding: Then nobody knows what the photo carries either.
    @Test(arguments: [true, false])
    func SELECTION_8_1_leavesOutAPhotoThatCannotBeRead(isHiding: Bool) async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.setReadable("b.png", false)
        defer { try? folder.setReadable("b.png", true) }
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        if isHiding { await app.perform(.hideRestricted) }
        try app.select("a b")

        app.model.perform(.copy)

        #expect(try await app.wait { app.model.notice?.text.contains("現在讀不到") == true })
        #expect(app.model.notice?.text.contains("1") == true)
        #expect(await app.handedOver() == "a")
    }

    // MARK: - Dragging

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func SELECTION_9_2_dragsAllThatAreSelected(device: Surroundings.Device) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: device)
        try app.select("c a")

        let several = app.model.photosToDrag(from: "c.png")
        #expect(several.photos == ["a.png", "c.png"])
        #expect(await app.drop(several) == "a c")
        let one = app.model.photosToDrag(from: "b.png")
        #expect(one.photos == ["b.png"])
        #expect(await app.drop(one) == "b")

        #expect(app.marked == "a c")
        #expect(app.model.photosToDrag(from: "d.png").photos == [])
        #expect(app.model.notice == nil)
    }

    @Test(arguments: [true, false])
    func SELECTION_9_2_downloadsAPhotoOnceItIsDropped(arrives: Bool) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPad)
        app.drive.setNotDownloaded(["/a.png"])
        await app.refresh()
        let dragged = app.model.photosToDrag(from: "a.png")
        #expect(dragged.photos == ["a.png"])
        await app.model.finishWork()
        #expect(app.downloads.asked == [])

        async let dropped = app.drop(dragged)
        try #require(try await app.wait { app.downloads.underWay == ["a.png"] }, "nothing is downloaded")
        // It goes on while the person does something else.
        app.model.show(.unfiled)
        app.model.press("b.png")
        #expect(app.viewed == "b.png")
        app.model.perform(.back)
        if arrives { app.downloads.arrive() } else { app.downloads.fail() }

        #expect(await dropped == (arrives ? "a" : ""))
        let text = app.model.notice?.text
        #expect(arrives ? text == nil : text?.contains("1") == true && text?.contains("連上網路") == true)
        #expect(!app.drive.wasAskedOnTheMainThread)
    }

    /// The address bar of a browser takes nothing else, and wants it when the drag begins.
    @Test func SELECTION_9_2_givesTheAddressesOfCopies() async throws {
        for number in 0...100 { try folder.image("\(number).png") }
        try folder.makeLibrary()
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        func drag(wasDropped: Bool) throws -> [URL] {
            let dragged = app.model.photosToDrag(from: "1.png")
            let copies = app.model.lend(dragged)
            for (photo, copy) in copies {
                #expect(!copy.path.contains(folder.url.lastPathComponent))
                #expect(try Data(contentsOf: copy) == Data(contentsOf: folder.url.appendingPathComponent(photo.path)))
            }
            app.model.endDrag(dragged, wasDropped: wasDropped)
            return Array(copies.values)
        }
        func isThere(_ copy: URL) -> Bool { FileManager.default.fileExists(atPath: copy.path) }

        app.model.perform(.selectAll)
        #expect(try drag(wasDropped: false) == [])
        app.model.press("0.png", with: .command)
        let copies = try drag(wasDropped: false)
        #expect(copies.count == 100 && !copies.contains(where: isThere))
        app.drive.setNotDownloaded(["/2.png"])
        #expect(try drag(wasDropped: false) == [])
        #expect(app.downloads.asked == [])

        app.model.press("1.png")
        let dropped = try drag(wasDropped: true)
        #expect(dropped.count == 1 && dropped.allSatisfy(isThere))
        await app.restart()
        #expect(!dropped.contains(where: isThere))
    }

    @Test func SELECTION_9_2_countsAllThatADropLacks() async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        app.drive.setNotDownloaded(["/a.png", "/b.png"])
        await app.refresh()
        try app.select("a b c")

        async let dropped = app.drop(app.model.photosToDrag(from: "a.png"))
        for name in ["a.png", "b.png"] {
            let isUnderWay = try await app.wait { app.downloads.underWay == [name] }
            #expect(isUnderWay, "\(name) is not downloaded")
            app.downloads.fail()
            if !isUnderWay { break }
        }

        let given = await dropped
        #expect(given == "c")
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("2") && text.contains("連上網路"))
    }

    /// Another library can have a photo of the same name.
    /// - Parameter isDropped: Whether it is opened after the drop, while the file is still on its way.
    @Test(arguments: [true, false])
    func SELECTION_9_2_givesNoPhotoOfAnotherLibrary(isDropped: Bool) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPad)
        if isDropped { app.drive.setNotDownloaded(["/a.png"]) }
        await app.refresh()
        let dragged = app.model.photosToDrag(from: "a.png")
        let other = try TestFolder(named: "乙")
        try other.image("a.png")
        try other.makeLibrary()

        async let dropped = isDropped ? app.drop(dragged) : ""
        if isDropped { try #require(try await app.wait { app.downloads.underWay == ["a.png"] }) }
        try await app.add(other)
        try #require(app.photos == ["a.png"])
        app.downloads.arrive()

        let given = await dropped
        #expect(given == "")
        // Nothing is downloaded any more, so that a wrong app does not wait for it here.
        app.drive.setNotDownloaded([])
        await app.refresh()
        if !isDropped { #expect(await app.drop(dragged) == "") }
        #expect(await app.drop(app.model.photosToDrag(from: "a.png")) == "a")
    }
}
