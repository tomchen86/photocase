import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What can go wrong with templates beyond the spec: files with more in them than a template has, and what changes while the
/// app reads or asks. The library here restricts `分級|限制級`.
@MainActor @Suite struct TemplatesInTheAppTests {
    private func file(_ name: String, in library: URL) -> URL {
        library.appendingPathComponent("_photocase/templates/\(name).json")
    }

    private func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// Puts a template among those of the open library, as another device does, and lets the app read it.
    private func add(_ text: String, as name: String, to library: URL, _ model: AppModel) async throws -> TemplateRow {
        try write(text, to: file(name, in: library))
        model.comeToFront()
        await model.finishWork()
        return try #require(model.templates.first { $0.title == name })
    }

    private func importFile(_ text: String, into library: URL, _ model: AppModel) async throws {
        let file = library.deletingLastPathComponent().appendingPathComponent("旅行.json")
        try write(text, to: file)
        model.importTemplate(file)
        await model.finishWork()
    }

    // MARK: - Private names

    /// Nobody knows what stands in a part of the file that the app does not know, so it says that a name could.
    @Test(arguments: [
        (#"{"tagList": {"tags": ["海邊"]}, "notes": "限制級"}"#, true),
        (#"{"tagList": {"tags": ["海邊"], "pinned": ["分級|限制級"]}}"#, true),
    ])
    func saysThatAFileWithMoreInItCanHavePrivateNames(text: String, asks: Bool) async throws {
        try await withLibrary { model, library in
            let row = try await add(text, as: "旅行", to: library, model)
            model.shareTemplate(row.id)
            await model.finishWork()

            #expect(model.question?.text.contains("可能有私密標籤的名稱") == asks && model.sharedTemplate == nil)
        }
    }

    @Test func saysThatPrivateNamesCanBeInItWhereNobodyKnowsWhatIsPrivate() async throws {
        try await withLibrary { model, library in
            model.perform(.saveAsTemplate)
            model.enterTemplate(name: "旅行")
            model.saveTemplateForm()
            await model.finishWork()
            let row = try #require(model.templates.first { $0.title == "旅行" })
            try write("not json", to: library.appendingPathComponent("_photocase/settings.json"))

            model.shareTemplate(row.id)
            await model.finishWork()

            #expect(model.question?.text.contains("可能有私密標籤的名稱") == true && model.sharedTemplate == nil)
        }
    }

    /// The app reads the file before it asks, and the person hides private photos meanwhile.
    @Test func namesNothingPrivateOnceItIsHiddenWhileTheFileIsRead() async throws {
        try await withLibrary { model, library in
            let row = try await add(
                #"{"tagList": {"categories": [{"name": "分級", "tags": ["限制級"]}]}}"#, as: "旅行", to: library, model)
            model.shareTemplate(row.id)
            model.perform(.hideRestricted)
            await model.finishWork()

            #expect(model.sharedTemplate == nil && model.question?.text.contains("限制級") != true)
            #expect(model.notice?.text.contains("限制級") != true)
        }
    }

    // MARK: - What others do meanwhile

    /// The other device's template came after the form had looked, so the form only now says that it would be replaced.
    @Test func replacesNoTemplateThatThePersonWasNotToldOf() async throws {
        try await withLibrary { model, library in
            model.perform(.saveAsTemplate)
            await model.finishWork()
            #expect(model.templateForm?.name == "旅遊" && model.templateForm?.note == nil)
            let others = #"{"tagList": {"tags": ["別人的"]}}"#
            try write(others, to: file("旅遊", in: library))

            model.saveTemplateForm()
            await model.finishWork()

            #expect(try String(contentsOf: file("旅遊", in: library), encoding: .utf8) == others)
            #expect(model.templateForm?.note?.contains("已經有「旅遊」範本") == true)
            #expect(model.templateForm?.agree == "取代" && model.templateForm?.canSave == true)

            model.saveTemplateForm()
            await model.finishWork()
            #expect(model.templateForm == nil)
            #expect(try !String(contentsOf: file("旅遊", in: library), encoding: .utf8).contains("別人的"))
        }
    }

    @Test func savesAndAsksNothingInALibraryThatWasOpenedMeanwhile() async throws {
        try await withLibrary { model, library in
            let other = library.deletingLastPathComponent().appendingPathComponent("乙", isDirectory: true)
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            _ = try Library.create(in: other, from: Template.builtIn[0])
            model.choose(other)
            await model.finishWork()
            let first = try #require(model.libraries.first { !$0.isOpen })
            let text = library.deletingLastPathComponent().appendingPathComponent("旅行.json")
            try write(#"{"tags": ["海邊"]}"#, to: text)

            model.importTemplate(text)
            model.open(first.id)
            await model.finishWork()

            #expect(model.templateQuestion == nil && model.notice == nil)
            #expect(!FileManager.default.fileExists(atPath: file("旅行", in: library).path))
        }
    }

    // MARK: - Failures

    /// What the app could not write is still wanted, with the rules too, and the person sees that and tries again.
    @Test func appliesATemplateOnceItCanBeWritten() async throws {
        try await withLibrary { model, library in
            let row = try await add(
                #"{"tagList": {"tags": ["海邊"]}, "rules": {"folderRule": "{yyyy}/{mm}"}}"#, as: "旅行", to: library, model)
            model.applyTemplate(row.id)
            await model.finishWork()
            let own = library.appendingPathComponent("_photocase").path
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: own)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: own) }

            model.answerTemplate(.everything)
            await model.finishWork()
            #expect(model.notice?.offersToTryAgain == true)
            #expect(try !Library.open(library).tagList.tags.contains("海邊"))

            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: own)
            model.tryAgain()
            await model.finishWork()
            #expect(model.notice == nil && model.templateQuestion == nil)
            let saved = try Library.open(library)
            #expect(saved.tagList.tags.contains("海邊") && saved.rules.folderRule == "{yyyy}/{mm}")
        }
    }

    // MARK: - Files from somebody else

    /// No name of a file fills the screen, however it is made: as a book, or as one letter with as many accents.
    @Test(arguments: [String(repeating: "長", count: 100_000), "e" + String(repeating: "\u{301}", count: 100_000)])
    func showsTheBeginningOfANameWithoutAnEnd(name: String) async throws {
        try await withLibrary { model, library in
            try await importFile(
                #"{"tagList": {"categories": [{"name": "\#(name)"}]}, "rules": {"restrictedTags": ["\#(name)"], "folderRule": "\#(name)"}}"#,
                into: library, model)

            let question = try #require(model.templateQuestion)
            #expect(question.text.contains("1 個分類") && question.text.unicodeScalars.count < 2_000)
            let row = try #require(model.templates.first { $0.title == "旅行" })
            #expect(row.text.unicodeScalars.count < 300)
        }
    }

    /// To compare each with each would take hours.
    @Test(arguments: ["tags", "categories"], TemplateUse.allCases)
    func asksAndAppliesWithAsManyAsAFileHasRoomFor(kind: String, use: TemplateUse) async throws {
        try await withLibrary { model, library in
            let names = (0..<10_000).map { "\"\(String($0, radix: 36))\"" }
            let all = names.joined(separator: ",")
            let list =
                kind == "tags"
                ? #""tags": [\#(all)]"#
                : #""categories": [\#(names.map { "{\"name\":\($0)}" }.joined(separator: ","))]"#
            try await importFile(
                #"{"tagList": {\#(list)}, "rules": {"restrictedTags": [\#(all)]}}"#, into: library, model)
            #expect(try #require(model.templateQuestion).text.count < 10_000)

            model.answerTemplate(use)
            await model.finishWork()

            let saved = try Library.open(library)
            #expect((kind == "tags" ? saved.tagList.tags : saved.tagList.categories).count > 10_000)
            #expect(saved.rules.restrictedTags.count == (use == .everything ? 10_000 : 1))
            #expect(model.places == [.allTags])
        }
    }

    // MARK: - Sharing

    @Test func givesACopyThatIsForgottenAtTheNextStart() async throws {
        try await withLibraryAndRestart { model, library, startAgain in
            let row = try await add(#"{"tagList":{},"rules":{}}"#, as: "旅行", to: library, model)
            model.shareTemplate(row.id)
            await model.finishWork()
            if model.question != nil {
                model.answer(agree: true)
                await model.finishWork()
            }
            let copy = try #require(model.sharedTemplate)
            #expect(copy.lastPathComponent == "旅行.json" && copy != file("旅行", in: library))
            #expect(try Data(contentsOf: copy) == Data(contentsOf: file("旅行", in: library)))

            // Another app can still read it once the sharing is closed.
            model.endSharing()
            await model.finishWork()
            #expect(model.sharedTemplate == nil && FileManager.default.fileExists(atPath: copy.path))

            let next = startAgain()
            next.start()
            await next.finishWork()
            #expect(!FileManager.default.fileExists(atPath: copy.path))
        }
    }

    // MARK: - A library that is to be made

    @Test func takesALaterFileInThePlaceOfOneOfTheSameName() async throws {
        try await withLibrary { model, library in
            let new = library.deletingLastPathComponent().appendingPathComponent("新的", isDirectory: true)
            try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
            model.choose(new)
            await model.finishWork()
            #expect(model.newLibraryTemplate == .builtIn("生活照片"))

            try await importFile(#"{"tags": ["海邊"]}"#, into: library, model)
            try await importFile(#"{"tags": ["山"]}"#, into: library, model)
            #expect(model.templates.filter { $0.id == .file("旅行") }.count == 1)
            #expect(model.newLibraryTemplate == .file("旅行"))

            // One that is not to choose changes nothing.
            model.chooseTemplate(.file("沒有"))
            #expect(model.newLibraryTemplate == .file("旅行"))
            model.answer(agree: true)
            await model.finishWork()
            #expect(try Library.open(new).tagList.tags == ["山"])
            // It was only for that question.
            #expect(!model.templates.contains { $0.id == .file("旅行") })
        }
    }
}
