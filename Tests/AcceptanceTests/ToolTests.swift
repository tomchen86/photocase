import Foundation
import PhotocaseCore
import Synchronization
import Testing

/// The command-line tool: its arguments, what it prints, and how it ends. The rules are the core's, and are tested
/// there.
@Suite struct ToolTests {
    let tool: Tool
    let folder: TestFolder

    init() throws {
        tool = try Tool()
        folder = try TestFolder()
        try folder.makeEmptyLibrary()
    }

    /// The path of a folder as the system names it, whichever way a program writes it.
    func path(_ text: String?) -> String? {
        text.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
    }

    /// The items that `list` printed, by their paths.
    func items(_ result: Tool.Result) -> [String: [String: Any]] {
        let items = result.json?["items"] as? [[String: Any]] ?? []
        return Dictionary(items.map { ($0["path"] as? String ?? "", $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Which library

    @Test func ORGANIZE_27_1_usesTheDefaultLibraryUnlessAnotherIsNamed() throws {
        let other = try TestFolder()
        try other.makeEmptyLibrary()
        try folder.image("a.png")
        try other.image("b.png")

        #expect(try tool.run(["use", folder.url.path]).status == 0)

        for (library, expected, name) in [(nil, folder, "a.png"), (other, other, "b.png"), (nil, folder, "a.png")] {
            let list = try tool.run(["list"], in: library)
            #expect(list.status == 0)
            #expect(path(list.json?["library"] as? String) == path(expected.url.path))
            #expect(Set(items(list).keys) == [name])
        }
    }

    @Test func ORGANIZE_27_1_keepsADefaultThatWasNamedFromItsOwnFolder() throws {
        let other = try TestFolder()
        try folder.image("a.png")
        try other.image("b.png")

        #expect(try tool.run(["use", "."], from: folder).status == 0)

        let list = try tool.run(["list", "--no-places"], from: other)
        #expect(path(list.json?["library"] as? String) == path(folder.url.path))
        #expect(Set(items(list).keys) == ["a.png"])
    }

    @Test func ORGANIZE_27_1_refusesWhereThereIsNoLibrary() throws {
        let none = try tool.run(["list"])
        #expect(none.status == 2)
        #expect(none.errors.contains("photocase use"))
        #expect(isChinese(none.errors))

        let missing = try tool.run(["list", "--library", tool.home.url.path + "/不在"])
        #expect(missing.status == 2)
        #expect(missing.errors.contains("不在"))

        let kept = tool.home.url.appendingPathComponent("照片")
        for file in [settingsFile, tagListFile] { try tool.home.write("{}", to: "照片/" + file) }
        #expect(try tool.run(["use", kept.path]).status == 0)
        #expect(try tool.run(["list"]).status == 0)
        try FileManager.default.removeItem(at: kept)
        let gone = try tool.run(["list"])
        #expect(gone.status == 2)
        #expect(gone.errors.contains("照片"))
        // The tool does not make the folder that is missing.
        #expect(!FileManager.default.fileExists(atPath: kept.path))
    }

    /// Until a drive has brought `_photocase`, the folder of a library looks like any other. Begun anew, it would show every
    /// private photo.
    @Test(arguments: [[settingsFile], [tagListFile], [settingsFile, tagListFile]])
    func ORGANIZE_27_1_refusesAFolderWithoutTheLibrarysOwnFiles(missing: [String]) throws {
        try folder.image("a.png")
        let plan = try tool.plan([["path": "a.png", "folder": "旅行"]])
        #expect(try tool.run(["use", folder.url.path]).status == 0)
        for file in missing { try folder.remove(file) }
        let (contents, state) = (folder.contents, folder.state)
        /// Expects that the tool refuses, and says what the folder lacks.
        func expectRefused(_ result: Tool.Result, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(result.status == 2, sourceLocation: sourceLocation)
            #expect(result.output == "" && isChinese(result.errors), sourceLocation: sourceLocation)
            let files = missing.map { PhotoPath($0).filename }
            let names = [folder.url.lastPathComponent] + files + (missing.count == 2 ? ["photocase create"] : [])
            for name in names { #expect(result.errors.contains(name), "\(name)", sourceLocation: sourceLocation) }
            #expect(folder.contents == contents && folder.state == state, sourceLocation: sourceLocation)
        }

        expectRefused(try tool.run(["list"]))
        expectRefused(try tool.run(["list"], in: folder))
        expectRefused(try tool.run(["apply", plan], in: folder))
        let new = try Tool()
        expectRefused(try new.run(["use", folder.url.path]))
        // So there is no default library.
        #expect(try new.run(["list"]).errors.contains("photocase use"))
    }

    @Test func ORGANIZE_27_1_keepsNothingOfItsOwnInTheLibrary() throws {
        try folder.image("a.png", width: 800, height: 600)
        // What a refresh writes is not the tool's own.
        try tool.run(["refresh"], in: folder)
        let before = folder.contents

        let preview = items(try tool.run(["list"], in: folder))["a.png"]?["preview"] as? String
        #expect(folder.contents == before)
        let plan = try tool.plan([["path": "a.png", "folder": "旅行", "rating": 5]])
        #expect(try tool.run(["apply", plan], in: folder).status == 0)

        let id = try #require(tool.home.text(Tool.support + "/device-id"))
        #expect(UUID(uuidString: id)?.uuidString.lowercased() == id)
        let caches = try #require(path(tool.home.url.appendingPathComponent(Tool.caches).path))
        #expect(path(preview)?.hasPrefix(caches + "/") == true)
        let new = folder.contents.subtracting(before).filter { !$0.hasPrefix(cacheFolder) }
        let log = try #require(new.first { $0.hasSuffix(".jsonl") })
        #expect(log.hasPrefix("_photocase/logs/\(id)/"))
        #expect(
            new.subtracting(["_photocase/", "_photocase/logs/", "_photocase/logs/\(id)/", log])
                == ["旅行/", "旅行/a.png", "旅行/_photocase.json"])
        // Every run of the tool on this Mac is the same device.
        #expect(try tool.run(["refresh"], in: folder).status == 0)
        #expect(tool.home.text(Tool.support + "/device-id") == id)
    }

    // MARK: - Creating a library

    @Test func ORGANIZE_28_1_createsALibraryFromATemplate() throws {
        let comics = tool.home.url.appendingPathComponent("收藏")
        #expect(try tool.run(["create", comics.path, "--template", "插畫與漫畫"]).status == 0)
        try #require(FileManager.default.fileExists(atPath: comics.path))
        let created = try Library.open(comics)
        #expect(Set(created.tagList.tags) == IllustrationsAndComics.tags)
        #expect(created.rules == IllustrationsAndComics.rules)

        var library = try folder.library(as: nil)
        try library.save(rulesOfTheirOwn)
        try library.save(makeTagList(tags: ["地點|京都"]))
        try library.saveAsTemplate(named: "我的")
        let file = folder.url.appendingPathComponent(templatesFolder + "/我的.json").path
        let travel = try TestFolder()
        #expect(try tool.run(["create", travel.url.path, "--template", file]).status == 0)
        #expect(try travel.library().tagList.tags == ["地點|京都"])
        #expect(try travel.library().rules == rulesOfTheirOwn)

        #expect(try tool.run(["list"]).status == 2)

        let help = try tool.run(["--help"]).output
        for template in ["生活照片", "插畫與漫畫"] { #expect(help.contains(template), "\(template)") }
    }

    @Test func ORGANIZE_28_1_refusesWhatIsNoTemplateAndWhatIsALibrary() throws {
        try folder.write("[]", to: "不是.json")
        let noTemplate = folder.url.appendingPathComponent("不是.json").path
        let new = tool.home.url.appendingPathComponent("收藏")

        for template in ["沒有這個", noTemplate] {
            let result = try tool.run(["create", new.path, "--template", template])
            #expect(result.status == 2)
            #expect(result.errors.contains(template) && isChinese(result.errors))
            #expect(!FileManager.default.fileExists(atPath: new.path))
        }

        var library = try folder.library(as: nil)
        try library.save(rulesOfTheirOwn)
        let before = folder.state
        let existing = try tool.run(["create", folder.url.path, "--template", "生活照片"])
        #expect(existing.status == 2)
        #expect(isChinese(existing.errors))
        #expect(folder.state == before)
    }

    // MARK: - From the list to the undo

    @Test func ORGANIZE_29_2_listsOrganizesAndUndoes() throws {
        try folder.fixture("phone.mov", to: "phone.mov")
        try folder.image("聊天.png")
        try folder.setTags(["地點|東京", "活動|旅行"])
        try folder.setRules { $0.agentInstructions = "同一趟旅行放在一起。" }

        let list = try tool.run(["list", "--no-places"], in: folder)
        #expect(list.status == 0)
        let listed = try #require(list.json, "not one JSON object: \(list.text)")
        #expect(Set(listed.keys) == ["library", "rules", "tags", "items"])
        #expect(listed["tags"] as? [String] == ["地點|東京", "活動|旅行"])
        let rules = listed["rules"] as? [String: Any]
        #expect(rules?["renaming"] as? Bool == false)
        #expect(rules?["agentInstructions"] as? String == "同一趟旅行放在一起。")
        #expect(rules?["folderRule"] as? String == defaultRules.folderRule)
        #expect(
            Set(rules?.keys.map(\.self) ?? []) == [
                "folderRule", "screenshotsFolderRule", "renaming", "filenameRule", "agentInstructions",
                "restrictedTags",
            ])
        let items = items(list)
        #expect(Set(items.keys) == ["phone.mov", "聊天.png"])
        let video = try #require(items["phone.mov"])
        #expect(
            Set(video.keys) == [
                "path", "taken", "takenFrom", "coordinates", "camera", "record", "restricted", "downloaded", "preview",
            ])
        #expect(video["taken"] as? String == "2026-08-14T23:30:00")
        #expect(video["takenFrom"] as? String == "photo")
        #expect(video["camera"] as? String == "Apple iPhone 15 Pro")
        let coordinates = video["coordinates"] as? [String: Double]
        #expect(abs((coordinates?["latitude"] ?? 0) - 35.6586) < 0.0001)
        #expect(abs((coordinates?["longitude"] ?? 0) - 139.7454) < 0.0001)
        #expect(video["record"] is NSNull)
        #expect(video["restricted"] as? Bool == false && video["downloaded"] as? Bool == true)
        #expect((video["preview"] as? String).flatMap { Thumbnail(URL(fileURLWithPath: $0)) }?.isJPEG == true)
        #expect(items["聊天.png"]?["takenFrom"] as? String == "file")

        let plan = try tool.plan([["path": "phone.mov", "folder": "旅行", "title": "東京鐵塔"]])
        let before = folder.state
        let dry = try tool.run(["apply", plan, "--dry-run"], in: folder)
        #expect(dry.status == 0)
        #expect(dry.output.contains("旅行/phone.mov") && dry.output.contains("東京鐵塔"))
        #expect(folder.state == before)

        let apply = try tool.run(["apply", plan], in: folder)
        #expect(apply.status == 0)
        let id = try #require(apply.identifier, "\(apply.text)")
        #expect(folder.contents.contains("旅行/phone.mov"))
        #expect(apply.output.contains("photocase undo"))

        let show = try tool.run(["show", "旅行/phone.mov"], in: folder)
        #expect(show.status == 0)
        #expect(show.json?["path"] as? String == "旅行/phone.mov" && show.json?["restricted"] as? Bool == false)
        #expect(
            show.json?["record"] as? NSDictionary
                == ["tags": [String](), "title": "東京鐵塔", "description": "", "rating": 0, "source": ""])
        let history = try tool.run(["history"], in: folder)
        #expect(history.status == 0)
        #expect(history.identifier == id)

        let undo = try tool.run(["undo", id], in: folder)
        #expect(undo.status == 0)
        #expect(Set(folder.photoFiles.keys) == ["phone.mov", "聊天.png"])
        let after = try tool.run(["show", "phone.mov"], in: folder)
        #expect(after.status == 0)
        #expect(after.json?["record"] is NSNull)
    }

    @Test func ORGANIZE_29_2_listsWhatTheOptionsAskFor() throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        for path in ["a.png", "旅行/b.png", "旅行/c.png"] {
            try folder.image(path)
        }
        try folder.library().set("旅行/b.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        let travel = items(try tool.run(["list", "旅行"], in: folder))
        #expect(Set(travel.keys) == ["旅行/b.png", "旅行/c.png"])
        #expect(travel["旅行/b.png"]?["restricted"] as? Bool == true)
        #expect(travel["旅行/b.png"]?["preview"] == nil)
        #expect(travel["旅行/c.png"]?["preview"] is String)

        let untagged = items(try tool.run(["list", "--untagged", "--no-previews"], in: folder))
        #expect(Set(untagged.keys) == ["a.png", "旅行/c.png"])
        #expect(untagged.values.allSatisfy { $0["preview"] == nil && $0["noPreview"] is String })
        #expect(Set(items(try tool.run(["list", "旅行", "--untagged"], in: folder)).keys) == ["旅行/c.png"])
        let restricted = items(try tool.run(["list", "旅行/b.png", "--restricted"], in: folder))
        #expect(restricted["旅行/b.png"]?["preview"] is String)
    }

    @Test func ORGANIZE_29_2_saysNothingOfWhatARestrictedPhotoHolds() throws {
        try folder.setTags(["分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.png")
        let secret = RecordValues(
            tags: ["分級|限制級|血腥"], title: "秘密", description: "不要給人看", source: "https://example.com/secret")
        try folder.library().set("a.png", at: at("09:00")) { $0 = secret }
        let move = try tool.plan([["path": "a.png", "folder": "旅行"]])
        let entitle = try tool.plan([["path": "a.png", "title": "夜景"]])
        /// Runs the tool, and expects that it prints nothing that the record holds.
        func run(_ arguments: [String]) throws -> Tool.Result {
            let result = try tool.run(arguments, in: folder)
            for word in ["血腥", "秘密", "不要給人看", "example.com"] {
                #expect(!result.text.contains(word), "\(arguments): \(word)")
            }
            return result
        }

        let list = try run(["list"])
        #expect(list.status == 0)
        #expect(items(list)["a.png"] as NSDictionary? == ["path": "a.png", "restricted": true, "downloaded": true])
        let show = try run(["show", "a.png"])
        #expect(show.status == 0)
        #expect(show.json as NSDictionary? == ["path": "a.png", "restricted": true])
        let dry = try run(["apply", move, "--dry-run"])
        #expect(dry.status == 0 && dry.output.contains("旅行/a.png"))
        let apply = try run(["apply", move])
        #expect(apply.status == 0)
        #expect(Set(folder.photoFiles.keys) == ["旅行/a.png"])
        #expect(try run(["history"]).status == 0)
        #expect(try run(["undo", try #require(apply.identifier)]).status == 0)
        let refused = try run(["apply", entitle])
        #expect(refused.status == 2)
        #expect(refused.errors.contains("a.png") && refused.errors.contains("--restricted"))
        #expect(try folder.allValues() == ["a.png": secret])

        let all = try #require(
            items(try tool.run(["list", "--no-places", "--restricted"], in: folder))["a.png"])
        #expect(
            Set(all.keys) == ["path", "taken", "takenFrom", "record", "restricted", "downloaded", "preview"])
        #expect((all["record"] as? [String: Any])?["title"] as? String == "秘密")
        let shown = try tool.run(["show", "a.png", "--restricted"], in: folder)
        #expect((shown.json?["record"] as? [String: Any])?["tags"] as? [String] == ["分級|限制級|血腥"])
        #expect(try tool.run(["apply", entitle, "--dry-run", "--restricted"], in: folder).output.contains("夜景"))
        #expect(try tool.run(["apply", entitle, "--restricted"], in: folder).status == 0)
        #expect(try folder.library().values(of: "a.png")?.title == "夜景")
    }

    /// Only the tag file said that the photo is private. The last photo list knew it.
    @Test func ORGANIZE_29_2_saysOfAPhotoWhoseRecordIsLostThatItIsRestricted() throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        let size = try folder.image("a.png")
        let secret: [String: Any] = ["tags": ["分級|限制級"], "title": "秘密"]
        try folder.writeTagFile([written("a.png", size: size, changed: at("08:00"), secret)])
        #expect(try tool.run(["refresh"], in: folder).status == 0)
        try folder.remove("_photocase.json")

        for options in [[], ["--restricted"]] {
            let show = try tool.run(["show", "a.png"] + options, in: folder)
            #expect(show.status == 0)
            #expect(show.json as NSDictionary? == ["path": "a.png", "restricted": true])
        }
        let list = try tool.run(["list", "--no-places", "--restricted"], in: folder)
        #expect(
            items(list)["a.png"].map { Set($0.keys) } == [
                "path", "taken", "takenFrom", "restricted", "downloaded", "preview",
            ])
    }

    /// `show` finds the photo again as `list` does, and so knows what its record says.
    @Test func ORGANIZE_29_2_showsAPhotoThatWasMovedInFinder() throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        let size = try folder.image("旅行/a.png")
        let secret: [String: Any] = ["tags": ["分級|限制級"], "title": "秘密"]
        try folder.writeTagFile(in: "旅行", [written("a.png", size: size, changed: at("08:00"), secret)])
        #expect(try tool.run(["refresh"], in: folder).status == 0)
        try folder.move("旅行/a.png", to: "京都/a.png")

        let show = try tool.run(["show", "京都/a.png"], in: folder)

        #expect(show.status == 0)
        #expect(show.json as NSDictionary? == ["path": "京都/a.png", "restricted": true])
    }

    @Test func ORGANIZE_29_2_listsAPartOfManyPhotos() throws {
        for name in ["a.png", "c.png"] { try folder.image(name) }
        try folder.photo("b.png", bytes: 1200)

        let first = try tool.run(["list", "--limit", "2"], in: folder)
        #expect(first.status == 0)
        #expect(Set(items(first).keys) == ["a.png", "b.png"])
        #expect((items(first)["b.png"]?["noPreview"] as? String).map(isChinese) == true)
        #expect(first.json?["more"] as? Int == 1)

        let plan = try tool.plan(["a.png", "b.png"].map { ["path": $0, "folder": "旅行"] })
        #expect(try tool.run(["apply", plan], in: folder).status == 0)
        let second = try tool.run(["list", "--limit", "2"], in: folder)
        #expect(Set(items(second).keys) == ["c.png"])
        #expect(second.json?["more"] as? Int == 0)
    }

    // MARK: - What is left, and what is refused

    @Test(arguments: ["list", "refresh"])
    func ORGANIZE_29_2_saysThatADriveListsNoPhotoAnyMore(command: String) throws {
        try folder.image("a.png")
        #expect(try tool.run(["refresh"], in: folder).status == 0)
        try folder.remove("a.png")

        let result = try tool.run([command], in: folder)

        #expect(result.status == 2)
        #expect(result.output == "")
        #expect(isChinese(result.errors) && result.errors.contains("照片"))
    }

    @Test func ORGANIZE_29_2_namesATagFileThatARefreshCannotRead() throws {
        try folder.image("壞/a.png")
        try folder.write("not json", to: "壞/_photocase.json")

        let result = try tool.run(["refresh"], in: folder)

        #expect(result.status == 1)
        #expect(result.text.contains("壞/_photocase.json"))
    }

    @Test func ORGANIZE_29_2_endsWithOneWhereItLeftAPhoto() throws {
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        try folder.setLocked("b.jpg", true)
        defer { try? folder.setLocked("b.jpg", false) }

        let plan = try tool.plan([["path": "a.jpg", "folder": "旅行"], ["path": "b.jpg", "folder": "旅行"]])
        let result = try tool.run(["apply", plan], in: folder)

        #expect(result.status == 1)
        #expect(result.text.contains("b.jpg") && isChinese(result.text))
        #expect(result.identifier == (try folder.library().loggedChanges().last { $0.undoes == nil }?.id))
        #expect(result.identifier != nil)
        #expect(Set(folder.photoFiles.keys) == ["旅行/a.jpg", "b.jpg"])

        // The same plan does not fit any more: what is left needs one of its own.
        let again = try tool.run(["apply", plan], in: folder)
        #expect(again.status == 2 && again.errors.contains("a.jpg"))
        try folder.setLocked("b.jpg", false)
        let rest = try tool.plan([["path": "b.jpg", "folder": "旅行"]])
        #expect(try tool.run(["apply", rest], in: folder).status == 0)
        #expect(Set(folder.photoFiles.keys) == ["旅行/a.jpg", "旅行/b.jpg"])
    }

    @Test func ORGANIZE_29_2_endsWithOneWhereAnUndoLeftAPhoto() throws {
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        let plan = try tool.plan([
            ["path": "a.jpg", "folder": "旅行", "rating": 5], ["path": "b.jpg", "folder": "旅行"],
        ])
        let run = try #require(try tool.run(["apply", plan], in: folder).identifier)
        try folder.library().set("旅行/a.jpg", at: Date()) { $0.title = "夜景" }

        let undo = try tool.run(["undo", run], in: folder)

        #expect(undo.status == 1)
        #expect(undo.text.contains("旅行/a.jpg") && isChinese(undo.text))
        #expect(Set(folder.photoFiles.keys) == ["旅行/a.jpg", "b.jpg"])
    }

    /// The library goes away once the photo is in its new folder. The tool cannot write the tag file there before that, since
    /// the test holds it.
    @Test(arguments: [false, true]) func ORGANIZE_29_2_saysHowToGoOnWhereItBrokeOff(isUndo: Bool) async throws {
        try folder.photo("匯入/a.jpg", bytes: 1200)
        let plan = try tool.plan([["path": "匯入/a.jpg", "folder": "旅行", "rating": 5]])
        let run = isUndo ? try tool.run(["apply", plan], in: folder).identifier : nil
        let (tool, folder, command) = (tool, folder, isUndo ? ["undo", run ?? ""] : ["apply", plan])
        let (target, away) = (isUndo ? "匯入" : "旅行", folder.url.appendingPathExtension("away"))
        let ended = Mutex<Result<Tool.Result, any Error>?>(nil)

        NSFileCoordinator().coordinate(
            writingItemAt: folder.url.appendingPathComponent(target + "/_photocase.json"), options: .forMerging,
            error: nil
        ) { _ in
            Thread.detachNewThread {
                let result = Result { try tool.run(command, in: folder) }
                ended.withLock { $0 = result }
            }
            let photo = folder.url.appendingPathComponent(target + "/a.jpg").path
            while !FileManager.default.fileExists(atPath: photo), ended.withLock({ $0 == nil }) { usleep(2000) }
            #expect(throws: Never.self) { try FileManager.default.moveItem(at: folder.url, to: away) }
        }
        while ended.withLock({ $0 == nil }) { try await Task.sleep(for: .milliseconds(5)) }
        try FileManager.default.moveItem(at: away, to: folder.url)

        let end = ended.withLock { $0 }
        let result = try #require(end).get()
        let identifier = try #require(run ?? result.identifier)
        #expect(result.status == 1 && isChinese(result.errors))
        #expect(result.errors.contains("undo \(identifier)"))
        #expect(try tool.run(["undo", identifier], in: folder).status == 0)
        #expect(Set(folder.photoFiles.keys) == ["匯入/a.jpg"])
        #expect(try folder.library().values(of: "匯入/a.jpg")?.rating ?? 0 == 0)
    }

    @Test func ORGANIZE_29_2_endsWithTwoWhereItRefusesAPlan() throws {
        try folder.setTags(["地點|京都"])
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        let before = folder.state

        let mistakes = try tool.run(
            [
                "apply",
                try tool.plan([
                    ["path": "a.jpg", "rating": 7, "folder": "_photocase"], ["path": "b.jpg", "tags": ["地點|大阪"]],
                ]),
            ], in: folder)
        #expect(mistakes.status == 2)
        #expect(isChinese(mistakes.errors))
        for name in ["a.jpg", "rating", "7", "folder", "_photocase", "b.jpg", "tags", "地點|大阪"] {
            #expect(mistakes.errors.contains(name), "\(name)")
        }

        let missing = try tool.run(["apply", "沒有.json"], in: folder)
        #expect(missing.status == 2)
        #expect(missing.errors.contains("沒有.json") && isChinese(missing.errors))
        #expect(folder.state == before)

        let newTag = try tool.plan([["path": "b.jpg", "tags": ["地點|大阪"]]])
        #expect(try tool.run(["apply", newTag], in: folder).status == 2)
        let dry = try tool.run(["apply", newTag, "--dry-run"], in: folder)
        #expect(dry.status == 0)
        let line = dry.output.split(separator: "\n").first { $0.contains("地點|大阪") && $0.contains("新") }
        #expect(line != nil, "\(dry.output)")
        #expect(folder.state == before)
    }

    @Test func ORGANIZE_29_2_undoesAChangeOfTheApp() throws {
        try folder.photo("a.jpg", bytes: 1200)
        let change = try #require(try folder.library(as: iPhone).set("a.jpg", at: at("09:00")) { $0.rating = 5 })

        let history = try tool.run(["history"], in: folder)
        #expect(history.status == 0)
        #expect(history.output.contains(change.id) && history.output.contains("iPhone"))

        #expect(try tool.run(["undo", change.id], in: folder).status == 0)
        #expect(try folder.library().values(of: "a.jpg") == RecordValues())
        #expect(try tool.run(["undo", change.id], in: folder).status == 1)
        let unknown = try tool.run(["undo", "cccccccc-0000-4000-8000-000000000001"], in: folder)
        #expect(unknown.status == 2)
        #expect(unknown.errors.contains("cccccccc-0000-4000-8000-000000000001") && isChinese(unknown.errors))
    }

    /// `history` does not say which change made a photo private.
    @Test func ORGANIZE_29_2_opensNoPhotoByAnUndoUnlessAsked() throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.png", bytes: 1200)
        let change = try #require(
            try folder.library(as: iPhone).set("a.png", at: at("09:00")) { $0.tags = ["分級|限制級"] })
        let before = folder.state

        let refused = try tool.run(["undo", change.id], in: folder)

        #expect(refused.status == 2)
        #expect(refused.errors.contains("a.png") && refused.errors.contains("--restricted"))
        #expect(isChinese(refused.errors))
        #expect(folder.state == before)

        #expect(try tool.run(["undo", change.id, "--restricted"], in: folder).status == 0)
        #expect(try folder.library().values(of: "a.png") == RecordValues())
    }

    @Test func ORGANIZE_29_2_listsTheLastTwentyChanges() throws {
        try folder.photo("a.jpg", bytes: 1200)
        var ids: [String] = []
        for minute in 10...31 {
            let library = try folder.library(as: minute % 2 == 0 ? macBook : iPhone)
            let change = try library.set("a.jpg", at: at("09:\(minute)")) { $0.title = "\(minute)" }
            ids.append(try #require(change).id)
        }

        let history = try tool.run(["history"], in: folder)

        #expect(history.status == 0)
        let printed = history.output.matches(of: /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/).map {
            String($0.output.0)
        }
        #expect(printed == ids.suffix(20).reversed())
    }

    @Test(arguments: [
        (["organise"], "organise"), (["list", "--all"], "--all"), (["apply"], "apply"),
        (["list", "--limit", "0"], "--limit"), (["list", "--limit", "-1"], "--limit"),
        (["list", "--limit", "many"], "--limit"), (["list", "--limit"], "--limit"),
    ])
    func ORGANIZE_29_2_namesWhatItDoesNotKnow(arguments: [String], name: String) throws {
        let result = try tool.run(arguments, in: folder)

        #expect(result.status == 2)
        #expect(result.output == "")
        #expect(result.errors.contains(name) && result.errors.contains("photocase --help"))
        #expect(isChinese(result.errors))
    }

    @Test func ORGANIZE_29_2_helpNamesEveryCommandAndOption() throws {
        let help = try tool.run(["--help"])

        #expect(help.status == 0)
        for name in [
            "create", "use", "list", "show", "apply", "undo", "history", "add-tags", "refresh", "videos", "convert",
            "--library", "--template", "--untagged", "--limit", "--no-previews", "--no-places", "--restricted",
            "--dry-run", "--reencode",
        ] {
            #expect(help.output.contains(name), "\(name)")
        }
        #expect(isChinese(help.output))
    }

    @Test func ORGANIZE_29_2_addsTagsAndChecksVideos() throws {
        try folder.setTags(["類型|Cosplay"])
        try folder.fixture("clip.mkv", to: "clip.mkv")

        let refused = try tool.run(["add-tags", "場景|海邊", "類型|cosplay"], in: folder)
        #expect(refused.status == 2)
        #expect(refused.errors.contains("類型|Cosplay") && isChinese(refused.errors))
        #expect(try folder.library().tagList.tags == ["類型|Cosplay"])
        #expect(try tool.run(["add-tags", "場景|海邊"], in: folder).status == 0)
        #expect(try folder.library().tagList.tags == ["類型|Cosplay", "場景|海邊"])

        #expect(try tool.run(["refresh"], in: folder).status == 0)
        #expect(try folder.library().photoList()?.paths == ["clip.mkv"])

        let videos = try tool.run(["videos"], in: folder)
        #expect(videos.status == 0)
        #expect(videos.output.contains("clip.mkv") && isChinese(videos.output))
        let convert = try tool.run(["convert", "clip.mkv"], in: folder)
        #expect(convert.status == 2)
        #expect(convert.errors.contains("brew install ffmpeg"))
        #expect(Set(folder.photoFiles.keys) == ["clip.mkv"])
    }
}
