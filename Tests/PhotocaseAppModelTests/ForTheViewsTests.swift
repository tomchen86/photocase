import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the views ask of the model beyond the spec.
@MainActor @Suite struct ForTheViewsTests {
    @Test func saysBeforeItIsStartedThatItReadsTheLibrary() async throws {
        try await withLibraryAndRestart { _, _, startAgain in
            let model = startAgain()
            let sidebar = model.sidebar
            #expect(sidebar.map(\.title) == ["旅遊"] && sidebar.first?.rows.count == 4)
            #expect(model.main == .reading("正在讀取「旅遊」…"))
            model.start()
            #expect(model.main == .reading("正在讀取「旅遊」…") && model.sidebar == sidebar)
            await model.finishWork()
            #expect(model.main == .photos)
        }
    }

    @Test func saysOfAPlaceThatIsHiddenThatItIsNotThere() async throws {
        try await withLibrary { model, _ in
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

    /// A tag that is chosen there takes its words out of the field, and its photos are what the person looks for.
    @Test func showsThePhotosOfASuggestionInTheTabForSearching() async throws {
        try await withLibrary { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            model.choose(.search)
            #expect(!model.searchExamples.isEmpty && model.grid.sections.isEmpty)

            model.search("限制")
            await model.finishWork()
            model.accept(try #require(model.suggestions.first))
            await model.finishWork()
            let found = model.grid.sections.flatMap(\.items).map(\.photo.path)
            #expect(model.searchText.isEmpty && model.searchExamples.isEmpty && found == ["秘密/b.png"])

            model.clearFilters()
            await model.finishWork()
            #expect(!model.searchExamples.isEmpty && model.grid.sections.isEmpty)
        }
    }

    @Test func tellsWhileARefreshRuns() async throws {
        try await withLibrary { model, _ in
            #expect(model.main == .photos)
            #expect(!model.isRefreshing)
            model.perform(.refresh)
            #expect(model.isRefreshing)
            await model.finishWork()
            #expect(!model.isRefreshing)
        }
    }

    @Test func takesNothingInTheSettingsWhileTheyAreSaved() async throws {
        try await withLibrary { model, _ in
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
        try await withLibrary { model, _ in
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
