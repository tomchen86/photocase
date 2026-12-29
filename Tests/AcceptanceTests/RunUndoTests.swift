import Foundation
import PhotocaseCore
import Testing

/// Undoing a run: what goes back, and what is left because it changed since.
@Suite struct RunUndoTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - Everything goes back

    /// `匯入` with a Live Photo and another photo, each with a record, and `封面.png` without one.
    func addPhotos() throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.photo("匯入/IMG_0001.HEIC", bytes: 1200)
        try folder.photo("匯入/IMG_0001.MOV", bytes: 900)
        try folder.photo("匯入/IMG_0002.jpg", bytes: 800)
        try folder.photo("封面.png", bytes: 700)
        try folder.writeTagFile(
            in: "匯入",
            [
                written("IMG_0001.HEIC", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"]]),
                written("IMG_0002.jpg", size: 800, changed: at("08:00"), ["title": "清水寺"]),
            ])
    }

    let items: [[String: Any]] = [
        ["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "date": "2026-08-14", "rating": 5],
        ["path": "匯入/IMG_0002.jpg", "folder": "旅行"], ["path": "封面.png", "title": "封面"],
    ]

    /// Expects the files and the records from before the run, once it was undone at 11:00.
    func expectAsBefore(_ before: [String: FileFacts], sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(folder.photoFiles == before, sourceLocation: sourceLocation)
        #expect(folder.photoFolders == ["匯入/"], sourceLocation: sourceLocation)
        let records = try folder.allRecords()
        #expect(
            records["匯入/IMG_0001.HEIC"]
                == Record(
                    filename: "IMG_0001.HEIC", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("11:00")),
            sourceLocation: sourceLocation)
        #expect(
            records["匯入/IMG_0002.jpg"]
                == Record(
                    filename: "IMG_0002.jpg", size: 800, values: RecordValues(title: "清水寺"), changed: at("08:00")),
            sourceLocation: sourceLocation)
        #expect(try folder.allValues().count == 2, sourceLocation: sourceLocation)
        #expect(folder.originalFilename("匯入/IMG_0001.HEIC") == nil, sourceLocation: sourceLocation)
    }

    @Test func ORGANIZE_12_2_putsBackEveryItemOfARun() async throws {
        try addPhotos()
        let before = folder.photoFiles
        let run = try #require(try await folder.organize(items).run)
        try #require(folder.photoFolders == ["旅行/"])

        let report = try folder.undo(run.id)

        try expectAsBefore(before)
        #expect(report.left == [])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.last?["undoes"] as? String == run.id)
        #expect(report.undo?.undoes == run.id)
        #expect(try folder.library().loggedChanges().last == report.undo)
    }

    /// The app's `undo(_:at:)` puts back the whole run as well, and not only what it did to records.
    @Test(arguments: [true, false])
    func ORGANIZE_12_2_undoesARunOfAnotherDevice(asAnyChange: Bool) async throws {
        try addPhotos()
        let before = folder.photoFiles
        let run = try #require(try await folder.organize(items, as: macBook).run)
        let logs = folder.files(under: folder.logFolder(macBook))

        var library = try folder.library(as: iPhone)

        let report =
            asAnyChange ? try library.undo(run.id, at: at("11:00")) : try folder.undo(run.id, as: iPhone)

        try expectAsBefore(before)
        #expect(report.left == [])
        #expect(try folder.logLines(iPhone).map { $0["undoes"] as? String } == [run.id])
        #expect(folder.files(under: folder.logFolder(macBook)) == logs)
    }

    @Test func ORGANIZE_12_2_undoesAnUndo() async throws {
        try addPhotos()
        let run = try #require(try await folder.organize(items).run)
        let (files, folders, values) = (folder.photoFiles, folder.photoFolders, try folder.allValues())
        #expect(values["旅行/2026-08-14 海邊 IMG_0001.HEIC"] == RecordValues(tags: ["地點|京都"], rating: 5))
        let undo = try #require(try folder.undo(run.id).undo)

        let report = try folder.undo(undo.id, at: at("12:00"))

        #expect(report.left == [])
        #expect(folder.photoFiles == files)
        #expect(folder.photoFolders == folders)
        #expect(try folder.allValues() == values)
        #expect(folder.originalFilename("旅行/2026-08-14 海邊 IMG_0001.HEIC") == "IMG_0001.HEIC")
        // And so on: that undo can be undone too.
        let third = try folder.undo(try #require(report.undo).id, at: at("13:00"))
        #expect(third.left == [])
        #expect(folder.photoFolders == ["匯入/"])
    }

    @Test func ORGANIZE_12_2_undoesARunWithAClockThatIsBehind() async throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        let first: [String: Any] = ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5]
        try await folder.organize([first], at: at("10:00"))
        let files = folder.photoFiles
        let second: [String: Any] = ["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 3]
        let run = try #require(try await folder.organize([second], at: at("10:02")).run)

        // By the clock of the `iPhone`, it undoes the second run before the first one began.
        let report = try folder.undo(run.id, at: at("09:59"), as: iPhone)

        #expect(report.left == [])
        for device in [macBook, iPhone] {
            #expect(folder.photoFiles == files)
            #expect(folder.photoFolders == ["旅行/"])
            #expect(try folder.allRecords().mapValues(\.values) == ["旅行/IMG_0001.jpg": RecordValues(rating: 5)])
            try folder.bringUpToDate(as: device)
        }

        // The undo comes after the run all the same, so a copy where the run had put the photo is another photo.
        try folder.photo("京都/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()
        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(rating: 5)])

        // But it comes before a later run, so a copy where the undo had put the photo is another one too.
        try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "海邊"]], at: at("10:05"))
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()
        #expect(try folder.allValues() == ["海邊/IMG_0001.jpg": RecordValues(rating: 5)])
    }

    /// Without the restriction of its old name, the photo would show as soon as it has the tag again.
    @Test func ORGANIZE_12_2_restrictsTheTagThatItGivesBack() async throws {
        try folder.setTags(["分級|R18", "地點|京都"])
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        for photo: PhotoPath in ["a.jpg", "b.jpg"] {
            try folder.library().set(photo, at: at("08:00")) { $0.tags = ["分級|R18"] }
        }
        let away: [String: Any] = ["path": "a.jpg", "folder": "旅行", "tags": ["地點|京都"]]
        let run = try #require(try await folder.organize([away]).run)
        var library = try folder.library()
        try library.editTagList(at: at("10:10")) { try $0.rename("分級|R18", to: "限制級") }
        // The first of the two restricts the older name as well (LIBRARY-39.1), and the second takes it off.
        for time in ["10:20", "10:25"] { try library.restrict(["分級|限制級"], at: at(time)) }
        try #require(try folder.library().rules.restrictedTags == ["分級|限制級"])
        let log = StepLog(folder)

        let report = try folder.undo(run.id, onStep: { log.add($0) })

        #expect(report.left == [])
        let values = [
            "a.jpg": RecordValues(tags: ["分級|R18"]), "b.jpg": RecordValues(tags: ["分級|限制級"]),
        ]
        #expect(try folder.allValues() == values)
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: try folder.library())
        #expect(folder.loggedRestrictedTags(try folder.logLines(macBook).last)?.added == ["分級|R18"])
        let settings = try #require(log.steps.firstIndex(of: .writeSettings))
        let tagFile = try #require(
            log.steps.firstIndex { if case .writeTagFile = $0 { true } else { false } })
        #expect(log.steps.first == .log && settings < tagFile)
        for (moment, next) in zip(log.moments, log.moments.dropFirst().map(\.state) + [folder.state]) {
            expectOnly(moment.step, from: moment.state, to: next)
        }
        for moment in log.moments.dropFirst() {
            try moment.copy.bringUpToDate(as: iPhone)
            #expect(
                Set(try moment.copy.allValues().values.flatMap(\.tags)) == ["分級|R18", "分級|限制級"], "before \(moment.step)"
            )
            try moment.copy.expectRestricted(["分級|R18", "分級|限制級"], in: try moment.copy.library())
        }
    }

    @Test func ORGANIZE_12_2_takesWhatAPhotoGotAfterTheRunAlong() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        let run = try #require(try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行"]]).run)
        try folder.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("10:30")) { $0.rating = 5 }

        let report = try folder.undo(run.id)

        #expect(report.left == [])
        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg"])
        #expect(
            try folder.allRecords() == [
                "IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 5), changed: at("10:30"))
            ])
    }

    @Test func ORGANIZE_12_2_removesOnlyFoldersThatItEmpties() async throws {
        try addPhotos()
        try folder.photo("旅行/a.jpg", bytes: 600)
        let run = try #require(try await folder.organize(items).run)

        #expect(try folder.undo(run.id).left == [])

        #expect(folder.photoFolders == ["匯入/", "旅行/"])
        #expect(folder.contents.contains("旅行/a.jpg"))
    }

    @Test func ORGANIZE_12_2_takesAFolderThatIsWrittenInOtherLetters() async throws {
        try folder.photo("Import/a.jpg", bytes: 1200)
        try folder.library().set("Import/a.jpg", at: at("08:00")) { $0.rating = 4 }
        let run = try #require(try await folder.organize([["path": "Import/a.jpg", "folder": "旅行"]]).run)
        #expect(folder.photoFolders == ["旅行/"])
        try folder.photo("import/b.jpg", bytes: 700)

        #expect(try folder.undo(run.id).left == [])

        for _ in 1...2 {
            #expect(folder.photoFolders == ["import/"])
            #expect(Set(folder.photoFiles.keys) == ["import/a.jpg", "import/b.jpg"])
            #expect(try folder.allValues() == ["import/a.jpg": RecordValues(rating: 4)])
            try folder.bringUpToDate()
        }
    }

    // MARK: - What changed since

    /// What happened after the run to the Live Photo that it moved.
    enum Change: String, Sendable, CaseIterable {
        case placeTaken, placeTakenInSmallLetters, placeTakenByACopy, replaced, replacedByOneOfTheSameSize, videoMoved,
            videoReplaced
        case recordChanged, recordChangedWithoutItsTime, fileJoined, locked
    }

    /// A run that moved a Live Photo and another photo to `旅行`, each with the rating 5.
    func moveTwoItems() async throws -> LoggedChange {
        for (index, name) in ["IMG_0001.HEIC", "IMG_0001.MOV", "IMG_0002.jpg"].enumerated() {
            try folder.photo(name, bytes: 1000 + index, modified: utc("2026-08-14T15:30:05.000Z"))
        }
        let report = try await folder.organize([
            ["path": "IMG_0001.HEIC", "folder": "旅行", "rating": 5],
            ["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5],
        ])
        return try #require(report.run)
    }

    @Test(arguments: Change.allCases)
    func ORGANIZE_13_3_leavesAnItemThatChanged(change: Change) async throws {
        let run = try await moveTwoItems()
        try #require(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.HEIC", "旅行/IMG_0001.MOV", "旅行/IMG_0002.jpg"])
        var rating = RecordValues(rating: 5)
        switch change {
        case .placeTaken: try folder.photo("IMG_0001.HEIC", bytes: 55)
        case .placeTakenInSmallLetters: try folder.photo("img_0001.mov", bytes: 55)
        case .placeTakenByACopy:
            try folder.photo("IMG_0001.HEIC", bytes: 1000, modified: utc("2026-08-14T15:30:05.000Z"))
        case .replaced: try folder.photo("旅行/IMG_0001.HEIC", bytes: 55, modified: utc("2026-08-14T15:30:05.000Z"))
        case .replacedByOneOfTheSameSize:
            try folder.photo("旅行/IMG_0001.HEIC", bytes: 1000, modified: utc("2026-09-01T08:00:00.000Z"))
        case .videoMoved: try folder.move("旅行/IMG_0001.MOV", to: "京都/IMG_0001.MOV")
        case .videoReplaced:
            try folder.photo("旅行/IMG_0001.MOV", bytes: 1001, modified: utc("2026-09-01T08:00:00.000Z"))
        case .recordChanged:
            try folder.library(as: iPhone).set("旅行/IMG_0001.HEIC", at: at("10:30")) { $0.rating = 3 }
            rating.rating = 3
        case .recordChangedWithoutItsTime:
            // Another program did it, in the tag file.
            try folder.writeTagFile(
                in: "旅行",
                [
                    written("IMG_0001.HEIC", size: 1000, changed: at("10:00"), ["rating": 3]),
                    written("IMG_0002.jpg", size: 1002, changed: at("10:00"), ["rating": 5]),
                ])
            rating.rating = 3
        case .fileJoined: try folder.photo("旅行/IMG_0001.xmp", bytes: 55)
        case .locked: try folder.setLocked("旅行/IMG_0001.MOV", true)
        }
        defer { try? folder.setLocked("旅行/IMG_0001.MOV", false) }
        let before = folder.photoFiles

        let report = try folder.undo(run.id)

        #expect(report.left == ["旅行/IMG_0001.HEIC"])
        var expected = before
        expected["IMG_0002.jpg"] = expected.removeValue(forKey: "旅行/IMG_0002.jpg")
        #expect(folder.photoFiles == expected)
        // Only what it tried to do is logged.
        let line = try folder.logLines(macBook).last
        if change != .locked {
            #expect(moves(line).map { $0["filename"] as? String } == ["IMG_0002.jpg"])
            #expect(entries(line).map { $0["filename"] as? String } == ["IMG_0002.jpg"])
        }
        let values = try folder.allValues()
        #expect(values["IMG_0002.jpg"] == nil)
        // The record of a photo that another one replaced is nobody's business here.
        if change != .replaced && change != .replacedByOneOfTheSameSize {
            #expect(values == ["旅行/IMG_0001.HEIC": rating])
            try folder.bringUpToDate()
            #expect(try folder.allValues() == values)
        }
    }

    /// Who gave a photo that a run moved the title that it has now: another program, which wrote it into the tag file and left
    /// the time, a person in the app, or another device before the run, which had not heard of that.
    enum TitleGiver: CaseIterable { case program, app, otherDevice }

    @Test(arguments: TitleGiver.allCases)
    func ORGANIZE_13_3_keepsATitleThatTheRunDidNotGive(giver: TitleGiver) async throws {
        let phone = try TestFolder()
        try phone.photo("IMG_0001.HEIC", bytes: 1000, modified: utc("2026-08-14T15:30:05.000Z"))
        try phone.library(as: iPhone).set("IMG_0001.HEIC", at: at("09:00")) { $0.title = "夜景" }
        let run = try await moveTwoItems()
        switch giver {
        case .program:
            try folder.writeTagFile(
                in: "旅行",
                [
                    written("IMG_0001.HEIC", size: 1000, changed: at("10:00"), ["title": "夜景", "rating": 5]),
                    written("IMG_0002.jpg", size: 1002, changed: at("10:00"), ["rating": 5]),
                ])
        case .app: try folder.library().set("旅行/IMG_0001.HEIC", at: at("10:30")) { $0.title = "夜景" }
        case .otherDevice: try folder.take(iPhone, from: phone)
        }
        try folder.bringUpToDate()
        #expect(try folder.library().values(of: "旅行/IMG_0001.HEIC") == RecordValues(title: "夜景", rating: 5))

        let report = try folder.undo(run.id)

        #expect(report.left == [])
        let entry = try #require(entries(folder.logLines(macBook).last).first)
        #expect(entry["filename"] as? String == "IMG_0001.HEIC")
        #expect(textValue(entry["after"], "title") == "夜景")
        #expect(number(entry["after"], "rating") ?? 0 == 0)
        for _ in 1...2 {
            #expect(Set(folder.photoFiles.keys) == ["IMG_0001.HEIC", "IMG_0001.MOV", "IMG_0002.jpg"])
            #expect(try folder.allValues() == ["IMG_0001.HEIC": RecordValues(title: "夜景")])
            try folder.bringUpToDate()
        }
    }

    @Test func ORGANIZE_13_3_givesACopyInTheOldPlaceNothing() async throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        try folder.photo("IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        let run = try #require(
            try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行", "rating": 5]]).run)
        // The same card is imported again.
        try folder.photo("IMG_0001.jpg", bytes: 1200, modified: shot)

        let report = try folder.undo(run.id)

        #expect(report == UndoReport(undo: nil, left: ["旅行/IMG_0001.jpg"]))
        #expect(try folder.library().loggedChanges().last == run)
        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg", "旅行/IMG_0001.jpg"])
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(title: "清水寺", rating: 5)])
            try folder.bringUpToDate(as: iPhone)
        }
    }

    /// `isCopy` is whether the file that comes is a copy of the one that would go there.
    @Test(arguments: ["IMG_0001.HEIC", "IMG_0001.MOV"], [false, true])
    func ORGANIZE_13_3_replacesNoFileThatComesAtTheLastMoment(name: String, isCopy: Bool) async throws {
        let run = try await moveTwoItems()
        let (folder, before) = (folder, folder.photoFiles)
        let place = "旅行/" + name
        let other = Meanwhile(before: { $0.moves(PhotoPath(place)) }) {
            if isCopy { try folder.copy(place, to: name) } else { try folder.photo(name, bytes: 55) }
        }

        let report = try folder.undo(run.id, onStep: { other.add($0) })

        #expect(other.happened)
        #expect(report.left == ["旅行/IMG_0001.HEIC"])
        var expected = before
        expected["IMG_0002.jpg"] = expected.removeValue(forKey: "旅行/IMG_0002.jpg")
        let came = try #require(folder.photoFiles[name])
        #expect(isCopy ? came.bytes == before[place]?.bytes : came.bytes.count == 55)
        #expect(came.number != before[place]?.number)
        expected[name] = came
        #expect(folder.photoFiles == expected)
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.HEIC": RecordValues(rating: 5)])
            try folder.bringUpToDate()
        }
    }

    /// Both photos got their tag together, so that only the photo that a record states tells the two records apart.
    @Test func ORGANIZE_13_3_leavesThePlaceToTheRecordOfAnotherPhoto() async throws {
        let (new, video, tagFile): (PhotoPath, PhotoPath, String) = (
            "旅行/IMG_0001.HEIC", "旅行/IMG_0001.MOV", "旅行/_photocase.json"
        )
        let (folder, phone) = (folder, try TestFolder())
        let restricted = RecordValues(tags: ["分級|限制級"])
        try folder.photo("匯入/IMG_0001.HEIC", bytes: 1200)
        try folder.photo("匯入/IMG_0001.MOV", bytes: 900)
        try folder.library().set("匯入/IMG_0001.HEIC", at: at("08:00")) { $0 = restricted }
        try phone.photo(new.path, bytes: 1500)
        try phone.library(as: iPhone).set(new, at: at("08:00")) { $0 = restricted }
        let brought = String(decoding: try #require(phone.data(tagFile)), as: UTF8.self)
        let run = try #require(try await folder.organize([["path": "匯入/IMG_0001.HEIC", "folder": "旅行"]]).run)
        try folder.setLocked(video.path, true)
        defer { try? folder.setLocked(video.path, false) }
        let drive = Meanwhile(before: { $0.moves(video) }) { try folder.write(brought, to: tagFile) }

        let report = try folder.undo(run.id, onStep: { drive.add($0) })

        #expect(drive.happened)
        #expect(report.left == [new])
        #expect(Set(folder.photoFiles.keys) == ["匯入/IMG_0001.HEIC", video.path])
        try folder.bringUpToDate()
        try folder.photo(new.path, bytes: 1500)
        for _ in 1...2 {
            #expect(try folder.allValues() == ["匯入/IMG_0001.HEIC": restricted, new.path: restricted])
            try folder.bringUpToDate()
        }
    }

    @Test func ORGANIZE_13_3_leavesAPhotoWhoseOldFolderIsAFileNow() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        let run = try #require(
            try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5]]).run)
        try folder.write("備忘", to: "匯入")
        let before = folder.photoFiles

        let report = try folder.undo(run.id)

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(folder.photoFiles == before)
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(rating: 5)])
            try folder.bringUpToDate()
        }
    }

    @Test func ORGANIZE_13_3_leavesARecordThatChangedWhereThePhotoStayed() async throws {
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.photo("封面.png", bytes: 700)
        let report = try await folder.organize([
            ["path": "IMG_0002.jpg", "folder": "旅行"], ["path": "封面.png", "title": "封面"],
        ])
        let run = try #require(report.run)
        try folder.library(as: iPhone).set("封面.png", at: at("10:30")) { $0.title = "夜景" }

        let undo = try folder.undo(run.id)

        #expect(undo.left == ["封面.png"])
        #expect(Set(folder.photoFiles.keys) == ["IMG_0002.jpg", "封面.png"])
        #expect(try folder.allValues() == ["封面.png": RecordValues(title: "夜景")])
    }

    /// The run gave both photos the same values, and the second has the first one's name now.
    @Test func ORGANIZE_13_3_leavesAnotherPhotoThatHasTheNameNow() async throws {
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.photo("封面.png", bytes: 700, modified: utc("2026-08-14T15:30:05.000Z"))
        try folder.photo("夜景.png", bytes: 700, modified: utc("2026-09-01T08:00:00.000Z"))
        try folder.library().set("夜景.png", at: at("08:00")) { $0.rating = 3 }
        let report = try await folder.organize([
            ["path": "IMG_0002.jpg", "folder": "旅行"], ["path": "封面.png", "rating": 5],
            ["path": "夜景.png", "rating": 5],
        ])
        let run = try #require(report.run)
        try folder.move("封面.png", to: "京都/封面.png")
        try folder.move("夜景.png", to: "封面.png")
        try folder.bringUpToDate()

        let undo = try folder.undo(run.id)

        #expect(Set(undo.left) == ["封面.png", "夜景.png"])
        #expect(Set(folder.photoFiles.keys) == ["IMG_0002.jpg", "京都/封面.png", "封面.png"])
        let rated = RecordValues(rating: 5)
        #expect(try folder.allValues() == ["京都/封面.png": rated, "封面.png": rated])
    }

    @Test func ORGANIZE_13_3_doesNothingWhenARunIsUndoneTwice() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        let run = try #require(
            try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行", "rating": 5]]).run)
        let first = try folder.undo(run.id)
        #expect(first.undo != nil)
        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg"])
        let (state, records) = (folder.state, try folder.allRecords())

        let second = try folder.undo(run.id, at: at("12:00"))

        #expect(second == UndoReport())
        #expect(folder.state == state)
        #expect(try folder.allRecords() == records)
    }

    /// The iPhone was cut off before one of the steps of the undo, and what it did has come to the MacBook.
    @Test func ORGANIZE_13_3_goesOnWithAnUndoThatAnotherDeviceBegan() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        let run = try #require(
            try await folder.organize([["path": "IMG_0001.jpg", "folder": "旅行", "rating": 5]]).run)
        let log = StepLog(folder)
        try folder.undo(run.id, as: iPhone, onStep: { log.add($0) })
        #expect(log.steps.count > 2)

        for folder in log.moments.map(\.copy) {
            try folder.bringUpToDate()
            #expect(try folder.undo(run.id, at: at("12:00")).left == [])
            #expect(Set(folder.photoFiles.keys) == ["IMG_0001.jpg"])
            #expect(try folder.allValues() == [:])
        }
    }

    @Test func ORGANIZE_13_3_undoesTheRestOnceAFileIsNoLongerLocked() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        let (folder, before) = (folder, folder.photoFiles)
        let run = try #require(
            try await folder.organize([
                ["path": "IMG_0001.jpg", "folder": "旅行", "rating": 5],
                ["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5],
            ]).run)
        try folder.setLocked("旅行/IMG_0001.jpg", true)
        defer { try? folder.setLocked("旅行/IMG_0001.jpg", false) }
        #expect(try folder.undo(run.id).left == ["旅行/IMG_0001.jpg"])
        try folder.setLocked("旅行/IMG_0001.jpg", false)

        let second = try folder.undo(run.id, at: at("12:00"))

        #expect(second.left == [])
        #expect(folder.photoFiles == before)
        #expect(try folder.allValues() == [:])
    }
}
