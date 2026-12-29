import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What a person does with a stack among photos: selecting it, taking it along, and going past it in an open photo.
@Suite @MainActor struct StackSelectionTests {
    let folder: TestFolder
    let comic = Place.folder("漫畫")
    let cover: PhotoPath = "漫畫/1.png"

    init() throws {
        folder = try TestFolder(named: "書櫃")
    }

    /// `漫畫` with three pages, and then `a b c`, by filename.
    private func open(
        _ device: Surroundings.Device = .mac, beside names: String = "a b c", isPrivate page: Int? = nil
    ) async throws -> TestApp {
        let tag: TagPath = "分級|限制級"
        try folder.makeLibrary(
            beside: names, restricted: page == nil ? [] : [tag],
            photos: page.map { [PhotoPath("漫畫/\($0).png"): [tag]] } ?? [:])
        let app = try TestApp(device)
        try await app.addSorted(folder)
        return app
    }

    // MARK: - Selecting

    @Test func SELECTION_20_1_selectsAllPagesOfAStack() async throws {
        let app = try await open()
        try #require(app.things == ["漫畫 3 頁", "a.png", "b.png", "c.png"])
        let steps: [(what: String, does: () -> Void, chosen: String, says: String?)] = [
            ("the stack", { app.model.press(cover) }, "1 2 3", "已選取 3 張"),
            ("⌘ b", { app.model.press("b.png", with: .command) }, "1 2 3 b", "已選取 4 張"),
            ("⌘ the stack", { app.model.press(cover, with: .command) }, "b", nil),
            ("⇧ the stack", { app.model.press(cover, with: .shift) }, "1 2 3 a b", "已選取 5 張"),
            ("a", { app.model.press("a.png") }, "a", nil),
            ("←", { app.model.moveSelection(.left) }, "1 2 3", "已選取 3 張"),
            ("⇧→", { app.model.moveSelection(.right, extends: true) }, "1 2 3 a", "已選取 4 張"),
            ("a frame", { app.model.frame(touches: [cover, "c.png"]) }, "1 2 3 c", "已選取 4 張"),
            ("the end of the frame", { app.model.endFrame() }, "1 2 3 c", "已選取 4 張"),
            ("⌘A", { app.model.perform(.selectAll) }, "1 2 3 a b c", "已選取 6 張"),
        ]
        for step in steps {
            step.does()
            #expect(app.chosen == step.chosen, "\(step.what)")
            #expect(app.model.selectionText == step.says, "\(step.what)")
        }
        app.model.press("a.png")
        app.model.moveSelection(.left)
        #expect(app.model.inView?.photo == cover && app.model.selected == cover)
    }

    @Test func SELECTION_20_1_selectsAStackWithTapsAndAFinger() async throws {
        let app = try await open(.iPad)
        app.model.perform(.select)

        app.model.press(cover)
        #expect(app.chosen == "1 2 3" && app.model.selectionText == "已選取 3 張")
        #expect(app.model.places == [.allPhotos])
        app.model.press(cover)
        #expect(app.chosen == "" && app.model.selectionText == "已選取 0 張")

        for photo in [cover, "a.png"] { app.model.slide(to: photo) }
        #expect(app.chosen == "1 2 3 a")
        app.model.endSlide()
        for photo in [cover, "a.png", cover] { app.model.slide(to: photo) }
        app.model.endSlide()
        #expect(app.chosen == "a" && app.model.selectionText == "已選取 1 張")
    }

    @Test func SELECTION_20_1_takesAllPagesAlong() async throws {
        let app = try await open()
        app.model.press("c.png")
        app.model.press(cover, with: .command)

        app.model.perform(.copy)
        #expect(await app.handedOver() == "1 2 3 c")
        app.model.endHandover()
        let together = app.model.photosToDrag(from: "c.png")
        #expect(together.photos.map(\.path) == ["漫畫/1.png", "漫畫/2.png", "漫畫/3.png", "c.png"])
        #expect(await app.drop(together) == "1 2 3 c")

        app.model.press("c.png")
        let alone = app.model.photosToDrag(from: cover)
        #expect(alone.photos.map(\.path) == ["漫畫/1.png", "漫畫/2.png", "漫畫/3.png"])
        #expect(await app.drop(alone) == "1 2 3")
        #expect(app.chosen == "c")
    }

    enum Change: CaseIterable { case coverGoes, pageComes, pageIsShown, someBecomeAStack, allBecomeAStack }

    @Test(arguments: Change.allCases)
    func SELECTION_20_1_selectsNoPartOfAStack(change: Change) async throws {
        let app = try await open(isPrivate: change == .pageIsShown ? 2 : nil)
        func select(_ photos: PhotoPath...) {
            for photo in photos { app.model.press(photo, with: .command) }
        }

        switch change {
        case .coverGoes:
            select(cover, "a.png")
            try folder.remove(cover.path)
            await app.refresh()
            #expect(app.things.first == "漫畫 2 頁" && app.chosen == "2 3 a")
            app.model.press("漫畫/2.png", with: .command)
            #expect(app.chosen == "a")
        case .pageComes:
            select(cover, "a.png")
            try folder.image("漫畫/0.png", .blue)
            await app.refresh()
            #expect(app.things.first == "漫畫 4 頁" && app.chosen == "a")
        case .pageIsShown:
            await app.perform(.hideRestricted)
            select(cover, "a.png")
            #expect(app.chosen == "1 3 a")
            app.model.perform(.hideRestricted)
            #expect(app.things.first == "漫畫 3 頁" && app.chosen == "a")
            await app.model.finishWork()
        case .someBecomeAStack:
            app.model.perform(.stackSets)
            select(cover, "漫畫/2.png", "a.png")
            #expect(app.things.count == 6 && app.chosen == "1 2 a")
            app.model.perform(.stackSets)
            #expect(app.things.count == 4 && app.chosen == "a")
        case .allBecomeAStack:
            app.model.perform(.stackSets)
            select(cover, "漫畫/2.png", "漫畫/3.png", "a.png")
            for count in [4, 6] {
                app.model.perform(.stackSets)
                #expect(app.things.count == count && app.chosen == "1 2 3 a")
            }
        }
        #expect(app.model.selectionText == (app.chosen == "a" ? nil : "已選取 \(app.model.selection.count) 張"))
    }

    // MARK: - An open photo

    @Test func VIEWER_40_1_goesPastAStack() async throws {
        let app = try await open(beside: "0 a")
        try #require(app.things == ["0.png", "漫畫 3 頁", "a.png"])
        try app.view("0.png")
        #expect(app.model.viewedPhotos == ["0.png", cover, "a.png"])

        app.model.perform(.next)
        #expect(app.viewed == cover.path)
        app.model.perform(.next)
        #expect(app.viewed == "a.png")
        app.model.perform(.previous)
        app.model.perform(.back)

        #expect(app.viewed == nil && app.model.places == [.allPhotos])
        #expect(app.model.inView?.photo == cover && app.model.selected == cover)
        #expect(app.chosen == "1 2 3" && app.model.selectionText == "已選取 3 張")

        app.model.view(cover)
        try app.view(cover)
        for page in ["漫畫/2.png", "漫畫/3.png", "漫畫/3.png"] {
            app.model.perform(.next)
            #expect(app.viewed == page)
        }
    }

    @Test func VIEWER_40_1_closesOnAStackThatThePhotoIsInByThen() async throws {
        try folder.makeLibrary(beside: "a")
        try folder.mark(["漫畫"], asSets: false, at: at("08:50"))
        let app = try TestApp(.mac)
        try await app.addSorted(folder)
        try app.view("漫畫/2.png")
        try folder.mark(["漫畫"], at: at("09:00"), as: iPhone)

        await app.refresh()
        #expect(app.viewed == "漫畫/2.png")
        app.model.perform(.next)
        #expect(app.viewed == "漫畫/3.png")
        app.model.perform(.back)

        #expect(app.things == ["漫畫 3 頁", "a.png"])
        #expect(app.model.inView?.photo == cover && app.chosen == "1 2 3")
    }
}
