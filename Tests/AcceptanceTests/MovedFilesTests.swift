import Foundation
import PhotocaseCore
import Testing

/// A record follows its file when the file was renamed or moved outside the app.
@Suite struct MovedFilesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A record that must follow its file in every test, so a test that expects another record to stay where it
    /// is also shows that the library was brought up to date.
    func addControl() throws {
        try folder.photo("對照/新名.jpg", bytes: 4321)
        try folder.writeTagFile(in: "對照", [written("舊名.jpg", size: 4321, changed: at("08:00"), ["rating": 1])])
    }

    func controlFollowed(_ library: Library) throws -> Bool {
        try library.values(of: "對照/新名.jpg") == RecordValues(rating: 1)
    }

    // MARK: - Another name in the folder

    @Test func RECORDS_23_4_givesTheRecordToTheFileThatWasRenamed() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 1500)
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["tags": ["地點|京都"]])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        let expected = Record(
            filename: "清水寺.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        #expect(try library.record(of: "旅行/清水寺.jpg") == expected)
        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["清水寺.jpg"])
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(report.notMoved.isEmpty)
        #expect(!folder.hasLogs)
    }

    @Test func RECORDS_23_4_leavesTheRecordWhenTheOnlyFileOfThatSizeHasARecord() throws {
        try addControl()
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4]),
                written("清水寺.jpg", size: 1200, changed: at("09:00"), ["rating": 5]),
            ]
        )
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try controlFollowed(library))
        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_doesNotCountAFileWhoseRecordStatesATime() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/金閣寺.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4]),
                written("金閣寺.jpg", size: 1200, changed: at("08:00"), ["rating": 5]),
            ]
        )
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(rating: 4))
        #expect(try library.values(of: "旅行/金閣寺.jpg") == RecordValues(rating: 5))
        #expect(folder.writtenRecords(in: "旅行").count == 2)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_leavesARecordThatStatesNoSize() throws {
        try addControl()
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try controlFollowed(library))
        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(try library.record(of: "旅行/清水寺.jpg") == nil)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_givesTheRecordToAFileThatIsNotDownloaded() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/清水寺.jpg"])
        var library = try folder.library(as: macBook, in: drive)

        try library.bringUpToDate()

        let expected = Record(filename: "清水寺.jpg", size: 1200, values: RecordValues(rating: 4), changed: at("09:00"))
        #expect(try library.record(of: "旅行/清水寺.jpg") == expected)
    }

    @Test func RECORDS_23_4_doesNotCountAFileWhoseNameStartsWithADot() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/.暫存.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(rating: 4))
        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["清水寺.jpg"])
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_followsAFileWhoseNameChangedOnlyInCase() throws {
        // The Mac's volume answers to `IMG_0001.jpg` for this file; the folder lists it as `img_0001.jpg`.
        try folder.photo("旅行/img_0001.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["img_0001.jpg"])
        #expect(number(folder.writtenRecord("旅行/img_0001.jpg"), "rating") == 4)
        #expect(folder.writtenRecord("旅行/img_0001.jpg")?["changed"] as? String == "2026-12-20T09:00:00.000Z")
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_doesNotCountAnXMPFile() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/清水寺.xmp", bytes: 1200)
        try folder.photo("旅行/舊檔.XMP", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(rating: 4))
        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["清水寺.jpg"])
        #expect(report.notMoved.isEmpty)
    }

    /// A program can leave there what a photo was before it changed it. The last file had no photo's name before either.
    @Test func RECORDS_23_4_doesNotCountAFileThatIsNoPhotoByItsName() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0001.jpg.bak", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg.bak", bytes: 1500)
        try folder.photo("底片/海邊.pef", bytes: 1700)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 1])])
        try folder.writeTagFile(in: "京都", [written("IMG_0002.jpg", size: 1500, changed: at("09:00"), ["rating": 2])])
        try folder.writeTagFile(in: "底片", [written("底片.pef", size: 1700, changed: at("09:00"), ["rating": 3])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(
            try folder.allValues() == [
                "旅行/清水寺.jpg": RecordValues(rating: 1), "京都/IMG_0002.jpg": RecordValues(rating: 2),
                "底片/海邊.pef": RecordValues(rating: 3),
            ])
        #expect(report.notMoved.isEmpty)
    }

    // MARK: - Another folder

    @Test func RECORDS_23_4_movesTheRecordToTheFolderTheFileWasMovedTo() throws {
        try folder.photo("旅行/京都/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["tags": ["地點|京都"]])])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        #expect(try library.record(of: "旅行/京都/IMG_0001.jpg") == expected)
        #expect(folder.tagFiles == ["_photocase.json", "旅行/京都/_photocase.json"])
        #expect(folder.json("_photocase.json") != nil)
        #expect(folder.writtenRecords().isEmpty)
        #expect(report.notMoved.isEmpty)
        #expect(!folder.hasLogs)
    }

    @Test func RECORDS_23_4_keepsTheRecordWhenTheOtherTagFileCannotBeWritten() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("_photocase.json"))
        var library = try folder.library(as: macBook)

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
        }
        #expect(folder.data("_photocase.json") == before)

        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 4))
        #expect(folder.writtenRecords().isEmpty)
    }

    /// Each folder gets one record and loses the other. Whichever is written first, no write may take the only record of a photo.
    @Test(arguments: ["京都", "旅行"])
    func RECORDS_23_4_keepsBothRecordsOfPhotosThatExchangedTheirFolders(locked: String) throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("京都/IMG_0002.jpg", bytes: 900, modified: shot)
        for (place, name, size, rating) in [("京都", "IMG_0001.jpg", 1200, 4), ("旅行", "IMG_0002.jpg", 900, 2)] {
            let values: [String: Any] = [
                "photo": "\(place)/\(name)/\(size)/2026-08-14T15:30:05.000Z", "modified": stamp(shot), "rating": rating,
            ]
            try folder.writeTagFile(in: place, [written(name, size: size, changed: at("09:00"), values)])
        }
        var library = try folder.library(as: macBook)

        try folder.withPermissions(0o555, on: locked) {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
        }
        #expect(number(folder.writtenRecord("京都/IMG_0001.jpg"), "rating") == 4)
        #expect(number(folder.writtenRecord("旅行/IMG_0002.jpg"), "rating") == 2)

        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 4))
        #expect(try library.values(of: "京都/IMG_0002.jpg") == RecordValues(rating: 2))
    }

    /// The files came before the tag files, and a first record says less than what somebody recorded.
    @Test func RECORDS_23_4_followsAPhotoWhoseFirstRecordWasReadBeforeItsOwnCame() throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        let size = try folder.fixture("tagged.jpg", to: "旅行/清水寺.jpg")
        try folder.setModified("旅行/清水寺.jpg", shot)
        var library = try folder.library(as: macBook)
        try library.bringUpToDate()
        try #require(try library.values(of: "旅行/清水寺.jpg") == carriedByTaggedFiles)
        let own: [String: Any] = [
            "photo": "匯入/IMG_0001.jpg/\(size)/2026-08-14T15:30:05.000Z", "modified": stamp(shot),
            "tags": ["分級|限制級"],
        ]
        try folder.writeTagFile(in: "匯入", [written("IMG_0001.jpg", size: size, changed: at("09:00"), own)])

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(tags: ["分級|限制級"]))
        #expect(report.notMoved.isEmpty)

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: shot + 3600)
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(tags: ["分級|限制級"]))
        #expect(folder.writtenRecords(in: "匯入").isEmpty)
    }

    @Test func RECORDS_23_4_leavesTheRecordWhenTheFileElsewhereHasAnotherName() throws {
        try addControl()
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try controlFollowed(library))
        #expect(folder.data("_photocase.json") == before)
        #expect(try library.record(of: "旅行/清水寺.jpg") == nil)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_23_4_leavesTheRecordWhenTheFileElsewhereHasARecord() throws {
        try addControl()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 3])])
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 5])])
        let top = try #require(folder.data("_photocase.json"))
        let travel = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try controlFollowed(library))
        #expect(folder.data("_photocase.json") == top)
        #expect(folder.data("旅行/_photocase.json") == travel)
        #expect(report.notMoved.isEmpty)
    }

    // MARK: - More than one file could take the record

    @Test func RECORDS_25_4_leavesAndReportsARecordThatTwoFilesInTheFolderCouldTake() throws {
        try folder.photo("旅行/a.jpg", bytes: 1200)
        try folder.photo("旅行/b.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.count == 1)
        #expect(report.notMoved.first?.record == "旅行/IMG_0001.jpg")
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/a.jpg", "旅行/b.jpg"])
        #expect(folder.data("旅行/_photocase.json") == before)
    }

    /// With the size alone, or with the time that both files have too.
    @Test(arguments: [false, true])
    func RECORDS_25_4_leavesARecordWhenOneOfTheFilesGetsAFirstRecordMeanwhile(statesTheTime: Bool) throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        let size = try folder.fixture("tagged.jpg", to: "旅行/a.jpg")
        try folder.setModified("旅行/a.jpg", shot)
        try folder.photo("旅行/b.jpg", bytes: size, modified: shot)
        let values: [String: Any] = statesTheTime ? ["rating": 5, "modified": stamp(shot)] : ["rating": 5]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: size, changed: at("09:00"), values)])
        var library = try folder.library(as: macBook)

        for time in 1...3 {
            let report = try library.bringUpToDate()

            #expect(report.notMoved.map(\.record) == ["旅行/IMG_0001.jpg"], "time \(time)")
            #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/a.jpg", "旅行/b.jpg"], "time \(time)")
            #expect(number(folder.writtenRecord("旅行/IMG_0001.jpg"), "rating") == 5, "time \(time)")
            #expect(try library.values(of: "旅行/a.jpg") == carriedByTaggedFiles, "time \(time)")
            #expect(try library.record(of: "旅行/b.jpg") == nil, "time \(time)")
        }
    }

    @Test func RECORDS_25_4_leavesARecordThatTwoFilesWithFirstRecordsCouldTake() throws {
        try folder.photo("旅行/a.jpg", bytes: 1200)
        try folder.photo("旅行/b.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 5]),
                written("a.jpg", size: 1200, ["rating": 1]),
                written("b.jpg", size: 1200, ["rating": 2]),
            ]
        )
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.map(\.record) == ["旅行/IMG_0001.jpg"])
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/a.jpg", "旅行/b.jpg"])
        #expect(folder.data("旅行/_photocase.json") == before)
    }

    @Test func RECORDS_25_4_leavesAndReportsARecordWhenTheOnlyFileHasAFirstRecord() throws {
        try folder.photo("旅行/a.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 5]),
                written("a.jpg", size: 1200, ["rating": 1]),
            ]
        )
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.map(\.record) == ["旅行/IMG_0001.jpg"])
        #expect(report.notMoved.first?.couldTake == ["旅行/a.jpg"])
        #expect(folder.data("旅行/_photocase.json") == before)
    }

    @Test func RECORDS_25_4_leavesARecordWhenOneOfTheFilesElsewhereHasAFirstRecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 5])])
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, ["rating": 1])])
        let before = try #require(folder.data("_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.map(\.record) == ["IMG_0001.jpg"])
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/IMG_0001.jpg", "備份/IMG_0001.jpg"])
        #expect(folder.data("_photocase.json") == before)
        #expect(try library.record(of: "備份/IMG_0001.jpg") == nil)
    }

    @Test func RECORDS_25_4_leavesAndReportsARecordThatTwoFilesElsewhereCouldTake() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.count == 1)
        #expect(report.notMoved.first?.record == "IMG_0001.jpg")
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/IMG_0001.jpg", "備份/IMG_0001.jpg"])
        #expect(folder.data("_photocase.json") == before)
        #expect(folder.tagFiles == ["_photocase.json"])
    }

    @Test func RECORDS_25_4_leavesAndReportsARecordThatAFileInItsFolderAndAFileElsewhereCouldTake() throws {
        try folder.photo("封面.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(report.notMoved.count == 1)
        #expect(report.notMoved.first?.record == "IMG_0001.jpg")
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["封面.jpg", "旅行/IMG_0001.jpg"])
        #expect(folder.data("_photocase.json") == before)
        #expect(folder.tagFiles == ["_photocase.json"])
    }

    @Test func RECORDS_25_4_leavesAndReportsTwoRecordsInTwoFoldersThatCouldTakeOneFile() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        try folder.writeTagFile(in: "京都", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 5])])
        let top = try #require(folder.data("_photocase.json"))
        let kyoto = try #require(folder.data("京都/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(Set(report.notMoved.map(\.record)) == ["IMG_0001.jpg", "京都/IMG_0001.jpg"])
        #expect(report.notMoved.count == 2)
        #expect(report.notMoved.allSatisfy { $0.couldTake == ["旅行/IMG_0001.jpg"] })
        #expect(folder.data("_photocase.json") == top)
        #expect(folder.data("京都/_photocase.json") == kyoto)
        #expect(folder.tagFiles == ["_photocase.json", "京都/_photocase.json"])
    }

    @Test func RECORDS_25_4_leavesAndReportsTwoRecordsThatCouldTakeOneFile() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4]),
                written("IMG_0002.jpg", size: 1200, changed: at("09:00"), ["rating": 5]),
            ]
        )
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(Set(report.notMoved.map(\.record)) == ["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"])
        #expect(report.notMoved.count == 2)
        #expect(report.notMoved.allSatisfy { $0.couldTake == ["旅行/清水寺.jpg"] })
        #expect(folder.data("旅行/_photocase.json") == before)
    }

    @Test func RECORDS_25_4_reportsNothingWhenNoFileCouldTakeTheRecord() throws {
        try addControl()
        try folder.photo("旅行/清水寺.jpg", bytes: 1500)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try controlFollowed(library))
        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(report.notMoved.isEmpty)
    }
}
