import Foundation
import PhotocaseCore
import Testing

/// A file that was renamed or moved outside the app, changed under that name, and then given its old name back: the
/// newer values win, whichever of the file's names they are under.
@Suite struct RenamedBackTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
    }

    /// A change in the MacBook's log that gave a photo, then of 1,200 bytes, these values.
    func writeLoggedChange(
        _ id: String,
        to photo: PhotoPath,
        at time: Date,
        from before: [String: Any] = [:],
        _ after: [String: Any]
    ) throws {
        let entry = logged(photo, size: 1200, changed: time, before: before, after: after)
        try folder.writeLog(macBook, [logLine(id: id, time: time, [entry])])
    }

    /// The one record that `旅行/_photocase.json` holds: that of `清水寺.jpg`, a file that is missing.
    func writeWaitingRecord(changed: Date, _ values: [String: Any]) throws {
        try folder.writeTagFile(in: "旅行", [written("清水寺.jpg", size: 1200, changed: changed, values)])
    }

    func record(_ values: RecordValues, changed: Date) -> Record {
        Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: changed)
    }

    // MARK: - Brought up to date

    /// The library is brought up to date each time the file has another name.
    @Test(arguments: ["旅行/清水寺.jpg", "京都/IMG_0001.jpg"], [false, true])
    func RECORDS_18_2_keepsOneRecordOfAFileThatIsRenamedAndRenamedBack(other: String, changedThere: Bool) throws {
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 3 }
        try folder.move("旅行/IMG_0001.jpg", to: other)
        try library.bringUpToDate()
        if changedThere {
            try library.set(PhotoPath(other), at: at("10:00")) { $0.rating = 5 }
        }
        try folder.move(other, to: "旅行/IMG_0001.jpg")

        let report = try library.bringUpToDate()

        let first = record(RecordValues(rating: 3), changed: at("09:00"))
        let second = record(RecordValues(rating: 5), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == (changedThere ? second : first))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
        #expect(folder.writtenRecords(in: "京都").isEmpty)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_18_2_buildsNoOlderRecordWhileANewerOneWaitsUnderAnotherName() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_18_2_buildsNoOlderRecordWhileANewerOneWaitsInAnotherFolder() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try folder.writeTagFile(in: "京都", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 5])])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(folder.writtenRecords(in: "京都").isEmpty)
    }

    @Test func RECORDS_18_2_comparesWithTheOtherRecordOnceTheLogsAreAppliedToIt() throws {
        // The tag file lost the change of 10:00 to 清水寺.jpg.
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:45"), ["rating": 3])
        try writeLoggedChange("m2", to: "旅行/清水寺.jpg", at: at("10:00"), from: ["rating": 4], ["rating": 5])
        try writeWaitingRecord(changed: at("09:30"), ["rating": 4])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
    }

    @Test func RECORDS_18_2_appliesAChangeThatIsNewerThanTheRecordUnderAnotherName() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("11:00"), ["rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 3), changed: at("11:00")))
    }

    @Test func RECORDS_18_2_buildsNoOlderRecordWhenAnotherFileCouldAlsoTakeTheNewerOne() throws {
        try folder.photo("旅行/b.jpg", bytes: 1200)
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(report.notMoved.map(\.record) == ["旅行/清水寺.jpg"])
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/IMG_0001.jpg", "旅行/b.jpg"])
    }

    /// The file was renamed twice, changed under each name, and then got its first name back.
    @Test func RECORDS_18_2_buildsNoOlderRecordWhenTheNewerOneWentThroughTwoNames() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeLoggedChange("m2", to: "旅行/a.jpg", at: at("09:30"), from: ["rating": 3], ["rating": 4])
        try writeLoggedChange("m3", to: "旅行/清水寺.jpg", at: at("10:00"), from: ["rating": 4], ["rating": 5])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
    }

    // MARK: - A newer record that is not the file's

    /// One of another size, and one of another name in another folder.
    @Test(arguments: ["旅行", "京都"])
    func RECORDS_18_2_appliesAChangeBesideANewerRecordThatTheFileCouldNotTake(other: String) throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try folder.writeTagFile(
            in: other,
            [written("清水寺.jpg", size: other == "旅行" ? 1500 : 1200, changed: at("10:00"), ["rating": 5])])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 3), changed: at("09:00")))
    }

    @Test func RECORDS_18_2_appliesAChangeToAFileThatHasARecordOfItsOwnBesideANewerOne() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 1]),
                written("清水寺.jpg", size: 1200, changed: at("10:00"), ["rating": 5]),
            ])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 3), changed: at("09:00")))
    }

    // MARK: - Before the library is brought up to date

    @Test(arguments: ["旅行/清水寺.jpg", "京都/IMG_0001.jpg"])
    func RECORDS_21_1_leavesAPhotoWhoseNewerRecordWaitsUnderAnotherName(other: String) throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        let waiting = PhotoPath(other)
        try folder.writeTagFile(
            in: waiting.folder, [written(waiting.filename, size: 1200, changed: at("10:00"), ["rating": 5])])
        let before = try #require(folder.data(folder.tagFile(in: waiting.folder)))
        var library = try folder.library(as: macBook)

        let report = try library.undo("m1", at: at("11:00"))

        #expect(report == UndoReport(undo: nil, left: ["旅行/IMG_0001.jpg"]))
        #expect(folder.data(folder.tagFile(in: waiting.folder)) == before)
        #expect(folder.tagFiles.count == 1)
        #expect(try folder.logLines(macBook).count == 1)

        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
    }

    @Test func RECORDS_26_1_followsInTheNewerRecordAndBuildsNoOlderOne() throws {
        try writeLoggedChange(
            "m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["tags": ["人物|家人"], "rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["tags": ["人物|家人"], "rating": 5])
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["人物|家人"]))

        try library.editTagList(at: at("11:00")) { try $0.rename("人物|家人", to: "親人") }

        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["清水寺.jpg"])
        #expect(tagTexts(folder.writtenRecord("旅行/清水寺.jpg")) == ["人物|親人"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect((lines.last?["records"] as? [[String: Any]])?.count == 1)

        try library.bringUpToDate()
        let expected = record(RecordValues(tags: ["人物|親人"], rating: 5), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_7_1_startsFromTheLogWhileANewerRecordWaitsUnderAnotherName() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["tags": ["分級|限制級"]])
        try writeWaitingRecord(changed: at("10:00"), ["title": "清水寺"])
        let library = try folder.library(as: macBook)

        try library.set("旅行/IMG_0001.jpg", at: at("11:00")) { $0.rating = 5 }

        // The photo keeps a tag that may be restricted, also before the library is brought up to date.
        let expected = record(RecordValues(tags: ["分級|限制級"], rating: 5), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }
}
