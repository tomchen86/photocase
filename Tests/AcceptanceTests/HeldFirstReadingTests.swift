import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// The photos of a library that is read for the first time, while the drive holds one of them.
    @Suite @MainActor struct HeldFirstReadingTests {
        let app: TestApp
        let folder: TestFolder

        init() throws {
            app = try TestApp()
            folder = try TestFolder(named: "旅遊")
        }

        /// A photo that was changed, and taken, some days ago.
        private func image(_ path: String, days: Int, in folder: TestFolder? = nil) throws {
            let day = at("08:00").addingTimeInterval(TimeInterval(-86_400 * days))
            try (folder ?? self.folder).image(path, modified: day)
        }

        private func fourPhotos() throws {
            try image("2026/a.png", days: 1)
            try image("2026/b.png", days: 2)
            try image("旅行/c.png", days: 3)
            try image("d.png", days: 4)
            try folder.makeLibrary(tags: ["地點|京都"], pins: ["地點"], photos: ["2026/b.png": ["地點|京都"]])
        }

        /// Opens the library, whose photo `file` the drive holds, and waits until all others are on the screen.
        private func open(holding file: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            let others = folder.contents.filter { $0.hasSuffix(".png") && $0 != file }
            app.drive.hold(reading: "/" + file)
            app.model.choose(folder.url)
            try #require(
                try await app.wait(seconds: 15) { Set(app.photos) == Set(others) },
                "the app does not show the photos that were read: \(app.photos)", sourceLocation: sourceLocation)
            #expect(app.drive.isHolding, sourceLocation: sourceLocation)
        }

        @Test func BROWSE_49_1_showsThePhotosThatWereRead() async throws {
            try fourPhotos()
            try await open(holding: "2026/b.png")

            #expect(app.photos == ["2026/a.png", "旅行/c.png", "d.png"])
            #expect(app.photos.allSatisfy { app.model.cell(of: PhotoPath($0))?.thumbnail != nil })
            #expect(app.lines(.library) == ["全部照片 4", "未歸檔 1", "未標籤 3", "所有標籤"])
            #expect(app.lines(.pins) == ["地點 1"] && app.lines(.folders) == ["2026 2", "旅行 1"])
            #expect(app.model.activity?.progress == RefreshProgress(done: 3, total: 4))

            app.model.show(.tag("地點|京都"))
            #expect(app.photos.isEmpty && app.model.grid.emptyText?.contains("還在讀取") == true)
            app.model.show(.folder("2026"))
            #expect(app.photos == ["2026/a.png"])
            try app.view("2026/a.png")
            #expect(app.model.viewer?.next == nil && app.model.viewer?.previous == nil)
            app.model.perform(.back)
            app.model.sort(by: .filename)
            // It can be the one that a person looks for.
            app.model.search("b.png")
            #expect(
                try await app.wait { app.photos.isEmpty && app.model.grid.emptyText?.contains("還在讀取") == true })
            app.model.search("")
            #expect(try await app.wait { app.photos == ["2026/a.png"] })

            await app.letGo()
            #expect(app.photos == ["2026/a.png", "2026/b.png"] && app.model.places.last == .folder("2026"))
            app.model.show(.tag("地點|京都"))
            #expect(app.photos == ["2026/b.png"] && app.model.activity == nil)
            #expect(!app.drive.wasAskedOnTheMainThread)
        }

        /// Another device can have made a folder a set before.
        @Test func BROWSE_66_1_showsASetBeforeAllIsRead() async throws {
            try fourPhotos()
            try folder.mark(["2026"], at: at("09:00"), as: iPhone)
            try await open(holding: "2026/b.png")
            #expect(app.row(.folder("2026"))?.symbol == PlaceRow.symbolOfSet)
            await app.letGo()
            #expect(app.row(.folder("2026"))?.symbol == PlaceRow.symbolOfSet)
        }

        /// A card has the newest photo that is read as its picture.
        @Test(arguments: [("2026/a.png", " : 2026/b.png", "2026/b.png"), ("2026/b.png", "", "2026/a.png")])
        func BROWSE_61_2_hasNoPhotoOnACardBeforeItIsRead(held: String, tagged: String, newest: String) async throws {
            try fourPhotos()
            let phone = try TestApp(.iPhone)
            phone.drive.hold(reading: "/" + held)
            phone.model.choose(folder.url)
            try #require(try await phone.wait(seconds: 15) { phone.photos.count == 3 })

            #expect(phone.cards(.pins) == ["地點 1 個標籤" + tagged])
            #expect(phone.cards(.folders) == ["2026 2 : \(newest)", "旅行 1 : 旅行/c.png"])
            await phone.letGo()
            #expect(phone.cards(.pins) == ["地點 1 個標籤 : 2026/b.png"])
            #expect(phone.cards(.folders) == ["2026 2 : 2026/a.png", "旅行 1 : 旅行/c.png"])
        }

        /// To take in what the files carry means to open each of them, which can take minutes.
        @Test(arguments: [false, true])
        func BROWSE_49_1_showsTheNewestBeforeAllFilesWereOpened(hides: Bool) async throws {
            let new = (0..<100).map { "旅行/\($0).png" }
            for name in new { try image(name, days: 0) }
            // It has no record, so the update opens it.
            try image("old.png", days: 9)
            try folder.makeLibrary()
            if hides { await app.perform(.hideRestricted) }
            let log = ScreenLog(app.model)

            app.drive.hold(reading: "/old.png")
            app.model.choose(folder.url)
            try #require(
                try await app.wait(seconds: 30) {
                    app.drive.isHolding && app.model.activity?.text.contains("正在更新照片清單") == true
                        && (hides || app.photos.count == 100)
                })
            app.clock.advance(by: .seconds(5))
            try await Task.sleep(for: .milliseconds(300))

            if !hides {
                #expect(Set(app.photos) == Set(new))
                #expect(app.model.activity?.progress == RefreshProgress(done: 100, total: 101))
                #expect(app.lines(.library) == ["全部照片 101", "未歸檔 1", "未標籤 101", "所有標籤"])
                #expect(app.lines(.folders) == ["旅行 100"])
                // Nobody knows yet what the others carry (BROWSE-29.2).
                app.model.perform(.hideRestricted)
                #expect(try await app.wait { app.photos.isEmpty && Screen(app.model).count == nil })
                app.model.perform(.hideRestricted)
                #expect(try await app.wait { app.photos.count == 100 })
            } else {
                #expect(log.screens.allSatisfy { $0.photos.isEmpty && $0.count == nil && !$0.names("旅行") })
            }
            await app.letGo()
            #expect(app.photos.count == 101 && app.model.activity == nil)
        }

        @Test func BROWSE_49_1_showsNewPhotosAtMostEveryTwoSeconds() async throws {
            for (days, name) in ["a.png", "b.png", "c.png"].enumerated() { try image(name, days: days) }
            try folder.makeLibrary(tags: ["山"], photos: ["b.png": ["山"]])
            app.drive.hold(reading: "/b.png")
            app.model.choose(folder.url)
            #expect(try await app.wait(seconds: 15) { app.photos.first == "a.png" })
            let first = app.photos

            // Now `b.png` is read, and no time passes for the app meanwhile.
            app.drive.hold(endOfTheRefresh)
            app.drive.hold(reading: nil)
            #expect(
                try await app.wait(passing: .zero) { app.drive.isHolding && app.model.activity?.progress?.done == 3 })
            app.clock.advance(by: .milliseconds(1300))
            try await Task.sleep(for: .milliseconds(300))
            #expect(app.photos == first)

            #expect(try await app.wait { app.photos == ["a.png", "b.png", "c.png"] })
            #expect(app.drive.isHolding)
            await app.letGo()
        }

        @Test(arguments: [false, true])
        func BROWSE_49_1_showsNoPhotoOfALibraryThatRestrictsATag(hides: Bool) async throws {
            try image("a.png", days: 1)
            try image("旅行/b.png", days: 2)
            try folder.makeLibrary(tags: ["私人"], restricted: ["私人"], photos: ["旅行/b.png": ["私人"]])
            if hides { await app.perform(.hideRestricted) }
            let log = ScreenLog(app.model)

            try await app.hold(endOfTheRefresh) { app.model.choose(folder.url) }
            #expect(try await app.wait { app.model.activity?.text.contains("正在更新照片清單") == true })
            app.clock.advance(by: .seconds(10))
            try await Task.sleep(for: .milliseconds(300))

            #expect(app.model.activity?.text.contains("讀完以後") == false)
            #expect(log.screens.allSatisfy { $0.photos.isEmpty && $0.count == nil && !$0.names("旅行") })
            await app.letGo()
            #expect(app.photos == (hides ? ["a.png"] : ["a.png", "旅行/b.png"]))
        }

        @Test func BROWSE_49_1_showsNothingOfItOnceAnotherLibraryIsOpened() async throws {
            let other = try TestFolder(named: "乙")
            try other.image("other.png")
            try other.makeLibrary()
            try await other.refresh()
            try fourPhotos()
            try await open(holding: "2026/b.png")
            app.drive.holdNoOther()

            app.model.choose(other.url)
            #expect(try await app.wait { app.libraries.first == "*乙" })
            let log = ScreenLog(app.model)
            #expect(try await app.wait { app.photos == ["other.png"] })
            app.clock.advance(by: .seconds(5))
            await app.letGo()

            #expect(app.photos == ["other.png"])
            #expect(!log.screens.contains { $0.names("旅行") || $0.names("d.png") || $0.count == 4 })
        }

        // MARK: - Changing

        private let commands: [Command] = [
            .rate3, .favorite, .makePrivate, .addTag, .addCategory, .saveAsTemplate, .importTemplate, .settings,
        ]

        private var canChange: [Bool] {
            commands.map { app.model.state(of: $0).isEnabled } + [app.model.viewer?.canChange == true]
        }

        @Test(arguments: [false, true])
        func BROWSE_50_3_changesNothingUntilAllIsRead(hides: Bool) async throws {
            try fourPhotos()
            // While restricted photos are hidden, none comes before the library is up to date, and that is after these.
            for number in 0..<(hides ? 100 : 0) { try image("新/\(number).png", days: 0) }
            if hides { await app.perform(.hideRestricted) }
            try await open(holding: "2026/b.png")
            #expect(app.model.menu(on: "d.png").allSatisfy { !["加入喜好項目", "設為私密"].contains($0.title) })
            try app.view("d.png")
            _ = try app.details()
            let before = folder.filesOutsideCache

            #expect(canChange == [Bool](repeating: false, count: 9))
            #expect(app.model.menu(on: "d.png").allSatisfy { !["加入喜好項目", "設為私密"].contains($0.title) })
            #expect(app.model.menu(on: .folder("2026")).allSatisfy { $0.action == .showInFinder })
            #expect(app.model.activity?.text.contains("讀完以後才能更改") == true)
            #expect(app.model.activity?.text.contains(/[0-9]/) == !hides)
            app.model.rate(3)
            app.model.typeTag("海邊")
            app.model.addTypedTag()
            for command in commands { app.model.perform(command) }
            app.model.choose(.makeSet, on: .folder("2026"))
            #expect(app.row(.folder("2026"))?.symbol != PlaceRow.symbolOfSet)
            try await Task.sleep(for: .milliseconds(200))
            #expect(app.model.settings == nil && app.model.notice == nil && folder.filesOutsideCache == before)

            await app.letGo()
            #expect(app.model.activity == nil && app.viewed == "d.png")
            #expect(canChange == [Bool](repeating: true, count: 9))
            #expect(app.model.menu(on: "d.png").last?.title == "設為私密")
            #expect(app.model.menu(on: "d.png").contains { $0.title == "加入喜好項目" })
            #expect(app.model.menu(on: .folder("2026")).last?.title == "設為套圖")
            app.model.rate(3)
            await app.model.finishWork()
            #expect(try folder.library(as: nil).values(of: "d.png")?.rating == 3)
        }

        @Test func BROWSE_50_3_changesNothingAfterAFirstRefreshThatFailed() async throws {
            try fourPhotos()
            try await open(holding: "2026/b.png")
            try app.view("d.png")
            let photos = app.photos

            // The thumbnails can be written, and the photo list cannot.
            let cache = folder.url.appendingPathComponent("_photocase/cache").path
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cache)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cache) }
            await app.letGo()

            #expect(app.model.notice?.offersToTryAgain == true)
            #expect(Set(app.photos).isSuperset(of: photos) && app.viewed == "d.png")
            #expect(canChange == [Bool](repeating: false, count: 9))

            // What was there stays while it is read again.
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cache)
            app.drive.hold(reading: "/d.png")
            app.model.tryAgain()
            #expect(try await app.wait { app.drive.isHolding && app.model.activity != nil })
            app.clock.advance(by: .seconds(5))
            try await Task.sleep(for: .milliseconds(300))
            #expect(Set(app.photos).isSuperset(of: photos) && app.viewed == "d.png")
            await app.letGo()
            #expect(app.model.notice == nil && app.photos.count == 4)
            #expect(canChange == [Bool](repeating: true, count: 9))
        }
    }
}
