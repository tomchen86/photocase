import Foundation
import PhotocaseCore
import Testing

/// Changing what is recorded for photos: what is written, the time a record gets, and what is refused.
@Suite struct RecordChangesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - Photo files are never written

    @Test func RECORDS_6_1_neverOpensAPhotoFileForWriting() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/清水寺.jpg", bytes: 1500)
        try folder.fixture("tagged.jpg", to: "收藏/雷電將軍.jpg")
        try folder.writeTagFile(in: "旅行", [written("IMG_0009.jpg", size: 1500, changed: at("08:00"), ["rating": 3])])
        let photos = ["旅行/IMG_0001.jpg", "旅行/清水寺.jpg", "收藏/雷電將軍.jpg"]
        for photo in photos {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o444], ofItemAtPath: folder.url.appendingPathComponent(photo).path)
        }
        func state() throws -> [String: [String]] {
            var result: [String: [String]] = [:]
            for photo in photos {
                let path = folder.url.appendingPathComponent(photo).path
                let modified = try #require(
                    try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
                let bytes = try #require(folder.data(photo))
                result[photo] = [bytes.base64EncodedString(), "\(modified.timeIntervalSinceReferenceDate)"]
            }
            return result
        }
        let before = try state()
        var library = try folder.library()
        try library.save(try makeTagList(tags: ["地點|京都"]))

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0 = RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 4)
        }
        let cleared = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0 = RecordValues() })
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues())
        try library.undo(cleared.id, at: at("09:20"))
        var tags = library.tagList
        try tags.rename("地點|京都", to: "古都")
        try library.save(tags, at: at("09:30"))
        try library.bringUpToDate()

        #expect(
            try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|古都"], title: "清水寺", rating: 4))
        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(rating: 3))
        #expect(try library.values(of: "收藏/雷電將軍.jpg") == carriedByTaggedFiles)
        #expect(try state() == before)
    }

    // MARK: - What a change writes

    @Test func RECORDS_7_2_writesEachPhotosValuesToTheTagFileOfItsFolder() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()

        try library.change(["旅行/IMG_0001.jpg", "京都/IMG_0002.jpg"], at: at("09:00")) { _, values in
            values.tags = ["地點|京都"]
        }

        let first = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        let second = Record(
            filename: "IMG_0002.jpg", size: 800, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == first)
        #expect(try library.record(of: "京都/IMG_0002.jpg") == second)
        #expect(folder.tagFiles == ["旅行/_photocase.json", "京都/_photocase.json"])
        #expect(folder.writtenRecords(in: "旅行").count == 1)
        #expect(folder.writtenRecords(in: "京都").count == 1)
    }

    @Test func RECORDS_7_2_leavesWhatAChangeDoesNotChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0 = RecordValues(tags: ["地點|京都"], title: "清水寺", source: "https://example.com/1")
        }

        try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let expected = RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 5, source: "https://example.com/1")
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_7_2_writesTheSizeTheFileHasAtTheTimeOfTheChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        #expect(number(folder.writtenRecord("旅行/IMG_0001.jpg"), "size") == 1200)

        try folder.photo("旅行/IMG_0001.jpg", bytes: 1500)
        try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }
        #expect(number(folder.writtenRecord("旅行/IMG_0001.jpg"), "size") == 1500)
    }

    @Test func RECORDS_7_2_changesTheRecordOfAPhotoThatIsNotDownloaded() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/IMG_0001.jpg"])
        let library = try folder.library(in: drive)

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_7_2_changesAPhotoThatIsNamedTwiceOnce() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0001.jpg"], at: at("09:00")) { _, values in
            values.rating = 5
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect((lines.first?["records"] as? [[String: Any]])?.count == 1)
    }

    // MARK: - The time a record gets

    @Test func RECORDS_8_1_givesARecordATimeAfterTheOneItHadWhenTheClockIsBehind() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:05"), ["rating": 3])])
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == "2026-12-20T09:05:00.001Z")
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.001Z")
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
    }

    @Test func RECORDS_8_1_givesTwoChangesInTheSameMillisecondTwoTimes() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == "2026-12-20T09:00:00.000Z")

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == "2026-12-20T09:00:00.001Z")
    }

    @Test func RECORDS_8_1_givesARecordTheTimeOfALaterChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }

        try library.set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.rating = 5 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == "2026-12-20T09:30:00.000Z")
    }

    // MARK: - A change starts from what the logs hold

    @Test func RECORDS_7_2_startsFromANewerChangeThatOnlyALogHolds() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        // The tag file lost these changes, and the library was not brought up to date since. The first was made
        // with a clock that is ahead of this device's.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:05"),
                    [
                        logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:05"), after: ["tags": ["地點|京都"]]),
                        logged("旅行/IMG_0002.jpg", size: 800, changed: at("09:05"), after: ["title": "夜景"]),
                    ])
            ]
        )
        let library = try folder.library(as: macBook)

        let change = try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"], rating: 5))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.001Z")
        #expect(change?.records.first?.before == RecordValues(tags: ["地點|京都"]))
        #expect(change?.records.first?.after == RecordValues(tags: ["地點|京都"], rating: 5))
        #expect(try folder.logLines(macBook).count == 1)
    }

    // MARK: - A change that changes nothing

    @Test func RECORDS_9_1_leavesARecordThatIsGivenTheValuesItHolds() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0 = RecordValues(tags: ["地點|京都"], rating: 4) }
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
        let before = try #require(folder.data("旅行/_photocase.json"))
        let number = try #require(folder.fileNumber("旅行/_photocase.json"))

        let again = try library.set("旅行/IMG_0001.jpg", at: at("10:00")) {
            $0 = RecordValues(tags: ["地點|京都"], rating: 4)
        }

        #expect(again == nil)
        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(folder.fileNumber("旅行/_photocase.json") == number)
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
        #expect(try folder.logLines(macBook).count == 1)
    }

    @Test func RECORDS_9_1_changesAndLogsOnlyThePhotosWhoseValuesChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()
        try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("09:00")) { _, values in
            values.rating = 4
        }

        try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("10:00")) { photo, values in
            values.rating = photo.filename == "IMG_0001.jpg" ? 4 : 5
        }

        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0002.jpg")?.changed == at("10:00"))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        let entries = try #require(lines.last?["records"] as? [[String: Any]])
        #expect(entries.map { $0["filename"] as? String } == ["IMG_0002.jpg"])
    }

    @Test func RECORDS_9_1_writesNothingForEmptyValuesOfAPhotoWithoutARecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        let nothing = try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0 = RecordValues() }

        #expect(nothing == nil)
        #expect(folder.tagFiles.isEmpty)
        #expect(!folder.hasLogs)

        let change = try library.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0.rating = 5 }
        #expect(change != nil)
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
    }

    @Test func RECORDS_9_1_writesNothingForAChangeThatNamesNoPhoto() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        let nothing = try library.change([], at: at("09:00")) { _, values in values.rating = 5 }

        #expect(nothing == nil)
        #expect(folder.tagFiles.isEmpty)
        #expect(!folder.hasLogs)

        let change = try library.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0.rating = 5 }
        #expect(change != nil)
        #expect(folder.hasLogs)
    }

    // MARK: - Clearing a record

    @Test func RECORDS_10_1_keepsAnEmptyRecordWithTheTimeOfTheChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0 = RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 4)
        }

        try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0 = RecordValues() }

        let record = try #require(folder.writtenRecord("旅行/IMG_0001.jpg"))
        #expect(tagTexts(record).isEmpty)
        #expect(textValue(record, "title").isEmpty)
        #expect((number(record, "rating") ?? 0) == 0)
        #expect(record["changed"] as? String == "2026-12-20T10:00:00.000Z")
        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    // MARK: - A tag once

    @Test func RECORDS_11_1_keepsATagThatIsGivenTwiceOnce() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人", "地點|京都", "人物|家人"] }

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|家人", "地點|京都"])
        #expect(tagTexts(folder.writtenRecord("旅行/IMG_0001.jpg")) == ["人物|家人", "地點|京都"])
    }

    @Test func RECORDS_11_1_keepsTheEarliestOfTwoWaysToWriteOneTag() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0.tags = ["類型|Cosplay", "地點|京都", "类型|ｃｏｓｐｌａｙ"]
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["類型|Cosplay", "地點|京都"])
    }

    // MARK: - What is refused

    @Test(arguments: [6, -1])
    func RECORDS_12_2_refusesARatingOutsideZeroToFive(rating: Int) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        #expect(throws: RecordsError.invalidRating(rating)) {
            try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = rating }
        }
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(folder.tagFiles.isEmpty)
        #expect(!folder.hasLogs)
    }

    @Test(arguments: ["人物||家人", "人物|   ", ""])
    func RECORDS_12_2_refusesATagWithAnEmptyName(tag: String) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library()

        #expect(throws: RecordsError.invalidTag(TagPath(tag))) {
            try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都", TagPath(tag)] }
        }
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(folder.tagFiles.isEmpty)
    }

    @Test func RECORDS_12_2_refusesWhatIsNotAPhotoOfTheLibrary() throws {
        let outside = "外面-\(UUID().uuidString).jpg"
        let outsideFile = folder.url.deletingLastPathComponent().appendingPathComponent(outside)
        try Data(repeating: 1, count: 100).write(to: outsideFile)
        defer { try? FileManager.default.removeItem(at: outsideFile) }
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.write("{}", to: "_photocase/settings.json")
        try folder.write(#"{"records": []}"#, to: "旅行/_photocase.json")
        try folder.write("", to: "旅行/.DS_Store")
        try folder.photo(".隱藏/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/.快取/縮圖/IMG_0001.jpg", bytes: 1200)
        try folder.write(exiftoolXMP(Carried(rating: "3")), to: "旅行/IMG_0001.xmp")
        try folder.photo("旅行/孤單.XMP", bytes: 300)
        let library = try folder.library()
        try library.set("旅行/IMG_0001.jpg", at: at("08:00")) { $0.rating = 1 }
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 1))
        let before = folder.allFiles

        let paths = [
            "旅行/IMG_0009.jpg", "旅行", "_photocase/settings.json", "旅行/_photocase.json", "旅行/.DS_Store",
            "../\(outside)", ".隱藏/IMG_0001.jpg", "旅行/.快取/縮圖/IMG_0001.jpg", "旅行/IMG_0001.xmp", "旅行/孤單.XMP",
        ]
        for path in paths {
            #expect(throws: RecordsError.notAPhoto(PhotoPath(path))) {
                try library.set(PhotoPath(path), at: at("09:00")) { $0.tags = ["地點|京都"] }
            }
        }
        #expect(folder.allFiles == before)
    }

    @Test func RECORDS_12_2_refusesTheFilesOfALibraryInsideTheLibrary() throws {
        try folder.photo("內/b.jpg", bytes: 1200)
        try folder.photo("內/_photocase/cache/thumbnails/b.jpg", bytes: 300)
        try folder.write("{}", to: "內/_photocase/settings.json")
        let library = try folder.library()
        let before = folder.allFiles

        for path in ["內/_photocase/cache/thumbnails/b.jpg", "內/_photocase/settings.json"] {
            #expect(throws: RecordsError.notAPhoto(PhotoPath(path))) {
                try library.set(PhotoPath(path), at: at("09:00")) { $0.tags = ["地點|京都"] }
            }
        }
        #expect(folder.allFiles == before)

        try library.set("內/b.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        #expect(try library.values(of: "內/b.jpg") == RecordValues(tags: ["地點|京都"]))
    }

    @Test(arguments: ["_PHOTOCASE/a.jpg", "旅行/_Photocase/b.jpg"])
    func RECORDS_12_2_refusesAFileInTheOwnFolderInOtherLetters(path: String) throws {
        try folder.photo("_PHOTOCASE/a.jpg", bytes: 1200)
        try folder.photo("旅行/_Photocase/b.jpg", bytes: 800)
        let library = try folder.library()
        let before = folder.allFiles

        #expect(throws: RecordsError.notAPhoto(PhotoPath(path))) {
            try library.set(PhotoPath(path), at: at("09:00")) { $0.tags = ["地點|京都"] }
        }
        #expect(folder.allFiles == before)
    }

    @Test func RECORDS_12_2_refusesTheWholeChangeWhenOnePhotosValuesAreRefused() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let library = try folder.library()

        #expect(throws: RecordsError.invalidRating(6)) {
            try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("09:00")) { photo, values in
                values.rating = photo.filename == "IMG_0001.jpg" ? 4 : 6
            }
        }
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(folder.tagFiles.isEmpty)
        #expect(!folder.hasLogs)
    }

    // MARK: - Another program changes the same record meanwhile

    @Test func RECORDS_37_1_reportsARecordThatAnotherProgramChangesDuringTheChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let others = written("IMG_0001.jpg", size: 1200, changed: at("08:30"), ["rating": 3])
        var library = try folder.library(as: macBook)

        #expect(throws: LibraryError.concurrentChange(file: "旅行/_photocase.json")) {
            try library.change(["旅行/IMG_0001.jpg"], at: at("09:00")) { _, values in
                // The core has read the tag file by now, and has not replaced it yet.
                try folder.writeTagFile(in: "旅行", [others])
                values.rating = 5
            }
        }

        let record = try #require(folder.writtenRecord("旅行/IMG_0001.jpg"))
        #expect(number(record, "rating") == 3)
        #expect(record["changed"] as? String == "2026-12-20T08:30:00.000Z")
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect(number((lines.first?["records"] as? [[String: Any]])?.first?["after"], "rating") == 5)

        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
    }

    // MARK: - Another program changes a record while the library is brought up to date

    /// A library in which the iPhone's log gives `旅行/IMG_0001.jpg` the rating 5. `旅行/IMG_0002.jpg` has no record, so the
    /// core asks the drive for that photo once it has read the tag files, and then `meanwhile` runs with the number of the
    /// time, and another such photo comes: the core opens none twice. Afterwards the core writes the record.
    func library(_ meanwhile: @escaping (Int) throws -> Void) throws -> Library {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["rating": 2],
                            after: ["rating": 5])
                    ])
            ])
        let drive = TestCloudDrive(folder)
        var times = 0
        drive.whenAskedFor = { file in
            guard file == "旅行/IMG_000\(times + 2).jpg" else { return }
            times += 1
            do {
                try meanwhile(times)
                try folder.photo("旅行/IMG_000\(times + 2).jpg", bytes: 800 + times)
            } catch { Issue.record(error) }
        }
        return try folder.library(in: drive)
    }

    /// The record as another program writes it at 08:30, with a tag.
    func write(tag: String) throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:30"), ["rating": 2, "tags": [tag]])
        try folder.writeTagFile(in: "旅行", [record])
    }

    @Test(arguments: [false, true], [false, true])
    func RECORDS_45_1_startsOverWhereARecordChangesMeanwhile(isRefresh: Bool, goes: Bool) async throws {
        var library = try library { time in
            guard time == 1 else { return }
            if goes { try folder.remove("旅行/_photocase.json") } else { try write(tag: "地點|京都") }
        }

        if isRefresh { _ = try await library.refresh() } else { try library.bringUpToDate() }

        let record = try #require(try library.record(of: "旅行/IMG_0001.jpg"))
        #expect(record.values == RecordValues(tags: goes ? [] : ["地點|京都"], rating: 5))
        #expect(record.changed == at("09:00"))
    }

    @Test(arguments: [false, true])
    func RECORDS_45_1_reportsARecordThatChangesEachTime(isRefresh: Bool) async throws {
        var library = try library { if $0 < 3 { try write(tag: "第\($0)次") } }

        await #expect(throws: LibraryError.concurrentChange(file: "旅行/_photocase.json")) {
            if isRefresh { _ = try await library.refresh() } else { try library.bringUpToDate() }
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["第2次"], rating: 2))
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["第2次"], rating: 5))
    }

    // MARK: - Another program changes a record that an update puts back

    /// Two photos exchanged their folders, and a third one came into `旅行`. The core has written the tag file of `旅行` when
    /// it finds that it cannot write that of `京都`, and puts back what it wrote. The other program changes nothing but the
    /// title, or writes the whole file in its own way.
    @Test(arguments: [false, true])
    func RECORDS_53_1_keepsWhatAnotherProgramWroteMeanwhile(writesAll: Bool) throws {
        let photos: [PhotoPath] = ["京都/x.png", "旅行/x.png", "匯入/c.png"]
        for (index, photo) in photos.enumerated() { try folder.photo(photo.path, bytes: 1000 + index) }
        var library = try folder.library()
        try library.change(photos, at: at("09:00")) { photo, values in values.title = "原本是\(photo.path)" }
        try folder.move("京都/x.png", to: "x.png")
        try folder.move("旅行/x.png", to: "京都/x.png")
        try folder.move("x.png", to: "旅行/x.png")
        try folder.move("匯入/c.png", to: "旅行/c.png")
        let folder = folder
        let other = WriterBefore(folder.url.appendingPathComponent("京都/_photocase.json")) {
            var records = folder.writtenRecords(in: "旅行")
            let third = try #require(records.firstIndex { $0["title"] as? String == "原本是匯入/c.png" })
            if writesAll {
                records[third]["title"] = "改過"
                try folder.writeTagFile(in: "旅行", records)
            } else {
                let text = try #require(folder.text("旅行/_photocase.json"))
                try folder.write(text.replacing("原本是匯入/c.png", with: "改過"), to: "旅行/_photocase.json")
            }
        }

        try folder.withAFileThatCannotBeReplaced("京都/_photocase.json") {
            NSFileCoordinator.addFilePresenter(other)
            defer { NSFileCoordinator.removeFilePresenter(other) }
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
        }

        #expect(other.happened)
        #expect(try library.values(of: "旅行/c.png")?.title == "改過")
        #expect(textValue(folder.writtenRecord("旅行/x.png"), "title") == "原本是旅行/x.png")

        try library.bringUpToDate()
        #expect(
            try folder.allValues().mapValues(\.title) == [
                "京都/x.png": "原本是旅行/x.png", "旅行/x.png": "原本是京都/x.png", "旅行/c.png": "改過",
            ])
    }
}

/// Another program that takes part in the system's coordination, and does something once just before somebody writes a file.
private final class WriterBefore: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    /// The shared queues get no thread while a test waits on each of Swift's.
    private let queue = DispatchQueue(label: "photocase.writer-before")
    private let body: @Sendable () throws -> Void
    private let lock = NSLock()
    private var isDone = false

    init(_ file: URL, _ body: @escaping @Sendable () throws -> Void) {
        presentedItemURL = file
        self.body = body
        super.init()
        presentedItemOperationQueue.underlyingQueue = queue
    }

    /// Whether somebody wanted to write the file, so that a test does not pass because nothing happened.
    var happened: Bool { lock.withLock { isDone } }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let isFirst = lock.withLock {
            defer { isDone = true }
            return !isDone
        }
        if isFirst { do { try body() } catch { Issue.record(error, "the other program failed") } }
        writer(nil)
    }
}
