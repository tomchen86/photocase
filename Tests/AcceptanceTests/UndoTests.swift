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

    @Test func RECORDS_20_1_putsBackTheValuesFromBeforeAndLogsTheUndo() throws {
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"], "rating": 4])]
        )
        let library = try folder.library(as: macBook)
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

    @Test func RECORDS_20_1_leavesAnEmptyRecordWhenAPhotosFirstChangeIsUndone() throws {
        let library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] })

        try library.undo(change.id, at: at("10:00"))

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_20_1_undoesAChangeToSeveralPhotosAsOneChange() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        try folder.writeTagFile(in: "京都", [written("IMG_0002.jpg", size: 900, changed: at("08:00"), ["rating": 3])])
        let library = try folder.library(as: macBook)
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

    @Test func RECORDS_20_1_undoesAnotherDevicesChangeInItsOwnLog() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let phone = try folder.library(as: iPhone)
        let change = try #require(try phone.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        let phoneLogs = folder.files(under: "_photocase/logs/iPhone")
        let mac = try folder.library(as: macBook)

        try mac.undo(change.id, at: at("10:00"))

        #expect(try mac.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect(lines.first?["undoes"] as? String == change.id)
        #expect(!phoneLogs.isEmpty)
        #expect(folder.files(under: "_photocase/logs/iPhone") == phoneLogs)
    }

    @Test func RECORDS_20_1_undoesAnUndo() throws {
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"]])])
        let library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|奈良"] })
        let undo = try #require(try library.undo(change.id, at: at("10:00")).undo)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"]))

        try library.undo(undo.id, at: at("11:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|奈良"]), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(try folder.logLines(macBook).count == 3)
    }

    @Test func RECORDS_20_1_undoesAChangeThatTheTagFileLost() throws {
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

    // MARK: - A record that changed again

    @Test func RECORDS_21_1_leavesAndReportsARecordThatChangedAgain() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let library = try folder.library(as: macBook)
        let change = try #require(
            try library.change(["旅行/IMG_0001.jpg", "旅行/IMG_0002.jpg"], at: at("09:00")) { _, values in
                values.rating = 5
            })
        try library.set("旅行/IMG_0002.jpg", at: at("09:30")) { $0.title = "夜景" }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let left = Record(
            filename: "IMG_0002.jpg", size: 800, values: RecordValues(title: "夜景", rating: 5), changed: at("09:30"))
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == left)
        #expect(report.left == ["旅行/IMG_0002.jpg"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 3)
        let entries = try #require(lines.last?["records"] as? [[String: Any]])
        #expect(entries.map { $0["filename"] as? String } == ["IMG_0001.jpg"])
    }

    @Test func RECORDS_21_1_logsNoUndoWhenEveryRecordChangedAgain() throws {
        let library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try library.set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.rating = 3 }

        let report = try library.undo(change.id, at: at("10:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:30"))
        #expect(try folder.logLines(macBook).count == 2)
    }

    @Test func RECORDS_21_1_leavesARecordThatChangedAgainAndHoldsTheSameValues() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try library.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0.rating = 3 }
        try library.set("旅行/IMG_0001.jpg", at: at("09:20")) { $0.rating = 5 }

        let report = try library.undo(change.id, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 5), changed: at("09:20"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(try folder.logLines(macBook).count == 3)
    }

    @Test func RECORDS_21_1_changesNothingWhenAChangeIsUndoneASecondTime() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let library = try folder.library(as: macBook)
        let change = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 })
        try library.undo(change.id, at: at("10:00"))
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        let before = folder.allFiles

        let report = try library.undo(change.id, at: at("11:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(report.undo == nil)
        #expect(folder.allFiles == before)
    }

    @Test func RECORDS_21_1_leavesARecordThatAnotherDevicesLogChangedAgain() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let library = try folder.library(as: macBook)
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

    @Test func RECORDS_21_1_leavesTheRecordOfAPhotoThatWasRenamed() throws {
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
        let library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        let before = folder.allFiles
        #expect(before.keys.contains("_photocase/logs/MacBook/2026-12-20.jsonl"))

        #expect(throws: RecordsError.noLoggedChange(id: "no-such-change")) {
            try library.undo("no-such-change", at: at("10:00"))
        }
        #expect(folder.allFiles == before)
    }
}
