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

        /// What the sidebar has is on the screen from one moment to the next, so every one of them counts.
        @Test func BROWSE_7_4_listsTheLinesOfALibraryThatIsBeingRead() async throws {
            let other = try TestFolder(named: "甲")
            try other.image("2025/b.png")
            try other.makeLibrary(tags: ["地點|京都"], pins: ["地點"], photos: ["2025/b.png": ["地點|京都"]])
            try await app.add(other)
            try #require(app.model.sidebar.map(\.kind) == [.library, .pins, .folders])
            try folder.image("旅行/e.png")
            // Of a library that restricts a tag, nothing is shown before the end (PHOTOLIST-42.1).
            try folder.makeLibrary(restricted: ["私人"], photos: ["旅行/e.png": ["海邊"]])

            app.drive.hold(endOfTheRefresh)
            app.model.choose(folder.url)
            #expect(try await app.wait { app.model.libraries.first?.name == "旅遊" })
            let log = ScreenLog(app.model)
            #expect(try await app.wait { app.drive.isHolding })

            #expect(app.model.sidebar.map(\.kind) == [.library] && app.model.sidebar.map(\.title) == ["旅遊"])
            #expect(app.lines(.library) == ["全部照片", "未歸檔", "未標籤", "所有標籤"])
            #expect(
                app.model.sidebar.first?.rows.map(\.place) == [.allPhotos, .unfiled, .untagged, .allTags])
            #expect(app.model.sidebar.flatMap(\.rows).allSatisfy { !$0.symbol.isEmpty && !$0.help.isEmpty })
            app.model.show(.untagged)
            #expect(app.model.places == [.allPhotos])

            await app.letGo()
            #expect(app.lines(.library) == ["全部照片 1", "所有標籤"] && app.lines(.folders) == ["旅行 1"])
            #expect(app.model.places == [.allPhotos])
            #expect(log.screens.allSatisfy { $0.sidebar.first?.title == "旅遊" })
            #expect(log.screens.allSatisfy { $0.sidebar.allSatisfy { !$0.rows.isEmpty } })
        }

        /// One of its two files had not arrived, and no device has read its photos.
        @Test func BROWSE_7_4_listsTheLinesOnceALibraryCanBeOpened() async throws {
            try folder.image("旅行/e.png")
            try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
            try await app.add(folder)
            try #require(app.model.canOpenWithoutFile && app.model.sidebar.isEmpty)
            // Of a library that restricts a tag, nothing is shown before the end (PHOTOLIST-42.1).
            try folder.write(#"{"restrictedTags": ["私人"]}"#, to: settingsFile)

            try await app.hold(endOfTheRefresh) { app.model.tryAgain() }

            #expect(app.lines(.library) == ["全部照片", "未歸檔", "未標籤", "所有標籤"])
            #expect(reading(app)?.contains("旅遊") == true)
            #expect(try await app.wait { app.model.activity != nil })
            #expect(app.lines(.library) == ["全部照片", "未歸檔", "未標籤", "所有標籤"] && reading(app) == nil)
            await app.letGo()
            #expect(app.photos == ["旅行/e.png"])
        }

        /// What says in the place of the photos that they are being read. Nil where nothing does.
        private func reading(_ app: TestApp) -> String? {
            guard case .reading(let text) = app.model.main else { return nil }
            return text.isEmpty ? nil : text
        }

        @Test(arguments: [Surroundings.Device.mac, .iPhone, .iPad])
        func BROWSE_48_2_saysOnceThatTheLibraryIsBeingRead(device: Surroundings.Device) async throws {
            let app = try TestApp(device)
            try folder.image("a.png")
            try folder.makeLibrary(restricted: ["私人"])

            // No time passes for the app until it is asked for.
            try await app.hold(endOfTheRefresh) { app.model.choose(folder.url) }
            let text = try #require(reading(app))
            #expect(text.contains("正在讀取") && text.contains("旅遊"))
            if device == .iPhone {
                app.model.choose(.collections)
                #expect(app.model.tab == .collections && app.model.places.isEmpty)
                #expect(reading(app) == text && app.model.collections.isEmpty)
            }
            #expect(app.model.activity == nil)

            #expect(try await app.wait { app.model.activity != nil })
            #expect(app.model.activity?.text.contains("正在更新照片清單") == true)
            #expect(reading(app) == nil && app.model.collections.isEmpty)
            #expect(app.photos.isEmpty && app.model.sidebar.map(\.kind) == [.library])

            await app.letGo()
            #expect(app.model.activity == nil && app.model.main == .photos)
            #expect(app.model.collections.isEmpty == (device != .iPhone))
            if device == .iPhone { app.model.choose(.library) }
            #expect(app.photos == ["a.png"])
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
