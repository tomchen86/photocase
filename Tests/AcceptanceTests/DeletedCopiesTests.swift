import Foundation
import PhotocaseCore
import Testing

/// The record of a copy whose file is gone waits for a file, and the photo has the size and the time that it states. It
/// is not the photo's, however much later it is. Every record and every line of a log below states whose it is, as the
/// core writes them.
@Suite struct DeletedCopiesTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"
    /// A copy that Finder makes keeps the time.
    let shot = utc("2026-08-14T15:30:05.000Z")

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
    }

    /// The identifier of the photo or the copy that was first written about at this place.
    func identifier(_ first: PhotoPath) -> String {
        first.path + "/1200/2026-08-14T15:30:05.000Z"
    }

    /// An entry of a log line about the photo or the copy, whose place was `first` when it was first written about.
    func entry(
        _ file: PhotoPath, first: PhotoPath? = nil, at time: Date, from before: [String: Any] = [:],
        to after: [String: Any]
    ) -> [String: Any] {
        logged(
            file, size: 1200, modified: shot, changed: time, before: before, after: after,
            photo: identifier(first ?? file), hasCopy: true)
    }

    /// The one record in a tag file: that of a file that is gone.
    func writeRecord(
        of copy: PhotoPath, first: PhotoPath? = nil, changed: Date, _ values: [String: Any]
    ) throws {
        let whole = values.merging(["photo": identifier(first ?? copy), "modified": stamp(shot)]) { $1 }
        try folder.writeTagFile(in: copy.folder, [written(copy.filename, size: 1200, changed: changed, whole)])
    }

    /// Brings the library up to date, and expects the photo to have the record that its own log gives it, and the
    /// record of the copy to be as it was.
    func expectItsOwn(
        _ values: RecordValues, changed: Date, copy: PhotoPath, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let before = folder.writtenRecord(copy) as NSDictionary?
        #expect(before != nil, sourceLocation: sourceLocation)
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: changed)
        #expect(try library.record(of: photo) == expected, sourceLocation: sourceLocation)
        #expect(folder.writtenRecord(copy) as NSDictionary? == before, sourceLocation: sourceLocation)
    }

    /// The copy had no record at first, or the photo and the copy had the same first record.
    @Test(arguments: ["旅行/IMG_0001 2.jpg", "備份/IMG_0001.jpg"], [[], ["地點|京都"]])
    func RECORDS_18_3_keepsThePhotosRecordOverThatOfADeletedCopy(copy: String, first: [String]) throws {
        let copy = PhotoPath(copy)
        let start: [String: Any] = first.isEmpty ? [:] : ["tags": first]
        let tagged: [String: Any] = ["tags": first + ["分級|限制級"]]
        let own = tagged.merging(["rating": 5]) { $1 }
        let copied = start.merging(["rating": 1]) { $1 }
        try folder.writeLog(
            macBook,
            [
                logLine(id: "m1", time: at("08:50"), [entry(photo, at: at("08:50"), from: start, to: tagged)]),
                logLine(id: "m2", time: at("09:00"), [entry(photo, at: at("09:00"), from: tagged, to: own)]),
            ])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("10:00"), [entry(copy, at: at("10:00"), from: start, to: copied)])])
        try writeRecord(of: copy, changed: at("10:00"), copied)

        let tags = (first + ["分級|限制級"]).map { TagPath($0) }
        try expectItsOwn(RecordValues(tags: tags, rating: 5), changed: at("09:00"), copy: copy)
    }

    /// The copy was renamed, and its record followed it, before it was deleted: the log has its first name.
    @Test func RECORDS_18_3_keepsThePhotosRecordOverThatOfACopyThatWasRenamed() throws {
        let own: [String: Any] = ["tags": ["分級|限制級"], "rating": 5]
        try folder.writeLog(
            macBook, [logLine(id: "m1", time: at("09:00"), [entry(photo, at: at("09:00"), to: own)])])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"), [entry("旅行/IMG_0001 2.jpg", at: at("10:00"), to: ["rating": 1])])
            ])
        try writeRecord(
            of: "旅行/清水寺.jpg", first: "旅行/IMG_0001 2.jpg", changed: at("10:00"), ["rating": 1])

        try expectItsOwn(
            RecordValues(tags: ["分級|限制級"], rating: 5), changed: at("09:00"), copy: "旅行/清水寺.jpg")
    }

    @Test func RECORDS_18_3_keepsThePhotosRecordOverThatOfACopyThatWasTaggedWithIt() throws {
        let copy: PhotoPath = "備份/IMG_0001.jpg"
        let both: [String: Any] = ["tags": ["地點|京都"]]
        let copied: [String: Any] = ["tags": ["地點|京都"], "rating": 1]
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [entry(photo, at: at("09:00"), to: both), entry(copy, at: at("09:00"), to: both)]),
                logLine(
                    id: "m2", time: at("09:30"),
                    [entry(photo, at: at("09:30"), from: both, to: ["tags": ["地點|京都", "分級|限制級"]])]),
                logLine(id: "m3", time: at("10:00"), [entry(copy, at: at("10:00"), from: both, to: copied)]),
            ])
        try writeRecord(of: copy, changed: at("10:00"), copied)

        try expectItsOwn(RecordValues(tags: ["地點|京都", "分級|限制級"]), changed: at("09:30"), copy: copy)
    }

    /// Both records have the same time, and not the same values.
    @Test func RECORDS_18_3_keepsThePhotosRecordWhenOneChangeGaveBothTheirValues() throws {
        let copy: PhotoPath = "備份/IMG_0001.jpg"
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        entry(
                            photo, at: at("09:00"), from: ["tags": ["分級|限制級"]],
                            to: ["tags": ["分級|限制級", "地點|京都"]]),
                        entry(copy, at: at("09:00"), to: ["tags": ["地點|京都"]]),
                    ])
            ])
        try writeRecord(of: copy, changed: at("09:00"), ["tags": ["地點|京都"]])

        try expectItsOwn(RecordValues(tags: ["分級|限制級", "地點|京都"]), changed: at("09:00"), copy: copy)
    }

    /// The photo and its copy had the same tag when one of the two was renamed to `清水寺.jpg`, and got another one. By
    /// values and times alone, nobody could say which of them it was.
    @Test(arguments: [true, false])
    func RECORDS_18_3_tellsWhichOfThePhotoAndItsCopyWasRenamed(isThePhoto: Bool) throws {
        let copy: PhotoPath = "備份/IMG_0001.jpg"
        let renamed: PhotoPath = "旅行/清水寺.jpg"
        let first = isThePhoto ? photo : copy
        let tagged: [String: Any] = ["tags": ["地點|京都"]]
        let newest: [String: Any] = ["tags": ["地點|京都", "分級|限制級"]]
        try folder.writeLog(
            macBook,
            [
                logLine(id: "m1", time: at("09:00"), [entry(photo, at: at("09:00"), to: tagged)]),
                logLine(id: "m2", time: at("09:10"), [entry(copy, at: at("09:10"), to: tagged)]),
                logLine(
                    id: "m3", time: at("10:00"),
                    [entry(renamed, first: first, at: at("10:00"), from: tagged, to: newest)]),
            ])
        try writeRecord(of: renamed, first: first, changed: at("10:00"), newest)
        guard isThePhoto else {
            return try expectItsOwn(RecordValues(tags: ["地點|京都"]), changed: at("09:00"), copy: renamed)
        }
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        let values = RecordValues(tags: ["地點|京都", "分級|限制級"])
        #expect(
            try library.record(of: photo)
                == Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: at("10:00")))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
    }

    /// On one device, with no file lost. The change of 10:00 started from no values, and the one that cleared the photo
    /// led to it.
    @Test func RECORDS_18_3_takesTheNewerRecordOfAFileThatWasClearedBeforeItWasRenamed() throws {
        let other: PhotoPath = "旅行/清水寺.jpg"
        var library = try folder.library(as: macBook)
        try library.set(photo, at: at("09:00")) { $0.tags = ["地點|京都"] }
        try library.set(photo, at: at("09:30")) { $0.tags = [] }
        try folder.move(photo.path, to: other.path)
        try library.bringUpToDate()
        try library.set(other, at: at("10:00")) { $0.tags = ["分級|限制級"] }
        try folder.move(other.path, to: photo.path)

        try library.bringUpToDate()

        let values = RecordValues(tags: ["分級|限制級"])
        #expect(
            try library.record(of: photo)
                == Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: at("10:00")))
    }

    /// Each applies the photo's own changes first (RECORDS-20.1, RECORDS-26.1), here without an update before it.
    @Test(arguments: [true, false])
    func RECORDS_18_3_anUndoAndARenameStartFromThePhotosRecord(undo: Bool) throws {
        let tagged: [String: Any] = ["tags": ["分級|限制級"]]
        let rated: [String: Any] = ["tags": ["分級|限制級"], "rating": 5]
        let copy: PhotoPath = "備份/IMG_0001.jpg"
        try folder.writeLog(
            iPhone,
            [
                logLine(id: "p1", time: at("08:00"), [entry(photo, at: at("08:00"), to: tagged)]),
                logLine(id: "p2", time: at("09:00"), [entry(photo, at: at("09:00"), from: tagged, to: rated)]),
                logLine(id: "p3", time: at("10:00"), [entry(copy, at: at("10:00"), to: ["rating": 1])]),
            ])
        try writeRecord(of: copy, changed: at("10:00"), ["rating": 1])
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級"]))

        if undo {
            #expect(try library.undo("p2", at: at("11:00")).left.isEmpty)
            #expect(try library.values(of: photo) == RecordValues(tags: ["分級|限制級"]))
        } else {
            try library.editTagList(at: at("11:00")) { try $0.rename("分級|限制級", to: "R18") }
            #expect(try library.values(of: photo) == RecordValues(tags: ["分級|R18"], rating: 5))
        }
    }
}
