import Foundation
import PhotocaseCore
import Testing

/// Which folders go when a run has moved everything out of them, and which stay.
@Suite struct EmptiedFoldersTests {
    let folder: TestFolder
    let drive: TestCloudDrive

    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
    }

    /// What `匯入` holds beside its only photo.
    enum Content: String, Sendable, CaseIterable {
        case nothing, ownFiles, unknownField, missingRecord, otherVersion, anotherFile, hiddenFile, emptyFolder

        var goes: Bool { self == .nothing || self == .ownFiles }
    }

    @Test(arguments: Content.allCases)
    func ORGANIZE_10_1_removesAFolderOnlyWhereNothingIsLeft(content: Content) async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 4])
        let tagFile = "匯入/_photocase.json"
        switch content {
        case .nothing: break
        case .ownFiles:
            try folder.writeTagFile(in: "匯入", [record])
            try folder.write("1", to: "匯入/.DS_Store")
        case .unknownField: try folder.writeTagFile(in: "匯入", [record], top: ["x-folder": 1])
        case .missingRecord:
            let missing = written("IMG_0009.jpg", size: 4321, changed: at("08:00"), ["title": "清水寺"])
            try folder.writeTagFile(in: "匯入", [record, missing])
        case .otherVersion:
            try folder.writeTagFile(in: "匯入", [record])
            drive.keep("not json", asVersion: "v1", of: tagFile)
        case .anotherFile: try folder.write("1", to: "匯入/筆記.txt")
        case .hiddenFile: try folder.write("1", to: "匯入/.備忘")
        case .emptyFolder:
            try FileManager.default.createDirectory(
                at: folder.url.appendingPathComponent("匯入/空的"), withIntermediateDirectories: true)
        }
        let before = folder.contents.filter { $0.hasPrefix("匯入/") }
        let items = [["path": "匯入/IMG_0001.jpg", "folder": "旅行"]]

        let preview = try await folder.dryRun(items, in: drive)
        try await folder.organize(items, in: drive)

        #expect(preview.items.count == 1)
        #expect(preview.removedFolders == (content.goes ? ["匯入"] : []))
        #expect(folder.contents.contains("旅行/IMG_0001.jpg"))
        let after = folder.contents.filter { $0.hasPrefix("匯入/") }
        if content.goes {
            #expect(after == [])
        } else {
            // A tag file that holds nothing any more may go or stay. It stays where the row names it.
            #expect(after.subtracting([tagFile]) == before.subtracting([tagFile, "匯入/IMG_0001.jpg"]))
        }
        switch content {
        case .unknownField: #expect(folder.json(tagFile)?["x-folder"] as? Int == 1)
        case .missingRecord:
            #expect(folder.writtenRecords(in: "匯入").map { $0["filename"] as? String } == ["IMG_0009.jpg"])
        case .otherVersion:
            #expect(after.contains(tagFile))
            #expect(drive.versions(of: tagFile) == ["v1"])
        default: break
        }
    }

    @Test(arguments: [true, false])
    func ORGANIZE_10_1_removesTheFoldersAboveInTheSameWay(anotherPhoto: Bool) async throws {
        try folder.photo("匯入/相機/2026/IMG_0001.jpg", bytes: 1200)
        if anotherPhoto {
            try folder.photo("匯入/a.jpg", bytes: 700)
        }

        try await folder.organize([["path": "匯入/相機/2026/IMG_0001.jpg", "folder": "旅行"]])

        #expect(folder.photoFolders == (anotherPhoto ? ["旅行/", "匯入/"] : ["旅行/"]))
        #expect(Set(folder.photoFiles.keys) == (anotherPhoto ? ["旅行/IMG_0001.jpg", "匯入/a.jpg"] : ["旅行/IMG_0001.jpg"]))
    }

    @Test func ORGANIZE_10_1_leavesFoldersThatExchangeTheirPhotos() async throws {
        try folder.photo("匯入/a.jpg", bytes: 1200)
        try folder.photo("旅行/b.jpg", bytes: 700)
        let items = [["path": "匯入/a.jpg", "folder": "旅行"], ["path": "旅行/b.jpg", "folder": "匯入"]]

        let preview = try await folder.dryRun(items)
        try await folder.organize(items)

        #expect(preview.items.count == 2)
        #expect(preview.removedFolders == [])
        #expect(folder.photoFolders == ["匯入/", "旅行/"])
        #expect(folder.photoFiles.mapValues(\.bytes.count) == ["旅行/a.jpg": 1200, "匯入/b.jpg": 700])
    }

    @Test func ORGANIZE_10_1_leavesAFolderThatWasEmptyBefore() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        for path in ["空的", "旅行/空的"] {
            try FileManager.default.createDirectory(
                at: folder.url.appendingPathComponent(path), withIntermediateDirectories: true)
        }

        try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行"]])

        #expect(folder.contents.contains("旅行/IMG_0001.jpg"))
        #expect(folder.photoFolders == ["空的/", "旅行/", "旅行/空的/"])
    }

    /// The last photo list knows a copy of the photo in the inner folder, which has the same size and modification time.
    func addFoldersWithPhotos() throws {
        try folder.image("匯入/a.png")
        try folder.image("旅行/b.png", .blue)
        try folder.image("旅行/京都/c.png", width: 60, modified: at("07:00"))
        try folder.copy("旅行/京都/c.png", to: "備份/c.png")
    }

    /// The drive does not list the folder inside, or neither that nor the photo beside it.
    @Test(arguments: [true, false])
    func ORGANIZE_10_1_leavesAFolderWhereTheLastListHadMore(movesThePhoto: Bool) async throws {
        let away = try TestFolder()
        try addFoldersWithPhotos()
        try await folder.refresh()
        try folder.move("旅行/京都", away: away)

        if movesThePhoto {
            let items = [["path": "旅行/b.png", "folder": "大阪"]]
            #expect(try await folder.dryRun(items).removedFolders == [])
            #expect(try await folder.organize(items).left == [])
            #expect(folder.has("大阪/b.png"))
        } else {
            try folder.move("旅行/b.png", away: away)
            try folder.setLocked("匯入/a.png", true)
            defer { try? folder.setLocked("匯入/a.png", false) }
            let report = try await folder.organize([["path": "匯入/a.png", "folder": "旅行/奈良"]])
            #expect(report.left.map(\.photo) == ["匯入/a.png"])
            #expect(!folder.has("旅行/奈良"))
        }

        #expect(folder.has("旅行"))
    }

    /// The photo that the run itself puts elsewhere is not the one that the drive does not list, though it is like it.
    @Test func ORGANIZE_10_1_leavesAFolderWithACopyOfWhatItMoved() async throws {
        let away = try TestFolder()
        try addFoldersWithPhotos()
        try folder.copy("匯入/a.png", to: "匯入/a 2.png")
        try await folder.refresh()
        try folder.move("匯入/a 2.png", away: away)
        let items = [["path": "匯入/a.png", "folder": "大阪"]]

        #expect(try await folder.dryRun(items).removedFolders == [])
        try await folder.organize(items)

        #expect(folder.has("大阪/a.png") && folder.has("匯入"))
    }

    /// One photo that is elsewhere now is not two that are gone: the drive does not list the other.
    @Test(arguments: ["a second run", "an undo", "a second undo"])
    func ORGANIZE_10_1_countsAPhotoThatIsElsewhereForOneAlone(what: String) async throws {
        let away = try TestFolder()
        let isRun = what == "a second run"
        let (copy, target) = isRun ? ("匯入/a 2.png", "大阪") : ("旅行/a 2.png", "旅行")
        try folder.image("封面.png", width: 60)
        try folder.image("匯入/a.png")
        if isRun { try folder.image("匯入/c.png", .blue) }
        try folder.copy("匯入/a.png", to: copy)
        try await folder.refresh()
        let run = try #require(try await folder.organize([["path": "匯入/a.png", "folder": target]]).run)
        if what == "a second undo" { try await folder.refresh() }
        try folder.move(copy, away: away)

        if isRun {
            let items = [["path": "匯入/c.png", "folder": "大阪"]]
            #expect(try await folder.dryRun(items).removedFolders == [])
            try await folder.organize(items, at: at("11:00"))
            #expect(folder.has("大阪/a.png") && folder.has("大阪/c.png") && folder.has("匯入"))
            return
        }
        for time in what == "an undo" ? ["11:00"] : ["11:00", "12:00"] {
            #expect(try folder.undo(run.id, at: at(time)).left == [])
            #expect(folder.has("匯入/a.png") && folder.has("旅行"), "\(time)")
        }
    }

    /// The same where the drive stops listing the other only once the run has begun.
    @Test func ORGANIZE_10_1_leavesAFolderWhoseFileGoesDuringTheRun() async throws {
        let (folder, away) = (folder, try TestFolder())
        try folder.image("匯入/a.png")
        try folder.image("匯入/c.png", .blue)
        try folder.copy("匯入/a.png", to: "匯入/a 2.png")
        try await folder.refresh()
        try folder.move("匯入/a.png", to: "存檔/a.png")
        let drive = Meanwhile(before: { $0.moves("匯入/c.png") }) { try folder.move("匯入/a 2.png", away: away) }

        try await folder.organize([["path": "匯入/c.png", "folder": "大阪"]], onStep: { drive.add($0) })

        #expect(drive.happened)
        #expect(folder.has("大阪/c.png") && folder.has("匯入"))
    }

    /// The last photo list knows the photo by the name from before the first run.
    @Test func ORGANIZE_10_1_removesAFolderWhosePhotoAnEarlierRunRenamed() async throws {
        try folder.nameBy("{keywords}")
        try folder.image("匯入/a.png")
        try folder.image("封面.png", width: 60)
        try await folder.refresh()
        try await folder.organize([["path": "匯入/a.png", "keywords": "海邊"]])
        try #require(folder.has("匯入/海邊.png"))
        let items = [["path": "匯入/海邊.png", "folder": "大阪"]]

        #expect(try await folder.dryRun(items).removedFolders == ["匯入"])
        try await folder.organize(items, at: at("11:00"))

        #expect(folder.has("大阪/海邊.png") && !folder.has("匯入"))
    }

    /// The run made the folder, so that without a refresh only its line in the log says what is there.
    @Test(arguments: ["奈良", "奈良/東大寺"], [true, false])
    func ORGANIZE_10_1_leavesAFolderWhereTheUndoneRunPutAPhoto(target: String, isRefreshed: Bool) async throws {
        let away = try TestFolder()
        try addFoldersWithPhotos()
        try await folder.refresh()
        let run = try #require(try await folder.organize([["path": "匯入/a.png", "folder": target]]).run)
        if isRefreshed { try await folder.refresh() }
        try folder.move(target == "奈良" ? "奈良/a.png" : target, away: away)

        #expect(try folder.undo(run.id).left.map(\.path) == [target + "/a.png"])

        #expect(folder.has("奈良"))
    }

    /// The other folder is not one that a drive does not list: its photo is elsewhere now, or was gone at the refresh.
    @Test(arguments: [true, false], [false, true])
    func ORGANIZE_10_1_removesAFolderWhoseOtherPhotosArePutElsewhere(isMoved: Bool, isEdited: Bool) async throws {
        try addFoldersWithPhotos()
        if !isMoved { try folder.remove("旅行/京都") }
        try await folder.refresh()
        if isMoved { try folder.move("旅行/京都", to: "存檔") }
        if isEdited { try folder.image("旅行/b.png", .blue, width: 100) }
        let items = [["path": "旅行/b.png", "folder": "大阪"]]

        #expect(try await folder.dryRun(items).removedFolders == ["旅行"])
        try await folder.organize(items)

        #expect(folder.has("大阪/b.png") && !folder.has("旅行"))
    }

    @Test func ORGANIZE_10_1_leavesAFileThatComesAtTheLastMoment() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        let folder = folder
        let other = Meanwhile(before: { $0 == .removeFolder("匯入") }) {
            try folder.photo("匯入/晚到.jpg", bytes: 55)
        }

        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], onStep: { other.add($0) })

        #expect(other.happened)
        #expect(folder.photoFiles.mapValues(\.bytes.count) == ["旅行/IMG_0001.jpg": 1200, "匯入/晚到.jpg": 55])
    }

    /// As a drive brings them from another device, whose log is not here yet.
    @Test func ORGANIZE_10_1_leavesARecordThatComesAtTheLastMoment() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.rating = 4 }
        let folder = folder
        let other = Meanwhile(before: { $0 == .removeFolder("匯入") }) {
            try folder.photo("匯入/晚到.jpg", bytes: 55)
            try folder.write(
                #"{"records": [{"filename": "晚到.jpg", "size": 55, "title": "夜景"}]}"#, to: "匯入/_photocase.json")
        }

        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], onStep: { other.add($0) })

        #expect(other.happened)
        #expect(
            try folder.allValues() == [
                "旅行/IMG_0001.jpg": RecordValues(rating: 4), "匯入/晚到.jpg": RecordValues(title: "夜景"),
            ])
    }

    @Test func ORGANIZE_10_1_leavesNoFolderForAnItemThatItLeft() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.setLocked("IMG_0001.jpg", true)
        defer { try? folder.setLocked("IMG_0001.jpg", false) }

        let report = try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行/京都", "rating": 5]])

        #expect(report.left.map(\.photo) == ["IMG_0001.jpg"])
        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg"])
        #expect(folder.photoFolders == [])
    }
}
