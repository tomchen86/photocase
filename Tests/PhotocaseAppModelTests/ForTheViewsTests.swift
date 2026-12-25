import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the views ask of the model beyond the spec.
@MainActor @Suite struct ForTheViewsTests {
    /// Folders by their paths.
    private struct Paths: FolderAccess {
        func save(_ folder: URL) throws -> Data { Data(folder.path.utf8) }
        func open(_ saved: Data) throws -> URL { URL(fileURLWithPath: String(decoding: saved, as: UTF8.self)) }
        func close(_ folder: URL) {}
        func isOnNetworkShare(_ folder: URL) -> Bool { false }
    }

    /// Runs `body` with an app that has one library open.
    private func withLibrary(_ body: (AppModel) async -> Void) async throws {
        try await withLibraryAndRestart { model, _ in await body(model) }
    }

    /// - Parameter body: Also gets what starts the same app once more.
    private func withLibraryAndRestart(
        _ body: @MainActor (AppModel, _ startAgain: @MainActor () -> AppModel) async throws -> Void
    ) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-views-\(UUID().uuidString)", isDirectory: true)
        let library = folder.appendingPathComponent("旅遊", isDirectory: true)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // This one restricts the tag of b.png.
        let template = try #require(Template.builtIn.first { $0.name == "插畫與動漫收藏" })
        _ = try Library.create(in: library, from: template)
        for path in ["旅行/a.png", "秘密/b.png"] {
            let file = library.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(path.utf8).write(to: file)
        }
        try Data(#"{"records": [{"filename": "b.png", "tags": ["分級|限制級"]}]}"#.utf8)
            .write(to: library.appendingPathComponent("秘密/_photocase.json"))
        let surroundings = Surroundings(
            device: .iPhone, deviceName: "iPhone", ownFolder: folder.appendingPathComponent("own"),
            folderAccess: Paths())
        let model = AppModel(surroundings)
        model.choose(library)
        await model.finishWork()
        try await body(model) { AppModel(surroundings) }
    }

    @Test func saysBeforeItIsStartedThatItReadsTheLibrary() async throws {
        try await withLibraryAndRestart { _, startAgain in
            let model = startAgain()
            #expect(model.main == .reading("正在讀取「旅遊」…"))
            model.start()
            #expect(model.main == .reading("正在讀取「旅遊」…"))
            await model.finishWork()
            #expect(model.main == .photos)
        }
    }

    @Test func saysOfAPlaceThatIsHiddenThatItIsNotThere() async throws {
        try await withLibrary { model in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            model.enter(.folder("秘密"))
            #expect(model.places == [.allPhotos, .folder("秘密")])
            model.perform(.back)
            // It slides away with its title.
            #expect(model.isThere(.folder("秘密")))
            model.enter(.folder("秘密"))
            model.perform(.hideRestricted)
            #expect(model.places == [.allPhotos])
            #expect(!model.isThere(.folder("秘密")))
            #expect(model.isThere(.folder("旅行")))
        }
    }

    @Test func tellsWhileARefreshRuns() async throws {
        try await withLibrary { model in
            #expect(model.main == .photos)
            #expect(!model.isRefreshing)
            model.perform(.refresh)
            #expect(model.isRefreshing)
            await model.finishWork()
            #expect(!model.isRefreshing)
        }
    }

    @Test func takesNothingInTheSettingsWhileTheyAreSaved() async throws {
        try await withLibrary { model in
            model.perform(.settings)
            await model.finishWork()
            model.enterSettings { $0.folderRule = "{yyyy}" }
            model.restrict("人物|家人")
            let entered = model.settings
            #expect(entered?.canEnter == true)

            model.saveSettings()
            model.enterSettings { $0.folderRule = "{yyyy}/{mm" }
            model.restrict("地點|京都")
            model.takeOffRestriction(of: "人物|家人")

            #expect(model.settings?.canEnter == false)
            #expect(model.settings?.rules == entered?.rules)
            await model.finishWork()
            #expect(model.settings == nil)
            model.perform(.settings)
            await model.finishWork()
            #expect(model.settings?.canEnter == true)
            #expect(model.settings?.rules == entered?.rules)
        }
    }

    @Test func offersNoOtherLibraryWhileTheSettingsAreOpen() async throws {
        try await withLibrary { model in
            let commands = [Command.addLibrary, .libraryMenu]
            #expect(commands.allSatisfy { model.state(of: $0).isEnabled })
            model.perform(.settings)
            await model.finishWork()
            #expect(model.settings != nil)
            #expect(commands.allSatisfy { !model.state(of: $0).isEnabled })
            model.closeSettings()
            #expect(commands.allSatisfy { model.state(of: $0).isEnabled })
        }
    }
}
