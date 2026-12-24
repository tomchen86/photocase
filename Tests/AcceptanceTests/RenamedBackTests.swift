import Foundation
import PhotocaseCore
import Testing

/// A photo that was renamed or moved outside the app, changed under that name, and then given its old name back: the
/// newer values win, whichever of the photo's names they are under. Every record and every line of a log below states
/// the photo's identifier, as the core writes them.
@Suite struct RenamedBackTests {
    let folder: TestFolder
    let shot = utc("2026-08-14T15:30:05.000Z")
    let photo = "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
    }

    /// A change in the MacBook's log that gave the photo, then at this place, these values.
    func writeLoggedChange(
        _ id: String,
        to place: PhotoPath,
        at time: Date,
        from before: [String: Any] = [:],
        _ after: [String: Any]
    ) throws {
        let entry = logged(
            place, size: 1200, modified: shot, changed: time, before: before, after: after, photo: photo)
        try folder.writeLog(macBook, [logLine(id: id, time: time, [entry])])
    }

    /// The one record that the library holds: the one that the photo had at another place.
    func writeWaitingRecord(at place: PhotoPath = "旅行/清水寺.jpg", changed: Date, _ values: [String: Any]) throws {
        let whole = values.merging(["photo": photo, "modified": stamp(shot)]) { $1 }
        try folder.writeTagFile(in: place.folder, [written(place.filename, size: 1200, changed: changed, whole)])
    }

    func record(_ values: RecordValues, changed: Date) -> Record {
        Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: changed)
    }

    /// Every record of the library, by its folder and filename.
    var places: Set<String> {
        Set(
            folder.tagFiles.flatMap { file in
                let path = file.split(separator: "/").dropLast().joined(separator: "/")
                return folder.writtenRecords(in: path).map { path + "/" + ($0["filename"] as? String ?? "") }
            })
    }

    // MARK: - Brought up to date

    /// The library is brought up to date each time the file has another name.
    @Test(arguments: ["旅行/清水寺.jpg", "京都/IMG_0001.jpg"], [false, true])
    func RECORDS_18_3_keepsOneRecordOfAFileThatIsRenamedAndRenamedBack(other: String, changedThere: Bool) throws {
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

    /// Alone, or beside a photo that nothing but its name and its missing record tells apart from it.
    @Test(arguments: [false, true])
    func RECORDS_18_3_buildsNoOlderRecordWhileANewerOneWaitsUnderAnotherName(besideAnother: Bool) throws {
        if besideAnother { try folder.photo("旅行/b.jpg", bytes: 1200, modified: shot) }
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(places == ["旅行/IMG_0001.jpg"])
        #expect(report.notMoved.isEmpty)
    }

    @Test func RECORDS_18_3_buildsNoOlderRecordWhileANewerOneWaitsInAnotherFolder() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeWaitingRecord(at: "京都/IMG_0001.jpg", changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(places == ["旅行/IMG_0001.jpg"])
    }

    @Test func RECORDS_18_3_comparesWithTheOtherRecordOnceTheLogsAreAppliedToIt() throws {
        // The tag file lost the change of 10:00, which was made to the photo as 清水寺.jpg.
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:45"), ["rating": 3])
        try writeLoggedChange("m2", to: "旅行/清水寺.jpg", at: at("10:00"), from: ["rating": 4], ["rating": 5])
        try writeWaitingRecord(changed: at("09:30"), ["rating": 4])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
        #expect(places == ["旅行/IMG_0001.jpg"])
    }

    @Test func RECORDS_18_3_appliesAChangeThatIsNewerThanTheRecordUnderAnotherName() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("11:00"), ["rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 3), changed: at("11:00")))
        #expect(places == ["旅行/IMG_0001.jpg"])
    }

    /// The photo was renamed twice, changed under each name, and then got its first name back.
    @Test func RECORDS_18_3_buildsNoOlderRecordWhenTheNewerOneWentThroughTwoNames() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try writeLoggedChange("m2", to: "旅行/a.jpg", at: at("09:30"), from: ["rating": 3], ["rating": 4])
        try writeLoggedChange("m3", to: "旅行/清水寺.jpg", at: at("10:00"), from: ["rating": 4], ["rating": 5])
        try writeWaitingRecord(changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 5), changed: at("10:00")))
    }

    // MARK: - A newer record that is not the photo's

    /// One of another size, and one of another name in another folder. Neither states whose it is.
    @Test(arguments: ["旅行", "京都"])
    func RECORDS_18_3_appliesAChangeBesideANewerRecordThatTheFileCouldNotTake(other: String) throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["rating": 3])
        try folder.writeTagFile(
            in: other,
            [written("清水寺.jpg", size: other == "旅行" ? 1500 : 1200, changed: at("10:00"), ["rating": 5])])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(RecordValues(rating: 3), changed: at("09:00")))
        #expect(places == ["旅行/IMG_0001.jpg", other + "/清水寺.jpg"])
    }

    @Test func RECORDS_18_3_appliesAChangeToAFileThatHasARecordOfItsOwnBesideANewerOne() throws {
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
        try writeWaitingRecord(at: PhotoPath(other), changed: at("10:00"), ["rating": 5])
        var library = try folder.library(as: macBook)
        let newer = record(RecordValues(rating: 5), changed: at("10:00"))

        let report = try library.undo("m1", at: at("11:00"))

        #expect(report == UndoReport(undo: nil, left: ["旅行/IMG_0001.jpg"]))
        #expect(try folder.logLines(macBook).count == 1)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == newer)

        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == newer)
        #expect(places == ["旅行/IMG_0001.jpg"])
    }

    @Test func RECORDS_26_1_followsInTheNewerRecordAndBuildsNoOlderOne() throws {
        try writeLoggedChange(
            "m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["tags": ["人物|家人"], "rating": 3])
        try writeWaitingRecord(changed: at("10:00"), ["tags": ["人物|家人"], "rating": 5])
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["人物|家人"]))

        try library.editTagList(at: at("11:00")) { try $0.rename("人物|家人", to: "親人") }

        let expected = record(RecordValues(tags: ["人物|親人"], rating: 5), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect((lines.last?["records"] as? [[String: Any]])?.count == 1)

        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(places == ["旅行/IMG_0001.jpg"])
    }

    /// The device that gave the title had not heard of the tag.
    @Test func RECORDS_7_2_startsFromEverythingThatTheLibraryHoldsForThePhoto() throws {
        try writeLoggedChange("m1", to: "旅行/IMG_0001.jpg", at: at("09:00"), ["tags": ["分級|限制級"]])
        try writeLoggedChange("m2", to: "旅行/清水寺.jpg", at: at("10:00"), ["title": "清水寺"])
        try writeWaitingRecord(changed: at("10:00"), ["title": "清水寺"])
        let library = try folder.library(as: macBook)

        try library.set("旅行/IMG_0001.jpg", at: at("11:00")) { $0.rating = 5 }

        // The photo keeps a tag that may be restricted, also before the library is brought up to date.
        let values = RecordValues(tags: ["分級|限制級"], title: "清水寺", rating: 5)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == record(values, changed: at("11:00")))
    }
}
