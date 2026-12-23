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
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-views-\(UUID().uuidString)", isDirectory: true)
        let library = folder.appendingPathComponent("旅遊", isDirectory: true)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try Library.create(in: library, from: try #require(Template.builtIn.first))
        let model = AppModel(
            Surroundings(
                device: .iPhone, deviceName: "iPhone", ownFolder: folder.appendingPathComponent("own"),
                folderAccess: Paths()))
        model.choose(library)
        await model.finishWork()
        await body(model)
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
