import Foundation
import PhotocaseCore
import Testing

/// Photos of one name or one size, where a run took one away or put one down: each keeps what is its own.
@Suite struct PlacesUsedAgainTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// When the photo that the runs move was last modified, and when another one was.
    let shot = utc("2026-08-14T15:30:05.000Z")
    let another = utc("2026-09-01T08:00:00.000Z")

    let runID = "aaaaaaaa-0000-4000-8000-000000000010"
    let secondRunID = "aaaaaaaa-0000-4000-8000-000000000011"
    let changeID = "aaaaaaaa-0000-4000-8000-000000000001"
    let phoneChangeID = "bbbbbbbb-0000-4000-8000-000000000001"

    /// The record that a photo of 1,200 bytes has with this rating.
    func rated(_ name: String, _ rating: Int, changed: Date) -> Record {
        Record(filename: name, size: 1200, values: RecordValues(rating: rating), changed: changed)
    }

    // MARK: - A folder for imports that is used again

    /// `匯入/DSC00001.ARW` got the rating 4 at 09:00 and went to `旅行` at 10:00. Another photo has come to its place.
    func useTheFolderAgain() throws {
        let record = written("DSC00001.ARW", size: 1200, changed: at("09:00"), ["rating": 4])
        try folder.photo("旅行/DSC00001.ARW", bytes: 1200, modified: shot)
        try folder.photo("匯入/DSC00001.ARW", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [record])
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: changeID, time: at("09:00"),
                    [logged("匯入/DSC00001.ARW", size: 1200, changed: at("09:00"), after: ["rating": 4])]),
                runLine(
                    id: runID, time: at("10:00"),
                    moves: [
                        loggedMove(
                            "匯入/DSC00001.ARW", to: "旅行/DSC00001.ARW", size: 1200, modified: shot, record: record)
                    ]),
            ])
    }

    @Test func RECORDS_41_1_givesANewPhotoNothingOfTheOneBefore() throws {
        try useTheFolderAgain()

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00"))])
    }

    @Test func RECORDS_41_1_saysAfterWhichRunAPhotoCame() throws {
        try useTheFolderAgain()

        try folder.library(as: macBook).set("匯入/DSC00001.ARW", at: at("11:00")) { $0.rating = 1 }

        let entry = try #require(entries(try folder.logLines(macBook).last).first)
        #expect(entry["cameAfter"] as? String == runID)
        #expect(number(entry["before"], "rating") ?? 0 == 0)
        #expect(number(entry["after"], "rating") == 1)
        #expect(try folder.library().record(of: "匯入/DSC00001.ARW") == rated("DSC00001.ARW", 1, changed: at("11:00")))
        // A photo at a place from which no run took one says nothing of the kind.
        try folder.library(as: macBook).set("旅行/DSC00001.ARW", at: at("11:30")) { $0.title = "夜景" }
        #expect(entries(try folder.logLines(macBook).last).first?["cameAfter"] == nil)
    }

    /// The new photo in `匯入` got the rating 1 at 11:00, by hand: what the core has to log then.
    func rateTheNewPhoto() throws {
        var entry = logged("匯入/DSC00001.ARW", size: 1200, changed: at("11:00"), after: ["rating": 1])
        entry["cameAfter"] = runID
        try folder.writeLog(
            macBook, [logLine(id: "aaaaaaaa-0000-4000-8000-000000000002", time: at("11:00"), [entry])])
    }

    @Test func RECORDS_41_1_keepsTheFirstPhotosRecordWhenTheNewOneGoes() throws {
        try useTheFolderAgain()
        try rateTheNewPhoto()
        try folder.writeTagFile(in: "匯入", [written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1])])
        try folder.remove("匯入/DSC00001.ARW")

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().record(of: "旅行/DSC00001.ARW") == rated("DSC00001.ARW", 4, changed: at("09:00")))
    }

    @Test func RECORDS_41_1_tellsThePhotosApartThatTwoRunsTookFromOnePlace() throws {
        try useTheFolderAgain()
        try rateTheNewPhoto()
        let record = written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1])
        try folder.move("匯入/DSC00001.ARW", to: "京都/DSC00001.ARW")
        try folder.writeTagFile(in: "匯入", [record])
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: secondRunID, time: at("12:00"),
                    moves: [
                        loggedMove(
                            "匯入/DSC00001.ARW", to: "京都/DSC00001.ARW", size: 1200, modified: another, record: record)
                    ])
            ])

        try folder.bringUpToDate(as: iPhone)

        let first = rated("DSC00001.ARW", 4, changed: at("09:00"))
        #expect(
            try folder.allRecords() == [
                "旅行/DSC00001.ARW": first, "京都/DSC00001.ARW": rated("DSC00001.ARW", 1, changed: at("11:00")),
            ])

        // The `iPhone` had not seen the second run when it changed the photo in `匯入`.
        var entry = logged(
            "匯入/DSC00001.ARW", size: 1200, changed: at("12:30"), before: ["rating": 1], after: ["rating": 2])
        entry["cameAfter"] = runID
        try folder.writeLog(iPhone, [logLine(id: phoneChangeID, time: at("12:30"), [entry])])
        try folder.bringUpToDate(as: iPhone)
        #expect(
            try folder.allRecords() == [
                "旅行/DSC00001.ARW": first, "京都/DSC00001.ARW": rated("DSC00001.ARW", 2, changed: at("12:30")),
            ])
    }

    @Test func RECORDS_41_1_doesNotFollowBySizeWhatALogKnows() throws {
        // Without a log, the record in `匯入` would go to the only photo of its name and size in another folder.
        try useTheFolderAgain()
        try rateTheNewPhoto()
        try folder.writeTagFile(in: "匯入", [written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1])])
        try folder.remove("匯入/DSC00001.ARW")
        try folder.writeTagFile(in: "旅行", [])

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().record(of: "旅行/DSC00001.ARW") == rated("DSC00001.ARW", 4, changed: at("09:00")))
    }

    // MARK: - One photo in the place of another

    /// Logs a run at 10:00 that moves `匯入/<name>`, a file of 1,200 bytes, to `旅行`.
    func logRun(_ name: String = "IMG_0001.jpg", record: [String: Any]?, rating: Int? = nil) throws {
        let entries = rating.map { rating -> [[String: Any]] in
            var after = record?.filter { $0.key == "title" } ?? [:]
            let before = after
            after["rating"] = rating
            return [
                logged(
                    PhotoPath(folder: "旅行", filename: name), size: 1200, changed: at("10:00"), before: before,
                    after: after)
            ]
        }
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: runID, time: at("10:00"),
                    moves: [
                        loggedMove(
                            PhotoPath(folder: "匯入", filename: name), to: PhotoPath(folder: "旅行", filename: name),
                            size: 1200, modified: shot, record: record)
                    ], entries ?? [])
            ])
    }

    @Test func RECORDS_41_1_givesTheOldRecordToThePhotoThatMovedAndNotToTheNewOne() throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 4])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(record: record)

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/IMG_0001.jpg": rated("IMG_0001.jpg", 4, changed: at("08:00"))])
    }

    @Test func RECORDS_41_1_givesTheValuesOfARunToNoOtherPhotoInTheNewPlace() throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(record: record, rating: 5)

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "匯入/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺"), changed: at("08:00"))
            ])
    }

    @Test func RECORDS_41_1_doesNotCountTheValuesOfARunThatLeftThePhoto() throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "旅行", [record])
        try logRun(record: record, rating: 5)
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: secondRunID, time: at("11:00"),
                    moves: [
                        loggedMove(
                            "匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg", size: 1200, modified: shot, record: record)
                    ])
            ])

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "旅行/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺"), changed: at("08:00"))
            ])
    }

    // MARK: - Photos of one size

    @Test func RECORDS_41_1_givesTheRecordOfAPhotoThatHasNotComeYetToNoOtherOfItsSize() throws {
        try folder.photo("旅行/DSC00050.ARW", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [written("DSC00001.ARW", size: 1200, changed: at("10:00"), ["rating": 5])])
        try folder.writeTagFile(in: "匯入", [])
        try logRun("DSC00001.ARW", record: nil, rating: 5)

        let report = try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().record(of: "旅行/DSC00050.ARW") == nil)
        #expect(report == UpToDateReport())

        try folder.photo("旅行/DSC00001.ARW", bytes: 1200, modified: shot)
        try folder.bringUpToDate(as: iPhone)
        #expect(try folder.allRecords() == ["旅行/DSC00001.ARW": rated("DSC00001.ARW", 5, changed: at("10:00"))])
    }

    @Test func RECORDS_41_1_followsAPhotoThatIsRenamedInFinderAfterARun() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/b.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 5])])
        try logRun(record: nil, rating: 5)

        let report = try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/清水寺.jpg": rated("清水寺.jpg", 5, changed: at("10:00"))])
        #expect(report == UpToDateReport())
    }
}
