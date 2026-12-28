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
}
