import Foundation
import PhotocaseCore
import Testing

/// The tag file of a folder: where it is, what a record holds, and how it is written and read.
@Suite struct TagFileTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - One tag file in each folder that has records

    @Test func RECORDS_1_1_keepsTheFirstRecordOfAFolderInItsTagFile() throws {
        try folder.photo("旅行/京都/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()

        try library.set("旅行/京都/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }

        let records = folder.writtenRecords(in: "旅行/京都")
        #expect(records.count == 1)
        #expect(records.first?["filename"] as? String == "IMG_0001.jpg")
        #expect(folder.isHidden("旅行/京都/_photocase.json") == false)
        #expect(folder.tagFiles == ["旅行/京都/_photocase.json"])
    }

    @Test func RECORDS_1_1_keepsTheRecordsOfTheLibrarysOwnFolderBesideItsPhotos() throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.set("IMG_0001.jpg", at: at("09:00")) { $0.tags = ["待整理"] }

        #expect(folder.writtenRecords().map { $0["filename"] as? String } == ["IMG_0001.jpg"])
        #expect(folder.tagFiles == ["_photocase.json"])
    }

    @Test func RECORDS_1_1_keepsOneRecordForEachPhoto() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try library.set("旅行/IMG_0002.jpg", at: at("09:01")) { $0.tags = ["地點|奈良"] }
        try library.set("旅行/IMG_0001.jpg", at: at("09:02")) { $0.rating = 5 }

        let records = folder.writtenRecords(in: "旅行")
        #expect(records.count == 2)
        #expect(Set(records.compactMap { $0["filename"] as? String }) == ["IMG_0001.jpg", "IMG_0002.jpg"])
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"], rating: 5))
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(tags: ["地點|奈良"]))
    }

    @Test func RECORDS_1_1_readsATagFileWrittenByHand() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.write(
            #"{"records": [{"filename": "IMG_0001.jpg", "tags": ["地點|京都"], "rating": 4}]}"#,
            to: "旅行/_photocase.json"
        )
        let library = try folder.library()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"], rating: 4))
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(try library.records(in: "旅行").map(\.filename) == ["IMG_0001.jpg"])
    }

    @Test func RECORDS_1_1_findsARecordWhoseFilenameIsWrittenWithCombiningCharacters() throws {
        // ポ as one character in the file's name, and as ホ followed by U+309A in the tag file.
        let composed = "\u{30DD}スター.png"
        let decomposed = "\u{30DB}\u{309A}スター.png"
        try folder.photo("旅行/\(composed)", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written(decomposed, size: 1200, changed: at("09:00"), ["rating": 3])])
        let library = try folder.library()

        #expect(try library.values(of: PhotoPath(folder: "旅行", filename: composed)) == RecordValues(rating: 3))
        try library.set(PhotoPath(folder: "旅行", filename: composed), at: at("10:00")) { $0.rating = 5 }

        #expect(try library.values(of: PhotoPath(folder: "旅行", filename: composed)) == RecordValues(rating: 5))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
    }

    @Test func RECORDS_1_1_writesNoTagFileUntilAFolderHasARecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(folder.contents == ["旅行/", "旅行/IMG_0001.jpg"])

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
    }

    // MARK: - What a record holds

    @Test func RECORDS_2_2_keepsEveryFieldOfARecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()
        let values = RecordValues(
            tags: ["角色|原神|雷電將軍", "地點|京都"],
            title: "稻妻的雷",
            description: "官方插畫",
            rating: 4,
            source: "https://example.com/art/1"
        )

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0 = values }

        let record = try #require(folder.writtenRecord("旅行/IMG_0001.jpg"))
        #expect(record["filename"] as? String == "IMG_0001.jpg")
        #expect(number(record, "size") == 1200)
        #expect(record["tags"] as? [String] == ["角色|原神|雷電將軍", "地點|京都"])
        #expect(record["title"] as? String == "稻妻的雷")
        #expect(record["description"] as? String == "官方插畫")
        #expect(number(record, "rating") == 4)
        #expect(record["source"] as? String == "https://example.com/art/1")
        #expect(record["changed"] as? String == "2026-12-20T09:00:00.000Z")
        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(try folder.library().record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_2_2_readsWhatARecordDoesNotStateAsEmpty() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.write(#"{"records": [{"filename": "IMG_0001.jpg"}]}"#, to: "旅行/_photocase.json")
        let library = try folder.library()

        let expected = Record(filename: "IMG_0001.jpg", size: nil, values: RecordValues(), changed: nil)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_2_2_readsTimesWrittenByHand() throws {
        for name in ["a.jpg", "b.jpg", "c.jpg"] {
            try folder.photo("旅行/\(name)", bytes: 1200)
        }
        try folder.write(
            """
            {"records": [
              {"filename": "a.jpg", "rating": 1, "changed": "2026-12-20T09:00:00Z"},
              {"filename": "b.jpg", "rating": 2, "changed": "2026-12-20T17:00:00.250+08:00"},
              {"filename": "c.jpg", "rating": 3, "changed": "2026-12-20T09:00:00.250Z"}
            ]}
            """,
            to: "旅行/_photocase.json"
        )
        let library = try folder.library()

        #expect(try library.record(of: "旅行/a.jpg")?.changed.map(stamp) == "2026-12-20T09:00:00.000Z")
        #expect(try library.record(of: "旅行/b.jpg")?.changed.map(stamp) == "2026-12-20T09:00:00.250Z")
        #expect(try library.record(of: "旅行/c.jpg")?.changed.map(stamp) == "2026-12-20T09:00:00.250Z")
    }

    // MARK: - Replaced in one step, starting from the file as it is

    @Test func RECORDS_3_1_letsAReaderThatOpenedTheFileBeforeAChangeReadAllOfIt() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        let before = try #require(folder.data("旅行/_photocase.json"))
        let reader = try FileHandle(forReadingFrom: folder.url.appendingPathComponent("旅行/_photocase.json"))
        defer { try? reader.close() }
        let library = try folder.library()

        try library.set("旅行/IMG_0002.jpg", at: at("10:00")) { $0.tags = ["地點|京都"] }

        #expect(try reader.readToEnd() == before)
        #expect(folder.writtenRecords(in: "旅行").count == 2)
    }

    @Test func RECORDS_3_1_keepsARecordAnotherProgramWroteAfterTheLibraryWasOpened() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        _ = try library.records(in: "旅行")

        var records = folder.writtenRecords(in: "旅行")
        records.append(written("IMG_0002.jpg", size: 800, changed: at("09:30"), ["title": "夜景"]))
        try folder.writeTagFile(in: "旅行", records)
        try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        #expect(folder.writtenRecords(in: "旅行").count == 2)
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(title: "夜景"))
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"], rating: 5))
    }

    @Test func RECORDS_3_1_leavesNoOtherFileInTheFolder() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try library.set("旅行/IMG_0002.jpg", at: at("09:01")) { $0.tags = ["地點|奈良"] }

        let inFolder = folder.contents.filter { $0.hasPrefix("旅行/") && $0 != "旅行/" }
        #expect(inFolder == ["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg", "旅行/_photocase.json"])
    }

    // MARK: - Fields the core does not recognize

    @Test func RECORDS_4_2_keepsUnrecognizedFieldsAtTheTopAndInEachRecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.write(
            """
            {"x-folder": {"note": "手動整理過"}, "records": [
              {"filename": "IMG_0001.jpg", "x-agent": {"run": 3}, "tags": ["地點|京都"]},
              {"filename": "IMG_0002.jpg", "x-agent": {"run": 4}}
            ]}
            """,
            to: "旅行/_photocase.json"
        )
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }

        let file = try #require(folder.json("旅行/_photocase.json"))
        #expect(file["x-folder"] as? NSDictionary == ["note": "手動整理過"])
        #expect(number(folder.writtenRecord("旅行/IMG_0001.jpg"), "rating") == 5)
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["x-agent"] as? NSDictionary == ["run": 3])
        #expect(folder.writtenRecord("旅行/IMG_0002.jpg")?["x-agent"] as? NSDictionary == ["run": 4])
    }

    @Test func RECORDS_4_2_keepsARecordsUnrecognizedFieldsWhenItIsGivenToAnotherFile() throws {
        try folder.photo("旅行/京都塔.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["x-agent": ["run": 3], "rating": 4])]
        )
        var library = try folder.library()

        try library.bringUpToDate()

        #expect(folder.writtenRecord("旅行/京都塔.jpg")?["x-agent"] as? NSDictionary == ["run": 3])
    }

    @Test func RECORDS_4_2_keepsARecordsUnrecognizedFieldsWhenItMovesToAnotherFolder() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(
            [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["x-agent": ["run": 3], "rating": 4])],
            top: ["x-folder": 1]
        )
        try folder.writeTagFile(in: "旅行", [], top: ["x-folder": 2])
        var library = try folder.library()

        try library.bringUpToDate()

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["x-agent"] as? NSDictionary == ["run": 3])
        #expect(number(folder.json("旅行/_photocase.json"), "x-folder") == 2)
        #expect(number(folder.json("_photocase.json"), "x-folder") == 1)
    }

    @Test func RECORDS_4_2_keepsTheUnrecognizedFieldsOfTheRecordThatWinsAMerge() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["x-agent": "old", "rating": 1])],
            top: ["x-folder": "mine"]
        )
        let drive = TestCloudDrive(folder)
        drive.keep(
            jsonText([
                "x-folder": "theirs",
                "x-theirs": ["n": 1],
                "records": [
                    written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["x-agent": "new", "rating": 2])
                ],
            ]),
            asVersion: "v1",
            of: "旅行/_photocase.json"
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["x-agent"] as? String == "new")
        #expect(folder.json("旅行/_photocase.json")?["x-folder"] as? String == "mine")
        #expect(number(folder.json("旅行/_photocase.json")?["x-theirs"], "n") == 1)
    }

    /// A record of a device that had not heard of the field, and two older ones of devices that know it.
    @Test(arguments: [true, false])
    func RECORDS_4_2_givesALaterRecordTheFieldOfTheOtherVersion(isLaterHere: Bool) throws {
        let modified = utc("2026-08-14T15:30:05.000Z")
        for name in ["IMG_0001.jpg", "IMG_0002.jpg"] {
            try folder.photo("旅行/\(name)", bytes: 1200, modified: modified)
        }
        // The photo that had the second name before was another one.
        func record(_ name: String, of size: Int, _ time: String, _ values: [String: Any]) -> [String: Any] {
            let photo = "旅行/\(name)/\(size)/\(stamp(modified))"
            return written(name, size: size, changed: at(time), values.merging(["photo": photo]) { $1 })
        }
        let later = ["IMG_0001.jpg", "IMG_0002.jpg"].map { record($0, of: 1200, "10:00", ["rating": 5]) }
        let older = [("IMG_0001.jpg", 1200), ("IMG_0002.jpg", 800)].map {
            record($0, of: $1, "09:00", ["rating": 3, "x-people": ["小明"]])
        }
        try folder.writeTagFile(in: "旅行", isLaterHere ? later : older)
        let oldest = record("IMG_0001.jpg", of: 1200, "08:00", ["rating": 1, "x-people": ["外婆"]])
        let drive = TestCloudDrive(folder)
        drive.keep(jsonText(["records": [oldest]]), asVersion: "v0", of: "旅行/_photocase.json")
        drive.keep(jsonText(["records": isLaterHere ? older : later]), asVersion: "v1", of: "旅行/_photocase.json")
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        for (name, people) in [("IMG_0001.jpg", ["小明"]), ("IMG_0002.jpg", nil)] {
            let record = folder.writtenRecord(PhotoPath(folder: "旅行", filename: name))
            #expect(number(record, "rating") == 5)
            #expect(record?["changed"] as? String == stamp(at("10:00")))
            #expect(record?["x-people"] as? [String] == people)
        }
        #expect(drive.versions(of: "旅行/_photocase.json").isEmpty)
    }

    /// The device that knows the field had not heard that the photo was moved, and its tag file comes last.
    @Test func RECORDS_4_2_givesTheRecordAFieldOfTheOneInAnotherFolder() throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 3 }
        var record = try #require(folder.writtenRecord("匯入/IMG_0001.jpg"))
        record["x-people"] = ["小明"]
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.library().set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }
        try folder.writeTagFile(in: "匯入", [record])

        try folder.bringUpToDate()

        let now = folder.writtenRecord("旅行/IMG_0001.jpg")
        #expect(number(now, "rating") == 5)
        #expect(now?["changed"] as? String == stamp(at("10:00")))
        #expect(now?["x-people"] as? [String] == ["小明"])
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg") == nil)
    }

    /// The log of the device that knows the field has come, and its tag file has not, or never will.
    @Test(arguments: [("09:00", 3, "10:00", 5), ("10:00", 5, "10:00", 5), ("11:00", 4, "11:00", 4)])
    func RECORDS_4_2_givesTheRecordAFieldThatOnlyALogStates(
        changed: String, rating: Int, changedThen: String, ratingThen: Int
    ) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at(changed), ["rating": rating])])
        let entry = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), after: ["rating": 5, "x-people": ["小明"]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("10:00"), [entry])])
        let logs = folder.files(under: "_photocase/logs")
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        let record = folder.writtenRecord("旅行/IMG_0001.jpg")
        #expect(record?["x-people"] as? [String] == ["小明"])
        #expect(number(record, "rating") == ratingThen)
        #expect(record?["changed"] as? String == stamp(at(changedThen)))
        #expect(folder.files(under: "_photocase/logs") == logs)
    }

    @Test(arguments: [true, false])
    func RECORDS_4_2_givesTheRecordTheNewestValueOfEachField(statesIt: Bool) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let own: [String: Any] = statesIt ? ["rating": 5, "x-people": ["外婆"]] : ["rating": 5]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("11:00"), own)])
        let first = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"),
            after: ["rating": 3, "x-people": ["小明"], "x-place": "京都"])
        let second = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["rating": 3],
            after: ["rating": 4, "x-people": ["小華"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("09:00"), [first]), logLine(id: "p2", time: at("10:00"), [second])])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        let record = folder.writtenRecord("旅行/IMG_0001.jpg")
        #expect(record?["x-place"] as? String == "京都")
        #expect(record?["x-people"] as? [String] == (statesIt ? ["外婆"] : ["小華"]))
        #expect(number(record, "rating") == 5)
        #expect(record?["changed"] as? String == stamp(at("11:00")))
    }

    @Test func RECORDS_4_2_givesTheRecordAFieldOfTheOneThatAMoveStates() throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("11:00"), ["rating": 5])])
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 3, "x-people": ["小明"]])
        let move = loggedMove(
            "匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg", size: 1200, modified: shot, record: record)
        try folder.writeLog(iPhone, [runLine(id: "run", time: at("09:00"), moves: [move])])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(number(folder.writtenRecord("旅行/IMG_0001.jpg"), "rating") == 5)
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["x-people"] as? [String] == ["小明"])
    }

    // MARK: - A tag file that cannot be read

    @Test func RECORDS_5_1_reportsATagFileThatIsNotJSONAndLeavesIt() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
        let library = try folder.library()

        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.record(of: "旅行/IMG_0001.jpg")
        }
        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        }
        #expect(folder.text("旅行/_photocase.json") == #"{"records": ["#)
        #expect(!folder.hasLogs)
    }

    @Test(arguments: [
        #"["IMG_0001.jpg"]"#,
        #"{"records": {"IMG_0001.jpg": {}}}"#,
        #"{"records": [{"tags": ["地點|京都"]}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "rating": 6}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "rating": 2.5}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "tags": "地點|京都"}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "size": "1200"}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "changed": "昨天"}]}"#,
        #"{"records": [{"filename": "IMG_0001.jpg", "title": null}]}"#,
    ])
    func RECORDS_5_1_reportsAValueOfTheWrongKind(text: String) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.write(text, to: "旅行/_photocase.json")
        let library = try folder.library()

        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.record(of: "旅行/IMG_0001.jpg")
        }
        #expect(folder.text("旅行/_photocase.json") == text)
    }

    @Test func RECORDS_5_1_reportsTwoRecordsWithTheSameFilename() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let text =
            #"{"records": [{"filename": "IMG_0001.jpg", "rating": 4}, {"filename": "IMG_0001.jpg", "rating": 5}]}"#
        try folder.write(text, to: "旅行/_photocase.json")
        let library = try folder.library()

        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.record(of: "旅行/IMG_0001.jpg")
        }
        #expect(folder.text("旅行/_photocase.json") == text)
    }

    @Test func RECORDS_5_1_refusesAChangeThatAlsoNamesAPhotoOfAnotherFolder() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
        try folder.write("not json", to: "旅行/_photocase.json")
        let library = try folder.library()

        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.change(["京都/IMG_0002.jpg", "旅行/IMG_0001.jpg"], at: at("09:00")) { _, values in
                values.tags = ["地點|京都"]
            }
        }
        #expect(try library.record(of: "京都/IMG_0002.jpg") == nil)
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
        #expect(folder.text("旅行/_photocase.json") == "not json")
        #expect(!folder.hasLogs)
    }

    @Test func RECORDS_5_1_goesOnWithTheOtherFoldersWhenTheLibraryIsBroughtUpToDate() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 900)
        try folder.write("not json", to: "旅行/_photocase.json")
        try folder.photo("京都/金閣寺.jpg", bytes: 1200)
        try folder.writeTagFile(in: "京都", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        // What would otherwise change the folder whose tag file cannot be read: an other version of the tag file, a
        // logged change, a record elsewhere whose file is now here, and a file that carries tags.
        let drive = TestCloudDrive(folder)
        drive.keep(
            jsonText(["records": [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 5])]]),
            asVersion: "v1", of: "旅行/_photocase.json")
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:30"),
                    [logged("旅行/IMG_0001.jpg", size: 900, changed: at("09:30"), after: ["rating": 3])])
            ]
        )
        try folder.photo("旅行/IMG_0007.jpg", bytes: 700)
        try folder.writeTagFile(in: "奈良", [written("IMG_0007.jpg", size: 700, changed: at("09:00"), ["rating": 2])])
        let moved = try #require(folder.data("奈良/_photocase.json"))
        try folder.fixture("tagged.jpg", to: "旅行/雷電將軍.jpg")
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(report.unreadable == ["旅行/_photocase.json"])
        #expect(folder.text("旅行/_photocase.json") == "not json")
        #expect(try library.values(of: "京都/金閣寺.jpg") == RecordValues(rating: 4))
        #expect(drive.versions(of: "旅行/_photocase.json") == ["v1"])
        #expect(folder.data("奈良/_photocase.json") == moved)
        #expect(report.notMoved.isEmpty)
    }
}
