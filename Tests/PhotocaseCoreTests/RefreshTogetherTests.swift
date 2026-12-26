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

    /// An update without a refresh, as at each start of the app: to open thousands of photos takes minutes on a share.
    @Test func opensNoPhotoInAnUpdateThatIsKnownToCarryNothing() async throws {
        try put("plain.jpg", at: "a.jpg")
        try await refresh()
        let longAgo = timeval(tv_sec: 1_000_000_000, tv_usec: 0)
        #expect(
            utimes(file("a.jpg").path, [longAgo, timeval(tv_sec: Int(time.timeIntervalSince1970), tv_usec: 0)]) == 0)

        var library = try Library.open(root)
        _ = try library.bringUpToDateWithList()

        var status = stat()
        #expect(stat(file("a.jpg").path, &status) == 0)
        #expect(status.st_atimespec.tv_sec == longAgo.tv_sec)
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

    /// Nor are they older than a record that waits, whose photo could be either of two files (RECORDS-25.4), also where no
    /// photo is left in the record's own folder.
    @Test(arguments: ["", "新/"])
    func hasTheTagThatFollowedMeanwhileInARecordThatWaits(folder: String) async throws {
        let app = try library(restricting: [Self.old])
        for photo in ["b.jpg", "c.jpg"] { try put("plain.jpg", at: folder + photo) }
        try FileManager.default.removeItem(at: file("a.jpg"))
        var library = try Library.open(root)
        let report = try await library.refresh {
            guard $0.done == 2 else { return }
            do {
                var app = app
                var tagList = app.tagList
                _ = try tagList.rename(Self.old, to: "R18")
                try app.save(tagList)
                var rules = app.rules
                rules.restrictedTags = ["分級|R18"]
                try app.save(rules)
            } catch { Issue.record(error) }
        }
        #expect(library.rules.restrictedTags == ["分級|R18"])
        #expect(report.upToDate.notMoved.map(\.tags) == [["分級|R18"]])
    }

    /// A photo has left a folder that lists nothing for now, and no log tells of it, so its record is not known. Where the
    /// folder's tag file is back before the refresh ends, it still tells of the photo at its old place: the photo then has
    /// its record, unless two files can be it.
    @Test(arguments: [false, true])
    func knowsTheRecordOfAPhotoThatLeftAFolderWhoseTagFileIsBackMeanwhile(isCopied: Bool) async throws {
        try library(restricting: [Self.old])
        try FileManager.default.createDirectory(at: file("旅行"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: file("a.jpg"), to: file("旅行/a.jpg"))
        #expect(try await refresh()["旅行/a.jpg"]?.record == .values(RecordValues(tags: [Self.old])))
        try FileManager.default.removeItem(at: file("_photocase/logs"))
        let (tagFile, aside) = (file("旅行/_photocase.json"), file("_photocase/aside"))
        try FileManager.default.moveItem(at: tagFile, to: aside)
        try FileManager.default.moveItem(at: file("旅行/a.jpg"), to: file("b.jpg"))
        if isCopied { try put("plain.jpg", at: "c.jpg") }

        let items = try await refresh(after: 1) { try? FileManager.default.moveItem(at: aside, to: tagFile) }
        #expect(FileManager.default.fileExists(atPath: tagFile.path))
        #expect(items.count == (isCopied ? 2 : 1))
        for item in items.values {
            #expect(item.record == (isCopied ? .unreadable : .values(RecordValues(tags: [Self.old]))))
        }
    }

    enum Bringing: CaseIterable { case newFolder, otherVersion, readableAgain }

    /// Only a tag file says that a photo is private, and none that the refresh read at its start: one in a folder that was
    /// not there yet, to which another device moved the photo, another version that the drive kept beside the one that it
    /// left alone, or one that could not be read then and lacks the photo, which carries the tag itself.
    @Test(arguments: Bringing.allCases)
    func hidesWhatOnlyATagFileHidesThatComesMeanwhile(_ bringing: Bringing) async throws {
        var library = try library(restricting: [Self.old])
        let logs = file("_photocase/logs")
        let (tagFile, aside) = (file(TagFile.name), file("_photocase/aside.json"))
        try FileManager.default.moveItem(at: tagFile, to: aside)
        let (new, drive) = (file("京都"), KeptVersions())
        switch bringing {
        case .newFolder: break
        case .otherVersion:
            try library.change(["a.jpg"]) { $1.rating = 3 }
        case .readableAgain:
            try put("tagged.jpg", at: "a.jpg")
            try Data("{".utf8).write(to: tagFile)
            var rules = library.rules
            rules.restrictedTags = ["海邊"]
            try library.save(rules)
        }
        try FileManager.default.removeItem(at: logs)
        library = try Library.open(root, as: nil, cloudDrive: drive)

        let report = try await library.refresh {
            guard $0.done == 1 else { return }
            do {
                switch bringing {
                case .newFolder:
                    try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
                    try FileManager.default.moveItem(at: aside, to: new.appendingPathComponent(TagFile.name))
                case .otherVersion:
                    drive.keep(
                        try Data(contentsOf: aside), of: tagFile.pathComponents.suffix(2).joined(separator: "/"))
                case .readableAgain: try Data(#"{"records": []}"#.utf8).write(to: tagFile)
                }
            } catch { Issue.record(error) }
        }
        let filter = PhotoFilter(hiddenTags: library.rules.restrictedTags)
        #expect(report.list.items.count == 1)
        #expect(!report.list.items.contains(where: filter.matches))
        #expect(report.list.items.first?.record != .unreadable)
    }

    /// The record of a private photo comes, by itself or in another version of its tag file, and two files can be the photo.
    /// The app hides both by what the report says of this record.
    @Test(arguments: [false, true])
    func reportsARecordThatComesMeanwhileAndWaits(inAnotherVersion: Bool) async throws {
        try library(restricting: [Self.old])
        let (tagFile, drive) = (file("京都/_photocase.json"), KeptVersions())
        let record = try Data(contentsOf: file(TagFile.name))
        for old in ["a.jpg", TagFile.name, "_photocase/logs"] { try FileManager.default.removeItem(at: file(old)) }
        for photo in ["b.jpg", "c.jpg"] { try put("plain.jpg", at: photo) }
        try FileManager.default.createDirectory(at: file("京都"), withIntermediateDirectories: true)
        try Data(#"{"records": []}"#.utf8).write(to: tagFile)
        var library = try Library.open(root, as: nil, cloudDrive: drive)

        let report = try await library.refresh {
            guard $0.done == 2 else { return }
            if inAnotherVersion { return drive.keep(record, of: "京都/_photocase.json") }
            do { try record.write(to: tagFile) } catch { Issue.record(error) }
        }
        #expect(report.upToDate.notMoved.map(\.record) == ["京都/a.jpg"])
        #expect(report.upToDate.notMoved.map(\.couldTake) == [["b.jpg", "c.jpg"]])
        #expect(report.upToDate.notMoved.map(\.tags) == [[Self.old]])
    }

    /// A private record waits for its photo, which two files can be, and nobody can read its tag file any more at the end. The
    /// app goes on hiding both by what the update said of this record.
    @Test func reportsARecordThatWaitsAlsoOnceItsTagFileCannotBeRead() async throws {
        var library = try library(restricting: [Self.old])
        try FileManager.default.removeItem(at: file("a.jpg"))
        for photo in ["京都/b.jpg", "京都/c.jpg"] { try put("plain.jpg", at: photo) }
        let tagFile = file(TagFile.name)

        let report = try await library.refresh {
            guard $0.done == 2 else { return }
            do { try Data("{".utf8).write(to: tagFile) } catch { Issue.record(error) }
        }
        #expect(report.upToDate.notMoved.map(\.record) == ["a.jpg"])
        #expect(report.upToDate.notMoved.map(\.couldTake) == [["京都/b.jpg", "京都/c.jpg"]])
    }

    /// The tag file of a folder changes at the end. An `.xmp` file in it that nobody can read still counts: it can carry a
    /// restricted tag.
    @Test func doesNotKnowTheRecordBesideAnXMPFileWhereTheTagFileChangesMeanwhile() async throws {
        let app = try library(restricting: [Self.old])
        for photo in ["旅行/b.jpg", "旅行/c.jpg"] { try put("plain.jpg", at: photo) }
        try Data("<x:xmpmeta/>".utf8).write(to: file("旅行/c.xmp"))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file("旅行/c.xmp").path)
        var library = try Library.open(root)

        let list = try await library.refresh {
            guard $0.done == $0.total else { return }
            do { try app.change(["旅行/b.jpg"]) { $1.rating = 3 } } catch { Issue.record(error) }
        }.list
        #expect(list.items.first { $0.photo == "旅行/b.jpg" }?.record == .values(RecordValues(rating: 3)))
        #expect(list.items.first { $0.photo == "旅行/c.jpg" }?.record == .unreadable)
    }

    /// The log of another device comes while the drive has an older log of this one, with fewer lines in all.
    @Test func seesALineThatComesWhileOthersGo() throws {
        let app = try library(restricting: [Self.old])
        let before = try DeviceLogs(in: app)
        try FileManager.default.removeItem(at: file("_photocase/logs"))
        let phone = Device(id: "11111111-1111-4111-8111-111111111111", name: "iPhone")
        let change = try Library.open(root, as: phone).change(["a.jpg"]) { $1.rating = 5 }
        let now = try before.current(in: app)
        #expect(now.lines.count < before.lines.count)
        #expect(now.since(before).lines.map(\.id) == [try #require(change).id])
    }

    /// The drive puts an older tag file back, which lacks the photo, and no log tells of its tag: only the refresh knows it.
    @Test func hasARecordThatIsGoneMeanwhile() async throws {
        try library(restricting: [Self.old])
        try FileManager.default.removeItem(at: file("_photocase/logs"))
        let tagFile = file(TagFile.name)
        #expect(try await refreshed { try Data(#"{"records": []}"#.utf8).write(to: tagFile) }.tags == [Self.old])
    }

    /// What is in a tag file now can be anything where a part of it is missing, also that a photo is private.
    @Test func doesNotKnowTheRecordsOfATagFileThatCannotBeReadMeanwhile() async throws {
        try library(restricting: [])
        let tagFile = file(TagFile.name)
        #expect(try await refresh(after: 1) { try? Data("{".utf8).write(to: tagFile) }["a.jpg"]?.record == .unreadable)
    }

    /// An update can leave what it worked out unwritten (RECORDS-43.2). Here a record was to follow its photo to the place of
    /// another one that is gone, and another program changes the tag file there.
    @Test func hasWhatAnUpdateLeftUnwrittenInATagFileThatChangesMeanwhile() throws {
        let app = try library(restricting: [Self.old])
        try put("tagged.jpg", at: "旅行/a.jpg", later: 60)
        try put("plain.jpg", at: "旅行/c.jpg", later: 120)
        try app.change(["旅行/a.jpg"]) { $1.rating = 3 }
        try FileManager.default.removeItem(at: file("旅行/a.jpg"))
        try FileManager.default.moveItem(at: file("a.jpg"), to: file("旅行/a.jpg"))
        var folders = try PhotoFolders(in: app)
        var records = UpToDateRecords(folders, try DeviceLogs(in: app).lines)
        folders.withhold(records.changesOfAll())
        #expect(folders.folders["旅行"]?.tags["a.jpg"]?.record.values.tags == [Self.old])

        try app.change(["旅行/c.jpg"]) { $1.rating = 3 }
        #expect(try folders.takeTagFilesNow(in: app))
        #expect(folders.folders["旅行"]?.tags["a.jpg"]?.record.values.tags == [Self.old])
        #expect(folders.folders["旅行"]?.tags["c.jpg"]?.record.values.rating == 3)
    }

    /// What an update writes itself is nothing that has come: the records are then not worked out once more.
    @Test func takesNothingForNewThatTheUpdateWrote() throws {
        let app = try library(restricting: [Self.old])
        try put("tagged.jpg", at: "旅行/b.jpg")
        try put("plain.jpg", at: "旅行/c.jpg", later: 60)
        try FileManager.default.moveItem(at: file("a.jpg"), to: file("旅行/a.jpg"))
        var library = try Library.open(root)
        var folders = try PhotoFolders(in: library)
        var files = KnownFiles(folders.files)
        _ = try library.bringUpToDate(logs: DeviceLogs(in: library), folders: folders, files: &files)
        #expect(folders.folders["旅行"]?.tags.names.sorted() == ["a.jpg", "b.jpg"])
        #expect(try !folders.takeTagFilesNow(in: library))
        try app.change(["旅行/c.jpg"]) { $1.rating = 3 }
        #expect(try folders.takeTagFilesNow(in: library))
        #expect(folders.folders["旅行"]?.tags.names.sorted() == ["a.jpg", "b.jpg", "c.jpg"])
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

    /// The drive puts older settings in the place of those that are the only file that says that the tag is restricted: no
    /// device logged it.
    @Test func keepsARestrictedTagThatOnlyTheOpenLibraryHas() async throws {
        try library(restricting: [])
        var library = try Library.open(root)
        var rules = library.rules
        rules.restrictedTags = [Self.old]
        try library.save(rules)
        let settings = file(Library.settingsFile)
        let (tags, refreshed) = try await refreshed { try Data("{}".utf8).write(to: settings) }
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
        #expect(tags == ["分級|R18"])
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
        #expect(tags == ["分級|R18"])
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

    /// Settings that restrict the old name of the tag come once the photo was read. No log says so, only that it was renamed.
    @Test func knowsTheOtherNameOfATagThatOnlyTheSettingsRestrictedMeanwhile() async throws {
        var app = try library(restricting: [])
        var tagList = app.tagList
        _ = try tagList.rename(Self.old, to: "R18")
        try app.save(tagList)
        let (tags, library) = try await refreshed { [root] in
            var other = try Library.open(root)
            var rules = other.rules
            rules.restrictedTags = [Self.old]
            try other.save(rules)
        }
        #expect(tags == ["分級|R18"])
        #expect(library.rules.restrictedTags == [Self.old, "分級|R18"])
    }

    enum Arrival: CaseIterable { case before, withTheLog, later }

    /// Two other devices renamed the tag, one after the other, the second with a clock that is behind. A person took
    /// its old names off there. The logs arrive while the refresh runs, before or after the library is brought up to
    /// date, and the tag file does not yet.
    @Test(arguments: [0, 1], Arrival.allCases)
    func keepsTheOldNameThatAnotherDeviceTookOffWhileARecordHasIt(after done: Int, settings: Arrival) async throws {
        try library(restricting: [Self.old])
        let (settingsFile, tagFile) = (file(Library.settingsFile), file(TagFile.name))
        let before = (settings: try Data(contentsOf: settingsFile), tags: try Data(contentsOf: tagFile))
        let renames: [(id: String, from: TagPath, to: String, clock: Double)] = [
            ("22222222-2222-4222-8222-222222222222", Self.old, "R18", 0),
            ("11111111-1111-4111-8111-111111111111", "分級|R18", "成人", -7200),
        ]
        try FileManager.default.createDirectory(at: file("_photocase/aside"), withIntermediateDirectories: true)
        let logs = renames.map { (file("_photocase/logs/\($0.id)"), aside: file("_photocase/aside/\($0.id)")) }
        for rename in renames {
            var other = try Library.open(root, as: Device(id: rename.id, name: "other"))
            var tagList = other.tagList
            _ = try tagList.rename(rename.from, to: rename.to)
            try other.save(tagList, at: Date().addingTimeInterval(rename.clock))
            guard rename.to == "成人" else { continue }
            var rules = other.rules
            rules.restrictedTags = ["分級|成人"]
            try other.save(rules, at: Date().addingTimeInterval(rename.clock))
        }

        let after = try Data(contentsOf: settingsFile)
        for (log, aside) in logs { try FileManager.default.moveItem(at: log, to: aside) }
        if settings != .before { try before.settings.write(to: settingsFile) }
        try before.tags.write(to: tagFile)
        let (tags, library) = try await refreshed(after: done) {
            if settings == .withTheLog { try after.write(to: settingsFile) }
            for (log, aside) in logs { try FileManager.default.moveItem(at: aside, to: log) }
        }
        #expect(tags == ["分級|成人"])
        #expect(Set(library.rules.restrictedTags) == [Self.old, "分級|成人"])
        let (next, last) = try await refreshed {}
        #expect(next == ["分級|成人"])
        #expect(last.rules.restrictedTags == next)
    }

    /// Both before the refresh, whose rule for the old name is only for what comes while it runs.
    @Test func doesNotRestrictAnOldNameThatAPersonTookOffAndGaveAPhotoAgain() async throws {
        var app = try library(restricting: [Self.old])
        var tagList = app.tagList
        _ = try tagList.rename(Self.old, to: "R18")
        try app.save(tagList)
        var rules = app.rules
        rules.restrictedTags = ["分級|R18"]
        try app.save(rules)
        try app.change(["a.jpg"]) { $1.tags = [Self.old] }
        let (tags, library) = try await refreshed {}
        #expect(tags == [Self.old])
        #expect(library.rules.restrictedTags == ["分級|R18"])
    }

    /// Keeps another version of the tag list, which an update joins before it comes to the settings.
    private struct WithoutSettings: CloudDrive {
        func isDownloaded(_ file: URL) -> Bool { file.lastPathComponent != "settings.json" }
        func otherVersions(of file: URL) throws -> [FileVersion] {
            guard file.lastPathComponent == "tag-list.json" else { return [] }
            return [FileVersion(id: "1", contents: Data(#"{"tags": ["乙"]}"#.utf8))]
        }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    @Test func writesNothingWhereTheDriveCannotFetchTheSettings() async throws {
        let app = try library(restricting: [Self.old])
        var library = try Library.open(root, as: app.device, cloudDrive: WithoutSettings())
        let before = try Data(contentsOf: file(Library.tagListFile))
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o000], ofItemAtPath: file(Library.settingsFile).path)
        let error = await #expect(throws: LibraryError.self) { try await library.refresh() }
        guard case .notDownloaded(Library.settingsFile, _)? = error else {
            Issue.record("\(String(describing: error))")
            return
        }
        #expect(try Data(contentsOf: file(Library.tagListFile)) == before)
    }

    /// Takes a file that may not be read for one that it cannot fetch.
    private struct Offline: CloudDrive {
        func isDownloaded(_ file: URL) -> Bool { FileManager.default.isReadableFile(atPath: file.path) }
        func otherVersions(of file: URL) throws -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    enum Late: CaseIterable { case log, settings, tagList, tagFile }

    /// Once the photo was read, the drive cannot fetch one file that is newer by then. Each but the tag list can be the
    /// only one that hides the photo: the log of a device that renamed the restricted tag, the settings where that log
    /// is not here yet, or the tag file in which the app just gave the photo the tag.
    @Test(arguments: Late.allCases)
    func givesNoListWhereOneFileCannotBeFetchedAgain(_ late: Late) async throws {
        let app = try library(restricting: [Self.old])
        if late == .tagFile { try app.change(["a.jpg"]) { $1.tags = [] } }
        let logs = file("_photocase/logs/22222222-2222-4222-8222-222222222222")
        let (settings, tagList) = (file(Library.settingsFile), file(Library.tagListFile))
        let (tagFile, aside) = (file(TagFile.name), file("_photocase/aside"))
        let setReadable: @Sendable (Bool) throws -> Void = { isReadable in
            let url =
                switch late {
                case .log: try FileManager.default.contentsOfDirectory(at: logs, includingPropertiesForKeys: nil)[0]
                case .settings: settings
                case .tagList: tagList
                case .tagFile: tagFile
                }
            try FileManager.default.setAttributes([.posixPermissions: isReadable ? 0o644 : 0], ofItemAtPath: url.path)
        }
        let arrive: @Sendable () throws -> Void = { [root] in
            if late == .tagFile {
                try app.change(["a.jpg"]) { $1.tags = [Self.old] }
            } else {
                let before = try Data(contentsOf: settings)
                var phone = try Library.open(root, as: Device(id: logs.lastPathComponent, name: "iPhone"))
                var tagList = phone.tagList
                _ = try tagList.rename(Self.old, to: "R18")
                try phone.save(tagList)
                if late == .log { try before.write(to: settings) }
                if late == .settings { try FileManager.default.moveItem(at: logs, to: aside) }
            }
            try setReadable(false)
        }
        var library = try Library.open(root, as: app.device, cloudDrive: Offline())
        let error = await #expect(throws: LibraryError.self) {
            try await library.refresh {
                guard $0.done == 1 else { return }
                do { try arrive() } catch { Issue.record(error) }
            }
        }
        guard case .notDownloaded? = error else {
            Issue.record("\(String(describing: error))")
            return
        }
        #expect(try library.photoList() == nil)

        try setReadable(true)
        let (tags, refreshed) = try await refreshed {}
        #expect(tags == [late == .tagFile ? Self.old : "分級|R18"])
        #expect(refreshed.rules.restrictedTags.contains(tags))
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
        #expect(try library.write(photoList: list.data()))
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
    }
}
