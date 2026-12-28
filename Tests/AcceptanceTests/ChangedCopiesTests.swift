import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Copies of photos that were dragged onto another app, which has changed them since.
@Suite @MainActor struct ChangedCopiesTests {
    let folder: TestFolder

    init() throws { folder = try TestFolder(named: "旅遊") }

    static let stays = "改過的檔案還留著"

    /// Drops a photo on an app that takes only the address of a file, and gives the address that it gets.
    private func lend(_ photo: PhotoPath, by app: TestApp) throws -> URL {
        let dragged = app.model.photosToDrag(from: photo)
        let copies = app.model.lend(dragged)
        app.model.endDrag(dragged, wasDropped: true)
        return try #require(copies[photo])
    }

    /// Draws on a copy. The file is as long afterwards as it was.
    private func draw(on copy: URL) throws -> Data {
        var bytes = try Data(contentsOf: copy)
        bytes[bytes.count - 1] ^= 1
        try bytes.write(to: copy, options: .atomic)
        return bytes
    }

    private func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// How another app saves, and what became of the photo in the library.
    enum Saving: CaseIterable, Sendable { case inPlace, besideIt, photoIsGone }

    @Test(arguments: Saving.allCases)
    func SELECTION_14_1_keepsACopyThatWasChanged(saving: Saving) async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        let original = folder.data("a.png")
        let (copy, unchanged) = (try lend("a.png", by: app), try lend("b.png", by: app))
        var saved = copy
        if saving == .besideIt { saved = copy.deletingLastPathComponent().appendingPathComponent("a 2.png") }
        if saving == .besideIt { try FileManager.default.copyItem(at: copy, to: saved) }
        let drawn = try draw(on: saved)
        // As the system does to a file that a person opens.
        try #require(setxattr(unchanged.path, "com.apple.lastuseddate#PS", "1", 1, 0, 0) == 0)
        if saving == .photoIsGone { try FileManager.default.removeItem(at: folder.url.appendingPathComponent("a.png")) }

        await app.restart()

        #expect(try isThere(saved) && Data(contentsOf: saved) == drawn)
        #expect(!isThere(unchanged))
        if saving != .photoIsGone { #expect(folder.data("a.png") == original) }
        let notice = try #require(app.model.notice, "the app says nothing")
        #expect(notice.text.contains(Self.stays) && notice.text.contains("沒有存進照片庫"))
        #expect(notice.text.contains(saved.lastPathComponent) && !notice.text.contains("b.png"))
        #expect(notice.files.map(\.lastPathComponent) == [saved.lastPathComponent])
        #expect(try notice.files.first.map { try Data(contentsOf: $0) } == drawn)
    }

    @Test func SELECTION_14_1_saysSoUntilThePersonHasLooked() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        let first = try lend("a.png", by: app)
        _ = try draw(on: first)

        for _ in 1...2 {
            await app.restart()
            #expect(app.model.notice?.text.contains(Self.stays) == true)
            app.model.show(.unfiled)
            #expect(app.model.notice == nil)
        }
        await app.restart()
        try #require(app.model.notice != nil, "the app says nothing")
        app.model.endNoticeOfFiles()
        #expect(app.model.notice == nil)
        await app.restart()
        #expect(app.model.notice == nil && isThere(first))

        // Of another one it says so again.
        let second = try lend("b.png", by: app)
        _ = try draw(on: second)
        await app.restart()
        #expect(app.model.notice?.files.map(\.lastPathComponent) == ["b.png"])
        #expect(isThere(first) && isThere(second))
    }

    /// What the person does just now is told first, and a problem that stays does not take the button away.
    @Test func SELECTION_14_1_saysSoBetweenOtherTexts() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, tags: ["b": ["海邊"]])
        _ = try draw(on: try lend("a.png", by: app))
        try folder.image("旅行/c.png")
        try folder.write("not json", to: "旅行/_photocase.json")
        try folder.setReplaceable("_photocase.json", false)
        defer { try? folder.setReplaceable("_photocase.json", true) }

        await app.restart()
        #expect(app.model.notice?.text.contains(Self.stays) == true)
        try app.view("b.png")
        app.model.rate(4)
        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        try folder.setReplaceable("_photocase.json", true)
        app.model.tryAgain()
        await app.model.finishWork()
        #expect(app.model.notice?.text.contains(Self.stays) == true)

        app.model.endNoticeOfFiles()
        #expect(app.model.notice?.text.contains("旅行/_photocase.json") == true)
    }

    @Test func SELECTION_14_1_saysNothingOfACopyThatThePersonTookAway() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder)
        let (taken, left) = (try lend("a.png", by: app), try lend("b.png", by: app))
        _ = try draw(on: taken)
        let elsewhere = try TestFolder()
        try FileManager.default.moveItem(at: taken, to: elsewhere.url.appendingPathComponent("a.png"))
        for copy in [taken, left] {
            try Data([0]).write(to: copy.deletingLastPathComponent().appendingPathComponent(".DS_Store"))
        }

        await app.restart()

        #expect(app.model.notice == nil && !isThere(left) && elsewhere.data("a.png") != nil)
        // The same app does say it of one that is still there.
        _ = try draw(on: try lend("b.png", by: app))
        await app.restart()
        #expect(app.model.notice?.text.contains(Self.stays) == true)
    }

    @Test func SELECTION_14_1_namesSixOfMany() async throws {
        let names = (1...8).map { "p\($0)" }
        let app = try await TestApp.withPhotos(names.joined(separator: " "), in: folder)
        for name in names { _ = try draw(on: try lend(PhotoPath(name + ".png"), by: app)) }

        await app.restart()

        let notice = try #require(app.model.notice, "the app says nothing")
        #expect(names.filter { notice.text.contains($0 + ".png") }.count == 6)
        #expect(notice.text.contains("還有 2 個") && notice.files.count == 8)
    }

    @Test func SELECTION_14_1_namesNoCopyWhileRestrictedPhotosAreHidden() async throws {
        var texts: [String] = []
        for photo in ["a", "b"] {
            let folder = try TestFolder(named: "旅遊")
            let app = try await TestApp.withPhotos(
                "a b", in: folder, tags: ["b": ["分級|限制級"]], restricted: ["分級|限制級"])
            _ = try draw(on: try lend(PhotoPath(photo + ".png"), by: app))
            await app.perform(.hideRestricted)

            await app.restart()

            try #require(app.photos == ["a.png"])
            let hidden = try #require(app.model.notice, "the app says nothing")
            #expect(hidden.text.contains(Self.stays) && hidden.text.contains("隱藏私密照片"))
            #expect(!hidden.text.contains("png") && !hidden.text.contains(where: \.isNumber) && hidden.files.isEmpty)
            texts.append(hidden.text)

            await app.perform(.hideRestricted)
            #expect(app.model.notice?.text.contains(photo + ".png") == true)
            #expect(app.model.notice?.files.count == 1)
            app.model.perform(.hideRestricted)
            #expect(app.model.notice == hidden, "at once")
            await app.model.finishWork()
            #expect(app.model.notice == hidden)
        }
        #expect(Set(texts).count == 1)
    }
}
