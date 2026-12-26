import Foundation
import PhotocaseCore
import Testing

/// What a run does with an item that is no longer as it was when the plan was checked, or that cannot be moved.
@Suite struct RunLeavesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// Items that go to `旅行`, each with the rating 5.
    func toTravel(_ paths: String...) -> [[String: Any]] {
        paths.map { ["path": $0, "folder": "旅行", "rating": 5] }
    }

    /// The time of a record whose values a run of 10:00 took back in the log, because it left the photo.
    let takenBack = at("10:00:00.001")

    /// `IMG_0001.HEIC` with its video and a record with the title 清水寺, and `IMG_0002.jpg`.
    func addLivePhoto() throws {
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.photo("IMG_0001.MOV", bytes: 900)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile([written("IMG_0001.HEIC", size: 1200, changed: at("08:00"), ["title": "清水寺"])])
    }

    /// Expects that the Live Photo is where it was, with its record, and that `旅行/IMG_0002.jpg` is done. What is
    /// recorded for `copy` is not looked at.
    func expectOnlyTheSecond(
        of before: [String: FileFacts], _ report: OrganizingReport, _ reason: LeftItem.Reason,
        and others: [String: FileFacts] = [:], butFor copy: String? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        var expected = others
        expected["IMG_0001.HEIC"] = before["IMG_0001.HEIC"]
        expected["IMG_0001.MOV"] = before["IMG_0001.MOV"]
        expected["旅行/IMG_0002.jpg"] = before["IMG_0002.jpg"]
        #expect(folder.photoFiles == expected, sourceLocation: sourceLocation)
        for _ in 1...2 {
            #expect(
                try folder.allRecords().filter { $0.key != copy } == [
                    "IMG_0001.HEIC": Record(
                        filename: "IMG_0001.HEIC", size: 1200, values: RecordValues(title: "清水寺"), changed: takenBack),
                    "旅行/IMG_0002.jpg": Record(
                        filename: "IMG_0002.jpg", size: 800, values: RecordValues(rating: 5), changed: at("10:00")),
                ], sourceLocation: sourceLocation)
            // It stays so when the logs are applied.
            try folder.bringUpToDate()
        }
        #expect(report.left == [LeftItem(photo: "IMG_0001.HEIC", reason: reason)], sourceLocation: sourceLocation)
    }

    // MARK: - What another program did

    enum Change: String, Sendable, CaseIterable {
        case removed, replaced, touched, joined, videoTouched
    }

    @Test(arguments: Change.allCases, [true, false])
    func ORGANIZE_9_1_leavesAPhotoThatChanged(change: Change, beforeTheLog: Bool) async throws {
        for (index, name) in ["IMG_0001.jpg", "IMG_0002.jpg", "IMG_0003.jpg"].enumerated() {
            try folder.photo(name, bytes: 1000 + index, modified: utc("2026-08-14T15:30:05.000Z"))
        }
        if change == .videoTouched {
            try folder.photo("IMG_0002.mov", bytes: 66, modified: utc("2026-08-14T15:30:05.000Z"))
        }
        let folder = folder
        let other = Meanwhile(before: { beforeTheLog ? $0 == .log : $0.moves("IMG_0001.jpg") }) {
            switch change {
            case .removed: try folder.remove("IMG_0002.jpg")
            case .replaced: try folder.photo("IMG_0002.jpg", bytes: 77, modified: utc("2026-08-14T15:30:05.000Z"))
            case .touched: try folder.setModified("IMG_0002.jpg", utc("2026-09-01T08:00:00.000Z"))
            case .joined: try folder.photo("IMG_0002.mov", bytes: 66)
            case .videoTouched: try folder.setModified("IMG_0002.mov", utc("2026-09-01T08:00:00.000Z"))
            }
        }

        let report = try await folder.organize(
            toTravel("IMG_0001.jpg", "IMG_0002.jpg", "IMG_0003.jpg"), onStep: { other.add($0) })

        #expect(other.happened)
        var expected = ["旅行/IMG_0001.jpg": 1000, "IMG_0002.jpg": 1001, "旅行/IMG_0003.jpg": 1002]
        switch change {
        case .removed: expected["IMG_0002.jpg"] = nil
        case .replaced: expected["IMG_0002.jpg"] = 77
        case .touched: break
        case .joined, .videoTouched: expected["IMG_0002.mov"] = 66
        }
        #expect(folder.photoFiles.mapValues(\.bytes.count) == expected)
        for _ in 1...2 {
            #expect(
                try folder.allValues() == [
                    "旅行/IMG_0001.jpg": RecordValues(rating: 5), "旅行/IMG_0003.jpg": RecordValues(rating: 5),
                ])
            try folder.bringUpToDate()
        }
        #expect(report.left == [LeftItem(photo: "IMG_0002.jpg", reason: .changed)])
    }

    @Test(arguments: [Change.removed, .replaced, .touched])
    func ORGANIZE_9_1_givesAPhotoThatStaysNoValuesOnceItIsGoneOrChanged(change: Change) async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("封面.png", bytes: 700, modified: utc("2026-08-14T15:30:05.000Z"))
        let folder = folder
        let other = Meanwhile(before: { $0.moves("IMG_0001.jpg") }) {
            switch change {
            case .removed: try folder.remove("封面.png")
            case .replaced: try folder.photo("封面.png", bytes: 77, modified: utc("2026-08-14T15:30:05.000Z"))
            default: try folder.setModified("封面.png", utc("2026-09-01T08:00:00.000Z"))
            }
        }

        let report = try await folder.organize(
            toTravel("IMG_0001.jpg") + [["path": "封面.png", "title": "封面"]], onStep: { other.add($0) })

        #expect(other.happened)
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(rating: 5)])
            // It stays so when the logs are applied.
            try folder.bringUpToDate()
        }
        #expect(report.left == [LeftItem(photo: "封面.png", reason: .changed)])
    }

    /// `isCopy` is whether the file that comes is a copy of the one that would get this name.
    @Test(arguments: ["IMG_0001.HEIC", "IMG_0001.MOV"], [false, true])
    func ORGANIZE_9_1_replacesNoFileThatTakesThePlace(name: String, isCopy: Bool) async throws {
        try addLivePhoto()
        let (folder, before) = (folder, folder.photoFiles)
        let place = "旅行/" + name
        let other = Meanwhile(before: { $0.moves(PhotoPath(name)) }) {
            if isCopy { try folder.copy(name, to: place) } else { try folder.photo(place, bytes: 55) }
        }

        let report = try await folder.organize(toTravel("IMG_0001.HEIC", "IMG_0002.jpg"), onStep: { other.add($0) })

        #expect(other.happened)
        let came = try #require(folder.photoFiles[place])
        #expect(isCopy ? came.bytes == before[name]?.bytes : came.bytes.count == 55)
        #expect(came.number != before[name]?.number)
        try expectOnlyTheSecond(of: before, report, .nameTaken, and: [place: came], butFor: isCopy ? place : nil)
    }

    @Test func ORGANIZE_9_1_leavesAnItemOfWhichOneFileCannotBeMoved() async throws {
        try addLivePhoto()
        try folder.setLocked("IMG_0001.MOV", true)
        defer { try? folder.setLocked("IMG_0001.MOV", false) }
        let before = folder.photoFiles

        let report = try await folder.organize(toTravel("IMG_0001.HEIC", "IMG_0002.jpg"))

        try expectOnlyTheSecond(of: before, report, .failed)
        let there = folder.contents.filter { $0.hasPrefix("旅行/") }
        #expect(there == ["旅行/", "旅行/IMG_0002.jpg", "旅行/_photocase.json"])
    }

    /// One file of the item is in `旅行`, the other cannot go there, and the place of the first is taken by then.
    @Test func ORGANIZE_9_1_replacesNoFileToPutOneBack() async throws {
        try addLivePhoto()
        let (folder, before) = (folder, folder.photoFiles)
        let names = ["IMG_0001.HEIC", "IMG_0001.MOV"]
        defer { for name in names { try? folder.setLocked(name, false) } }
        // Whichever file goes first.
        let first: @Sendable () -> String? = { names.first { folder.contents.contains("旅行/" + $0) } }
        let isMove: @Sendable (OrganizingStep) -> Bool = { if case .move = $0 { true } else { false } }
        let other = Meanwhile(before: { isMove($0) && first() != nil }) {
            let moved = try #require(first())
            try folder.photo(moved, bytes: 55)
            try folder.setLocked(try #require(names.first { $0 != moved }), true)
        }

        let report = try await folder.organize(
            [["path": "IMG_0001.HEIC", "folder": "旅行"]], onStep: { other.add($0) })

        #expect(other.happened)
        #expect(report.left == [LeftItem(photo: "IMG_0001.HEIC", reason: .failed)])
        let moved = try #require(first())
        var expected = before
        expected["旅行/" + moved] = before[moved]
        expected[moved] = folder.photoFiles[moved]
        #expect(folder.photoFiles == expected)
        #expect(folder.data(moved)?.count == 55)
        // The log takes back the move of the other file alone.
        let back = try folder.logLines(macBook).last?["moves"] as? [[String: Any]] ?? []
        #expect(back.map { $0["filename"] as? String } == names.filter { $0 != moved })
        for _ in 1...2 {
            let photo = moved == "IMG_0001.HEIC" ? "旅行/IMG_0001.HEIC" : "IMG_0001.HEIC"
            #expect(try folder.allValues() == [photo: RecordValues(title: "清水寺")])
            try folder.bringUpToDate()
        }
    }

    /// Both photos got their tag together, so that only the photo that a record states tells the two records apart.
    @Test(arguments: [true, false])
    func ORGANIZE_9_1_leavesTheOldPlaceToTheRecordOfAnotherPhoto(canBeRead: Bool) async throws {
        let (photo, video, tagFile): (PhotoPath, PhotoPath, String) = (
            "匯入/IMG_0001.HEIC", "匯入/IMG_0001.MOV", "匯入/_photocase.json"
        )
        let (folder, phone) = (folder, try TestFolder())
        let restricted = RecordValues(tags: ["分級|限制級"])
        try folder.photo(photo.path, bytes: 1200)
        try folder.photo(video.path, bytes: 900)
        try folder.library().set(photo, at: at("08:00")) { $0 = restricted }
        try phone.photo(photo.path, bytes: 1500)
        try phone.library(as: iPhone).set(photo, at: at("08:00")) { $0 = restricted }
        let brought = String(decoding: try #require(phone.data(tagFile)), as: UTF8.self)
        try folder.setLocked(video.path, true)
        defer { try? folder.setLocked(video.path, false) }
        let drive = Meanwhile(before: { $0.moves(video) }) {
            try folder.write(brought, to: tagFile)
            if !canBeRead { try folder.setRights(0o000, of: tagFile) }
        }

        let report = try await folder.organize([["path": photo.path, "folder": "旅行"]], onStep: { drive.add($0) })

        #expect(drive.happened)
        try folder.setRights(0o644, of: tagFile)
        #expect(report.left == [LeftItem(photo: photo, reason: .failed)])
        #expect(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.HEIC", video.path])
        try folder.bringUpToDate()
        try folder.photo(photo.path, bytes: 1500)
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.HEIC": restricted, photo.path: restricted])
            try folder.bringUpToDate()
        }
    }

    /// Who gives a photo the title 夜景. The other program leaves the time in the record as it was.
    enum Writer: String, Sendable, CaseIterable {
        case app, anotherProgram
    }

    @Test(arguments: Writer.allCases, [true, false])
    func ORGANIZE_9_1_leavesAPhotoWhoseRecordChanged(by writer: Writer, beforeTheLog: Bool) async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile([written("IMG_0002.jpg", size: 800, changed: at("08:00"), ["title": "清水寺"])])
        let folder = folder
        let other = Meanwhile(before: { beforeTheLog ? $0 == .log : $0.moves("IMG_0001.jpg") }) {
            switch writer {
            case .app: try folder.library(as: iPhone).set("IMG_0002.jpg", at: at("10:00:01")) { $0.title = "夜景" }
            case .anotherProgram:
                try folder.writeTagFile([written("IMG_0002.jpg", size: 800, changed: at("08:00"), ["title": "夜景"])])
            }
        }

        let report = try await folder.organize(toTravel("IMG_0001.jpg", "IMG_0002.jpg"), onStep: { other.add($0) })

        #expect(other.happened)
        #expect(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.jpg", "IMG_0002.jpg"])
        for _ in 1...2 {
            #expect(
                try folder.allValues() == [
                    "旅行/IMG_0001.jpg": RecordValues(rating: 5),
                    // What the log held by then was there when the app gave the title.
                    "IMG_0002.jpg": RecordValues(title: "夜景", rating: writer == .app && !beforeTheLog ? 5 : 0),
                ])
            try folder.bringUpToDate()
        }
        #expect(report.left == [LeftItem(photo: "IMG_0002.jpg", reason: .changed)])
    }

    @Test func ORGANIZE_9_1_leavesAPhotoWhoseFolderCannotBeWritten() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.photo("唯讀/a.jpg", bytes: 700)
        try folder.library().set("IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        try folder.setRights(0o555, of: "唯讀")
        defer { try? folder.setRights(0o755, of: "唯讀") }

        let report = try await folder.organize([
            ["path": "IMG_0001.jpg", "folder": "唯讀", "rating": 5],
            ["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5],
        ])

        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg", "唯讀/a.jpg", "旅行/IMG_0002.jpg"])
        #expect(
            try folder.allRecords() == [
                "IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺"), changed: takenBack),
                "旅行/IMG_0002.jpg": Record(
                    filename: "IMG_0002.jpg", size: 800, values: RecordValues(rating: 5), changed: at("10:00")),
            ])
        #expect(report.left == [LeftItem(photo: "IMG_0001.jpg", reason: .failed)])
    }

    /// The record goes into the tag file of the new folder first, and then out of that of the old one.
    @Test(arguments: ["旅行", "匯入"])
    func ORGANIZE_9_1_putsAPhotoBackWhoseRecordCannotBeWritten(locked: String) async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/a.jpg", bytes: 700)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        try folder.library().set("旅行/a.jpg", at: at("08:00")) { $0.title = "夜景" }
        let (folder, before) = (folder, folder.photoFiles)
        let other = Meanwhile(before: { $0.moves("匯入/IMG_0001.jpg") }) {
            try folder.setLocked(locked + "/_photocase.json", true)
        }
        defer { try? folder.setLocked(locked + "/_photocase.json", false) }

        let report = try await folder.organize(toTravel("匯入/IMG_0001.jpg"), onStep: { other.add($0) })

        #expect(other.happened)
        #expect(folder.photoFiles == before)
        #expect(
            try folder.allValues() == [
                "匯入/IMG_0001.jpg": RecordValues(title: "清水寺"), "旅行/a.jpg": RecordValues(title: "夜景"),
            ])
        #expect(report.left == [LeftItem(photo: "匯入/IMG_0001.jpg", reason: .failed)])
    }
}
