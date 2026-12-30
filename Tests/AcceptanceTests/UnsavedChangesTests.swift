import Foundation
import Observation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Changes of a photo that cannot be saved at once: nothing that a person did is lost without a word.
@Suite @MainActor struct UnsavedChangesTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp(.mac)
        folder = try TestFolder(named: "旅遊")
    }

    private func open(_ photo: PhotoPath) async throws {
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        try app.view(photo)
        _ = try app.details()
    }

    private func type(_ text: String, in field: EditedText) {
        app.model.beginTyping(field)
        app.model.type(text)
    }

    private func recorded(_ photo: PhotoPath) throws -> RecordValues? {
        try folder.library(as: nil).values(of: photo)
    }

    /// Lets nothing be written into the folder of the tag file of `旅行`, or into another one.
    private func setWritable(_ isWritable: Bool, _ path: String = "旅行") throws {
        try folder.setWritable(path, isWritable)
    }

    // MARK: - Records that are not known

    /// Two photos in `旅行` had records of which only the tag file told, which is gone.
    private func openWithoutRecords(restricting restricted: [TagPath] = []) async throws {
        let sizes = try ["a.png", "b.png"].map { try ($0, folder.image("旅行/" + $0)) }
        try folder.makeLibrary(tags: restricted, restricted: restricted)
        try folder.writeTagFile(
            in: "旅行", sizes.map { written($0.0, size: $0.1, changed: at("09:00"), ["tags": ["海邊"]]) })
        try await app.add(folder)
        app.model.sort(by: .filename)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        try app.view("旅行/a.png")
    }

    @Test func EDITING_9_1_asksBeforeItBeginsANewRecord() async throws {
        try await openWithoutRecords()
        #expect(try app.details()[.rating]?.text.contains("現在讀不到") == true)
        #expect(app.model.viewer?.canChange == true)

        app.model.rate(3)
        await app.model.finishWork()
        #expect(app.model.question?.text.contains("a.png") == true)
        #expect(app.model.question?.text.contains("新的記錄") == true)
        #expect(folder.tagFiles.contains("旅行/_photocase.json") == false)

        app.model.answer(agree: false)
        await app.model.finishWork()
        #expect(app.model.question == nil)
        #expect(folder.tagFiles.contains("旅行/_photocase.json") == false)
        #expect(try app.details()[.rating]?.text.contains("現在讀不到") == true)

        app.model.rate(3)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(try recorded("旅行/a.png")?.rating == 3)
        app.model.perform(.rate4)
        #expect(app.model.question == nil)
        await app.model.finishWork()
        #expect(try recorded("旅行/a.png")?.rating == 4)

        app.model.perform(.next)
        app.model.perform(.rate3)
        await app.model.finishWork()
        #expect(app.model.question?.text.contains("b.png") == true)
        #expect(folder.writtenRecord("旅行/b.png") == nil)
    }

    @Test(arguments: [true, false])
    func EDITING_9_1_asksBeforeThePersonTypes(agrees: Bool) async throws {
        try await openWithoutRecords()
        _ = try app.details()

        app.model.beginTyping(.title)

        #expect(app.model.question?.text.contains("a.png") == true)
        #expect(app.model.viewer?.typing == nil)
        app.model.answer(agree: agrees)
        #expect(app.model.question == nil)
        #expect(app.model.viewer?.typing == (agrees ? .title : nil))
        app.model.type("清水寺")
        app.model.endTyping()
        await app.model.finishWork()
        #expect(app.model.question == nil)
        #expect(try recorded("旅行/a.png")?.title == (agrees ? "清水寺" : nil))
    }

    enum Leaving: CaseIterable { case closes, hides, opensAnotherLibrary }

    @Test(arguments: Leaving.allCases)
    func EDITING_9_1_takesTheQuestionAwayWithThePhoto(leaving: Leaving) async throws {
        let other = try TestFolder(named: "別的")
        try other.image("旅行/a.png")
        try other.makeLibrary()
        try await app.add(other)
        try await openWithoutRecords(restricting: ["分級|限制級"])
        _ = try app.details()
        app.model.beginTyping(.title)
        app.model.type("清水寺")
        #expect(app.model.question != nil)

        switch leaving {
        case .closes: app.model.perform(.back)
        case .hides: app.model.perform(.hideRestricted)
        case .opensAnotherLibrary: app.model.open(try app.entry("別的").id)
        }
        await app.model.finishWork()

        #expect(app.model.question == nil)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(try other.library(as: nil).values(of: "旅行/a.png") == nil)
        #expect(folder.writtenRecord("旅行/a.png") == nil)
    }

    @Test func EDITING_9_1_changesNothingWhereTheTagFileCannotBeRead() async throws {
        try folder.image("旅行/a.png")
        try folder.image("z.png")
        try folder.makeLibrary()
        let broken = #"{"records": ["#
        try folder.write(broken, to: "旅行/_photocase.json")
        try await open("旅行/a.png")
        #expect(app.model.viewer?.canChange == false)
        #expect(!app.model.state(of: .rate3).isEnabled)

        app.model.rate(3)
        app.model.add("海邊")
        type("清水寺", in: .title)
        app.model.endTyping()
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(folder.text("旅行/_photocase.json") == broken)
        #expect(try app.details()[.title]?.text.contains("現在讀不到") == true)
        app.model.perform(.next)
        #expect(app.model.viewer?.canChange == true)
    }

    enum Loss: CaseIterable { case removed, broken, removedWhileHiding }

    /// A new record would not have what the lost one says, and the photo would show without it.
    @Test(arguments: Loss.allCases)
    func EDITING_9_1_keepsATextWhoseRecordIsLost(loss: Loss) async throws {
        let size = try folder.image("旅行/a.png")
        try folder.image("z.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try folder.writeTagFile(
            in: "旅行", [written("a.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        let file = folder.tagFile(in: "旅行")
        let whole = try #require(folder.text(file))
        try await open("旅行/a.png")
        if loss == .removedWhileHiding { await app.perform(.hideRestricted) }
        type("清水寺", in: .title)
        #expect(app.model.viewer?.typing == .title)

        if loss == .broken { try folder.write(#"{"records": ["#, to: file) } else { try folder.remove(file) }
        let lost = folder.text(file)
        await app.refresh()
        if loss == .removedWhileHiding {
            #expect(app.viewed == "z.png")
        } else {
            #expect(try app.details()[.title]?.text == "清水寺")
            app.model.endTyping()
            #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        }
        await app.refresh()
        #expect(app.model.question == nil)
        #expect(folder.text(file) == lost)
        if loss == .removedWhileHiding {
            // The text about the photo that went stands before it. What is kept for the photo does not make it known.
            app.model.perform(.back)
            #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
            let screen = Screen(app.model)
            #expect(!["旅行", "a.png", "清水寺"].contains(where: screen.names))
        }

        try folder.write(whole, to: file)
        await app.refresh()
        #expect(try await app.wait { (try? recorded("旅行/a.png")) == RecordValues(tags: ["海邊"], title: "清水寺") })
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") != true })
    }

    /// Nobody was asked while the text was typed, and without an answer it could never be saved.
    @Test func EDITING_9_1_savesAKeptTextOnceThePersonAgrees() async throws {
        let size = try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try folder.writeTagFile(
            in: "旅行", [written("a.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        try await open("旅行/a.png")
        type("清水寺", in: .title)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        app.model.endTyping()
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })

        app.model.rate(3)

        #expect(app.model.question?.text.contains("新的記錄") == true)
        #expect(folder.text("旅行/_photocase.json") == nil)
        app.model.answer(agree: true)
        #expect(
            try await app.wait { (try? recorded("旅行/a.png")) == RecordValues(title: "清水寺", rating: 3) })
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") != true })
    }

    /// By the last list the record is not known, but the file is there again, as it was.
    @Test func EDITING_9_1_findsTheRecordWhenItTriesAgain() async throws {
        // It refreshes only when it is asked to.
        let app = try TestApp(.iPad)
        let size = try folder.image("a.png")
        try folder.makeLibrary()
        // No log has this record.
        try folder.writeTagFile([written("a.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        let whole = try #require(folder.text("_photocase.json"))
        try await app.add(folder)
        try app.view("a.png")
        try folder.write(#"{"records": ["#, to: "_photocase.json")
        app.model.rate(4)
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()

        try folder.write(whole, to: "_photocase.json")
        app.model.tryAgain()

        #expect(
            try await app.wait { (try? recorded("a.png")) == RecordValues(tags: ["海邊"], rating: 4) })
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") != true })
    }

    // MARK: - A photo that is not downloaded

    /// What it carries could restrict it, and is not taken over once there is a record.
    @Test func EDITING_10_1_beginsNoRecordForAPhotoThatCannotBeRead() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.setReadable("b.jpg", false)
        try folder.makeLibrary()
        try await open("b.jpg")

        app.model.rate(2)

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(folder.writtenRecord("b.jpg") == nil)
        try folder.setReadable("b.jpg", true)
        app.model.tryAgain()
        #expect(try await app.wait { folder.writtenRecord("b.jpg")?["rating"] as? Int == 2 })
        #expect(try recorded("b.jpg")?.title == "稻妻的雷")
        #expect(try await app.wait { app.model.notice == nil })
    }

    @Test func EDITING_10_1_savesOnlyOnceItIsKnownWhatThePhotoCarries() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary(tags: ["地點|京都"])
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })

        app.model.add("地點|京都")

        #expect(try app.details()[.tags]?.places.map(\.title) == ["京都"])
        app.clock.advance(by: .seconds(5))
        try await Task.sleep(for: .milliseconds(200))
        #expect(folder.writtenRecord("b.jpg") == nil)
        app.downloads.arrive()
        let tags: [TagPath] = ["角色|原神|雷電將軍", "海邊", "地點|京都"]
        #expect(try await app.wait { (try? recorded("b.jpg"))??.tags == tags })
        #expect(try recorded("b.jpg")?.rating == 4)
        #expect(try await app.wait { (try? app.details()[.tags]?.places.count) == 3 })
    }

    /// It carries a restricted tag. The rating that waits for the download does not make it a photo with a record.
    @Test func EDITING_10_1_drawsNoRatedPhotoThatNobodyHasRead() async throws {
        try folder.image("a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary(tags: ["海邊"], restricted: ["海邊"])
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        await app.perform(.hideRestricted)
        #expect(app.viewed == "b.jpg")
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        app.model.rate(2)
        let log = ScreenLog(app.model)

        app.downloads.arrive()

        #expect(try await app.wait { app.viewed == "a.png" })
        await app.model.finishWork()
        #expect(
            !(log.screens + [Screen(app.model)]).flatMap(\.drawings).contains {
                if case .picture(let file) = $0.kind { file.lastPathComponent == "b.jpg" } else { false }
            })
        #expect(try await app.wait { (try? recorded("b.jpg"))??.rating == 2 })
        #expect(try recorded("b.jpg")?.tags.contains("海邊") == true)
    }

    @Test func EDITING_10_1_goesOnWithTheDownloadAfterThePersonWentOn() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.image("c.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })

        app.model.perform(.rate2)
        app.model.perform(.next)
        #expect(app.viewed == "c.png")
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.downloads.underWay == ["b.jpg"])
        #expect(try await app.wait { app.model.activity?.text.contains("下載完才會存好") == true })
        #expect(app.model.activity?.text.contains("b.jpg") == true)
        app.model.perform(.rate5)
        #expect(try await app.wait { folder.writtenRecord("c.png")?["rating"] as? Int == 5 })
        #expect(folder.writtenRecord("b.jpg") == nil)
        app.model.perform(.back)
        app.downloads.arrive()

        #expect(try await app.wait { (try? recorded("b.jpg"))??.rating == 2 })
        #expect(try recorded("b.jpg")?.title == "稻妻的雷")
        await app.model.finishWork()
        #expect(app.model.notice == nil)
        #expect(app.model.activity == nil)
    }

    /// Another program downloaded it, and no refresh has read it since.
    @Test func EDITING_10_1_readsAPhotoThatIsThereFirst() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await app.add(folder)
        app.drive.bring("b.jpg")
        try app.view("b.jpg")

        app.model.rate(2)

        #expect(try await app.wait { folder.writtenRecord("b.jpg")?["rating"] as? Int == 2 })
        #expect(try recorded("b.jpg")?.title == "稻妻的雷")
    }

    @Test func EDITING_10_1_keepsTheChangeWhereThePhotoCannotBeFetched() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        app.model.rate(2)

        app.downloads.fail()

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(app.model.notice?.text.contains("連上網路") == true)
        #expect(folder.writtenRecord("b.jpg") == nil)
        app.model.tryAgain()
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        app.downloads.arrive()
        #expect(try await app.wait { (try? recorded("b.jpg"))??.rating == 2 })
        #expect(try recorded("b.jpg")?.title == "稻妻的雷")
        #expect(try await app.wait { app.model.notice == nil })
    }

    // MARK: - Files that cannot be written

    @Test func EDITING_11_1_keepsAChangeUntilTheTagFileCanBeFetched() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(photos: ["a.png": ["海邊"]])
        try await open("a.png")
        try folder.setReadable("_photocase.json", false)
        app.drive.setNotDownloaded(["/_photocase.json"])

        app.model.rate(4)
        app.model.perform(.next)

        #expect(try await app.wait { app.model.notice != nil })
        let text = try #require(app.model.notice?.text)
        #expect(["還沒有存好", "a.png", "連上網路"].allSatisfy(text.contains), "\(text)")
        #expect(app.model.notice?.offersToTryAgain == true)
        #expect(app.viewed == "b.png")
        app.model.perform(.back)
        #expect(app.model.notice?.text == text)
        try app.view("a.png")
        #expect(try app.details()[.rating]?.text == "4")

        try folder.setReadable("_photocase.json", true)
        app.drive.setNotDownloaded([])
        app.model.tryAgain()
        #expect(try await app.wait { app.model.notice == nil })
        #expect(try recorded("a.png") == RecordValues(tags: ["海邊"], rating: 4))
    }

    enum NextTry: CaseIterable { case refresh, asked, nextChange }

    @Test(arguments: NextTry.allCases)
    func EDITING_11_1_savesEveryChangeThatIsKept(by nextTry: NextTry) async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.image("z.png")
        try folder.makeLibrary()
        try await open("旅行/a.png")
        try setWritable(false)
        defer { try? setWritable(true) }

        app.model.perform(.rate1)
        app.model.perform(.next)
        app.model.perform(.rate2)
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(folder.writtenRecord("旅行/a.png") == nil)

        try setWritable(true)
        switch nextTry {
        case .refresh: app.model.perform(.refresh)
        case .asked: app.model.tryAgain()
        case .nextChange:
            app.model.perform(.next)
            app.model.perform(.rate3)
        }
        #expect(try await app.wait { app.model.notice == nil })
        await app.model.finishWork()
        // The log had them before.
        #expect(folder.writtenRecord("旅行/a.png")?["rating"] as? Int == 1)
        #expect(folder.writtenRecord("旅行/b.png")?["rating"] as? Int == 2)
    }

    @Test func EDITING_11_1_savesTheChangesOfALibraryThatWasLeft() async throws {
        let other = try TestFolder(named: "別的")
        try other.image("z.png")
        try other.makeLibrary()
        try await app.add(other)
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await open("旅行/a.png")
        try setWritable(false)
        defer { try? setWritable(true) }

        app.model.rate(4)
        app.model.open(try app.entry("別的").id)
        await app.model.finishWork()

        #expect(app.photos == ["z.png"])
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(app.model.notice?.text.contains("旅遊") == true)
        try await app.open("旅遊")
        try app.view("旅行/a.png")
        #expect(try app.details()[.rating]?.text == "4")
        try await app.open("別的")
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        try setWritable(true)
        app.model.tryAgain()
        #expect(try await app.wait { app.model.notice == nil })
        #expect(try recorded("旅行/a.png")?.rating == 4)
    }

    @Test func EDITING_11_1_givesBackTheTextOfAPhotoThatWent() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary()
        // It hears of nothing by itself.
        let app = try TestApp(.iPad)
        try await app.add(folder)
        try app.view("a.png")
        _ = try app.details()
        app.model.beginTyping(.title)
        app.model.type("清水寺")
        #expect(app.model.viewer?.typing == .title)
        try folder.remove("a.png")

        app.model.endTyping()
        await app.model.finishWork()

        let text = try #require(app.model.notice?.text)
        #expect(text.contains("a.png") && text.contains("清水寺"), "\(text)")
        #expect(folder.writtenRecord("a.png") == nil)
        await app.refresh()
        #expect(app.viewed == "b.png")
        #expect(app.model.notice?.text.contains("清水寺") == true)
        app.model.show(.untagged)
        #expect(app.model.notice == nil)
    }

    @Test func EDITING_11_1_waitsForNoPhotoThatWent() async throws {
        try folder.image("a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        app.model.rate(2)
        app.model.perform(.previous)
        #expect(try await app.wait { app.model.activity?.text.contains("下載完才會存好") == true })

        try folder.remove("b.jpg")
        await app.refresh()

        #expect(try await app.wait { app.model.activity == nil })
        #expect(try await app.wait { app.model.notice?.text.contains("b.jpg") == true })
        app.model.quit()
        #expect(try await app.wait(passing: .zero) { app.model.quits })
    }

    enum Return: CaseIterable { case isBack, isLocated, isWholeAgain }

    /// The library goes while a title is typed, and nobody left the field.
    @Test(arguments: Return.allCases)
    func EDITING_1_1_keepsATextWhoseLibraryGoes(library: Return) async throws {
        // It hears of nothing by itself.
        let app = try TestApp(.iPad)
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        if library == .isWholeAgain { await app.perform(.hideRestricted) }
        try app.view("a.png")
        _ = try app.details()
        app.model.beginTyping(.title)
        app.model.type("清水寺")

        var now = folder
        if library == .isWholeAgain {
            try folder.move("_photocase", to: "weg")
        } else {
            now = try TestFolder(moving: folder, to: "別處")
        }
        await app.refresh()
        #expect(app.viewed == nil)
        switch library {
        case .isWholeAgain: try folder.move("weg", to: "_photocase")
        case .isBack:
            try FileManager.default.moveItem(at: now.url, to: folder.url)
            now = folder
        case .isLocated: app.model.locate(try app.entry("旅遊").id, at: now.url)
        }
        await app.model.finishWork()
        await app.refresh()

        #expect(try await app.wait { now.writtenRecord("a.png")?["title"] as? String == "清水寺" })
    }

    /// The change waits for the photo, so it is nowhere but in the app.
    @Test func EDITING_11_1_showsNoPrivatePhotoAfterAnotherLibrary() async throws {
        let restricted: TagPath = "分級|限制級"
        let other = try TestFolder(named: "別的")
        try other.image("z.png")
        try other.makeLibrary()
        try await app.add(other)
        try folder.image("a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        await app.perform(.hideRestricted)
        #expect(try await app.wait { app.downloads.underWay == ["b.jpg"] })
        app.model.add(restricted)
        #expect(app.viewed == "a.png")
        try await app.open("別的")
        let log = ScreenLog(app.model)

        try await app.open("旅遊")

        #expect(app.photos == ["a.png"])
        #expect(!log.screens.contains { $0.names("b.jpg") })
        app.downloads.arrive()
        // The record has what the file carries first, and then the change.
        #expect(try await app.wait { (try? recorded("b.jpg"))??.tags.contains(restricted) == true })
    }

    @Test func EDITING_11_1_namesNoHiddenPhotoThatWent() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await open("旅行/a.png")
        await app.perform(.hideRestricted)
        try setWritable(false)
        defer { try? setWritable(true) }
        type("清水寺", in: .title)
        app.model.add(restricted)
        app.model.perform(.back)
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        let log = ScreenLog(app.model)
        try setWritable(true)
        try folder.remove("旅行/a.png")

        app.model.tryAgain()
        await app.model.finishWork()

        #expect(app.model.notice?.text.contains("還沒有存好") != true)
        #expect(!(log.screens + [Screen(app.model)]).contains { $0.names("a.png") || $0.names("清水寺") })
    }

    @Test func EDITING_5_1_keepsATagThatTheTagListCannotTake() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary(tags: ["地點|京都"])
        try await open("旅行/a.png")
        // The device has its log already.
        app.model.rate(1)
        await app.model.finishWork()
        try setWritable(false, "_photocase")
        defer { try? setWritable(true, "_photocase") }

        app.model.typeTag("奈良")
        app.model.addTypedTag(in: "地點")

        #expect(try app.details()[.tags]?.places.map(\.title) == ["奈良"])
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        try setWritable(true, "_photocase")
        app.model.tryAgain()
        #expect(try await app.wait { app.model.notice == nil })
        #expect(try folder.library(as: nil).tagList.tags.contains("地點|奈良"))
        #expect(try recorded("旅行/a.png")?.tags == ["地點|奈良"])
    }

    @Test func EDITING_11_1_namesNoHiddenPhoto() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try await open("旅行/a.png")
        await app.perform(.hideRestricted)
        #expect(app.viewed == "旅行/a.png")
        try setWritable(false)
        defer { try? setWritable(true) }

        app.model.add(restricted)
        #expect(app.viewed == "旅行/b.png")
        let log = ScreenLog(app.model)
        app.model.perform(.back)

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        await app.refresh()
        #expect(!app.photos.contains("旅行/a.png"))
        #expect(!log.screens.contains { $0.names("a.png") || $0.notice?.text.contains("a.png") == true })
        try setWritable(true)
        app.model.tryAgain()
        await app.refresh()
        #expect(try await app.wait { app.model.notice == nil })
        #expect(app.photos == ["旅行/b.png"])
        #expect(try recorded("旅行/a.png")?.tags == [restricted])
    }

    // MARK: - Leaving the field

    @Test(arguments: [true, false])
    func EDITING_1_1_leavesTheFieldWithTheDetails(isFullScreen: Bool) async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary()
        try await open("a.png")
        type("清水寺", in: .title)
        #expect(app.model.viewer?.typing == .title)

        if isFullScreen { app.model.setFullScreen(true) } else { app.model.perform(.details) }

        #expect(app.model.viewer?.typing == nil)
        await app.model.finishWork()
        #expect(try recorded("a.png")?.title == "清水寺")
        // The keys are for the photo again.
        app.model.perform(.next)
        #expect(app.viewed == "b.png")
    }

    // MARK: - Quitting

    /// As iOS ends an app that is not in front.
    @Test(arguments: [true, false])
    func EDITING_12_1_saysAfterTheNextStartWhatWasLost(agrees: Bool) async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.image("c.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("c.png")
        app.model.rate(5)
        await app.restart()
        #expect(app.model.notice == nil)
        try app.view("b.jpg")
        app.model.rate(2)
        if agrees {
            app.model.quit()
            #expect(try await app.wait { app.model.question != nil })
            app.model.answer(agree: true)
            #expect(try await app.wait(passing: .zero) { app.model.quits })
        }
        // Only what the core keeps of the library's own files names photos (BROWSE-3.10).
        #expect(app.own.files(holding: "b.jpg").allSatisfy { $0.hasPrefix("library-files/") })

        await app.restart()

        let text = app.model.notice?.text
        #expect(text?.contains("上次有 1 張照片的更改沒有存好") == (agrees ? nil : true))
        #expect(text?.contains("b.jpg") != true)
        app.model.show(.untagged)
        #expect(app.model.notice == nil)
        await app.restart()
        #expect(app.model.notice == nil)
    }

    /// The text of the last time does not stand before it.
    @Test func EDITING_12_1_saysFirstWhatIsNotSavedNow() async throws {
        try folder.image("旅行/a.png")
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        app.model.rate(2)
        await app.restart()
        try #require(app.model.notice?.text.contains("上次有 1 張") == true)

        try app.view("旅行/a.png")
        try setWritable(false)
        defer { try? setWritable(true) }
        app.model.rate(4)

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(app.model.notice?.offersToTryAgain == true)
    }

    /// Nothing runs any more once the app has quit, so its own file has the right number before.
    @Test(arguments: [true, false])
    func EDITING_12_1_hasCountedBeforeItQuits(agrees: Bool) async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.image("c.png")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open(agrees ? "b.jpg" : "c.png")
        app.model.rate(2)
        let (app, quitting) = (app, app.model)
        withObservationTracking {
            _ = quitting.quits
        } onChange: {
            MainActor.assumeIsolated { app.startAgain() }
        }

        quitting.quit()
        if agrees {
            #expect(try await app.wait { quitting.question != nil })
            quitting.answer(agree: true)
        }

        #expect(try await app.wait(passing: .zero) { app.model !== quitting })
        await app.model.finishWork()
        #expect(Set(app.photos) == ["b.jpg", "c.png"])
        #expect(app.model.notice == nil)
    }

    @Test func EDITING_12_1_savesBeforeItQuits() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await open("a.png")
        type("清水寺", in: .title)

        app.model.quit()

        #expect(try await app.wait(passing: .zero) { app.model.quits })
        #expect(app.model.question == nil)
        #expect(try recorded("a.png")?.title == "清水寺")
    }

    /// It can take long, or never end.
    @Test func EDITING_12_1_asksWhileThePhotoIsDownloaded() async throws {
        try folder.fixture("tagged.jpg", to: "b.jpg")
        try folder.makeLibrary()
        app.drive.setNotDownloaded(["b.jpg"])
        try await open("b.jpg")
        app.model.rate(2)

        app.model.quit()

        #expect(try await app.wait { app.model.question?.text.contains("1 張") == true })
        #expect(!app.model.quits)
    }

    @Test func EDITING_12_1_saysWhatIsLostWithALibrary() async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await open("旅行/a.png")
        app.model.remove(try app.entry("旅遊").id)
        #expect(app.model.question?.text.contains("還沒有存好") == false)
        app.model.answer(agree: false)
        try setWritable(false)
        defer { try? setWritable(true) }
        app.model.rate(4)
        #expect(try await app.wait { app.model.notice != nil })

        app.model.remove(try app.entry("旅遊").id)

        #expect(try await app.wait { app.model.question?.text.contains("還沒有存好") == true })
        #expect(app.model.question?.text.contains("1 張") == true)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.model.libraries == [])
        #expect(app.model.notice == nil)
    }

    @Test(arguments: [true, false])
    func EDITING_12_1_asksWhereAChangeCannotBeSaved(agrees: Bool) async throws {
        try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try await open("旅行/a.png")
        try setWritable(false)
        defer { try? setWritable(true) }
        app.model.rate(4)

        app.model.quit()

        #expect(try await app.wait { app.model.question != nil })
        #expect(app.model.question?.text.contains("1 張") == true)
        #expect(!app.model.quits)
        app.model.answer(agree: agrees)
        #expect(try await app.wait(seconds: agrees ? 30 : 0.5, passing: .zero) { app.model.quits } == agrees)
        #expect(app.model.question == nil)
        #expect(app.viewed == "旅行/a.png")
    }
}
