import Foundation
import PhotocaseCore
import Testing

/// Undoing a change that a log holds.
@Suite struct UndoTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.photo("京都/IMG_0002.jpg", bytes: 900)
    }

    // MARK: - Putting back the values from before

    @Test func RECORDS_20_2_putsBackTheValuesFromBeforeAndLogsTheUndo() throws {
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"], "rating": 4])]
        )
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|奈良"] })

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"], rating: 4),
            changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left.isEmpty)
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        let undo = try #require(lines.last)
        #expect(undo["time"] as? String == "2026-12-20T10:00:00.000Z")
        #expect(undo["undoes"] as? String == change.id)
        #expect(undo["id"] as? String != change.id)
        let entries = try #require(undo["records"] as? [[String: Any]])
        #expect(entries.count == 1)
        #expect(entries.first?["filename"] as? String == "IMG_0001.jpg")
        #expect(entries.first?["changed"] as? String == "2026-12-20T10:00:00.000Z")
        #expect(tagTexts(entries.first?["before"]) == ["地點|奈良"])
        #expect(tagTexts(entries.first?["after"]) == ["地點|京都"])
        #expect(number(entries.first?["after"], "rating") == 4)
        #expect(report.undo?.undoes == change.id)
        #expect(try library.loggedChanges().last == report.undo)
    }

    @Test func RECORDS_20_2_leavesAnEmptyRecordWhenAPhotosFirstChangeIsUndone() throws {
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] })

        try library.undo(change.id, at: at("10:00"))

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_20_2_undoesAChangeToSeveralPhotosAsOneChange() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        try folder.writeTagFile(in: "京都", [written("IMG_0002.jpg", size: 900, changed: at("08:00"), ["rating": 3])])
        var library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(["旅行/IMG_0001.jpg", "京都/IMG_0002.jpg"], at: at("09:00")) { _, values in
                values.rating = 5
            })
        #expect(try library.values(of: "京都/IMG_0002.jpg") == RecordValues(rating: 5))

        try library.undo(change.id, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        #expect(try library.values(of: "京都/IMG_0002.jpg") == RecordValues(rating: 3))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect((lines.last?["records"] as? [[String: Any]])?.count == 2)
    }

    @Test func RECORDS_20_2_undoesAnotherDevicesChangeInItsOwnLog() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let phone = try folder.library(as: iPhone)
        let change = try #require(try phone.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        let phoneLogs = folder.files(under: folder.logFolder(iPhone))
        var mac = try folder.library(as: macBook)

        try mac.undo(change.id, at: at("10:00"))

        #expect(try mac.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect(lines.first?["undoes"] as? String == change.id)
        #expect(!phoneLogs.isEmpty)
        #expect(folder.files(under: folder.logFolder(iPhone)) == phoneLogs)
    }

    @Test func RECORDS_20_2_undoesAnUndo() throws {
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"]])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|奈良"] })
        let undo = try #require(try library.undo(change.id, at: at("10:00")).undo)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"]))

        try library.undo(undo.id, at: at("11:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|奈良"]), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(try folder.logLines(macBook).count == 3)
    }

    @Test func RECORDS_20_2_undoesAChangeThatTheTagFileLost() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let before = try #require(folder.data("旅行/_photocase.json"))
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try before.write(to: folder.url.appendingPathComponent("旅行/_photocase.json"))

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 2), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left.isEmpty)
        #expect(try folder.logLines(macBook).count == 2)

        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_20_2_givesAnUndoATimeAfterTheOneTheRecordHasWhenTheClockIsBehind() throws {
        // A device whose clock is ahead wrote the record at 09:05; this device's clock says 09:00.
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:05"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.001Z")

        let report = try library.undo(change.id, at: at("09:01"))

        #expect(report.left.isEmpty)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.002Z")
        let undo = try #require(try folder.logLines(macBook).last)
        #expect(undo["time"] as? String == "2026-12-20T09:01:00.000Z")
        #expect((undo["records"] as? [[String: Any]])?.first?["changed"] as? String == "2026-12-20T09:05:00.002Z")

        // The undone change is in the log with 09:05:00.001: it must not come back.
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.002Z")
    }

    // MARK: - A record that changed again

    /// Somebody takes the private tag off two photos by mistake, and gives one of them a rating before they see it.
    @Test func RECORDS_21_3_givesATagBackToAPhotoThatGotARatingSince() throws {
        let photos: [PhotoPath] = ["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"]
        var library = try folder.library(as: macBook)
        try library.change(photos, at: at("08:00")) { $1.tags = ["分級|限制級"] }
        let change = try #require(try library.change(photos, at: at("09:00")) { $1.tags = [] })
        try library.set("旅行/IMG_0002.jpg", at: at("09:30")) { $0.rating = 5 }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(report.left == [])
        let undo = try #require(report.undo)
        #expect(undo.records.map(\.photo) == photos)
        for _ in 1...2 {
            #expect(
                try folder.allValues() == [
                    "旅行/IMG_0001.jpg": RecordValues(tags: ["分級|限制級"]),
                    "旅行/IMG_0002.jpg": RecordValues(tags: ["分級|限制級"], rating: 5),
                ])
            for photo in photos { #expect(try library.record(of: photo)?.changed == at("10:00")) }
            try folder.bringUpToDate()
        }

        #expect(try library.undo(undo.id, at: at("11:00")).left == [])
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0002.jpg": RecordValues(rating: 5)])
            try folder.bringUpToDate()
        }
    }

    /// The rating is what the first change gave again, but only since the second one was undone.
    @Test func RECORDS_21_3_undoesOneChangeAfterTheOther() throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let first = try #require(try library.set(photo, at: at("09:00")) { $0.rating = 5 })
        let second = try #require(try library.set(photo, at: at("09:10")) { $0.rating = 3 })
        try library.undo(second.id, at: at("09:20"))
        #expect(try library.values(of: photo) == RecordValues(rating: 5))

        let report = try library.undo(first.id, at: at("10:00"))

        #expect(report.left == [])
        for _ in 1...2 {
            #expect(try folder.allValues() == [photo.path: RecordValues(rating: 2)])
            #expect(try library.record(of: photo)?.changed == at("10:00"))
            try folder.bringUpToDate()
        }
    }

    /// One change gave both photos the same values, and the second has the first one's name now.
    @Test func RECORDS_21_3_leavesAnotherPhotoThatHasTheNameNow() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: utc("2026-08-14T15:30:05.000Z"))
        try folder.photo("旅行/IMG_0002.jpg", bytes: 1200, modified: utc("2026-09-01T08:00:00.000Z"))
        try folder.library().set("旅行/IMG_0002.jpg", at: at("08:00")) { $0.rating = 3 }
        let photos: [PhotoPath] = ["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"]
        let change = try #require(try folder.library().change(photos, at: at("09:00")) { $1.rating = 5 })
        try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg")
        try folder.move("旅行/IMG_0002.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()

        let report = try folder.undo(change.id, at: at("10:00"))

        #expect(report.undo == nil)
        #expect(report.left == photos)
        let rated = RecordValues(rating: 5)
        #expect(try folder.allValues() == ["京都/IMG_0001.jpg": rated, "旅行/IMG_0001.jpg": rated])
    }

    @Test func RECORDS_21_3_leavesAndReportsARecordThatChangedAgain() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("09:00")) { _, values in
                (values.tags, values.rating) = (["地點|京都"], 5)
            })
        try library.set("旅行/IMG_0002.jpg", at: at("09:30")) { $0.rating = 3 }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let left = Record(
            filename: "IMG_0002.jpg", size: 800, values: RecordValues(tags: ["地點|京都"], rating: 3),
            changed: at("09:30"))
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == left)
        #expect(report.left == ["旅行/IMG_0002.jpg"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 3)
        let entries = try #require(lines.last?["records"] as? [[String: Any]])
        #expect(entries.map { $0["filename"] as? String } == ["IMG_0001.jpg"])
    }

    /// Another program corrects the title that the change gave, or adds a description, and leaves the time of the record.
    @Test(arguments: [true, false])
    func RECORDS_21_3_leavesARecordInWhichSomebodyCorrectedWhatTheChangeGave(isCorrected: Bool) throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        let change = try #require(
            try folder.library().set(photo, at: at("09:00")) { ($0.title, $0.rating) = ("清水寺", 5) })
        var record = try #require(folder.writtenRecord(photo))
        if isCorrected { record["title"] = "音羽山清水寺" } else { record["description"] = "夜景" }
        try folder.writeTagFile(in: "旅行", [record])

        let report = try folder.undo(change.id, at: at("10:00"))

        #expect(report.left == (isCorrected ? [photo] : []))
        #expect((report.undo == nil) == isCorrected)
        let values = isCorrected ? RecordValues(title: "音羽山清水寺", rating: 5) : RecordValues(description: "夜景")
        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: values, changed: at(isCorrected ? "09:00" : "10:00"))
        for _ in 1...2 {
            #expect(try folder.library().record(of: photo) == expected)
            try folder.bringUpToDate()
        }
    }

    /// The change put one tag in the place of another. Somebody takes the new one out of the tag file, or puts the old one back,
    /// and leaves the time of the record.
    @Test(arguments: [[], ["地點|京都", "地點|奈良"]])
    func RECORDS_21_3_leavesARecordInWhichSomebodyCorrectedTheTags(tags: [TagPath]) throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"]])])
        let change = try #require(try folder.library().set(photo, at: at("09:00")) { $0.tags = ["地點|奈良"] })
        var record = try #require(folder.writtenRecord(photo))
        record["tags"] = tags.map(\.text)
        try folder.writeTagFile(in: "旅行", [record])

        let report = try folder.undo(change.id, at: at("10:00"))

        #expect(report.left == [photo])
        #expect(report.undo == nil)
        #expect(try folder.library().values(of: photo) == RecordValues(tags: tags))
    }

    @Test func RECORDS_21_3_logsNoUndoWhenEveryRecordChangedAgain() throws {
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try library.set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.rating = 3 }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:30"))
        #expect(try folder.logLines(macBook).count == 2)
    }

    @Test(arguments: [
        [RecordValues(rating: 5), RecordValues(rating: 3)],
        [RecordValues(tags: ["分級|限制級"], rating: 2), RecordValues(rating: 2)],
        [RecordValues(title: "清水寺", rating: 2), RecordValues(rating: 2)],
        [RecordValues(description: "夜景", rating: 2), RecordValues(rating: 2)],
        [RecordValues(rating: 2, source: "https://example.com/1"), RecordValues(rating: 2)],
    ])
    func RECORDS_21_3_leavesARecordThatChangedAgainAndHoldsTheSameValues(values: [RecordValues]) throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0 = values[0] })
        try library.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0 = values[1] }
        try library.set("旅行/IMG_0001.jpg", at: at("09:20")) { $0 = values[0] }

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: values[0], changed: at("09:20"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(try folder.logLines(macBook).count == 3)
    }

    @Test func RECORDS_21_3_changesNothingWhenAChangeIsUndoneASecondTime() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try library.undo(change.id, at: at("10:00"))
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let before = folder.allFiles
        let numbers = folder.fileNumbers

        let report = try library.undo(change.id, at: at("11:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(folder.allFiles == before)
        #expect(folder.fileNumbers == numbers)
    }

    /// The first undo leaves the second photo for its later rating. Once that is undone too, nothing keeps the photo from it.
    @Test func RECORDS_21_3_undoesAChangeOnceMoreForAPhotoThatItsUndoLeft() throws {
        let photos: [PhotoPath] = ["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"]
        var library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(photos, at: at("09:00")) { ($1.tags, $1.rating) = (["地點|京都"], 5) })
        let later = try #require(try library.set(photos[1], at: at("09:30")) { $0.rating = 3 })
        #expect(try library.undo(change.id, at: at("10:00")).left == [photos[1]])
        #expect(try library.undo(later.id, at: at("10:10")).left == [])
        #expect(try folder.allValues() == [photos[1].path: RecordValues(tags: ["地點|京都"], rating: 5)])

        let report = try library.undo(change.id, at: at("10:20"))

        #expect(report.left == [photos[0]])
        #expect(report.undo?.records.map(\.photo) == [photos[1]])
        for _ in 1...2 {
            #expect(try folder.allValues() == [:])
            #expect(try library.record(of: photos[1])?.changed == at("10:20"))
            try folder.bringUpToDate()
        }
    }

    /// Somebody takes an undo back, and then wants it after all.
    @Test func RECORDS_21_3_undoesAChangeAgainOnceItsUndoIsUndone() throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set(photo, at: at("09:00")) { $0.rating = 5 })
        let undo = try #require(try library.undo(change.id, at: at("10:00")).undo)
        try library.undo(undo.id, at: at("11:00"))
        #expect(try library.values(of: photo) == RecordValues(rating: 5))

        // The undo is undone already, and the change is not.
        #expect(try library.undo(undo.id, at: at("11:30")).left == [photo])
        #expect(try library.undo(change.id, at: at("12:00")).left == [])
        #expect(try library.undo(undo.id, at: at("12:30")).left == [photo])

        for _ in 1...2 {
            #expect(try folder.allValues() == [photo.path: RecordValues(rating: 2)])
            #expect(try library.record(of: photo)?.changed == at("12:00"))
            try folder.bringUpToDate()
        }
    }

    /// Another program puts the tag back in the tag file, and leaves the time.
    @Test func RECORDS_21_3_changesNothingASecondTimeWhereSomebodyPutTheTagBackByHand() throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        var library = try folder.library(as: macBook)
        try library.set(photo, at: at("08:00")) { $0.rating = 2 }
        let change = try #require(try library.set(photo, at: at("09:00")) { $0.tags = ["分級|限制級"] })
        try library.undo(change.id, at: at("10:00"))
        var record = try #require(folder.writtenRecord(photo))
        record["tags"] = ["分級|限制級"]
        try folder.writeTagFile(in: "旅行", [record])

        let report = try library.undo(change.id, at: at("11:00"))

        #expect(report == UndoReport(undo: nil, left: [photo]))
        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["分級|限制級"], rating: 2),
            changed: at("10:00"))
        #expect(try library.record(of: photo) == expected)
        #expect(try folder.logLines(macBook).count == 3)
    }

    /// Nobody knows what else the other program has changed.
    @Test func RECORDS_21_3_leavesARecordThatAnotherProgramGaveANewTime() throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set(photo, at: at("09:00")) { $0.rating = 5 })
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", size: 1200, changed: at("09:30"), ["rating": 5, "description": "夜景"])])

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(report == UndoReport(undo: nil, left: [photo]))
        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(description: "夜景", rating: 5),
            changed: at("09:30"))
        for _ in 1...2 {
            #expect(try library.record(of: photo) == expected)
            try folder.bringUpToDate()
        }
    }

    /// The iPhone found the tag in the photo itself, or in a record that another program had written, and gave a rating. Without
    /// the undone change the photo is private too.
    @Test(arguments: [nil, "08:30", "09:10"])
    func RECORDS_21_3_leavesAPhotoThatHasTheTagFromElsewhereToo(since: String?) throws {
        let photo: PhotoPath = "旅行/IMG_0001.jpg"
        let change = try #require(
            try folder.library().set(photo, at: at("09:00")) { $0.tags = ["分級|限制級"] })
        var found: [String: Any] = ["tags": ["分級|限制級"]]
        found["changed"] = since.map { stamp(at($0)) }
        let rated = logged(
            photo, size: 1200, changed: at("09:30"), before: found, after: ["tags": ["分級|限制級"], "rating": 5])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:30"), [rated])])
        try folder.bringUpToDate()

        let report = try folder.undo(change.id, at: at("10:00"))

        #expect(report == UndoReport(undo: nil, left: [photo]))
        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["分級|限制級"], rating: 5),
            changed: at("09:30"))
        for device in [macBook, iPhone] {
            try folder.bringUpToDate(as: device)
            #expect(try folder.library().record(of: photo) == expected)
        }
    }

    @Test func RECORDS_21_3_leavesARecordThatAnotherDevicesLogChangedAgain() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:30"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:30"), before: ["rating": 5],
                            after: ["rating": 3])
                    ])
            ]
        )

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 3), changed: at("09:30"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
    }

    @Test func RECORDS_21_3_leavesARecordThatAnotherDeviceChangedAtTheSameTime() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        // The drive made another device's record the file: the same time, other values.
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 3])])

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 3), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(try folder.logLines(macBook).count == 1)
    }

    @Test(arguments: [true, false])
    func RECORDS_21_3_leavesTheRecordOfAPhotoThatIsNoLongerThereBeforeTheLibraryIsBroughtUpToDate(
        renamed: Bool
    ) throws {
        var library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("09:00")) { _, values in
                values.rating = 5
            })
        if renamed {
            try folder.move("旅行/IMG_0001.jpg", to: "旅行/清水寺.jpg")
        } else {
            // Another file under the same name: its size differs.
            try folder.photo("旅行/IMG_0001.jpg", bytes: 1500)
        }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        let left = try #require(folder.writtenRecord("旅行/IMG_0001.jpg"))
        #expect(number(left, "rating") == 5)
        #expect(left["changed"] as? String == "2026-12-20T09:00:00.000Z")
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues())
        let entries = try #require(try folder.logLines(macBook).last?["records"] as? [[String: Any]])
        #expect(entries.map { $0["filename"] as? String } == ["IMG_0002.jpg"])
    }

    @Test func RECORDS_5_1_refusesAnUndoThatNamesARecordOfAFolderWhoseTagFileCannotBeRead() throws {
        var library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(["旅行/IMG_0001.jpg", "京都/IMG_0002.jpg"], at: at("09:00")) { _, values in
                values.rating = 5
            })
        try folder.write("not json", to: "旅行/_photocase.json")
        let logs = folder.files(under: "_photocase/logs")

        #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try library.undo(change.id, at: at("10:00"))
        }
        #expect(try library.values(of: "京都/IMG_0002.jpg") == RecordValues(rating: 5))
        #expect(folder.text("旅行/_photocase.json") == "not json")
        #expect(!logs.isEmpty)
        #expect(folder.files(under: "_photocase/logs") == logs)
    }

    @Test func RECORDS_21_3_leavesTheRecordOfAPhotoThatWasRenamed() throws {
        var library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try folder.move("旅行/IMG_0001.jpg", to: "旅行/清水寺.jpg")
        try library.bringUpToDate()

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(try library.values(of: "旅行/清水寺.jpg") == RecordValues(rating: 5))
        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
    }

    // MARK: - A change no log holds

    @Test func RECORDS_22_1_reportsAChangeThatNoLogHolds() throws {
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        let before = folder.allFiles
        #expect(before.keys.contains("_photocase/logs/\(macBookID)/2026-12-20.jsonl"))

        #expect(throws: RecordsError.noLoggedChange(id: "no-such-change")) {
            try library.undo("no-such-change", at: at("10:00"))
        }
        #expect(folder.allFiles == before)
    }
}
