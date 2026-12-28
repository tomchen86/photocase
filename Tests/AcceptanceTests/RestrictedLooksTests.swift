import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// A photo that counts as restricted only because it looks like one that is: why, and how a person says that it is not.
@Suite @MainActor struct RestrictedLooksTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// Opens a library with a private photo, a public one, `旅行/c.png`, a copy of each, and a copy that is private itself.
    private func openLibrary(copy: String = "b.png") async throws {
        try folder.image("旅行/a.png")
        try folder.copy("旅行/a.png", to: copy)
        try folder.image("旅行/c.png")
        try folder.copy("旅行/c.png", to: "d.png")
        try folder.copy("旅行/a.png", to: "龍/e.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"],
            photos: ["旅行/a.png": ["分級|限制級"], "旅行/c.png": ["地點|京都"], "龍/e.png": ["分級|限制級"]])
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        #expect(Set(app.photos) == ["旅行/a.png", copy, "旅行/c.png", "d.png", "龍/e.png"])
    }

    @Test func VIEWER_23_1_saysWhyAPhotoCountsAsRestricted() async throws {
        try await openLibrary()
        try app.view("b.png")
        #expect(app.model.viewer?.restrictedLook == nil)

        _ = try app.details()
        let look = try #require(app.model.viewer?.restrictedLook)
        #expect(look.text.contains("「旅行/a.png」") && look.text.contains("「分級 › 限制級」"))
        #expect(look.button == "這張不是私密照片")
        for other: PhotoPath in ["旅行/a.png", "旅行/c.png", "d.png", "龍/e.png"] {
            app.model.jump(to: other)
            #expect(app.viewed == other.path && app.model.viewer?.details != nil)
            #expect(app.model.viewer?.restrictedLook == nil, "\(other)")
        }
        app.model.jump(to: "b.png")
        #expect(app.model.viewer?.restrictedLook == look)

        await app.perform(.hideRestricted)

        #expect(app.viewed == "旅行/c.png" && app.model.viewer?.restrictedLook == nil)
        for isOpen in [true, false] {
            if !isOpen { app.model.perform(.back) }
            let screen = Screen(app.model)
            #expect(screen.photos == ["旅行/c.png", "d.png"])
            #expect(!screen.names("b.png") && !screen.names("這張不是私密照片"))
        }
    }

    @Test func VIEWER_24_1_savesThatAPhotoIsNotRestricted() async throws {
        try await openLibrary()
        try app.view("b.png")
        _ = try app.details()
        #expect(app.model.viewer?.restrictedLook != nil)

        app.model.sayThatItIsNotRestricted()
        await app.model.finishWork()

        #expect(app.viewed == "b.png" && app.model.viewer?.details != nil)
        #expect(app.model.viewer?.restrictedLook == nil)
        #expect(try folder.library(as: nil).values(of: "b.png") == RecordValues(isNotRestricted: true))
        #expect(try folder.library(as: nil).values(of: "旅行/a.png") == RecordValues(tags: ["分級|限制級"]))
        await app.perform(.hideRestricted)
        #expect(app.viewed == "b.png")
        app.model.perform(.back)
        #expect(Set(app.photos) == ["b.png", "旅行/c.png", "d.png"])
        await app.restart()
        #expect(Set(app.photos) == ["b.png", "旅行/c.png", "d.png"])
    }

    @Test func VIEWER_24_1_savesItAfterTheNextRefresh() async throws {
        try await openLibrary(copy: "旅行/b.png")
        try app.view("旅行/b.png")
        _ = try app.details()
        // Not in the log either, which would bring the answer back by itself.
        let closed = ["旅行", "_photocase/logs", "_photocase"]
        for folder in closed { try self.folder.setRights(0o555, of: folder) }
        defer { for folder in closed.reversed() { try? self.folder.setRights(0o755, of: folder) } }

        app.model.sayThatItIsNotRestricted()
        await app.model.finishWork()
        #expect(Screen(app.model).names("還沒有存好"))
        await app.perform(.hideRestricted)
        // That the open photo went has the place of any other text, until the person goes on.
        for place: Place in [.untagged, .allPhotos] {
            #expect(!Screen(app.model).names("還沒有存好"))
            app.model.show(place)
        }
        #expect(app.model.notice == nil)
        await app.perform(.hideRestricted)
        #expect(Screen(app.model).names("還沒有存好"))

        for folder in closed.reversed() { try self.folder.setRights(0o755, of: folder) }
        await app.refresh()
        #expect(!Screen(app.model).names("還沒有存好"))
        #expect(try folder.library(as: nil).values(of: "旅行/b.png") == RecordValues(isNotRestricted: true))
        try app.view("旅行/b.png")
        _ = try app.details()
        #expect(app.model.viewer?.restrictedLook == nil)
    }

    /// The private photo was renamed in Finder. Either file could be it until the person says of one that it is not.
    @Test func VIEWER_24_1_showsAPhotoThatCouldHaveBeenTheRestrictedOne() async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/c.png")
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["旅行/a.png": ["分級|限制級"]])
        try folder.move("旅行/a.png", to: "龍/b.png")
        try folder.copy("龍/b.png", to: "秘密/d.png")
        try await app.add(folder)
        await app.model.finishWork()
        try app.view("秘密/d.png")
        _ = try app.details()
        #expect(app.model.viewer?.restrictedLook?.text.contains("「旅行/a.png」") == true)

        app.model.sayThatItIsNotRestricted()
        await app.model.finishWork()
        await app.perform(.hideRestricted)

        #expect(app.viewed == "秘密/d.png")
        app.model.perform(.back)
        #expect(Set(app.photos) == ["秘密/d.png", "旅行/c.png"])
    }

    /// The copy carries a private tag, too. A record that began without it would never get it (EDITING-10.1).
    @Test func VIEWER_24_1_savesItOnceItIsKnownWhatThePhotoCarries() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        try folder.copy("a.jpg", to: "b.jpg")
        try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
        app.drive.setNotDownloaded(["b.jpg"])
        try await app.add(folder)
        await app.model.finishWork()
        try app.view("b.jpg")
        _ = try app.details()
        #expect(app.model.viewer?.restrictedLook?.text.contains("「a.jpg」") == true)
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })

        app.model.sayThatItIsNotRestricted()
        app.clock.advance(by: .seconds(5))
        try await Task.sleep(for: .milliseconds(200))
        #expect(folder.writtenRecord("b.jpg") == nil)
        app.downloads.arrive()

        #expect(try await app.wait { folder.writtenRecord("b.jpg")?["notRestricted"] as? Bool == true })
        #expect(try folder.library(as: nil).values(of: "b.jpg")?.tags == carriedByTaggedFiles.tags)
        await app.model.finishWork()
        await app.perform(.hideRestricted)
        app.model.perform(.back)
        #expect(app.photos.isEmpty)
    }

    // MARK: - A photo that could be a missing one

    /// Opens a library with a private photo that another program then crops, and that gets another name in another folder, and
    /// shows the details of it.
    private func openCroppedPhoto() async throws {
        try folder.image("旅行/a.jpg", stating: Stated(original: "2026:08:14 15:30:05"))
        try folder.image("旅行/c.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都", "海邊"], restricted: ["分級|限制級"], records: ["旅行/a.jpg": waiting])
        try await app.add(folder)
        await app.model.finishWork()
        try folder.image("旅行/a.jpg", width: 40, stating: Stated(original: "2026:08:14 15:30:05"))
        try folder.move("旅行/a.jpg", to: "龍/b.jpg")
        await app.refresh()
        try app.view("龍/b.jpg")
        _ = try app.details()
    }

    private let waiting = RecordValues(tags: ["分級|限制級", "地點|京都"], title: "清水寺", rating: 4)

    @Test func VIEWER_30_1_saysWhichMissingPhotoItCouldBe() async throws {
        try await openCroppedPhoto()

        let look = try #require(app.model.viewer?.restrictedLook)
        #expect(look.text.contains("「旅行/a.jpg」") && look.text.contains("「分級 › 限制級」"))
        #expect(look.text.contains("改過") && !look.text.contains("大小和時間"))
        #expect(look.button == "這張不是私密照片" && look.other == "這就是那張照片")
        await app.perform(.hideRestricted)

        app.model.perform(.back)
        let screen = Screen(app.model)
        #expect(screen.photos == ["旅行/c.png"])
        #expect(!screen.names("b.jpg") && !screen.names("這就是那張照片"))
    }

    /// While the photo that a copy looks like has its file, no record waits. Then either of two copies could be the photo.
    @Test func VIEWER_30_1_offersTheRecordOnceThePhotoIsGone() async throws {
        try await openLibrary()
        try app.view("b.png")
        _ = try app.details()
        let look = try #require(app.model.viewer?.restrictedLook)
        #expect(look.other == nil)

        try folder.copy("旅行/a.png", to: "龍/f.png")
        try folder.remove("旅行/a.png")
        await app.refresh()

        #expect(app.viewed == "b.png" && app.model.viewer?.details != nil)
        #expect(app.model.viewer?.restrictedLook?.text == look.text)
        #expect(app.model.viewer?.restrictedLook?.other == "這就是那張照片")
    }

    /// Also where it can only be saved later. The person has given the photo a tag and a title before, which says nothing of what
    /// it is, and what they typed stays.
    @Test(arguments: [false, true])
    func VIEWER_30_1_givesThePhotoTheRecordThatWaits(isLater: Bool) async throws {
        try await openCroppedPhoto()
        app.model.add("海邊")
        app.model.beginTyping(.title)
        app.model.type("音羽山")
        app.model.endTyping()
        await app.model.finishWork()
        await app.refresh()
        #expect(app.model.viewer?.restrictedLook?.other == "這就是那張照片")
        let closed = isLater ? ["龍", "_photocase/logs", "_photocase"] : []
        for folder in closed { try self.folder.setRights(0o555, of: folder) }
        defer { for folder in closed.reversed() { try? self.folder.setRights(0o755, of: folder) } }

        app.model.sayThatItIsThatPhoto()
        await app.model.finishWork()
        #expect(Screen(app.model).names("還沒有存好") == isLater)
        for folder in closed.reversed() { try self.folder.setRights(0o755, of: folder) }
        if isLater { await app.refresh() }

        #expect(app.viewed == "龍/b.jpg" && app.model.viewer?.details != nil && app.model.viewer?.restrictedLook == nil)
        var values = waiting
        values.tags.insert("海邊", at: 0)
        values.title = "音羽山"
        #expect(try folder.library(as: nil).values(of: "龍/b.jpg") == values)
        await app.perform(.hideRestricted)
        await app.restart()
        #expect(app.photos == ["旅行/c.png"])
    }
}
