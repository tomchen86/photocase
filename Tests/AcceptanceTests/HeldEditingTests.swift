import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// Changing an open photo while the library, or a file in it, is held.
    @Suite @MainActor struct HeldEditingTests {
        let app: TestApp
        let folder: TestFolder
        let restricted: TagPath = "分級|限制級"

        init() throws {
            app = try TestApp()
            folder = try TestFolder(named: "旅遊")
        }

        /// Opens the library, its photos by filename, and then one of them with its details.
        private func open(_ photo: PhotoPath, hiding: Bool = false) async throws {
            try await app.add(folder)
            app.model.sort(by: .filename)
            if hiding { app.model.perform(.hideRestricted) }
            await app.model.finishWork()
            try app.view(photo)
            _ = try app.details()
        }

        private func recorded(_ photo: PhotoPath) throws -> RecordValues? {
            try folder.library(as: nil).values(of: photo)
        }

        @Test func EDITING_7_3_saysWhyAPhotoGoesThatThePersonMadePrivate() async throws {
            try folder.image("a.png")
            try folder.image("b.png")
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await open("a.png", hiding: true)
            #expect(Screen(app.model).count == 2)
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"))

            app.model.typeTag("限制級")
            app.model.addTypedTag()

            #expect(app.viewed == "b.png")
            #expect(app.model.notice?.text == "這張照片現在有私密標籤，所以不再顯示。關掉「隱藏私密照片」就看得到。")
            #expect(app.model.viewedPhotos == ["b.png"])
            let log = ScreenLog(app.model)
            #expect(try await app.wait { app.photos == ["b.png"] })
            held.letGo()
            await app.model.finishWork()
            await app.refresh()
            #expect(!log.screens.contains { $0.names("a.png") })
            #expect(Screen(app.model).count == 1)
            #expect(try recorded("a.png")?.tags == [restricted])
            await app.perform(.hideRestricted)
            #expect(app.photos == ["a.png", "b.png"])
        }

        /// The copy looks like a private photo from then on (PHOTOLIST-39.2).
        @Test func EDITING_7_3_hidesACopyOfAPhotoThatThePersonMadePrivate() async throws {
            try folder.image("a.png")
            try folder.copy("a.png", to: "b.png")
            try folder.image("c.png")
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await open("a.png", hiding: true)
            #expect(Screen(app.model).count == 3)
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"))

            app.model.typeTag("限制級")
            app.model.addTypedTag()

            #expect(app.viewed == "c.png")
            #expect(app.model.viewedPhotos == ["c.png"])
            let log = ScreenLog(app.model)
            #expect(try await app.wait { app.photos == ["c.png"] })
            held.letGo()
            await app.model.finishWork()
            #expect(app.photos == ["c.png"])
            await app.refresh()
            #expect(!log.screens.contains { $0.names("a.png") || $0.names("b.png") || ($0.count ?? 0) > 1 })
            #expect(Screen(app.model).count == 1)
        }

        /// The raw is private with its photo (RECORDS-56.1), and the copy looks like the raw. The app reads neither again.
        @Test func EDITING_7_3_hidesACopyOfTheRawOfAPhotoThatThePersonMadePrivate() async throws {
            try folder.image("a.jpg")
            try folder.photo("a.CR2", bytes: 2100)
            try folder.copy("a.CR2", to: "匯出/a.CR2")
            try folder.image("c.png")
            // Many cameras write every raw with one size.
            try folder.copy("a.CR2", to: "c.CR2")
            try folder.makeLibrary(tags: [restricted], restricted: [restricted])
            try await open("a.jpg", hiding: true)
            #expect(Screen(app.model).count == 3)
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"))

            app.model.typeTag("限制級")
            app.model.addTypedTag()

            #expect(app.viewed == "c.png")
            #expect(app.model.viewedPhotos == ["c.png"])
            let log = ScreenLog(app.model)
            #expect(try await app.wait { app.photos == ["c.png"] })
            held.letGo()
            await app.model.finishWork()
            #expect(app.photos == ["c.png"])
            await app.refresh()
            #expect(
                !log.screens.contains { screen in
                    ["a.jpg", "a.CR2"].contains { screen.names($0) } || (screen.count ?? 0) > 1
                })
            #expect(Screen(app.model).count == 1)
        }

        @Test func EDITING_13_1_showsAChangeEverywhereWithoutARefresh() async throws {
            try folder.image("a.png")
            try folder.image("b.png")
            try folder.makeLibrary(
                tags: ["地點|京都"], pins: ["地點"], photos: ["a.png": ["地點|京都"], "b.png": ["地點|京都"]])
            try await open("a.png")
            #expect(app.lines(.pins) == ["地點 2"])
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            app.model.takeOff("地點|京都")

            #expect(try await app.wait { app.lines(.pins) == ["地點 1"] })
            #expect(app.drive.isHolding)
            let log = ScreenLog(app.model)
            await app.letGo()
            #expect(app.lines(.pins) == ["地點 1"])
            #expect(
                log.screens.allSatisfy { screen in
                    screen.sidebar.first { $0.kind == .pins }.map { outline($0.rows) } == ["地點 1"]
                })
        }

        @Test func EDITING_13_1_savesOnePhotoAfterAnotherDuringARefresh() async throws {
            for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
            try folder.makeLibrary()
            try await open("a.png")
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            for (command, stars) in [(Command.rate1, "1"), (.rate2, "2"), (.rate3, "3")] {
                app.model.perform(command)
                #expect(try app.details()[.rating]?.text == stars)
                app.model.perform(.next)
            }

            let ratings = { (try? ["a.png", "b.png", "c.png"].map { try recorded($0)?.rating }) ?? [] }
            #expect(try await app.wait { ratings() == [1, 2, 3] })
            #expect(app.drive.isHolding)
            #expect(!app.drive.wasAskedOnTheMainThread)
            await app.letGo()
            #expect(try app.details()[.rating]?.text == "3")
        }

        @Test func EDITING_11_1_waitsForAnotherProgram() async throws {
            try folder.image("a.png")
            try folder.makeLibrary(photos: ["a.png": ["海邊"]])
            try await open("a.png")
            let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"))
            let log = ScreenLog(app.model)

            app.model.rate(4)
            app.model.beginTyping(.title)
            app.model.type("清水寺")
            app.model.endTyping()

            #expect(try app.details()[.rating]?.text == "4")
            #expect(try app.details()[.title]?.text == "清水寺")
            try await Task.sleep(for: .milliseconds(500))
            held.letGo()
            #expect(
                try await app.wait {
                    (try? recorded("a.png")) == RecordValues(tags: ["海邊"], title: "清水寺", rating: 4)
                })
            await app.model.finishWork()
            #expect(log.screens.allSatisfy { $0.notice == nil })
        }

        /// The drive answers nothing when the change is tried again, so that neither ends nor fails.
        @Test func EDITING_12_1_asksWhereASaveDoesNotEnd() async throws {
            try folder.image("旅行/a.png")
            try folder.makeLibrary()
            try await open("旅行/a.png")
            try folder.setWritable("旅行", false)
            defer { try? folder.setWritable("旅行", true) }
            app.model.rate(4)
            #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
            try folder.setWritable("旅行", true)
            try await app.hold(duringTheUpdate) { app.model.tryAgain() }

            app.model.quit()

            #expect(try await app.wait { app.model.question?.text.contains("1 張") == true })
            #expect(!app.model.quits)
            #expect(app.drive.isHolding)
            await app.letGo()
        }

        @Test func EDITING_12_1_quitsDuringARefresh() async throws {
            try folder.image("a.png")
            try folder.makeLibrary()
            try await open("a.png")
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }
            app.model.beginTyping(.title)
            app.model.type("清水寺")

            app.model.quit()

            #expect(try await app.wait(passing: .zero) { app.model.quits })
            #expect(app.drive.isHolding)
            #expect(try recorded("a.png")?.title == "清水寺")
            await app.letGo()
        }
    }
}
