import Foundation
import PhotocaseCore
import Testing

/// Every photo has an identifier, by which its record and the changes in the logs find it wherever it goes.
@Suite struct PhotoIdentifiersTests {
    let folder: TestFolder
    let shot = utc("2026-08-14T15:30:05.000Z")
    let another = utc("2026-09-01T08:00:00.000Z")
    let restricted: TagPath = "分級|限制級"
    /// The identifier of `匯入/IMG_0001.jpg` as it is at the beginning.
    let first = "匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"

    init() throws {
        folder = try TestFolder()
        try folder.setTags(["分級|限制級"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
    }

    func expect(_ values: [String: RecordValues], sourceLocation: SourceLocation = #_sourceLocation) throws {
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == values, sourceLocation: sourceLocation)
        }
    }

    // MARK: - What records and logs state

    @Test func RECORDS_2_2_statesTheSameIdentifierWhereverThePhotoGoes() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["modified"] as? String == stamp(shot))

        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.title = "清水寺" }
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["photo"] as? String == first + "/2")
        try expect([
            "旅行/IMG_0001.jpg": RecordValues(title: "清水寺", rating: 4), "匯入/IMG_0001.jpg": RecordValues(rating: 2),
        ])
    }

    @Test func RECORDS_15_2_statesWhichPhotoAnEntryIsAbout() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let entries = try folder.logLines(macBook).flatMap { entries($0) }

        #expect(entries.map { $0["photo"] as? String } == [first, first])
        // The second time, the library holds another file that is just like it.
        #expect(entries.map { $0["hasCopy"] as? Bool ?? false } == [false, true])
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["hasCopy"] == nil)
    }

    @Test func RECORDS_38_1_statesWhichPhotoAMoveIsAbout() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], at: at("11:00"))

        let lines = try folder.logLines(macBook)

        #expect(lines.flatMap { moves($0) }.map { $0["photo"] as? String } == [first, first])
        #expect(entries(lines.last).map { $0["photo"] as? String } == [first])
        #expect(folder.writtenRecord("京都/IMG_0001.jpg")?["photo"] as? String == first)
    }

    // MARK: - Photos that are moved by hand

    @Test func RECORDS_23_2_leavesNoRatingToTheNextPhotoOfTheName() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    @Test func RECORDS_23_2_followsPhotosOfOneSecondByTheirNames() throws {
        let names = ["DSC00001.ARW", "DSC00002.ARW", "DSC00003.ARW"]
        for (rating, name) in zip(1..., names) {
            try folder.photo("匯入/" + name, bytes: 1400, modified: shot)
            try folder.library().set(PhotoPath("匯入/" + name), at: at("09:00")) { $0.rating = rating }
        }
        for name in names { try folder.move("匯入/" + name, to: "旅行/" + name) }

        try expect([
            "旅行/DSC00001.ARW": RecordValues(rating: 1), "旅行/DSC00002.ARW": RecordValues(rating: 2),
            "旅行/DSC00003.ARW": RecordValues(rating: 3),
        ])
        #expect(folder.writtenRecords(in: "匯入").isEmpty)
    }

    @Test func RECORDS_23_2_keepsTheNewestValuesOfAPhotoThatComesBack() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.tags = [restricted] }
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")
        try folder.remove("旅行/_photocase.json")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 4)])
    }

    /// Another folder and another name at once, which only the modification time tells from any other file of the size.
    @Test(arguments: ["same", "another", "none"])
    func RECORDS_23_2_followsAFileToAnotherFolderAndNameByItsTime(stated: String) throws {
        let modified = ["same": stamp(shot), "another": stamp(another)][stated]
        var record = written("IMG_0009.jpg", size: 1200, changed: at("09:00"), ["rating": 4])
        record["modified"] = modified
        try folder.writeTagFile([record])

        try expect([stated == "same" ? "匯入/IMG_0001.jpg" : "IMG_0009.jpg": RecordValues(rating: 4)])
    }

    // MARK: - Two devices

    @Test(arguments: ["2026-08-14T15:30:04.000Z", "2026-08-14T15:30:06.000Z"])
    func RECORDS_23_2_knowsAPhotoWhoseTimeAVolumeCut(there: String) async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.setModified("旅行/IMG_0001.jpg", utc(there))
        try folder.remove("旅行/_photocase.json")

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The `iPhone` sees that time, and has not heard of the run.
    @Test(arguments: ["2026-08-14T15:30:04.000Z", "2026-08-14T15:30:06.000Z"])
    func RECORDS_23_2_knowsAPhotoThatADeviceNamesWithATimeThatWasCut(there: String) async throws {
        let phone = try folder.copyOfLibrary()
        try phone.setModified("匯入/IMG_0001.jpg", utc(there))
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    @Test func RECORDS_23_2_keepsTheIdentifierOfAPhotoThatAnotherProgramChanges() async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: another)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.library().set("旅行/IMG_0001.jpg", at: at("11:00")) { $0.rating = 1 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(entries(try folder.logLines(macBook).last).first?["photo"] as? String == first)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 1)])
    }

    /// By its clock, the phone moved the photo on before the Mac had moved it there.
    @Test func RECORDS_23_2_followsAPhotoThroughRunsWhoseClocksDisagree() async throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        let tablet = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize(
            [["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], at: at("09:59"), as: iPhone)
        try tablet.library(as: iPad).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }

        try folder.take(iPad, from: tablet, tagFilesIn: ["匯入"])

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The other photo is gone again, its record is there before the log, and the clock behind it is an hour late.
    @Test func RECORDS_23_2_givesAPhotoNothingOfTheNextOneOfItsName() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        let phone = try folder.copyOfLibrary()
        try phone.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 1 }

        try folder.write(try #require(phone.text("匯入/_photocase.json")), to: "匯入/_photocase.json")

        try folder.bringUpToDate()
        #expect(try folder.allValues()["旅行/IMG_0001.jpg"] == RecordValues(tags: [restricted]))
    }

    @Test(arguments: [false, true])
    func RECORDS_23_2_knowsAPhotoThatTwoDevicesMoved(driveKeepsTheFirst: Bool) async throws {
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5]], at: at("10:00"))
        try await phone.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "京都", "tags": ["分級|限制級"]]], at: at("10:05"), as: iPhone)

        if !driveKeepsTheFirst { try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg") }
        try folder.take(iPhone, from: phone, tagFilesIn: ["京都"])

        try expect([
            (driveKeepsTheFirst ? "旅行" : "京都") + "/IMG_0001.jpg": RecordValues(tags: [restricted])
        ])
        #expect(folder.writtenRecords(in: driveKeepsTheFirst ? "京都" : "旅行").isEmpty)
    }

    /// The drive has the phone's photo first, and gives the Mac's another name.
    @Test func RECORDS_23_2_tellsTwoPhotosApartThatTwoDevicesGaveOneName() async throws {
        let phone = try folder.copyOfLibrary()
        try phone.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])

        try folder.move("旅行/IMG_0001.jpg", to: "旅行/IMG_0001 (1).jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001 (1).jpg": RecordValues(tags: [restricted])])
    }

    // MARK: - Copies

    @Test func RECORDS_23_2_givesAPhotoNothingOfACopyThatIsDeleted() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:50")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library(as: iPhone).set("備份/IMG_0001.jpg", at: at("10:00")) { $0.rating = 1 }
        #expect(entries(try folder.logLines(iPhone).last).first?["hasCopy"] as? Bool == true)

        try folder.remove("備份/IMG_0001.jpg")
        try folder.remove("匯入/_photocase.json")

        try folder.bringUpToDate()
        #expect(try folder.allValues()["匯入/IMG_0001.jpg"] == RecordValues(tags: [restricted], rating: 5))
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["changed"] as? String == stamp(at("09:00")))
    }

    /// One of the two names comes before `匯入`, and one after it.
    @Test(arguments: ["備份", "複本"])
    func RECORDS_41_1_givesACopiedFolderRecordsOfItsOwn(copy: String) throws {
        try #require("備份/" < "匯入/" && "匯入/" < "複本/")
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try FileManager.default.copyItem(
            at: folder.url.appendingPathComponent("匯入"), to: folder.url.appendingPathComponent(copy))
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let rated = RecordValues(tags: [restricted], rating: 5)
        try expect(["匯入/IMG_0001.jpg": rated, copy + "/IMG_0001.jpg": RecordValues(tags: [restricted])])
        let identifiers = ["匯入/IMG_0001.jpg", copy + "/IMG_0001.jpg"].map {
            folder.writtenRecord(PhotoPath($0))?["photo"] as? String
        }
        #expect(identifiers.allSatisfy { $0 != nil } && identifiers[0] != identifiers[1])

        try folder.library().set(PhotoPath(copy + "/IMG_0001.jpg"), at: at("11:00")) { $0.rating = 1 }
        try expect(["匯入/IMG_0001.jpg": rated, copy + "/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 1)])
    }

    // MARK: - What a run leaves

    @Test func RECORDS_42_1_takesBackInTheLogWhatARunLeaves() async throws {
        try folder.photo("封面.png", bytes: 700)
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("封面.png", at: at("09:55")) { $0.tags = [restricted] }
        try folder.setLocked("匯入/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("匯入/IMG_0001.jpg", false) }
        let drive = Meanwhile(before: { $0.moves("匯入/IMG_0001.jpg") }) {
            try folder.take(iPhone, from: phone, tagFilesIn: [""])
        }

        let report = try await folder.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5], ["path": "封面.png", "rating": 5]],
            onStep: { drive.add($0) })

        #expect(drive.happened)
        #expect(report.left.map(\.photo) == ["匯入/IMG_0001.jpg", "封面.png"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.last?["undoes"] as? String == report.run?.id)
        let back = moves(lines.last)
        #expect(back.map { $0["folder"] as? String } == ["旅行"] && back.map { $0["toFolder"] as? String } == ["匯入"])
        #expect(entries(lines.last).map { number($0["before"], "rating") } == [5, 5])
        #expect(entries(lines.last).map { number($0["after"], "rating") ?? 0 } == [0, 0])
        try expect(["封面.png": RecordValues(tags: [restricted])])

        try folder.setLocked("匯入/IMG_0001.jpg", false)
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("11:00"))
        #expect(folder.contents.contains("旅行/IMG_0001.jpg"))
        try expect(["封面.png": RecordValues(tags: [restricted])])
    }

    /// The app has the library open, and applies the line of the run before the run comes to its photos.
    @Test func RECORDS_42_1_takesBackWhatTheAppHasAppliedAlready() async throws {
        try folder.photo("封面.png", bytes: 700)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("封面.png", at: at("09:55")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        try folder.setLocked("匯入/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("匯入/IMG_0001.jpg", false) }
        let app = Meanwhile(before: { $0 != .log }) {
            try folder.take(iPhone, from: phone, tagFilesIn: [""])
            try folder.bringUpToDate(as: iPhone)
        }

        let report = try await folder.organize(
            [
                ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5], ["path": "封面.png", "rating": 5],
                ["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5],
            ], onStep: { app.add($0) })

        #expect(app.happened)
        #expect(report.left.map(\.photo) == ["匯入/IMG_0001.jpg", "封面.png"])
        let left = ["匯入/IMG_0001.jpg": RecordValues(title: "清水寺"), "封面.png": RecordValues(tags: [restricted])]
        try expect(left.merging(["旅行/IMG_0002.jpg": RecordValues(rating: 5)]) { $1 })

        // An undo of the run puts back the third, and says nothing of the two that the run left.
        let undo = try folder.undo(try #require(report.run).id)
        #expect(undo.left == [])
        #expect(Set(folder.photoFiles.keys) == ["匯入/IMG_0001.jpg", "封面.png", "IMG_0002.jpg"])
        try expect(left)
    }
}
