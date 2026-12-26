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

    @Test func goesFromThePhotoIntoTheFirstField() async throws {
        try await withOpenPhoto { model, _ in
            #expect(model.press(.tab))
            #expect(model.viewer?.typing == .title)
            // From there it is the text's.
            #expect(!model.press(.tab))
            model.endTyping()
            model.perform(.details)
            #expect(!model.press(.tab))
            #expect(model.viewer != nil && model.viewer?.typing == nil)
            model.perform(.back)
            #expect(!model.press(.tab))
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

    /// What an input method has not finished is only in the field. The system finishes it once the person leaves that.
    @Test func savesAnUnfinishedWordOnlyWithTheField() async throws {
        let ways: [(String, isLeft: Bool, (AppModel) -> Void)] = [
            ("the app is left", false, { $0.leaveFront() }),
            ("two seconds, or another app on a Mac", false, { $0.saveTyped() }),
            ("Return", true, { $0.endTyping() }),
            ("another field", true, { $0.beginTyping(.source) }),
            ("the details are closed", true, { $0.perform(.details) }),
            ("the photo fills the screen", true, { $0.setFullScreen(true) }),
            ("another photo", true, swipe),
            ("the grid", true, { $0.perform(.back) }),
            ("the app is quit", true, { $0.quit() }),
        ]
        for (way, isLeft, leave) in ways {
            try await withOpenPhoto { model, library in
                model.beginTyping(.title)
                model.type("清")
                model.textInField = { "清ㄕㄨㄟ" }
                leave(model)
                await model.finishWork()
                let title = try recorded("旅行/a.png", in: library)?.title
                #expect(title == (isLeft ? "清ㄕㄨㄟ" : "清"), "\(way)")
                #expect((model.textInField == nil) == isLeft, "\(way)")
            }
        }
    }

    @Test func leavesTheFieldAtATapOnThePhoto() async throws {
        try await withOpenPhoto { model, library in
            model.beginTyping(.description)
            model.type("雨後")
            model.tap()
            #expect(model.viewer?.typing == nil && model.viewer?.isAlone == false)
            await model.finishWork()
            let values = try recorded("旅行/a.png", in: library)
            #expect(values?.description == "雨後")
            model.tap()
            #expect(model.viewer?.isAlone == true)
        }
    }

    @Test func tellsATagFromACategory() async throws {
        try await withLibrary { model, _ in
            #expect(model.isTag(.tag("分級|限制級")))
            #expect(!model.isTag(.tag("分級")) && !model.isTag(.allPhotos) && !model.isTag(.tag("限制級")))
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

    /// The field holds the whole address, also while the details only show its host.
    @Test func hasTheWholeSourceBesideItsHost() async throws {
        try await withOpenPhoto { model, _ in
            let source = { model.viewer?.details?.first { $0.kind == .source } }
            #expect(source()?.whole == nil)
            model.beginTyping(.source)
            model.type("https://example.com/works/1")
            #expect(source()?.text == "https://example.com/works/1" && source()?.whole == nil)
            model.endTyping()
            #expect(source()?.text == "example.com" && source()?.whole == "https://example.com/works/1")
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
            #expect(!model.quits && !model.isQuitting)
            model.quit()
            #expect(model.isQuitting)
            await model.finishWork()
            #expect(model.quits && !model.isQuitting && model.question == nil)
        }
    }

    /// The view waits for the answer, and tells the system then whether the app ends.
    @Test(arguments: [true, false]) func tellsWhenItIsDecidedWhetherTheAppEnds(agrees: Bool) async throws {
        try await withOpenPhoto(.mac) { model, library in
            let (files, folder) = (FileManager.default, library.appending(path: "旅行").path)
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
            model.rate(3)
            model.quit()
            await model.finishWork()
            #expect(model.question != nil && model.isQuitting && !model.quits)
            model.answer(agree: agrees)
            await model.finishWork()
            #expect(!model.isQuitting && model.quits == agrees)
            // Where they did not agree, the next time is as the first one.
            guard !agrees else { return }
            model.quit()
            await model.finishWork()
            #expect(model.question != nil && model.isQuitting && !model.quits)
            // Something else that they do is an answer too.
            let library = try #require(model.libraries.first?.id)
            model.open(library)
            #expect(model.question == nil && !model.isQuitting && !model.quits)
        }
    }

    /// The changes of a library that is not open any more are lost too when the app quits, or when it is taken from the
    /// list.
    @Test func asksForTheChangesOfALibraryThatWasLeft() async throws {
        try await withLibraryAndRestart(.mac) { model, library, startAgain in
            let (files, folder) = (FileManager.default, library.appending(path: "旅行").path)
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
            let left = try #require(model.libraries.first?.id)
            model.view("旅行/a.png")
            await model.finishWork()
            model.perform(.rate3)
            await model.finishWork()
            let other = library.deletingLastPathComponent().appendingPathComponent("別的")
            _ = try Library.create(in: other, from: Template.builtIn[0])
            model.choose(other)
            await model.finishWork()
            try #require(model.libraries.contains { $0.isOpen && $0.id != left })

            model.quit()
            await model.finishWork()
            #expect(model.question?.text.contains("1 張") == true && !model.quits)
            model.answer(agree: false)
            model.remove(left)
            await model.finishWork()
            #expect(model.question?.text.contains("1 張") == true)
            model.answer(agree: false)
            await model.finishWork()

            // The system ends the app.
            let next = startAgain()
            next.start()
            await next.finishWork()
            #expect(next.notice?.text.contains("上次有 1 張") == true)
        }
    }

    /// Nobody can see that there is such a category, and it is no tag.
    @Test func addsNoCategoryThatIsHidden() async throws {
        try await withOpenPhoto { model, library in
            let own = library.deletingLastPathComponent().appendingPathComponent("tool")
            var tool = try Library.open(library, as: Device.ofInstall(keptIn: own, name: "Mac"))
            var tagList = tool.tagList
            try tagList.addCategory("甲", in: nil)
            try tagList.addCategory("秘密", in: "甲")
            try tagList.addTag("乙", in: "甲|秘密")
            try tool.save(tagList)
            var rules = tool.rules
            rules.restrictedTags.append("甲|秘密")
            try tool.save(rules)
            model.perform(.refresh)
            await model.finishWork()
            model.perform(.hideRestricted)
            await model.finishWork()

            model.typeTag("秘密")
            #expect(model.viewer?.tagEntry.new == "新增「秘密」")
            model.addTypedTag()
            await model.finishWork()
            #expect(try recorded("旅行/a.png", in: library)?.tags == ["秘密"])
        }
    }

    /// The tag file in the folder of a hidden photo tells where there is one.
    @Test func namesNoFolderOfAHiddenPhotoThatCannotBeSaved() async throws {
        try await withLibrary(.iPad) { model, library in
            let (files, folder) = (FileManager.default, library.appending(path: "秘密").path)
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
            model.view("秘密/b.png")
            await model.finishWork()
            model.rate(3)
            await model.finishWork()
            #expect(model.notice?.text.contains("b.png") == true && model.notice?.text.contains("秘密") == true)

            model.perform(.hideRestricted)
            await model.finishWork()

            let text = try #require(model.notice?.text)
            #expect(text.contains("還沒有存好") && !text.contains("b.png") && !text.contains("秘密"), "\(text)")
        }
    }

    // MARK: With what narrows the photos down

    private func inGrid(_ model: AppModel) -> Set<String> {
        Set(model.grids.last?.sections.flatMap(\.items).map(\.photo.path) ?? [])
    }

    private func enterTitle(_ title: String, _ model: AppModel) async {
        if model.viewer?.details == nil { model.perform(.details) }
        model.beginTyping(.title)
        model.type(title)
        model.endTyping()
        await model.finishWork()
    }

    @Test func keepsAPhotoOpenThatTheSearchDoesNotFindAnyMore() async throws {
        try await withOpenPhoto { model, _ in
            await enterTitle("海邊", model)
            model.perform(.back)
            model.view("旅行/c.png")
            await enterTitle("海邊", model)
            model.perform(.back)
            model.search("海邊")
            await model.finishWork()
            #expect(inGrid(model) == ["旅行/a.png", "旅行/c.png"])

            model.view("旅行/a.png")
            await enterTitle("", model)
            #expect(model.viewer?.photo == "旅行/a.png" && model.viewer?.details != nil)
            model.perform(.back)
            #expect(inGrid(model) == ["旅行/c.png"] && model.searchText == "海邊")
        }
    }

    /// The tag list lacks the tag, so nothing is left of it.
    @Test func takesAConditionOffWithTheLastTagOfItsName() async throws {
        try await withOpenPhoto { model, _ in
            model.add("燈塔")
            await model.finishWork()
            model.perform(.back)
            model.openPanel(.tags)
            model.pressBox(of: "燈塔")
            #expect(inGrid(model) == ["旅行/a.png"] && model.isFiltered)

            model.view("旅行/a.png")
            model.takeOff("燈塔")
            await model.finishWork()
            #expect(model.viewer?.photo == "旅行/a.png" && !model.isFiltered)
            model.perform(.back)
            #expect(inGrid(model) == ["旅行/a.png", "旅行/c.png", "秘密/b.png"])
        }
    }
}
