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
    func BROWSE_20_3_offersWhatCanBeDoneWithSeveralPhotos(device: Surroundings.Device) async throws {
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
        #expect(together.map(\.title) == ["拷貝", "分享…"] + (isMac ? ["用其他 App 打開", "在 Finder 中顯示"] : []))
        #expect(together.allSatisfy { names($0) == ["a.png", "b.png"] })
        let alone = menu("z.png")
        #expect(alone.first?.title == "打開" && alone.last?.title == "在資料夾中顯示")
        #expect(alone.allSatisfy { names($0) == ["z.png"] })
        #expect(app.marked == "a b")

        press("z.png")
        #expect(menu("z.png").map(\.title) == ["拷貝", "分享…"] + (isMac ? ["用其他 App 打開"] : []))
        // The menu of an open photo is about this one.
        app.model.choose(.open, on: "旅行/c.png")
        #expect(menu("旅行/c.png").allSatisfy { names($0) == ["c.png"] })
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
    private func copyFromTheCloud() async throws -> TestApp {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
        app.drive.setNotDownloaded(["/b.png", "/c.png"])
        await app.refresh()
        try app.select("a b c")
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

    @Test func SELECTION_8_1_leavesOutWhatCannotBeFetched() async throws {
        let app = try await copyFromTheCloud()

        try await app.failEveryDownload()

        #expect(await app.handedOver() == "a")
        let text = try #require(app.model.notice?.text)
        #expect(text.contains("2") && text.contains("連上網路"))
        #expect(app.model.activity == nil)
        app.model.press("c.png")
        #expect(app.model.notice == nil)
    }

    enum Leaving: CaseIterable { case place, copying, library }

    @Test(arguments: Leaving.allCases)
    func SELECTION_8_1_givesUpWhatIsUnderWay(leaving: Leaving) async throws {
        let app = try await copyFromTheCloud()

        switch leaving {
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

    @Test func SELECTION_8_1_leavesOutAPhotoThatIsGone() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPhone)
        try folder.remove("b.png")

        for (selected, given) in [("a b", "a"), ("b", nil)] {
            try app.select(selected)
            app.model.perform(.share)
            #expect(await app.handedOver() == given)
            let text = try #require(app.model.notice?.text)
            #expect(text.contains("1") && text.contains("找不到"))
            app.model.endHandover()
        }
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func SELECTION_8_1_handsOverNoMoreThanTheSystemTakes(device: Surroundings.Device) async throws {
        let names = (100...300).map(String.init)
        let app = try await TestApp.withPhotos(names.joined(separator: " "), in: folder, on: device)
        app.drive.setNotDownloaded(["/200.png"])
        await app.refresh()
        for command in [Command.copy, .share] {
            app.model.perform(.selectAll)
            app.model.perform(command)
            if device == .mac {
                try #require(try await app.handedOverWithDownloads() == names.joined(separator: " "))
                #expect(app.model.notice == nil)
            } else {
                #expect(await app.handedOver() == nil)
                try #require(app.model.notice?.text.contains("一次最多 200 張") == true)
                #expect(app.model.activity == nil)
                #expect(app.downloads.underWay == [])
                #expect(app.model.selection.count == 201)

                app.model.press("300.png", with: .command)
                #expect(app.model.notice == nil)
                app.model.perform(command)
                #expect(try await app.handedOverWithDownloads() == names.dropLast().joined(separator: " "))
            }
            app.model.endHandover()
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
    func SELECTION_9_1_dragsAllThatAreSelected(device: Surroundings.Device) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: device)
        try app.select("c a")

        let several = app.model.photosToDrag(from: "c.png")
        #expect(several == ["a.png", "c.png"])
        #expect(await app.drop(several) == "a c")
        let one = app.model.photosToDrag(from: "b.png")
        #expect(one == ["b.png"])
        #expect(await app.drop(one) == "b")

        #expect(app.marked == "a c")
        #expect(app.model.photosToDrag(from: "d.png") == [])
        #expect(app.model.notice == nil)
    }

    @Test(arguments: [true, false])
    func SELECTION_9_1_downloadsAPhotoOnceItIsDropped(arrives: Bool) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPad)
        app.drive.setNotDownloaded(["/a.png"])
        await app.refresh()
        let dragged = app.model.photosToDrag(from: "a.png")
        #expect(dragged == ["a.png"])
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
}
