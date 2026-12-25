import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What the views of the details ask of the model beyond the spec, while a person changes the open photo.
@MainActor @Suite struct EditingTheOpenPhotoTests {
    private func withOpenPhoto(
        _ device: Surroundings.Device = .iPad, _ body: (AppModel, URL) async throws -> Void
    ) async throws {
        try await withLibrary(device, more: ["旅行/c.png"]) { model, library in
            model.view("旅行/a.png")
            await model.finishWork()
            model.perform(.details)
            try #require(model.viewer?.details != nil)
            try await body(model, library)
        }
    }

    private func recorded(_ photo: PhotoPath, in library: URL) throws -> RecordValues? {
        let device = try Device.ofInstall(keptIn: library.deletingLastPathComponent(), name: "test")
        return try Library.open(library, as: device).record(of: photo)?.values
    }

    private func text(_ kind: DetailRow.Kind, _ model: AppModel) -> String? {
        model.viewer?.details?.first { $0.kind == kind }?.text
    }

    /// Swipes to the photo beside it: a file is not always the newer one that was made later.
    private func swipe(_ model: AppModel) {
        (model.viewer?.next ?? model.viewer?.previous).map(model.jump)
    }

    /// The keys are those of the text while a person is in a field.
    @Test func leavesTheKeysToTheTextWhileAPersonTypes() async throws {
        try await withOpenPhoto { model, _ in
            model.beginTyping(.title)
            #expect(model.viewer?.typing == .title)
            for command in [Command.rate3, .moreStars, .fewerStars, .rate0] {
                #expect(!model.state(of: command).isEnabled, "\(command)")
            }
            #expect(!model.press(.space))
            #expect(!model.press(.up))
            #expect(model.viewer != nil)
            // Escape leaves the field first, and closes the photo then.
            #expect(model.press(.escape))
            #expect(model.viewer != nil && model.viewer?.typing == nil)
            #expect(model.state(of: .rate3).isEnabled)
            #expect(model.press(.escape))
            #expect(model.viewer == nil)
        }
    }

    @Test func savesTheTextOfAFieldThatGoesAway() async throws {
        let ways: [(String, (AppModel) -> Void)] = [
            ("the details are closed", { $0.perform(.details) }),
            ("the photo fills the screen", { $0.setFullScreen(true) }),
            ("another photo", swipe),
            ("the grid", { $0.perform(.back) }),
            ("another field", { $0.beginTyping(.description) }),
            ("the app is left", { $0.leaveFront() }),
        ]
        for (way, leave) in ways {
            try await withOpenPhoto { model, library in
                model.beginTyping(.title)
                model.type("清水寺")
                leave(model)
                await model.finishWork()
                let (title, other) = try (recorded("旅行/a.png", in: library), recorded("旅行/c.png", in: library))
                #expect(title?.title == "清水寺" && other == nil, "\(way)")
            }
        }
    }

    /// The field that a person goes into tells the view so by `typing`, and the view tells the model when it has the
    /// focus. Neither is a change.
    @Test func changesNothingWhereNothingIsTyped() async throws {
        try await withOpenPhoto { model, library in
            for field in EditedText.allCases {
                model.beginTyping(field)
                model.beginTyping(field)
                #expect(model.viewer?.typing == field)
                model.endTyping()
                model.endTyping()
            }
            model.type("no field")
            await model.finishWork()
            let values = try recorded("旅行/a.png", in: library)
            #expect(values == nil && model.notice == nil)
        }
    }

    @Test func showsAnEmptyFieldWhereTheTextIsDeleted() async throws {
        try await withOpenPhoto { model, library in
            let placeholder = text(.title, model)
            model.beginTyping(.title)
            model.type("清")
            #expect(text(.title, model) == "清")
            model.type("")
            #expect(text(.title, model) == placeholder)
            #expect(model.viewer?.details?.first { $0.kind == .title }?.isEmpty == true)
            model.endTyping()
            await model.finishWork()
            let values = try recorded("旅行/a.png", in: library)
            #expect(values == nil)
        }
    }

    /// What is typed for a tag is no change until the tag is added.
    @Test func forgetsTheNameOfATagWithThePhoto() async throws {
        try await withOpenPhoto { model, library in
            model.typeTag("京")
            #expect(model.viewer?.tagEntry.text == "京")
            swipe(model)
            #expect(model.viewer?.tagEntry == TagEntry())
            model.typeTag("新的")
            model.addTypedTag()
            #expect(model.viewer?.tagEntry == TagEntry())
            await model.finishWork()
            let photo = try #require(model.viewer?.photo)
            #expect(try recorded(photo, in: library)?.tags.last == "新的")
            #expect(try recorded("旅行/a.png", in: library) == nil)
        }
    }

    @Test func countsTheStarsFromWhatIsShown() async throws {
        try await withOpenPhoto { model, library in
            for _ in 1...7 { model.perform(.moreStars) }
            #expect(text(.rating, model) == "5")
            for _ in 1...2 { model.perform(.fewerStars) }
            #expect(text(.rating, model) == "3")
            await model.finishWork()
            let three = try recorded("旅行/a.png", in: library)
            #expect(three?.rating == 3)
            for _ in 1...4 { model.perform(.fewerStars) }
            await model.finishWork()
            let none = try recorded("旅行/a.png", in: library)
            #expect(none?.rating == 0)
        }
    }

    /// A view asks for it on a Mac, where nothing else ends the app.
    @Test func quitsWhereNothingWasChanged() async throws {
        try await withLibrary(.mac) { model, _ in
            #expect(!model.quits)
            model.quit()
            await model.finishWork()
            #expect(model.quits && model.question == nil)
        }
    }
}
