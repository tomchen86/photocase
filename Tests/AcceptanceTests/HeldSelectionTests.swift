import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// Selecting and taking along while a library does not answer.
    @Suite @MainActor struct HeldSelectionTests {
        let folder: TestFolder

        init() throws {
            folder = try TestFolder(named: "旅遊")
        }

        @Test func BROWSE_27_1_goesOnSelecting() async throws {
            let app = try await TestApp.withPhotos("a b c", in: folder, on: .iPad)
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.perform(.select)
            app.slide("a b")
            app.model.endSlide()
            #expect(app.marked == "a b")
            app.model.perform(.copy)
            #expect(try await app.wait { app.model.handover?.files.count == 2 })

            #expect(app.drive.isHolding)
            #expect(!app.drive.wasAskedOnTheMainThread)
            await app.letGo()
            #expect(app.marked == "a b")
        }

        /// The refresh that finds out what the file carries takes long.
        @Test func SELECTION_10_1_waitsUntilItIsKnownWhatAPhotoCarries() async throws {
            try folder.image("a.png")
            try folder.fixture("tagged.jpg", to: "b.jpg")
            try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
            let app = try TestApp(.iPad)
            app.drive.setNotDownloaded(["b.jpg"])
            try await app.addSorted(folder)
            await app.perform(.hideRestricted)
            app.model.perform(.selectAll)
            app.model.perform(.copy)
            try #require(try await app.wait { app.downloads.underWay == ["b.jpg"] }, "nothing is downloaded")

            app.drive.hold(endOfTheRefresh)
            app.downloads.arrive()
            #expect(try await app.wait { app.drive.isHolding })
            try await Task.sleep(for: .milliseconds(200))
            #expect(app.model.handover == nil)
            #expect(app.model.activity != nil)
            await app.letGo()

            #expect(try await app.wait { app.model.handover != nil })
            #expect(app.model.handover?.files.map(\.lastPathComponent) == ["a.png"])
        }
    }
}
