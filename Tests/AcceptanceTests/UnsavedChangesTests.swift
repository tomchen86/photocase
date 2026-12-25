import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Changes of a photo that cannot be saved at once: nothing that a person did is lost without a word. One at a time,
/// since some keep a thread waiting.
@Suite(.serialized) @MainActor struct UnsavedChangesTests {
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

    /// Lets nothing be written into the folder of the tag file of `旅行`.
    private func setWritable(_ isWritable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: isWritable ? 0o755 : 0o555],
            ofItemAtPath: folder.url.appendingPathComponent("旅行").path)
    }

    // MARK: - Records that are not known

    @Test func EDITING_9_1_asksBeforeItBeginsANewRecord() async throws {
        let size = try folder.image("旅行/a.png")
        try folder.makeLibrary()
        try folder.writeTagFile(
            in: "旅行", [written("a.png", size: size, changed: at("09:00"), ["tags": ["海邊"]])])
        try await app.add(folder)
        try folder.remove("旅行/_photocase.json")
        await app.refresh()
        try app.view("旅行/a.png")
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

    // MARK: - A photo that is not downloaded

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
        app.model.perform(.back)
        app.downloads.arrive()

        #expect(try await app.wait { (try? recorded("b.jpg"))??.rating == 2 })
        #expect(try recorded("b.jpg")?.title == "稻妻的雷")
        await app.model.finishWork()
        #expect(app.model.notice == nil)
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

    @Test func EDITING_11_1_waitsForAnotherProgram() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(photos: ["a.png": ["海邊"]])
        try await open("a.png")
        let held = await HeldFile(folder.url.appendingPathComponent("_photocase.json"))
        let log = ScreenLog(app.model)

        app.model.rate(4)
        type("清水寺", in: .title)
        app.model.endTyping()

        #expect(try app.details()[.rating]?.text == "4")
        #expect(try app.details()[.title]?.text == "清水寺")
        try await Task.sleep(for: .milliseconds(500))
        held.letGo()
        #expect(
            try await app.wait {
                (try? recorded("a.png")) == RecordValues(tags: ["海邊"], title: "清水寺", rating: 4)
            })
        await app.model.finishWork()
        #expect(log.screens.allSatisfy { $0.notice == nil })
    }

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

    @Test(arguments: [true, false])
    func EDITING_11_1_savesEveryChangeThatIsKept(byARefresh: Bool) async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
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
        if byARefresh { app.model.perform(.refresh) } else { app.model.tryAgain() }
        #expect(try await app.wait { app.model.notice == nil })
        await app.model.finishWork()
        #expect(try recorded("旅行/a.png")?.rating == 1)
        #expect(try recorded("旅行/b.png")?.rating == 2)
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

    // MARK: - Quitting

    @Test func EDITING_12_1_savesBeforeItQuits() async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        try await open("a.png")
        type("清水寺", in: .title)

        app.model.quit()

        #expect(try await app.wait { app.model.quits })
        #expect(app.model.question == nil)
        #expect(try recorded("a.png")?.title == "清水寺")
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
        #expect(app.model.quits == agrees)
        #expect(app.model.question == nil)
        #expect(app.viewed == "旅行/a.png")
    }
}
