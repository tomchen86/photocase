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

    /// Adds the library `乙` to the list, whose template `工作` has the private tag of the open one, and opens that again.
    private func addAnother(beside library: URL, _ model: AppModel) async throws -> URL {
        let other = library.deletingLastPathComponent().appendingPathComponent("乙", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        var tagList = TagList()
        try tagList.addCategory("分級", in: nil)
        try tagList.addTag("限制級", in: "分級")
        try tagList.addCategory("地點", in: nil)
        try Library.create(in: other, from: Template(name: "", tagList: tagList, rules: Template.builtIn[0].rules))
            .saveAsTemplate(named: "工作")
        model.choose(other)
        await model.finishWork()
        model.open(try #require(model.libraries.first { !$0.isOpen }).id)
        await model.finishWork()
        return other
    }

    /// Each of these is alone enough to ask: what the open library restricts, what another device restricted of which
    /// only the log is there yet, and settings that are gone.
    @Test func asksBeforeATemplateOfAnotherLibraryIsShared() async throws {
        try await withLibrary { model, library in
            let other = try await addAnother(beside: library, model)
            let settings = other.appendingPathComponent("_photocase/settings.json")
            @MainActor func asked() async throws -> String {
                model.shareTemplate(try #require(model.templates.first { $0.title == "工作" }).id)
                await model.finishWork()
                #expect(model.sharedTemplate == nil)
                let text = model.question?.text ?? ""
                model.answer(agree: false)
                return text
            }
            let first = try await asked()
            #expect(first.contains("分級 › 限制級") && !first.contains("地點") && !first.contains("可能有"))

            let old = try Data(contentsOf: settings)
            let own = library.deletingLastPathComponent().appendingPathComponent("tool")
            var tool = try Library.open(other, as: Device.ofInstall(keptIn: own, name: "Mac"))
            var rules = tool.rules
            rules.restrictedTags = ["地點"]
            try tool.save(rules)
            try old.write(to: settings)
            #expect(try await asked().contains("地點"))

            try FileManager.default.removeItem(at: settings)
            #expect(try await asked().contains("可能有私密標籤的名稱"))
        }
    }

    /// Where the settings of its library are gone, or the open library cannot be read.
    @Test(arguments: ["乙", "旅遊"]) func namesNoCategoryWhereNobodyKnowsWhatIsPrivate(gone: String) async throws {
        try await withLibraryAndRestart { model, library, startAgain in
            let other = try await addAnother(beside: library, model)
            model.perform(.hideRestricted)
            await model.finishWork()
            #expect(model.templates.first { $0.title == "工作" }?.text == "分級、地點")
            try write(
                "not json", to: (gone == "乙" ? other : library).appendingPathComponent("_photocase/settings.json"))

            let next = startAgain()
            next.start()
            await next.finishWork()
            #expect(next.state(of: .hideRestricted).isOn == true)
            #expect(next.templates.first { $0.title == "工作" }?.text == "")
            // Nobody could say either what is private in a file that goes out.
            #expect(next.state(of: .importTemplate).isEnabled == (gone == "乙"))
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

    /// An iPhone does not watch the folder, so the save is the first that knows of it.
    @Test func hidesAPhotoThatAnotherDeviceMadePrivate() async throws {
        try await withLibrary(.iPhone) { model, library in
            @MainActor func shown() -> [String] { model.grids.last?.sections.flatMap(\.items).map(\.photo.path) ?? [] }
            model.perform(.hideRestricted)
            await model.finishWork()
            #expect(shown() == ["旅行/a.png"])
            try write(
                #"{"records": [{"filename": "a.png", "tags": ["分級|限制級"]}]}"#,
                to: library.appendingPathComponent("旅行/_photocase.json"))

            model.perform(.saveAsTemplate)
            model.saveTemplateForm()
            await model.finishWork()

            #expect(model.templateForm == nil && shown() == [])
        }
    }

    /// It names nothing private, so there is no reason to take it away.
    @Test func saysWhyATemplateCannotBeAppliedUntilThePersonHasReadIt() async throws {
        try await withLibrary { model, library in
            model.perform(.hideRestricted)
            try await importFile(
                #"{"categories": [{"name": "分級", "categories": [{"name": "限制級"}]}]}"#, into: library, model)
            let text = try #require(model.notice?.text)
            #expect(text.contains("隱藏私密照片") && !text.contains("限制級"))

            model.comeToFront()
            await model.finishWork()
            #expect(model.notice?.text == text)
        }
    }

    /// The menu bar works also while a sheet or a question is on the screen, and its keys while a name is typed.
    @Test func leavesWhatAPersonIsAskedOrTypesInItsPlace() async throws {
        try await withLibrary(.mac) { model, library in
            let own = try await add(#"{"tagList": {"tags": ["海邊"]}}"#, as: "旅行", to: library, model)
            let builtIn = try #require(model.templates.first)
            model.view("旅行/a.png")
            await model.finishWork()
            #expect(model.state(of: .rate3).isEnabled)
            @MainActor func expectNothingElse(_ step: String) async {
                for command in [
                    Command.addTag, .addCategory, .saveAsTemplate, .importTemplate, .rate3, .row, .fewerStars,
                ] { #expect(!model.state(of: command).isEnabled, "\(command) \(step)") }
                let before = (model.templateForm, model.templateQuestion, model.question, model.sharedTemplate)
                model.applyTemplate(builtIn.id)
                model.shareTemplate(own.id)
                model.perform(.addTag)
                await model.finishWork()
                let after = (model.templateForm, model.templateQuestion, model.question, model.sharedTemplate)
                #expect(before == after && model.tagForm == nil, "\(step)")
            }

            model.perform(.saveAsTemplate)
            model.enterTemplate(name: "爵士 jazz")
            await expectNothingElse("the form")
            model.closeTemplateForm()

            model.applyTemplate(builtIn.id)
            await model.finishWork()
            #expect(model.templateQuestion != nil)
            await expectNothingElse("the question before applying")
            model.answerTemplate(nil)

            model.shareTemplate(own.id)
            await model.finishWork()
            #expect(model.question != nil)
            await expectNothingElse("the question before sharing")
            model.answer(agree: true)
            await model.finishWork()
            #expect(model.sharedTemplate != nil)
            await expectNothingElse("sharing")
            model.endSharing()
            #expect(model.state(of: .saveAsTemplate).isEnabled && model.state(of: .rate3).isEnabled)
        }
    }

    /// The tag list here has no pins of its own, so its top-level categories are pinned.
    @Test func pinsNoCategoryThatOnlyPhotosHave() async throws {
        try await withLibrary { model, library in
            try write(
                #"{"records": [{"filename": "a.png", "tags": ["旅行|日本"]}]}"#,
                to: library.appendingPathComponent("旅行/_photocase.json"))
            model.perform(.refresh)
            await model.finishWork()
            let list = library.appendingPathComponent("_photocase/tag-list.json")
            let before = try Library.open(library).tagList.pins

            try await importFile(#"{"categories": [{"name": "天氣", "tags": ["雨"]}]}"#, into: library, model)
            model.answerTemplate(.everything)
            await model.finishWork()

            #expect(try Library.open(library).tagList.pins == before + ["天氣"])
            #expect(try !String(contentsOf: list, encoding: .utf8).contains("pinned"))
            #expect(model.tagPage(at: .category("旅行"))?.tags.rows.map(\.title) == ["日本"])
        }
    }

    /// It is there again since the person wanted it, and not since another device has it.
    @Test func saysNothingOfATagThatATemplateBringsBack() async throws {
        try await withLibrary { model, library in
            model.perform(.delete, on: "作者")
            model.answer(agree: true)
            await model.finishWork()
            #expect(model.tagPage(at: .category("作者")) == nil)

            model.applyTemplate(try #require(model.templates.first { $0.text.contains("作者") }).id)
            await model.finishWork()
            model.answerTemplate(.categoriesAndTags)
            await model.finishWork()
            model.perform(.refresh)
            await model.finishWork()

            #expect(model.tagPage(at: .category("作者")) != nil)
            #expect(model.notice == nil, "\(model.notice?.text ?? "")")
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

    /// The question says how many photos would show. A rule of the file must not say it too.
    @Test func showsARuleInOneLine() async throws {
        try await withLibrary { model, library in
            try await importFile(
                #"{"rules": {"folderRule": "{yyyy}\n3 張照片會變成私密照片。\u202e", "restrictedTags": ["甲\n乙"]}}"#,
                into: library, model)

            let text = try #require(model.templateQuestion).text
            #expect(text.contains("→ {yyyy} 3 張照片會變成私密照片。\n") && text.contains("→ 甲 乙\n"), "\(text)")
        }
    }

    /// Each is a tag whose photos would show, or not, once the person agrees.
    @Test func namesEachOfManyPrivateTags() async throws {
        try await withLibrary { model, library in
            let names = (10..<70).map { "朋友\($0)" }
            let tags = names.map { "\"人物|\($0)\"" }.joined(separator: ",")
            try await importFile(#"{"rules": {"restrictedTags": [\#(tags)]}}"#, into: library, model)

            let text = try #require(model.templateQuestion).text
            #expect(names.filter { !text.contains("人物 › \($0)") } == [] && !text.contains("…"))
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
