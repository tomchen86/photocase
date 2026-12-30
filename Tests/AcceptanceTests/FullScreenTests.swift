import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the pointer brings over a photo in full screen, on a Mac.
@Suite @MainActor struct FullScreenTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    private func open(_ photo: PhotoPath) async throws -> TestApp {
        try folder.makeLibrary()
        let app = try TestApp(.mac)
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        app.model.setFullScreen(true)
        try app.view(photo)
        _ = try await app.drawing()
        return app
    }

    @Test func VIEWER_44_1_hasAnArrowWhereThePointerIs() async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        let app = try await open("a.png")
        func arrow(at edge: ScreenEdge?) -> ScreenEdge? {
            app.model.pointer(at: edge)
            return app.model.viewer?.arrow
        }
        #expect(app.model.viewer?.arrow == nil)
        #expect(arrow(at: .left) == nil)
        #expect(arrow(at: .right) == .right)

        app.model.jump(to: "b.png")
        #expect(app.model.viewer?.arrow == .right)
        #expect(arrow(at: .left) == .left)
        #expect(arrow(at: nil) == nil)
        #expect(arrow(at: .right) == .right)
        app.model.jump(to: "c.png")
        #expect(app.model.viewer?.arrow == nil)
        #expect(arrow(at: .left) == .left)

        // There both are beside the photo.
        app.model.setFullScreen(false)
        #expect(app.model.viewer?.arrow == nil)

        // Nobody knows where the pointer is when a photo is opened the next time.
        app.model.setFullScreen(true)
        app.model.perform(.back)
        #expect(try app.view("b.png").arrow == nil)
    }

    @Test func VIEWER_44_1_leavesTheControlsOfAVideoAway() async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.fixture("phone.mov", to: "b.mov")
        let app = try await open("b.mov")

        app.model.pointer(at: .left)
        app.model.movePointer()
        #expect(app.model.viewer?.arrow == .left && app.model.viewer?.showsControls == false)
        app.model.perform(.playPause)
        #expect(app.model.viewer?.showsControls == true)
        #expect(try await app.wait { app.model.viewer?.showsControls == false })

        app.model.pointer(at: nil)
        app.model.movePointer()
        #expect(app.model.viewer?.arrow == nil && app.model.viewer?.showsControls == true)
        #expect(try await app.wait { app.model.viewer?.showsControls == false })

        // In a window the edge is a part of the photo as any other.
        app.model.setFullScreen(false)
        app.model.pointer(at: .left)
        app.model.movePointer()
        #expect(app.model.viewer?.showsControls == true)
    }
}
