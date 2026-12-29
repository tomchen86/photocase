import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What the search text and the conditions find, as far as the acceptance tests do not reach it.
@Suite @MainActor struct NarrowingTests {
    private let locale = Locale(identifier: "zh_Hant_TW")

    private func item(_ name: String, title: String = "", tags: [TagPath] = []) -> PhotoItem {
        PhotoItem(
            photo: PhotoPath(name), files: [PhotoPath(name).filename], kind: .photo, format: "png", size: 1,
            contents: .read, record: .values(RecordValues(tags: tags, title: title)))
    }

    private func shown(_ items: PhotoItem..., hidden: [TagPath] = []) -> ShownPhotos {
        let photos = SortedPhotos(PhotoList(items: items), locale: locale)
        return ShownPhotos(photos, tagList: TagList(), leavingOut: hidden, locale: locale)
    }

    private func found(_ narrowing: Narrowing, in shown: ShownPhotos) -> Set<String> {
        let isFound = narrowing.result(in: shown).isFound ?? shown.items.map { _ in true }
        return Set(zip(shown.items, isFound).filter(\.1).map(\.0.photo.path))
    }

    private func narrowing(for text: String, in shown: ShownPhotos) async throws -> Narrowing {
        var narrowing = Narrowing()
        narrowing.look(for: text)
        narrowing.take(try #require(await FoundByText.look(for: text, narrowing.expression, among: shown)))
        return narrowing
    }

    // MARK: - Another list

    @Test func findsInANewListOnlyWhatItFoundBefore() async throws {
        let old = shown(item("a.png", title: "海邊"), item("b.png", title: "海邊"), item("c.png"))
        var narrowing = try await narrowing(for: "海邊", in: old)
        #expect(found(narrowing, in: old) == ["a.png", "b.png"])

        // Nobody has looked at d.png yet, and b.png is hidden.
        let new = shown(item("旅行/d.png", title: "海邊"), item("c.png"), item("a.png", title: "海邊"))
        narrowing.follow(new)
        #expect(found(narrowing, in: new) == ["a.png"])
        #expect(narrowing.found.isOld)

        narrowing.take(try #require(await FoundByText.look(for: "海邊", narrowing.expression, among: new)))
        #expect(found(narrowing, in: new) == ["a.png", "旅行/d.png"])
        #expect(!narrowing.found.isOld)
    }

    @Test func takesNoResultOfAnEarlierText() async throws {
        let shown = shown(item("a.png", title: "海邊"), item("b.png", title: "山"))
        var narrowing = Narrowing()
        narrowing.look(for: "海邊")
        let first = try #require(await FoundByText.look(for: "海邊", narrowing.expression, among: shown))
        narrowing.look(for: "山")
        narrowing.take(first)
        #expect(found(narrowing, in: shown) == ["a.png", "b.png"])
    }

    @Test func givesUpALookThatIsCancelled() async {
        let shown = shown(item("a.png"))
        let looking = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await FoundByText.look(for: "a", SearchExpression("a"), among: shown)
        }
        #expect(await looking.value == nil)
    }

    @Test func forgetsAConditionWithItsTag() {
        var narrowing = Narrowing()
        narrowing.set("地點|京都", .required)
        narrowing.set("分級|限制級", .excluded)
        narrowing.follow(shown(item("a.png", tags: ["地點|京都"]), hidden: ["分級|限制級"]))
        #expect(narrowing.conditions.requiredTags == ["地點|京都"])
        #expect(narrowing.conditions.excludedTags.isEmpty)
        // A tag has one state, however it is written.
        narrowing.set("類型|漫畫", .required)
        narrowing.set("類型|漫画", .excluded)
        #expect(narrowing.conditions.requiredTags == ["地點|京都"])
        #expect(narrowing.conditions.excludedTags == ["類型|漫画"])
    }

    // MARK: - Words

    @Test(arguments: [
        ("-夜 海  -夜 山", "海  山"), ("海 -夜", "海"), ("海 -夜 -夜  ", "海"), ("-夜", ""), ("  -夜 海 ", "  海 "),
        ("海 --夜", "海 -"),
    ])
    func takesWordsOutOfTheText(text: String, rest: String) {
        var narrowing = Narrowing()
        narrowing.look(for: text)
        #expect(narrowing.rest(without: narrowing.expression.words.filter(\.isExcluded)) == rest)
    }

    // MARK: - In the app

    @Test func saysOnTheButtonWhatIsSet() async throws {
        try await withLibrary { model, _ in
            model.toggle(.format("png"))
            model.toggle(.minimumRating(5))
            #expect(model.state(of: .filter).help.hasSuffix("（⌥⌘F）。現在的條件：PNG；5 星"))
            model.clearFilters()
            #expect(model.state(of: .filter).help.hasSuffix("（⌥⌘F）"))
        }
    }

    /// The row has the number of photos that the grid has, also while the grid waits for the fingers.
    @Test func leavesTheGridAsItIsUnderTwoFingers() async throws {
        try await withLibrary(.iPad, more: ["旅行/c.png"]) { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            @MainActor func photos() -> [String] { model.grid.sections.flatMap(\.items).map(\.photo.path).sorted() }
            model.toggle(.format("png"))
            #expect(model.filterBar?.count == "3 張")

            model.pinch(to: 1.1, around: nil)
            model.search("c")
            await model.finishWork()
            #expect(photos().count == 3)
            #expect(model.filterBar?.count == "3 張")
            model.endPinch()
            #expect(photos() == ["旅行/c.png"])
            #expect(model.filterBar?.count == "1 張")
        }
    }

    @Test func forgetsWhatWasEnteredWithTheLastLibrary() async throws {
        try await withLibrary { model, _ in
            model.toggle(.kind(.photo))
            model.search("海邊")
            model.remove(try #require(model.libraries.first).id)
            model.answer(agree: true)
            await model.finishWork()
            #expect(model.libraries.isEmpty && model.searchText.isEmpty && !model.isFiltered)
            #expect(model.state(of: .filter).help.hasSuffix("（⌥⌘F）"))
        }
    }

    @Test func offersNothingInAllTags() async throws {
        try await withLibrary(.iPad) { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            model.search("限")
            #expect(model.suggestions.map(\.title) == ["分級 › 限制級"])
            model.show(.allTags)
            #expect(model.suggestions.isEmpty)
            model.submitSearch()
            model.show(.allPhotos)
            #expect(model.suggestions.map(\.title) == ["分級 › 限制級"])
        }
    }

    /// The last photo of the folder that is not private becomes so while the folder is offered.
    @Test func offersAFolderNoMoreOnceAllOfItIsPrivate() async throws {
        try await withLibrary(.iPad, more: ["山/c.png"]) { model, _ in
            if model.state(of: .hideRestricted).isOn == false { model.perform(.hideRestricted) }
            await model.finishWork()
            model.search("山")
            await model.finishWork()
            let offered = try #require(model.suggestions.first)
            #expect(model.suggestions.map(\.place) == [.folder("山")])

            model.choose(.makePrivate, on: "山/c.png")
            #expect(model.suggestions.isEmpty)
            // A press that was on its way leads nowhere, and takes nothing out of the field.
            model.accept(offered)
            #expect(model.places == [.allPhotos] && model.searchText == "山")
            await model.finishWork()
            #expect(model.suggestions.isEmpty)
        }
    }

    /// The suggestions of the place that is shown, not of the one above it.
    @Test func offersTheFolderAboveFromTheOneInIt() async throws {
        try await withLibrary(.iPad, more: ["山/雪山/c.png"]) { model, _ in
            model.show(.folder("山/雪山"))
            model.search("山")
            #expect(model.suggestions.map(\.place) == [.folder("山")])
            model.show(.folder("山"))
            #expect(model.suggestions.map(\.title) == ["山 › 雪山"])
        }
    }

    /// A photo that the search text no longer finds is in the folder, but not in the grid there.
    @Test func selectsNoPhotoOfTheFolderThatIsNotFound() async throws {
        try await withLibrary(.mac) { model, _ in
            model.search("沒有這個")
            await model.finishWork()
            model.showInFolder("旅行/a.png")
            #expect(model.places == [.allPhotos, .folder("旅行")])
            #expect(model.selected == nil && model.inView == nil)
        }
    }
}
