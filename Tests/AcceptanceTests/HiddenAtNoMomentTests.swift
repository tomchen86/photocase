import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// While restricted photos are hidden, moments in which one could show: when a library is opened, located, or saved, and
    /// when files beside a photo have changed.
    @Suite @MainActor struct HiddenAtNoMomentTests {
        let app: TestApp
        let folder: TestFolder
        let kyoto: TagPath = "地點|京都"
        let restricted: TagPath = "分級|限制級"

        init() throws {
            app = try TestApp()
            folder = try TestFolder(named: "甲")
            try folder.image("a.png")
        }

        private func openHiding(_ photos: Set<String>) async throws {
            try await app.add(folder)
            await app.perform(.hideRestricted)
            try #require(Set(app.photos) == photos)
        }

        /// What the app shows after a start, before its first refresh has ended.
        private func photosAtTheStart() async throws -> [String] {
            try await app.hold(endOfTheRefresh) { app.startAgain() }
            #expect(try await app.wait { app.photos.contains("a.png") })
            return app.photos
        }

        /// A photo has the tags of the files beside it that have its name (PHOTOLIST-34.1).
        @Test(arguments: ["b.CR2", "b.old version"])
        func BROWSE_29_2_hidesAPhotoWhoseNewFileIsRestricted(other: PhotoPath) async throws {
            try folder.image("b.jpg", .blue)
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await openHiding(["a.png", "b.jpg"])
            try folder.photo(other.path, bytes: 4000)
            try folder.library().set(other, at: at("09:00")) { $0.tags = [restricted] }

            #expect(try await photosAtTheStart() == ["a.png"])

            await app.letGo()
            #expect(app.photos == ["a.png"])
        }

        /// Many programs put one beside each photo, and the last refresh found that it carries nothing (PHOTOLIST-6.3).
        @Test func BROWSE_29_2_showsAPhotoWhoseXMPFileCarriesNothing() async throws {
            try folder.image("b.png", .blue, bytes: 3000)
            try folder.write(exiftoolXMP(Carried()), to: "b.xmp")
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await openHiding(["a.png", "b.png"])

            #expect(Set(try await photosAtTheStart()) == ["a.png", "b.png"])
            await app.letGo()
        }

        /// Where the drive takes both names for one, the photos seem to be where they were.
        @Test func BROWSE_29_2_hidesAPhotoWhoseFolderHasOtherCapitals() async throws {
            try folder.image("Trip/b.png", .blue)
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await openHiding(["a.png", "Trip/b.png"])
            try folder.move("Trip", to: "weg")
            try folder.move("weg", to: "trip")
            try folder.library().set("trip/b.png", at: at("09:00")) { $0.tags = [restricted] }

            #expect(try await photosAtTheStart() == ["a.png"])

            await app.letGo()
            #expect(app.photos == ["a.png"])
        }

        /// Nobody can tell what the records of the folder restrict.
        @Test func BROWSE_29_2_hidesAFolderWhoseTagFileCannotBeReadAnyMore() async throws {
            try folder.image("旅行/b.png", .blue)
            try folder.makeLibrary(tags: [restricted, kyoto], restricted: [restricted], photos: ["旅行/b.png": [kyoto]])
            try await openHiding(["a.png", "旅行/b.png"])
            try Data("{".utf8).write(to: folder.url.appendingPathComponent("旅行/_photocase.json"))

            #expect(try await photosAtTheStart() == ["a.png"])

            await app.letGo()
            #expect(app.photos == ["a.png"])
        }

        /// The record that waits for one of two files has a tag that is restricted only now.
        @Test func BROWSE_29_2_hidesWhatCouldHaveATagThatASaveRestricts() async throws {
            try folder.image("秘密/b.png", .blue, bytes: 3000, modified: at("07:00"))
            try folder.makeLibrary(tags: [kyoto], photos: ["秘密/b.png": [kyoto]])
            try folder.move("秘密/b.png", to: "秘密/c.png")
            try folder.image("秘密/d.png", .red, bytes: 3000, modified: at("07:00"))
            try await openHiding(["a.png", "秘密/c.png", "秘密/d.png"])
            try await app.openSettings()
            app.model.restrict(kyoto)

            try await app.hold(endOfTheRefresh) { app.model.saveSettings() }

            #expect(try await app.wait { app.model.settings == nil })
            #expect(app.photos == ["a.png"])
            await app.letGo()
            #expect(app.photos == ["a.png"])
        }

        /// The folder that a person locates can be another library, or a copy in which more is restricted.
        @Test func BROWSE_4_2_showsNothingOfTheFolderBeforeTheOneThatIsLocated() async throws {
            try folder.image("b.png", .blue)
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            let other = try TestFolder(named: "別的")
            try other.image("a.png")
            try other.image("b.png", .blue)
            try other.makeLibrary(tags: [restricted], restricted: [restricted], photos: ["b.png": [restricted]])
            try await openHiding(["a.png", "b.png"])
            try folder.move("_photocase", to: "weg")
            await app.refresh()
            let library = try app.entry("甲").id

            try await app.hold(endOfTheRefresh) { app.model.locate(library, at: other.url) }

            #expect(!Screen(app.model).names("b.png"))
            await app.letGo()
            #expect(app.photos == ["a.png"])
        }

        /// The app forgets what it knew once the folder is gone, but not what the save was to restrict.
        @Test func BROWSE_32_1_hidesWhatASaveRestrictsThatFailedWhereTheFolderWasGone() async throws {
            try folder.image("b.png", .blue)
            try folder.makeLibrary(tags: [kyoto], photos: ["b.png": [kyoto]])
            try await openHiding(["a.png", "b.png"])
            try await app.openSettings()
            app.model.restrict(kyoto)
            let moved = try TestFolder(moving: folder, to: "甲")
            await app.saveSettings()
            #expect(app.photos.isEmpty)
            app.access.follow(folder, to: moved)

            try await app.hold(endOfTheRefresh) { app.model.comeToFront() }

            #expect(try await app.wait { app.photos.contains("a.png") })
            #expect(app.photos == ["a.png"])
            await app.letGo()
        }
    }
}
