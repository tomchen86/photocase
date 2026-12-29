import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// Folders that a person makes sets while a refresh is held.
    @Suite @MainActor struct HeldSetsTests {
        let folder: TestFolder
        let one = Place.folder("漫畫/第一話")
        let two = Place.folder("漫畫/第二話")

        init() throws {
            folder = try TestFolder(named: "書櫃")
        }

        @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
        func BROWSE_66_1_makesAFolderASetInItsMenu(device: Surroundings.Device) async throws {
            let app = try await TestApp.withComics(device, in: folder)
            #expect(app.setLines(of: one) == ["設為套圖"] && app.saysSet(one) == false)
            #expect(app.model.menu(on: one).map(\.action).last == .makeSet)
            // The core has brought the library up to date, and waits for the drive before the refresh ends.
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.choose(.makeSet, on: one)

            #expect(app.saysSet(one) == true && app.saysSet(two) == false)
            #expect(app.setLines(of: one) == ["取消套圖"] && app.setLines(of: two) == ["設為套圖"])
            #expect(app.model.menu(on: one).map(\.action).last == .endSet)
            await app.letGo()
            #expect(folder.markedFolders == ["漫畫/第一話"])
            #expect(app.saysSet(one) == true && app.saysSet(two) == false)
            await app.restart()
            app.model.show(.folder("漫畫"))
            #expect(app.saysSet(one) == true && app.saysSet(two) == false)

            app.model.choose(.endSet, on: one)
            #expect(app.saysSet(one) == false && app.setLines(of: one) == ["設為套圖"])
            await app.model.finishWork()
            #expect(app.saysSet(one) == false && folder.markedFolders == [])
        }

        @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
        func BROWSE_65_1_makesTheFoldersInAFolderSets(device: Surroundings.Device) async throws {
            let comics = Place.folder("漫畫")
            try folder.image("漫畫/封面.png", width: 60)
            try folder.image("漫畫/特典/海報/1.png", width: 50)
            let app = try await TestApp.withComics(device, in: folder)
            app.model.choose(.makeSet, on: one)
            await app.model.finishWork()
            let lines = try folder.logLines(ofApp: app).count
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            try app.choose(makeSetsInside, on: comics)

            #expect(app.sets() == ["漫畫/第一話", "漫畫/第二話"])
            #expect(app.setLines(of: comics) == ["設為套圖", endSetsInside])
            #expect(app.model.question == nil)
            await app.letGo()
            #expect(app.sets() == ["漫畫/第一話", "漫畫/第二話"] && app.model.notice == nil)
            #expect(folder.markedFolders == ["漫畫/第一話", "漫畫/第二話"])
            var new = try folder.logLines(ofApp: app).dropFirst(lines).map { marks($0).map(\.new?.folder) }
            #expect(new == [["漫畫/第二話"]])

            try app.choose(endSetsInside, on: comics)

            #expect(app.sets() == [] && app.setLines(of: comics) == ["設為套圖", makeSetsInside])
            await app.model.finishWork()
            #expect(app.sets() == [] && folder.markedFolders == [])
            new = try folder.logLines(ofApp: app).dropFirst(lines + 1).map { marks($0).map(\.new?.folder) }
            #expect(new.map(Set.init) == [["漫畫/第一話", "漫畫/第二話"]])
        }

        @Test func EDITING_25_1_savesASetWhileARefreshIsHeld() async throws {
            let app = try await TestApp.withComics(in: folder)
            try folder.image("旅行/a.png", width: 60)
            await app.refresh()
            let lines = try folder.logLines(ofApp: app)
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.choose(.makeSet, on: Place.folder("旅行"))
            app.model.choose(.makeSet, on: one)

            #expect(try await app.wait { folder.markedFolders == ["旅行", "漫畫/第一話"] })
            #expect(app.drive.isHolding)
            await app.letGo()
            #expect(folder.markedFolders == ["旅行", "漫畫/第一話"])
            #expect(app.saysSet(one) == true)
            let new = try folder.logLines(ofApp: app).dropFirst(lines.count)
            #expect(new.map { marks($0).map(\.new?.folder) } == [["旅行"], ["漫畫/第一話"]])
        }
    }
}
