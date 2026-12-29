import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// Making photos private while a file of the library is held.
    @Suite @MainActor struct HeldMakingPrivateTests {
        @Test(arguments: [true, false])
        func EDITING_17_1_showsNoneOfThemAtAnyMoment(restrictsATag: Bool) async throws {
            let folder = try TestFolder(named: "旅遊")
            let app = try TestApp()
            let tag: TagPath = restrictsATag ? "分級|限制級" : "私密"
            try folder.images("a.png", "b.png", "d.png")
            try folder.copy("a.png", to: "c.png")
            try folder.makeLibrary(tags: restrictsATag ? [tag] : [], restricted: restrictsATag ? [tag] : [])
            try await app.addSorted(folder)
            await app.perform(.hideRestricted)
            #expect(Screen(app.model).count == 4)
            try app.select("a b")
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"), othersCanRead: true)
            defer { held.letGo() }

            app.model.choose(.makePrivate, on: "a.png")

            try #require(app.photos == ["d.png"])
            #expect(app.model.selection.isEmpty)
            let text = app.model.notice?.text
            for part in ["這 2 張照片", "隱藏私密照片", "只有相匣會藏起來"] { #expect(text?.contains(part) == true, "\(part)") }
            let log = ScreenLog(app.model)
            // Only a record is left to be written then.
            #expect(try await app.wait { (try? folder.library(as: nil).rules.restrictedTags) == [tag] })
            held.letGo()
            await app.model.finishWork()
            await app.refresh()
            #expect(try folder.tags(of: "a.png") == [tag] && folder.tags(of: "b.png") == [tag])
            #expect(app.photos == ["d.png"])
            // The name of the tag as a line has it, since the text has it too.
            let hidden = ["a.png", "b.png", "c.png", "\"\(tag.names.last ?? "")\""]
            #expect(!log.screens.contains { screen in hidden.contains { screen.names($0) } || (screen.count ?? 0) > 1 })
            #expect(app.model.notice?.text == text)

            await app.perform(.hideRestricted)
            #expect(app.photos == ["a.png", "b.png", "c.png", "d.png"])
            #expect(app.model.notice == nil)
        }

        /// It has read the rules, the tag list, and the records before the tag was made.
        @Test func EDITING_17_1_showsNoneOfThemAfterARefreshThatBeganBefore() async throws {
            let folder = try TestFolder(named: "旅遊")
            let app = try await TestApp.withPhotos("a b", in: folder)
            await app.perform(.hideRestricted)
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.choose(.makePrivate, on: "a.png")

            try #require(app.photos == ["b.png"])
            let log = ScreenLog(app.model)
            #expect(try await app.wait { (try? folder.tags(of: "a.png")) == ["私密"] })
            #expect(app.drive.isHolding)
            await app.letGo()
            #expect(app.photos == ["b.png"])
            #expect(!log.screens.contains { $0.names("a.png") || $0.names("\"私密\"") || ($0.count ?? 0) > 1 })
        }
    }
}
