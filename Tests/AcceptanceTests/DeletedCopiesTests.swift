import Foundation
import PhotocaseCore
import Testing

/// The record of a copy whose file is gone waits for a file, and the photo has the size that it states. It is not the
/// photo's, however much later it is, where the logs show that it is the copy's.
@Suite struct DeletedCopiesTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
    }

    /// An entry of a log line about a file of 1,200 bytes.
    func entry(
        _ file: PhotoPath, at time: Date, from before: [String: Any] = [:], to after: [String: Any]
    ) -> [String: Any] {
        logged(file, size: 1200, changed: time, before: before, after: after)
    }

    /// The one record in a tag file: that of the copy, a file that is gone.
    func writeRecord(of copy: PhotoPath, changed: Date, _ values: [String: Any]) throws {
        try folder.writeTagFile(in: copy.folder, [written(copy.filename, size: 1200, changed: changed, values)])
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
    func RECORDS_18_2_keepsThePhotosRecordOverThatOfADeletedCopy(copy: String, first: [String]) throws {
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
    @Test func RECORDS_18_2_keepsThePhotosRecordOverThatOfACopyThatWasRenamed() throws {
        let own: [String: Any] = ["tags": ["分級|限制級"], "rating": 5]
        try folder.writeLog(
            macBook, [logLine(id: "m1", time: at("09:00"), [entry(photo, at: at("09:00"), to: own)])])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"), [entry("旅行/IMG_0001 2.jpg", at: at("10:00"), to: ["rating": 1])])
            ])
        try writeRecord(of: "旅行/清水寺.jpg", changed: at("10:00"), ["rating": 1])

        try expectItsOwn(
            RecordValues(tags: ["分級|限制級"], rating: 5), changed: at("09:00"), copy: "旅行/清水寺.jpg")
    }

    @Test func RECORDS_18_2_keepsThePhotosRecordOverThatOfACopyThatWasTaggedWithIt() throws {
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
    @Test func RECORDS_18_2_keepsThePhotosRecordWhenOneChangeGaveBothTheirValues() throws {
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

    /// The logs do not say whether the tag of `清水寺.jpg` came from the photo or from its copy, so the photo takes it.
    @Test func RECORDS_18_2_takesARecordThatAChangeToThePhotoCouldHaveLedTo() throws {
        let tagged: [String: Any] = ["tags": ["地點|京都"]]
        let newest: [String: Any] = ["tags": ["地點|京都", "分級|限制級"]]
        try folder.writeLog(
            macBook,
            [
                logLine(id: "m1", time: at("09:00"), [entry(photo, at: at("09:00"), to: tagged)]),
                logLine(id: "m2", time: at("09:10"), [entry("備份/IMG_0001.jpg", at: at("09:10"), to: tagged)]),
                logLine(
                    id: "m3", time: at("10:00"), [entry("旅行/清水寺.jpg", at: at("10:00"), from: tagged, to: newest)]),
            ])
        try writeRecord(of: "旅行/清水寺.jpg", changed: at("10:00"), newest)
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        let values = RecordValues(tags: ["地點|京都", "分級|限制級"])
        #expect(
            try library.record(of: photo)
                == Record(filename: "IMG_0001.jpg", size: 1200, values: values, changed: at("10:00")))
    }

    /// On one device, with no file lost. The change of 10:00 started from no values, and the one that cleared the photo
    /// led to it.
    @Test func RECORDS_18_2_takesTheNewerRecordOfAFileThatWasClearedBeforeItWasRenamed() throws {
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
    func RECORDS_18_2_anUndoAndARenameStartFromThePhotosRecord(undo: Bool) throws {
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
