import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// Giving photos a heart while a file of the library is held.
    @Suite @MainActor struct HeldHeartsTests {
        let folder: TestFolder

        init() throws {
            folder = try TestFolder(named: "旅遊")
        }

        private func recorded(_ photo: PhotoPath) -> Bool? {
            (try? folder.library(as: nil).values(of: photo))?.favorite
        }

        @Test func EDITING_19_1_showsItAtOnce() async throws {
            let app = try await TestApp.withPhotos("a b", in: folder)
            try app.view("a.png")
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"), othersCanRead: true)
            defer { held.letGo() }

            app.model.perform(.favorite)
            #expect(app.model.state(of: .favorite).isOn == true && app.viewed == "a.png")
            #expect(app.model.state(of: .favorite).title == "從喜好項目中移除")
            #expect(recorded("a.png") == nil)
            app.model.perform(.favorite)
            #expect(app.model.state(of: .favorite).isOn != true && app.viewed == "a.png")
            #expect(app.model.state(of: .favorite).title == "喜好")
            held.letGo()
            await app.model.finishWork()

            #expect(recorded("a.png") != true && app.model.state(of: .favorite).isOn != true)
            await app.perform(.favorite)
            #expect(recorded("a.png") == true && app.viewed == "a.png")
        }

        @Test func BROWSE_58_1_saysItBeforeItIsSaved() async throws {
            let app = try TestApp(.mac)
            try folder.image("a.png")
            try folder.fixture("phone.mov", to: "b.mov")
            try folder.makeLibrary()
            try await app.addSorted(folder)
            let cells = [DrawnCell(app.model, "a.png"), DrawnCell(app.model, "b.mov")]
            #expect(cells.map { $0.cell?.isFavorite } == [false, false])
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"), othersCanRead: true)
            defer { held.letGo() }

            app.model.perform(.selectAll)
            app.model.perform(.favorite)

            #expect(recorded("a.png") == nil)
            #expect(app.model.cell(of: "a.png")?.isFavorite == true)
            #expect(app.model.cell(of: "b.mov")?.isFavorite == true && app.model.cell(of: "b.mov")?.badge == .video)
            // The number and the place too (BROWSE-57.1).
            #expect(app.row(.favorites)?.count == 2)
            // The views hear of it.
            #expect(try await app.wait { cells.allSatisfy { $0.cell?.isFavorite == true } })
            held.letGo()
            await app.model.finishWork()
            #expect(recorded("a.png") == true && recorded("b.mov") == true)

            app.model.press("b.mov")
            await app.perform(.favorite)
            #expect(try await app.wait { cells.map { $0.cell?.isFavorite } == [true, false] })
            #expect(recorded("a.png") == true && recorded("b.mov") == false)
        }

        /// It has read the records before the heart was given.
        @Test func BROWSE_58_1_keepsItAfterARefreshThatBeganBefore() async throws {
            let app = try await TestApp.withPhotos("a b", in: folder)
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.choose(.favorite, on: "a.png")

            #expect(app.model.cell(of: "a.png")?.isFavorite == true)
            let log = ScreenLog(app.model)
            #expect(try await app.wait { recorded("a.png") == true })
            await app.letGo()
            #expect(app.model.cell(of: "a.png")?.isFavorite == true && app.row(.favorites)?.count == 1)
            #expect(!log.screens.contains { !$0.names("喜好項目") })
        }
    }
}
