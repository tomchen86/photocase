import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// A photo that is hidden for the raw, the video, or another file beside it: which one, and how a person ends that.
@Suite @MainActor struct RestrictedFilesTests {
    let app: TestApp
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"
    let place: TagPath = "地點|京都"

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    /// Opens a library with `旅行/a.jpg`, which only the file beside it hides, `b.jpg` with a raw that is not private, and
    /// `c.jpg`, which is private itself, and so is its raw.
    private func openLibrary(beside file: String = "a.CR2") async throws {
        try folder.image("旅行/a.jpg")
        try folder.photo("旅行/" + file, bytes: 2100)
        try folder.image("b.jpg")
        try folder.photo("b.CR2", bytes: 2200)
        try folder.image("c.jpg")
        try folder.photo("c.CR2", bytes: 2300)
        try folder.makeLibrary(
            tags: [restricted, place], restricted: [restricted],
            photos: [
                PhotoPath("旅行/" + file): [place, restricted], "b.CR2": [place], "c.jpg": [restricted],
                "c.CR2": [restricted],
            ])
        try await app.add(folder)
        #expect(Set(app.photos) == ["旅行/a.jpg", "b.jpg", "c.jpg"])
    }

    /// Opens a photo with its details, and gives what these say of a file beside it.
    private func open(_ photo: PhotoPath) throws -> RestrictedLook? {
        try app.view(photo)
        _ = try app.details()
        return app.model.viewer?.restrictedFile
    }

    /// Every line of every log.
    private var logged: [[String: Any]] {
        folder.files(under: "_photocase/logs").values.flatMap { data in
            String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap {
                (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any]
            }
        }
    }

    // MARK: - Which file it is

    @Test(arguments: ["a.CR2", "a.mov", "a.AAE"])
    func VIEWER_28_1_namesTheFileThatHidesThePhoto(file: String) async throws {
        try await openLibrary(beside: file)
        try app.view("旅行/a.jpg")
        #expect(app.model.viewer?.restrictedFile == nil)

        _ = try app.details()
        let told = try #require(app.model.viewer?.restrictedFile)
        #expect(told.text.contains("「\(file)」") && told.text.contains("「分級 › 限制級」"))
        #expect(told.button == "拿掉「\(file)」的這個標籤")
        #expect(app.model.viewer?.restrictedLook == nil)
        for other: PhotoPath in ["b.jpg", "c.jpg"] {
            app.model.jump(to: other)
            #expect(app.viewed == other.path && app.model.viewer?.details != nil)
            #expect(app.model.viewer?.restrictedFile == nil, "\(other)")
        }
        app.model.jump(to: "旅行/a.jpg")
        #expect(app.model.viewer?.restrictedFile == told)

        app.model.perform(.hideRestricted)
        #expect(!Screen(app.model).names(file) && !Screen(app.model).names("這個標籤"))
        await app.model.finishWork()

        #expect(app.viewed == "b.jpg" && app.model.viewer?.restrictedFile == nil)
        for isOpen in [true, false] {
            if !isOpen { app.model.perform(.back) }
            let screen = Screen(app.model)
            #expect(screen.photos == ["b.jpg"])
            #expect(!screen.names(file) && !screen.names("這個標籤"))
        }
    }

    /// The person takes the tag off two photos. The first raw also has it from another program, so that its photo would be hidden
    /// all the same. The other one has it only from its photo, and there is nothing to explain, also before that is saved.
    @Test func VIEWER_28_1_namesARawThatKeepsATagOfItsOwn() async throws {
        let closed = ["旅行", "_photocase/logs", "_photocase"]
        for (name, bytes) in [("a", 2100), ("b", 2200)] {
            try folder.image("旅行/\(name).jpg")
            try folder.photo("旅行/\(name).CR2", bytes: bytes)
        }
        try folder.makeLibrary(tags: [restricted], restricted: [restricted])
        try folder.writeTagFile(
            in: "旅行", [written("a.CR2", size: 2100, changed: at("08:00"), ["tags": [restricted.text]])])
        for photo: PhotoPath in ["旅行/a.jpg", "旅行/b.jpg"] {
            try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }
        }
        try await app.add(folder)
        #expect(try open("旅行/a.jpg") == nil)

        app.model.takeOff(restricted)
        // Nobody can tell yet whether the raw keeps it.
        #expect(app.model.viewer?.restrictedFile == nil)
        await app.model.finishWork()
        #expect(try folder.library(as: nil).values(of: "旅行/a.jpg")?.tags == [])
        #expect(app.model.viewer?.restrictedFile?.text.contains("「a.CR2」") == true)

        app.model.jump(to: "旅行/b.jpg")
        let log = ScreenLog(app.model)
        for folder in closed { try self.folder.setRights(0o555, of: folder) }
        defer { for folder in closed.reversed() { try? self.folder.setRights(0o755, of: folder) } }
        app.model.takeOff(restricted)
        await app.model.finishWork()
        #expect(Screen(app.model).names("還沒有存好") && app.model.viewer?.restrictedFile == nil)
        for folder in closed.reversed() { try self.folder.setRights(0o755, of: folder) }
        await app.refresh()
        #expect(app.viewed == "旅行/b.jpg" && app.model.viewer?.details != nil)
        #expect(log.screens.allSatisfy { $0.viewer?.restrictedFile == nil })
        for photo: PhotoPath in ["旅行/b.jpg", "旅行/b.CR2"] {
            #expect(try folder.library(as: nil).values(of: photo)?.tags == [], "\(photo)")
        }
    }

    // MARK: - The tag is taken off

    /// Nobody needs the raw itself for it, so it is not downloaded.
    @Test(arguments: [false, true])
    func VIEWER_29_1_takesTheTagOffTheFile(isInTheCloud: Bool) async throws {
        if isInTheCloud { app.drive.setNotDownloaded(["a.CR2"]) }
        try await openLibrary()
        #expect(try open("旅行/a.jpg") != nil)
        let before = logged.count

        app.model.takeTagOffTheFile()
        await app.model.finishWork()

        #expect(app.viewed == "旅行/a.jpg" && app.model.viewer?.details != nil)
        #expect(app.model.viewer?.restrictedFile == nil && app.model.viewer?.restrictedLook == nil)
        #expect(try folder.library(as: nil).values(of: "旅行/a.CR2") == RecordValues(tags: [place]))
        #expect(folder.writtenRecord("旅行/a.jpg") == nil)
        #expect(!app.downloads.asked.contains("a.CR2"))
        try #require(logged.count == before + 1)
        let change = try #require(logged.max { textValue($0, "time") < textValue($1, "time") })
        let entries = try #require(change["records"] as? [[String: Any]])
        #expect(entries.map { [textValue($0, "folder"), textValue($0, "filename")] } == [["旅行", "a.CR2"]])

        // No update gives it back.
        for _ in 1...2 { await app.refresh() }
        await app.perform(.hideRestricted)
        app.model.perform(.back)
        #expect(Set(app.photos) == ["旅行/a.jpg", "b.jpg"])
        await app.restart()
        #expect(Set(app.photos) == ["旅行/a.jpg", "b.jpg"])

        var library = try folder.library()
        #expect(try library.undo(textValue(change, "id")).left == [])
        await app.refresh()
        #expect(app.photos == ["b.jpg"])
        #expect(Set(try folder.library(as: nil).values(of: "旅行/a.CR2")?.tags ?? []) == [place, restricted])
    }

    @Test func VIEWER_29_1_goesOnToWhatElseHidesThePhoto() async throws {
        let own: TagPath = "私人"
        try folder.image("a.jpg")
        try folder.photo("a.CR2", bytes: 2100)
        try folder.photo("a.mov", bytes: 3100)
        try folder.copy("a.CR2", to: "秘密/x.CR2")
        try folder.makeLibrary(
            tags: [restricted, own], restricted: [restricted, own],
            photos: ["a.CR2": [restricted, own], "a.mov": [own], "秘密/x.CR2": [restricted]])
        try await app.add(folder)

        for (file, tag) in [("a.CR2", "分級 › 限制級"), ("a.CR2", "私人"), ("a.mov", "私人")] {
            let text = try #require(try open("a.jpg")?.text, "\(file) \(tag)")
            #expect(text.contains("「\(file)」") && text.contains("「\(tag)」"))
            #expect(app.model.viewer?.restrictedLook == nil)
            app.model.takeTagOffTheFile()
            await app.model.finishWork()
        }
        #expect(app.model.viewer?.restrictedFile == nil)
        #expect(app.model.viewer?.restrictedLook?.text.contains("「秘密/x.CR2」") == true)
        #expect(try folder.library(as: nil).values(of: "秘密/x.CR2")?.tags == [restricted])
        app.model.sayThatItIsNotRestricted()
        await app.model.finishWork()

        #expect(app.model.viewer?.restrictedFile == nil && app.model.viewer?.restrictedLook == nil)
        await app.perform(.hideRestricted)
        app.model.perform(.back)
        #expect(app.photos == ["a.jpg"])
    }

    @Test func VIEWER_29_1_savesItAfterTheNextRefresh() async throws {
        try await openLibrary()
        #expect(try open("旅行/a.jpg") != nil)
        // Not in the log either, which would bring the change back by itself.
        let closed = ["旅行", "_photocase/logs", "_photocase"]
        for folder in closed { try self.folder.setRights(0o555, of: folder) }
        defer { for folder in closed.reversed() { try? self.folder.setRights(0o755, of: folder) } }

        app.model.takeTagOffTheFile()
        await app.model.finishWork()
        #expect(Screen(app.model).names("還沒有存好"))
        await app.perform(.hideRestricted)
        // That the open photo went has the place of any other text, until the person goes on.
        for place: Place in [.untagged, .allPhotos] {
            #expect(!Screen(app.model).names("還沒有存好") && !app.photos.contains("旅行/a.jpg"))
            app.model.show(place)
        }
        #expect(app.model.notice == nil && app.photos == ["b.jpg"])
        await app.perform(.hideRestricted)
        #expect(Screen(app.model).names("還沒有存好"))

        for folder in closed.reversed() { try self.folder.setRights(0o755, of: folder) }
        await app.refresh()
        #expect(!Screen(app.model).names("還沒有存好"))
        #expect(try folder.library(as: nil).values(of: "旅行/a.CR2") == RecordValues(tags: [place]))
        await app.perform(.hideRestricted)
        app.model.perform(.back)
        #expect(Set(app.photos) == ["旅行/a.jpg", "b.jpg"])
    }
}
