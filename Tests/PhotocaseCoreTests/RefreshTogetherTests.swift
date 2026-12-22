import Foundation
import Testing

@testable import PhotocaseCore

/// Refreshes of a library that somebody changes at the same time, or that another device refreshed.
@Suite final class RefreshTogetherTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let time = Date(timeIntervalSince1970: 1_770_000_000)

    init() throws { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }

    func file(_ path: String) -> URL { root.appendingPathComponent(path) }

    func put(_ fixture: String, at path: String, later seconds: Double = 0) throws {
        try FileManager.default.createDirectory(
            at: file(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: PhotocaseCoreTests.fixture(fixture)).write(to: file(path))
        try FileManager.default.setAttributes(
            [.modificationDate: time.addingTimeInterval(seconds)], ofItemAtPath: file(path).path)
    }

    /// Refreshes the library and gives its items by their paths. `meanwhile` runs once the folders are listed.
    @discardableResult
    func refresh(after done: Int = 0, _ meanwhile: @escaping @Sendable () -> Void = {}) async throws -> [String:
        PhotoItem]
    {
        var library = try Library.open(root)
        let report = try await library.refresh { if $0.done == done { meanwhile() } }
        return Dictionary(uniqueKeysWithValues: report.list.items.map { ($0.photo.path, $0) })
    }

    /// A photo with tags moves away, and one that carries nothing takes its place before it is read.
    @Test func doesNotTakeTheTagsOfOnePhotoForThoseOfAnother() async throws {
        try put("tagged.jpg", at: "a.jpg")
        try put("plain.jpg", at: "新/a.jpg", later: 60)
        try FileManager.default.createDirectory(at: file("舊"), withIntermediateDirectories: true)
        let moves = [(file("a.jpg"), file("舊/a.jpg")), (file("新/a.jpg"), file("a.jpg"))]
        try await refresh {
            for (from, to) in moves { try? FileManager.default.moveItem(at: from, to: to) }
        }
        #expect(try Library.open(root).record(of: "a.jpg") == nil)
        let items = try await refresh()
        #expect(items["a.jpg"]?.record == ItemRecord.none)
        let record = try #require(try Library.open(root).record(of: "舊/a.jpg"))
        #expect(!record.values.tags.isEmpty)
        #expect(record.size == items["舊/a.jpg"]?.size)
    }

    /// The app gives a tag once the refresh has listed the folders, and before it takes the photo's first record from the
    /// file. `other` has a record already in the second case, so that there is a tag file from the start.
    @Test(arguments: [false, true])
    func doesNotFailWhereAPhotoGetsATagBeforeItsFirstRecord(withATagFile: Bool) async throws {
        try put("tagged.jpg", at: "a.jpg")
        let app = try Library.open(root, as: Device(id: "app", name: "app"))
        if withATagFile {
            try put("plain.jpg", at: "other.jpg")
            try app.change(["other.jpg"]) { $1.rating = 3 }
        }
        let items = try await refresh {
            _ = try? app.change(["a.jpg"]) { $1.tags = ["地點|京都"] }
        }
        #expect(items["a.jpg"]?.record == .values(RecordValues(tags: ["地點|京都"])))
        #expect(try app.record(of: "a.jpg")?.values == RecordValues(tags: ["地點|京都"]))
        if withATagFile { #expect(items["other.jpg"]?.record == .values(RecordValues(rating: 3))) }
    }

    // MARK: - Restricted tags

    static let old: TagPath = "分級|限制級"

    /// A library with one photo that has the tag `old`, and the app that has it open.
    @discardableResult
    func library(restricting restricted: [TagPath]) throws -> Library {
        try put("plain.jpg", at: "a.jpg")
        var app = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "app"))
        var tagList = app.tagList
        _ = try tagList.addCategory("分級", in: nil)
        _ = try tagList.addTag("限制級", in: "分級")
        try app.save(tagList)
        var rules = app.rules
        rules.restrictedTags = restricted
        try app.save(rules)
        try app.change(["a.jpg"]) { $1.tags = [Self.old] }
        return app
    }

    /// Refreshes the library, and changes it with `meanwhile` once its one photo was read, when only the records and
    /// the rules are still to be read, or, after 0, once the logs and the tag files were read, and not yet the settings.
    /// Gives the tags of the photo and the library's restricted tags.
    func refreshed(after done: Int = 1, _ meanwhile: @escaping @Sendable () throws -> Void) async throws -> (
        tags: [TagPath], library: Library
    ) {
        var library = try Library.open(root)
        let report = try await library.refresh {
            guard $0.done == done else { return }
            do { try meanwhile() } catch { Issue.record(error) }
        }
        guard case .values(let values)? = report.list.items.first?.record else { return ([], library) }
        return (values.tags, library)
    }

    enum Change: CaseIterable { case renamed, movedOut }

    /// The rules that come with the list are not older than its records.
    @Test(arguments: Change.allCases)
    func hasTheRestrictedTagThatFollowedMeanwhile(_ change: Change) async throws {
        let app = try library(restricting: [Self.old])
        let (tags, library) = try await refreshed {
            var app = app
            var tagList = app.tagList
            switch change {
            case .renamed: _ = try tagList.rename(Self.old, to: "R18")
            case .movedOut: _ = try tagList.move(Self.old, to: nil)
            }
            try app.save(tagList)
        }
        #expect(tags == [change == .renamed ? "分級|R18" : "限制級"])
        #expect(library.rules.restrictedTags == [Self.old] + tags)
        #expect(library.rules == (try Library.open(root).rules))
        #expect(library.tagList.root == (try Library.open(root).tagList.root))
    }

    @Test func hasTheTagThatWasRestrictedMeanwhile() async throws {
        let app = try library(restricting: [])
        let (tags, library) = try await refreshed {
            var app = app
            var rules = app.rules
            rules.restrictedTags = [Self.old]
            try app.save(rules)
        }
        #expect(tags == [Self.old])
        #expect(library.rules.restrictedTags == [Self.old])
    }

    @Test func doesNotKeepATagRestrictedThatWasFreedMeanwhile() async throws {
        let app = try library(restricting: [Self.old])
        let (tags, library) = try await refreshed {
            var app = app
            var rules = app.rules
            rules.restrictedTags = []
            try app.save(rules)
        }
        #expect(tags == [Self.old])
        #expect(library.rules.restrictedTags.isEmpty)
    }

    /// The settings cannot be read after the app renamed the tag. Its log says so all the same.
    @Test func keepsTheRulesWhereTheSettingsCannotBeRead() async throws {
        var app = try library(restricting: [Self.old, "人物|家人"])
        var rules = app.rules
        rules.folderRule = "{yyyy}"
        try app.save(rules)
        let settings = file(Library.settingsFile)
        let (tags, library) = try await refreshed { [app] in
            var app = app
            var tagList = app.tagList
            _ = try tagList.rename(Self.old, to: "R18")
            try app.save(tagList)
            try Data("{".utf8).write(to: settings)
        }
        #expect(tags == ["分級|R18"])
        #expect(Set(library.rules.restrictedTags) == [Self.old, "人物|家人", "分級|R18"])
        #expect(library.rules.folderRule == "{yyyy}")
    }

    /// The drive takes the settings away, or puts older ones in their place, which are the only file that says that the
    /// tag is restricted: no device logged it.
    @Test(arguments: [nil, "{}"])
    func keepsARestrictedTagThatOnlyTheOpenLibraryHas(_ older: String?) async throws {
        try library(restricting: [])
        var library = try Library.open(root)
        var rules = library.rules
        rules.restrictedTags = [Self.old]
        try library.save(rules)
        let (settings, tagList) = (file(Library.settingsFile), file(Library.tagListFile))
        let (tags, refreshed) = try await refreshed {
            if let older {
                try Data(older.utf8).write(to: settings)
            } else {
                try FileManager.default.removeItem(at: settings)
                try FileManager.default.removeItem(at: tagList)
            }
        }
        #expect(tags == [Self.old])
        #expect(refreshed.rules.restrictedTags == [Self.old])
        #expect(refreshed.tagList.root == library.tagList.root)
    }

    /// A rename writes the log, the settings, and then the tag files. Here the refresh ends before the last of them.
    @Test func keepsTheOldNameRestrictedWhileARecordHasIt() async throws {
        let app = try library(restricting: [Self.old])
        let tagFile = file(TagFile.name)
        let (tags, library) = try await refreshed {
            var app = app
            let before = try Data(contentsOf: tagFile)
            var tagList = app.tagList
            _ = try tagList.rename(Self.old, to: "R18")
            try app.save(tagList)
            try before.write(to: tagFile)
        }
        #expect(tags == [Self.old])
        #expect(Set(library.rules.restrictedTags) == [Self.old, "分級|R18"])
    }

    /// The same in a library from a template, where only the settings say that the tag is restricted. The app writes the
    /// new ones before the refresh reads them, and after it read the logs.
    @Test func keepsTheOldNameRestrictedThatOnlyTheSettingsHad() async throws {
        try library(restricting: [])
        var library = try Library.open(root)
        var rules = library.rules
        rules.restrictedTags = [Self.old]
        try library.save(rules)
        let app = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "app"))
        let tagFile = file(TagFile.name)
        let (tags, refreshed) = try await refreshed(after: 0) {
            var app = app
            let before = try Data(contentsOf: tagFile)
            var tagList = app.tagList
            _ = try tagList.rename(Self.old, to: "R18")
            try app.save(tagList)
            try before.write(to: tagFile)
        }
        #expect(tags == [Self.old])
        #expect(Set(refreshed.rules.restrictedTags) == [Self.old, "分級|R18"])
    }

    /// A device that knows of no restriction renamed the tag. Its log and the tag file arrive once the photo was read.
    @Test func knowsTheOtherNameOfATagThatAnotherDeviceRenamedMeanwhile() async throws {
        let app = try library(restricting: [Self.old])
        let own = file("_photocase/logs/\(try #require(app.device).id)")
        let (settings, aside) = (file(Library.settingsFile), file("_photocase/aside"))
        let (tags, library) = try await refreshed { [root] in
            let held = try Data(contentsOf: settings)
            try Data("{}".utf8).write(to: settings)
            try FileManager.default.moveItem(at: own, to: aside)
            var phone = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
            var tagList = phone.tagList
            _ = try tagList.rename(Self.old, to: "R18")
            try phone.save(tagList)
            try held.write(to: settings)
            try FileManager.default.moveItem(at: aside, to: own)
        }
        #expect(tags == ["分級|R18"])
        #expect(library.rules.restrictedTags == [Self.old, "分級|R18"])
    }

    /// Another device renamed the tag, and a person took its old name off there. The log arrives while the refresh runs,
    /// with the settings or without them, and before the tag file.
    @Test(arguments: [false, true])
    func keepsTheOldNameThatAnotherDeviceTookOffWhileARecordHasIt(withTheSettings: Bool) async throws {
        try library(restricting: [Self.old])
        let (settings, tagFile) = (file(Library.settingsFile), file(TagFile.name))
        let (tags, library) = try await refreshed { [root] in
            let before = (settings: try Data(contentsOf: settings), tagFile: try Data(contentsOf: tagFile))
            var phone = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
            var tagList = phone.tagList
            _ = try tagList.rename(Self.old, to: "R18")
            try phone.save(tagList)
            var rules = phone.rules
            rules.restrictedTags = ["分級|R18"]
            try phone.save(rules)
            if !withTheSettings { try before.settings.write(to: settings) }
            try before.tagFile.write(to: tagFile)
        }
        #expect(tags == [Self.old])
        #expect(Set(library.rules.restrictedTags) == [Self.old, "分級|R18"])
        let (next, after) = try await refreshed {}
        #expect(next == ["分級|R18"])
        #expect(after.rules.restrictedTags == next)
    }

    /// A photo without its records could show what its restricted tags hide.
    @Test func keepsTheRecordsOfAFolderThatIsMovedAwayMeanwhile() async throws {
        try put("tagged.jpg", at: "舊/a.jpg")
        let (from, to) = (file("舊"), file("新"))
        let items = try await refresh(after: 1) { try? FileManager.default.moveItem(at: from, to: to) }
        guard case .values(let values)? = items["舊/a.jpg"]?.record else {
            Issue.record("\(String(describing: items["舊/a.jpg"]?.record))")
            return
        }
        #expect(!values.tags.isEmpty)
    }

    @Test func givesTheThumbnailToBothPlacesThatAPhotoWasMovedTo() async throws {
        try put("plain.jpg", at: "a.jpg")
        try await refresh()
        try put("plain.jpg", at: "甲/a.jpg")
        try put("plain.jpg", at: "乙/a.jpg")
        try FileManager.default.removeItem(at: file("a.jpg"))
        let library = try Library.open(root)
        let last = try #require(try library.storedPhotoList())
        let files = KnownFiles(
            try PhotoFolders(in: library).files, last: last, thumbnails: try Thumbnails(in: library))
        #expect(files["甲/a.jpg"]?.origin?.isShared == true)
        let items = try await refresh()
        #expect(items.count == 2)
        for item in items.values { #expect(library.thumbnail(of: item) != nil) }
    }

    /// The drive brings the list before the photo, whose size is the same.
    @Test func givesNoThumbnailOfAnOlderStateOfThePhoto() async throws {
        try put("plain.jpg", at: "a.jpg")
        let item = try #require(try await refresh()["a.jpg"])
        let library = try Library.open(root)
        #expect(library.thumbnail(of: item) != nil)
        var newer = item
        newer.state.stamp?.modified += 60
        #expect(library.thumbnail(of: newer) == nil)
        #expect(newer == item)
    }

    /// Another device does not play `a.m4v`, and took `a.mp4` without having it. Here it is, and it is damaged.
    @Test func looksFirstIntoTheVideoThatAnotherDeviceChose() async throws {
        try put("utc.mp4", at: "a.m4v")
        try Data("no video".utf8).write(to: file("a.mp4"))
        try await refresh()
        let library = try Library.open(root)
        var list = try #require(try library.storedPhotoList())
        list.folders[0].items = [.init(main: "a.mp4", others: ["a.m4v"])]
        let index = try #require(list.folders[0].files.firstIndex { $0.name == "a.mp4" })
        list.folders[0].files[index].known = nil
        try library.write(list)
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
    }
}
