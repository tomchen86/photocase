import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the views of the categories and tags ask of the model beyond the spec.
@MainActor @Suite struct ArrangingTagsTests {
    /// Two photos with `地點|京都`, beside the categories that every library here has, such as `人物`.
    private func withTags(
        _ device: Surroundings.Device = .iPad, _ body: (AppModel, URL) async throws -> Void
    ) async throws {
        try await withLibrary(device, more: ["旅行/c.png"]) { model, library in
            for (kind, name, category) in [
                (Command.addCategory, "地點", nil), (.addTag, "京都", "地點"),
            ] as [(Command, String, TagPath?)] {
                model.perform(kind)
                model.enterTag(name: name)
                model.enterTag(category: category)
                model.saveTagForm()
                await model.finishWork()
            }
            // The app shows where the new tag is.
            model.show(.allPhotos)
            for photo in ["旅行/a.png", "旅行/c.png"] as [PhotoPath] {
                model.view(photo)
                await model.finishWork()
                model.add("地點|京都")
                await model.finishWork()
                model.perform(.back)
            }
            #expect(tags(model, in: "地點") == ["京都 2"])
            try await body(model, library)
        }
    }

    private func tags(_ model: AppModel, in category: TagPath) -> [String] {
        model.tagPage(at: .category(category))?.tags.rows.map { "\($0.title) \($0.count ?? 0)" } ?? []
    }

    /// A line of a table is still selected under its new name.
    @Test func knowsWhereALineIsAfterAChange() async throws {
        try await withTags { model, _ in
            #expect(model.now("地點|京都") == "地點|京都")
            model.perform(.rename, on: "地點|京都")
            model.enterTag(name: "Kyoto")
            model.saveTagForm()
            await model.finishWork()

            #expect(model.now("地點|京都") == "地點|Kyoto" && model.now("人物") == "人物")
            #expect(tags(model, in: "地點") == ["Kyoto 2"])

            model.perform(.delete, on: "地點|Kyoto")
            model.answer(agree: true)
            await model.finishWork()
            #expect(model.now("地點|京都") == nil)
        }
    }

    /// The keys of the menu bar work also while a sheet or a question is on the screen.
    @Test func asksForNoOtherTagWhileAPersonIsAskedOrTypes() async throws {
        try await withTags { model, _ in
            @MainActor func canAdd() -> Bool {
                model.state(of: .addTag).isEnabled || model.state(of: .addCategory).isEnabled
            }
            model.perform(.rename, on: "地點|京都")
            model.enterTag(name: "Kyoto")
            #expect(!canAdd())
            model.perform(.addTag)
            #expect(model.tagForm?.name == "Kyoto")
            model.closeTagForm()

            model.perform(.delete, on: "地點|京都")
            #expect(model.question != nil && !canAdd())
            model.answer(agree: false)

            model.perform(.settings)
            await model.finishWork()
            #expect(model.settings != nil && !canAdd())
            model.closeSettings()
            await model.finishWork()
            #expect(canAdd())
        }
    }

    /// A button that nobody tells stays as it was, and does nothing or cannot be pressed.
    @Test func tellsTheButtonsWhenTagsCanBeChanged() async throws {
        try await withTags { model, _ in
            let button = Drawn { model.state(of: .addTag).isEnabled }
            let menu = Drawn { model.tagMenu(on: .category("地點")).contains { $0.action == .rename } }
            #expect(button.last && menu.last)

            model.perform(.rename, on: "地點|京都")
            await Task.yield()
            #expect(!button.last)
            model.closeTagForm()
            await Task.yield()
            #expect(button.last)

            model.perform(.pin, on: "地點")
            await Task.yield()
            #expect(!button.last && !menu.last)
            await model.finishWork()
            await Task.yield()
            #expect(button.last && menu.last)
        }
    }

    @Test func movesOnlyWhereThePersonHasChosen() async throws {
        try await withTags { model, _ in
            model.perform(.move, on: "地點|京都")
            let form = try #require(model.tagForm)
            #expect(form.category == "地點" && !form.categories.contains { $0.value == "地點" } && !form.canSave)

            model.enterTag(category: "人物")
            #expect(model.tagForm?.canSave == true)
            model.enterTag(category: nil)
            #expect(model.tagForm?.canSave == true)
            model.closeTagForm()
        }
    }

    @Test func saysWhereNoCategoryCanTakeIt() async throws {
        try await withTags { model, _ in
            for row in model.tagPage(at: .allTags)?.categories.rows ?? [] where row.place != .category("地點") {
                guard case .category(let category) = row.place else { continue }
                model.perform(.delete, on: category)
                model.answer(agree: true)
                await model.finishWork()
            }
            #expect(model.tagPage(at: .allTags)?.categories.rows.map(\.title) == ["地點"])

            model.perform(.move, on: "地點")
            #expect(model.tagForm?.categories.isEmpty == true && model.tagForm?.canSave == false)
            #expect(model.tagForm?.text?.contains("先新增一個分類") == true)
        }
    }

    /// A Mac has the field in the line, which goes with the place.
    @Test func closesTheFieldOfALineThatIsLeft() async throws {
        try await withTags(.mac) { model, _ in
            model.show(.allTags)
            model.enter(.category("地點"))
            model.perform(.rename, on: "地點|京都")
            #expect(model.tagForm?.name == "京都")
            model.enter(.category("人物"))
            #expect(model.tagForm == nil && model.places == [.allTags, .category("人物")])
        }
    }

    /// The same name closes the form without a change, and white space around it is no change either.
    @Test func changesNothingWhereTheNameIsTheSame() async throws {
        try await withTags { model, library in
            let file = library.appendingPathComponent("_photocase/tag-list.json")
            let before = try Data(contentsOf: file)
            for name in ["京都", " 京都 "] {
                model.perform(.rename, on: "地點|京都")
                model.enterTag(name: name)
                model.saveTagForm()
                #expect(model.tagForm == nil && model.activity == nil, "\(name)")
                await model.finishWork()
            }
            #expect(try Data(contentsOf: file) == before)
        }
    }

    @Test func offersNothingOfWhatIsNotThere() async throws {
        try await withTags { model, _ in
            for place in [Place.tag("沒有"), .category("地點|京都府"), .allPhotos, .untagged, .folder("旅行")] {
                #expect(model.tagMenu(on: place).isEmpty, "\(place)")
            }
            #expect(model.styleMenu(of: "地點|京都") == nil && model.styleMenu(of: "沒有") == nil)
            #expect(!model.canDrop("沒有", on: "地點") && !model.canDrop("地點|京都", on: "沒有"))
            // Neither onto a tag, nor to where it is.
            #expect(!model.canDrop("人物", on: "地點|京都") && !model.canDrop("地點|京都", on: "地點"))
            #expect(model.canDrop("地點|京都", on: "人物") && model.canDrop("地點|京都", on: nil))
            model.perform(.delete, on: "沒有")
            model.perform(.rename, on: "沒有")
            #expect(model.question == nil && model.tagForm == nil && model.notice == nil)
        }
    }

    /// A second letter or a second press while the first change is saved changes nothing.
    @Test func takesOneChangeAtATime() async throws {
        try await withTags { model, _ in
            model.perform(.rename, on: "地點|京都")
            model.enterTag(name: "Kyoto")
            model.saveTagForm()
            #expect(model.tagForm?.canEnter == false)
            model.enterTag(name: "Osaka")
            model.saveTagForm()
            model.perform(.pin, on: "人物")
            model.perform(.addTag)
            #expect(model.tagForm?.name == "Kyoto")
            #expect(!model.state(of: .addTag).isEnabled && !model.state(of: .addCategory).isEnabled)
            await model.finishWork()
            #expect(tags(model, in: "地點") == ["Kyoto 2"] && model.tagForm == nil)
        }
    }

    /// The form that is closed while the app still looks saves nothing.
    @Test func dropsTheChangeOfAFormThatIsClosed() async throws {
        try await withTags { model, _ in
            model.perform(.rename, on: "地點|京都")
            model.enterTag(name: "Kyoto")
            model.saveTagForm()
            model.closeTagForm()
            await model.finishWork()
            #expect(tags(model, in: "地點") == ["京都 2"] && model.notice == nil && model.question == nil)
            #expect(model.state(of: .addTag).isEnabled)
        }
    }

    // MARK: With what narrows the photos down

    private func require(_ tag: TagPath, _ model: AppModel) {
        model.openPanel(.tags)
        model.pressBox(of: tag)
        model.closePanel()
    }

    /// All its pages have lines and no photos (FILTERBAR-3.1), and their numbers are those of all photos.
    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func hasNoFilterBarOnThePagesOfAllTags(device: Surroundings.Device) async throws {
        try await withTags(device) { model, _ in
            model.show(.allPhotos)
            require("地點|京都", model)
            #expect(model.filterBar != nil && model.isFiltered)

            for place in [.category("地點"), .sameNames] as [Place] {
                model.show(.allTags)
                model.enter(place)
                #expect(model.places.last == place && model.filterBar == nil)
                #expect(!model.state(of: .filter).isEnabled && !model.state(of: .search).isEnabled)
                #expect(tags(model, in: "地點") == ["京都 2"])
            }
            model.show(.allPhotos)
            #expect(model.filterBar != nil && model.isFiltered)
        }
    }

    /// FILTERBAR-8.1 has it so for a tag that is not in All Tags any more, whoever gave it another name.
    @Test func takesAConditionOffWithTheOldNameOfATag() async throws {
        try await withTags { model, _ in
            model.show(.allPhotos)
            require("地點|京都", model)
            let count = { model.grids.last?.sections.flatMap(\.items).count }
            #expect(count() == 2)

            model.perform(.rename, on: "地點|京都")
            model.enterTag(name: "Kyoto")
            model.saveTagForm()
            await model.finishWork()
            #expect(!model.isFiltered && count() == 3)
        }
    }
}

/// What a view that asked the model has drawn last.
@MainActor private final class Drawn {
    private(set) var last = false
    private let ask: @MainActor () -> Bool

    init(_ ask: @escaping @MainActor () -> Bool) {
        self.ask = ask
        look()
    }

    private func look() {
        last = withObservationTracking(ask) { [weak self] in
            // It is called before the value changes.
            Task { @MainActor in self?.look() }
        }
    }
}
