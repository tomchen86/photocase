import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// They belong to the suite that runs one test at a time, since each of them keeps a thread waiting too.
extension HeldLibraryTests {
    /// The viewer, and the sidebar, while a library does not answer.
    @Suite @MainActor struct HeldViewerTests {
        let app: TestApp
        let folder: TestFolder

        init() throws {
            app = try TestApp()
            folder = try TestFolder(named: "旅遊")
        }

        private func open() async throws {
            try await app.add(folder)
            app.model.sort(by: .filename)
            await app.model.finishWork()
        }

        @Test func BROWSE_27_1_goesOnWithAnOpenPhoto() async throws {
            try folder.image("a.png")
            try folder.image("b.png")
            try folder.makeLibrary()
            try await open()
            try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

            try app.view("a.png")
            app.model.perform(.next)
            #expect(app.viewed == "b.png")
            app.model.perform(.back)
            #expect(app.viewed == nil)

            #expect(app.drive.isHolding)
            #expect(!app.drive.wasAskedOnTheMainThread)
            await app.letGo()
        }

        @Test func BROWSE_7_2_saysThatTheLibraryIsBeingRead() async throws {
            let app = try TestApp(.iPhone)
            try folder.image("a.png")
            try folder.makeLibrary()

            try await app.hold(endOfTheRefresh) { app.model.choose(folder.url) }

            #expect(app.model.sidebar.isEmpty)
            #expect(app.model.sidebarText?.contains("正在讀取") == true)
            #expect(app.model.sidebarText?.contains("旅遊") == true)
            await app.letGo()
            #expect(app.lines(.library).first == "全部照片 1")
            #expect(app.model.sidebarText == nil)
        }

        /// The list cannot say what a file carries that no device has read.
        @Test func VIEWER_5_1_showsNoPhotoBeforeItIsKnownWhatItCarries() async throws {
            try folder.image("a.png")
            try folder.fixture("tagged.jpg", to: "b.jpg")
            try folder.image("c.png")
            try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
            app.drive.setNotDownloaded(["b.jpg"])
            try await open()
            await app.perform(.hideRestricted)
            #expect(app.photos == ["a.png", "b.jpg", "c.png"])
            try app.view("b.jpg")
            #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
            let log = ScreenLog(app.model)

            app.drive.hold(endOfTheRefresh)
            app.downloads.arrive()
            #expect(try await app.wait { app.drive.isHolding })
            guard case .downloading(let text) = app.model.drawing(of: "b.jpg")?.kind, text.contains("正在讀取") else {
                Issue.record("the app does not wait for what the photo carries")
                return
            }
            await app.letGo()

            #expect(try await app.wait { app.viewed == "c.png" })
            #expect(app.model.notice?.text.contains("隱藏私密照片") == true)
            #expect(!isDrawn("b.jpg", in: log.screens))
        }

        /// It was drawn at once, since restricted photos were shown, and nobody knows yet that it is one.
        @Test func VIEWER_5_1_drawsNoUnreadPhotoOnceTheSwitchIsOn() async throws {
            try folder.image("a.png")
            try folder.fixture("tagged.jpg", to: "b.jpg")
            try folder.image("c.png")
            try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
            app.drive.setNotDownloaded(["b.jpg"])
            try await open()
            try app.view("b.jpg")
            #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
            app.drive.hold(endOfTheRefresh)
            app.downloads.arrive()
            try #require(
                try await app.wait { app.drive.isHolding && isDrawn("b.jpg", in: [Screen(app.model)]) })

            app.model.perform(.hideRestricted)
            let log = ScreenLog(app.model)

            #expect(try await !app.wait(seconds: 0.5) { app.viewed != "b.jpg" })
            await app.letGo()
            #expect(try await app.wait { app.viewed == "c.png" })
            #expect(!isDrawn("b.jpg", in: log.screens))
        }

        private func isDrawn(_ photo: String, in screens: [Screen]) -> Bool {
            screens.flatMap(\.drawings).contains {
                if case .picture(let file) = $0.kind { file.lastPathComponent == photo } else { false }
            }
        }
    }
}
