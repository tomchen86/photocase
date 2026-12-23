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
