import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Choosing a folder, and the list of libraries.
@Suite @MainActor struct AppLibrariesTests {
    // MARK: - A chosen folder

    @Test func BROWSE_1_4_asksBeforeAFolderBecomesALibrary() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        try folder.image("京都/b.png")
        try folder.write("筆記", to: "筆記.txt")
        let before = folder.allFiles
        app.model.start()
        await app.model.finishWork()
        #expect(app.model.main == .noLibrary)

        app.model.choose(folder.url)
        await app.model.finishWork()

        let question = try #require(app.model.question)
        let text = question.title + question.text
        #expect(text.contains("旅遊") && text.contains("_photocase"))
        // The tags of photos that carry some are written beside them.
        #expect(text.contains("_photocase.json"))
        #expect(!text.contains("可能是還沒同步完的照片庫") && !text.contains("範本"))
        #expect(!question.agree.isEmpty)
        #expect(folder.allFiles == before)
        #expect(app.libraries.isEmpty)

        app.model.answer(agree: true)
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(Set(app.photos) == ["a.png", "京都/b.png"])
        #expect(app.libraries == ["*旅遊"])
        #expect(folder.allFiles.filter { before.keys.contains($0.key) } == before)
    }

    @Test func BROWSE_1_4_beginsALibraryWithoutATemplate() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")

        try await app.add(folder)

        let library = try folder.library(as: nil)
        #expect(library.tagList.categories.isEmpty && library.tagList.tags.isEmpty)
        // A folder without settings has the default of each rule.
        #expect(library.rules == (try TestFolder().library(as: nil).rules))
        #expect(library.rules.folderRule == "{yyyy}/{yyyy}-{mm} {event}")
        #expect(app.model.sidebar.map(\.kind) == [.library])

        try await app.add(.addCategory, "地點")
        #expect(app.lines(.pins) == ["地點 0"])
    }

    @Test(arguments: ["_photocase/", "旅行/_photocase.json"])
    func BROWSE_1_4_saysThatALibraryMayNotHaveArrivedYet(file: String) async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("旅行/a.png")
        if file.hasSuffix("/") {
            try FileManager.default.createDirectory(
                at: folder.url.appendingPathComponent(file), withIntermediateDirectories: true)
        } else {
            try folder.write(#"{"records": []}"#, to: file)
        }
        let before = folder.contents

        app.model.choose(folder.url)
        await app.model.finishWork()

        #expect(app.model.question?.text.contains("可能是還沒同步完的照片庫") == true)
        #expect(folder.contents == before)
    }

    @Test func BROWSE_1_4_leavesTheFolderWhenThePersonDoesNotAgree() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        app.model.choose(folder.url)
        await app.model.finishWork()
        try #require(app.model.question != nil)

        app.model.answer(agree: false)
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(folder.contents == ["a.png"])
        #expect(app.model.main == .noLibrary)
        #expect(app.libraries.isEmpty)
    }

    @Test func BROWSE_1_4_saysThatNoLibraryCouldBeMade() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.url.path) }
        app.model.choose(folder.url)
        await app.model.finishWork()
        try #require(app.model.question != nil)

        app.model.answer(agree: true)
        await app.model.finishWork()

        #expect(app.model.notice?.text.contains("旅遊") == true)
        #expect(app.libraries.isEmpty)
        #expect(folder.contents == ["a.png"])
    }

    /// The core reads nothing in a package, also in one that the system does not know (RECORDS-44.1), and a Mac asks a
    /// person before a program looks into a library of Photos.
    @Test(arguments: ["相片圖庫.photoslibrary", "目錄 Previews.LRDATA"])
    func BROWSE_1_4_looksForNoTagFileInAPackage(package: String) async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        try folder.write(#"{"records": []}"#, to: package + "/originals/_photocase.json")

        app.model.choose(folder.url)
        await app.model.finishWork()

        let question = try #require(app.model.question)
        #expect(!question.text.contains("可能是還沒同步完的照片庫"))
    }

    @Test func BROWSE_1_4_opensALibraryWithoutAsking() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        let texts = [settingsFile: #"{"folderRule": "{yyyy}"}"#, tagListFile: #"{"tags": ["待整理"]}"#]
        for (file, text) in texts { try folder.write(text, to: file) }

        app.model.choose(folder.url)
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(app.photos == ["a.png"])
        for (file, text) in texts { #expect(folder.text(file) == text) }
    }

    @Test(arguments: [
        (settingsFile, #"{"folderRule": "{yyyy}"}"#, "tag-list.json"),
        (tagListFile, #"{"tags": ["待整理"]}"#, "settings.json"),
    ])
    func BROWSE_1_4_namesTheFileThatALibraryLacks(file: String, text: String, missing: String) async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        try folder.write(text, to: file)

        app.model.choose(folder.url)
        await app.model.finishWork()

        #expect(app.model.question == nil)
        #expect(app.photos.isEmpty)
        if case .unavailable(let reason) = app.model.main {
            #expect(reason.contains("旅遊") && reason.contains(missing))
        } else {
            Issue.record("the app shows \(app.model.main)")
        }

        app.model.openWithoutFile()
        await app.model.finishWork()
        #expect(app.photos == ["a.png"])
        #expect(folder.text(file) == text)
        #expect(!folder.has("_photocase/" + missing))
    }

    @Test func BROWSE_1_4_opensAFolderThatIsInTheListAlready() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        try first.makeLibrary()
        try second.makeLibrary()
        try await app.add(first)
        try await app.add(second)

        app.model.choose(first.url)
        await app.model.finishWork()

        #expect(app.libraries == ["*甲", "乙"])
    }

    // MARK: - The list

    @Test func BROWSE_2_1_switchesToTheLibraryThatIsPressed() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        try first.makeLibrary()
        try first.image("a.png")
        try second.makeLibrary()
        try second.image("旅行/b.png")
        try await app.add(first)
        try await app.add(second)
        #expect(app.libraries == ["*乙", "甲"])
        app.model.show(.folder("旅行"))

        try await app.open("甲")

        #expect(app.libraries == ["*甲", "乙"])
        #expect(app.model.places == [.allPhotos])
        #expect(app.photos == ["a.png"])
    }

    @Test func BROWSE_2_1_opensAtAllPhotosWhereBothLibrariesHaveTheFolder() async throws {
        let app = try TestApp()
        let folders = [try TestFolder(named: "甲"), try TestFolder(named: "乙")]
        try folders[0].image("旅行/a.png")
        try folders[1].image("旅行/b.png")
        for folder in folders {
            try folder.makeLibrary()
            try await app.add(folder)
        }
        app.model.show(.folder("旅行"))
        #expect(app.photos == ["旅行/b.png"])

        try await app.open("甲")

        #expect(app.model.places == [.allPhotos])
        #expect(app.photos == ["旅行/a.png"])
    }

    @Test func BROWSE_2_1_tellsTwoLibrariesOfOneNameApart() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "照片", in: "家裡")
        let second = try TestFolder(named: "照片", in: "備份")
        let third = try TestFolder(named: "旅遊", in: "家裡")
        for folder in [first, second, third] {
            try folder.makeLibrary()
            try await app.add(folder)
        }

        #expect(app.model.libraries.map(\.name) == ["旅遊", "照片", "照片"])
        #expect(app.model.libraries.map(\.detail) == [nil, "備份", "家裡"])
    }

    @Test func BROWSE_2_1_removesALibraryFromTheListAndNotItsFiles() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] {
            try folder.makeLibrary()
            try folder.image("a.png")
            try await app.add(folder)
        }
        let files = second.allFiles

        app.model.remove(try app.entry("乙").id)
        let question = try #require(app.model.question)
        #expect((question.title + question.text).contains("乙"))
        app.model.answer(agree: false)
        await app.model.finishWork()
        #expect(app.libraries == ["*乙", "甲"])

        app.model.remove(try app.entry("乙").id)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.libraries == ["*甲"])
        #expect(app.photos == ["a.png"])
        #expect(second.allFiles == files)

        app.model.remove(try app.entry("甲").id)
        app.model.answer(agree: true)
        await app.model.finishWork()
        #expect(app.libraries.isEmpty)
        #expect(app.model.main == .noLibrary)
        await app.restart()
        #expect(app.libraries.isEmpty)
    }

    @Test func BROWSE_2_1_opensTheNextLibraryThatIsThere() async throws {
        let app = try TestApp()
        let first = try TestFolder(named: "甲")
        let second = try TestFolder(named: "乙")
        for folder in [first, second] {
            try folder.makeLibrary()
            try folder.image("a.png")
            try await app.add(folder)
        }

        // One that is not open is removed: the open one stays as it is.
        app.model.show(.unfiled)
        app.model.remove(try app.entry("甲").id)
        app.model.answer(agree: true)
        await app.model.finishWork()

        #expect(app.libraries == ["*乙"])
        #expect(app.model.places == [.unfiled])
    }
}
