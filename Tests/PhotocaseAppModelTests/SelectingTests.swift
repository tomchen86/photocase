import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Selecting, beyond what the spec's own examples say.
@MainActor @Suite(.timeLimit(.minutes(5))) struct SelectingTests {
    @Test func saysHowManyFromItsBeginningOn() async throws {
        try await withLibrary(.iPad) { model, _ in
            model.perform(.select)
            #expect(model.selectionText == "已選取 0 張")
            model.slide(to: "旅行/a.png")
            #expect(model.selectionText == "已選取 1 張")
            model.endSlide()
            model.perform(.select)
            #expect(model.selectionText == nil)
        }
    }
}
