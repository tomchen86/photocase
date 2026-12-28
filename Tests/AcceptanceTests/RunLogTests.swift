import Foundation
import PhotocaseCore
import Testing

/// What a run logs before it moves a photo, and how the photo's record then follows it on every device.
@Suite struct RunLogTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - The line of a run

    @Test func RECORDS_38_1_statesEveryMoveAndTheWholeRecord() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("匯入/IMG_0001.HEIC", bytes: 1200, modified: utc("2026-08-14T15:30:05.250Z"))
        try folder.photo("匯入/IMG_0001.MOV", bytes: 900, modified: utc("2026-08-14T15:30:07.750Z"))
        try folder.writeTagFile(
            in: "匯入",
            [
                written(
                    "IMG_0001.HEIC", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"], "x-agent": ["run": 3]])
            ])

        let report = try await folder.organize([
            ["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "rating": 5]
        ])

        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        let line = try #require(lines.first)
        #expect(line["id"] as? String == report.run?.id)
        #expect(line["device"] as? String == "MacBook")
        #expect(line["time"] as? String == "2026-12-20T10:00:00.000Z")
        #expect(line["undoes"] == nil)

        let moves = moves(line)
        try #require(moves.count == 2)
        for (move, name, new, size, modified) in [
            (moves[0], "IMG_0001.HEIC", "海邊.HEIC", 1200, "2026-08-14T15:30:05.000Z"),
            (moves[1], "IMG_0001.MOV", "海邊.MOV", 900, "2026-08-14T15:30:07.000Z"),
        ] {
            #expect(move["folder"] as? String == "匯入")
            #expect(move["filename"] as? String == name)
            #expect(number(move, "size") == size)
            #expect(move["modified"] as? String == modified)
            #expect(move["toFolder"] as? String == "旅行")
            #expect(move["toFilename"] as? String == new)
        }
        let record = try #require(moves[0]["record"] as? [String: Any])
        #expect(record["filename"] as? String == "IMG_0001.HEIC")
        #expect(tagTexts(record) == ["地點|京都"])
        #expect(number(record["x-agent"], "run") == 3)
        #expect(record["changed"] as? String == "2026-12-20T08:00:00.000Z")
        #expect(moves[1]["record"] == nil)

        let entries = entries(line)
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry["folder"] as? String == "旅行")
        #expect(entry["filename"] as? String == "海邊.HEIC")
        #expect(number(entry, "size") == 1200)
        #expect(entry["modified"] as? String == "2026-08-14T15:30:05.000Z")
        #expect(entry["changed"] as? String == "2026-12-20T10:00:00.000Z")
        #expect(tagTexts(entry["before"]) == ["地點|京都"])
        #expect(number(entry["before"], "rating") ?? 0 == 0)
        #expect(tagTexts(entry["after"]) == ["地點|京都"])
        #expect(number(entry["after"], "rating") == 5)

        let run = try #require(report.run)
        #expect(try folder.library(as: iPhone).loggedChanges() == [run])
        #expect(
            run.moves == [
                LoggedMove(
                    from: "匯入/IMG_0001.HEIC", to: "旅行/海邊.HEIC", size: 1200,
                    modified: utc("2026-08-14T15:30:05.000Z"),
                    record: Record(
                        filename: "IMG_0001.HEIC", size: 1200, values: RecordValues(tags: ["地點|京都"]),
                        changed: at("08:00"))),
                LoggedMove(
                    from: "匯入/IMG_0001.MOV", to: "旅行/海邊.MOV", size: 900, modified: utc("2026-08-14T15:30:07.000Z")),
            ])
    }

    /// A run that only moves `IMG_0001.jpg`, and only gives `封面.png` a title.
    func moveOneAndNameOne() async throws -> LoggedChange {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("封面.png", bytes: 700)
        try folder.writeTagFile([written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 4])])
        let report = try await folder.organize([
            ["path": "IMG_0001.jpg", "folder": "旅行"], ["path": "封面.png", "title": "封面"],
        ])
        return try #require(report.run)
    }

    @Test func RECORDS_38_1_statesAChangeOnlyWhereARecordChanges() async throws {
        let run = try await moveOneAndNameOne()

        let line = try #require(try folder.logLines(macBook).last)
        #expect(moves(line).map { $0["filename"] as? String } == ["IMG_0001.jpg"])
        #expect(entries(line).map { $0["filename"] as? String } == ["封面.png"])
        #expect(run.moves.count == 1 && run.records.count == 1)
    }

    @Test func RECORDS_38_1_logsTheMovesOfAnUndo() async throws {
        let run = try await moveOneAndNameOne()

        try folder.undo(run.id)

        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        let line = try #require(lines.last)
        #expect(line["undoes"] as? String == run.id)
        let moves = moves(line)
        #expect(moves.count == 1)
        #expect(moves.first?["folder"] as? String == "旅行")
        #expect(moves.first?["filename"] as? String == "IMG_0001.jpg")
        #expect(moves.first?["toFolder"] as? String == "")
        #expect(moves.first?["toFilename"] as? String == "IMG_0001.jpg")
    }

    @Test func RECORDS_38_1_writesTheLineBeforeAnythingElse() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200)
        try folder.photo("封面.png", bytes: 700)
        let before = folder.state
        let runSteps = StepLog(folder)
        let report = try await folder.organize(
            [["path": "封面.png", "rating": 3], ["path": "匯入/IMG_0001.jpg", "folder": "旅行/京都", "rating": 5]],
            onStep: { runSteps.add($0) })
        let run = try #require(report.run)
        let done = folder.state
        let undoSteps = StepLog(folder)
        try folder.undo(run.id, onStep: { undoSteps.add($0) })

        for (steps, start, lines) in [(runSteps, before, 1), (undoSteps, done, 2)] {
            try #require(steps.moments.count > 1)
            #expect(steps.steps.first == .log)
            #expect(steps.moments[0].state == start)
            #expect(!steps.steps.dropFirst().contains(.log))
            for moment in steps.moments.dropFirst() {
                let logged = try moment.copy.logLines(macBook)
                #expect(logged.count == lines)
                #expect(moves(logged.last).count == 1 && entries(logged.last).count == 2)
            }
        }
    }

    // MARK: - A record goes where its photo went

    let shot = utc("2026-08-14T15:30:05.000Z")
    let runID = "aaaaaaaa-0000-4000-8000-000000000010"
    let undoID = "aaaaaaaa-0000-4000-8000-000000000011"

    /// The record of `匯入/IMG_0001.jpg` from before the run, as its tag file and the log state it.
    let record = written(
        "IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"], "x-agent": ["run": 3]])

    /// The record of `旅行/海邊.jpg` once the run is done, as the tool writes it.
    let newRecord = written(
        "海邊.jpg", size: 1200, changed: at("10:00"),
        ["tags": ["地點|京都"], "rating": 5, "x-agent": ["run": 3], "originalFilename": "IMG_0001.jpg"])

    /// Logs a run of the `MacBook` at 10:00 that moves `匯入/IMG_0001.jpg` to `旅行/海邊.jpg`.
    func logRun(rating: Int? = 5) throws {
        let entries = rating.map {
            [
                logged(
                    "旅行/海邊.jpg", size: 1200, changed: at("10:00"), before: ["tags": ["地點|京都"]],
                    after: ["tags": ["地點|京都"], "rating": $0])
            ]
        }
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: runID, time: at("10:00"),
                    moves: [
                        loggedMove("匯入/IMG_0001.jpg", to: "旅行/海邊.jpg", size: 1200, modified: shot, record: record)
                    ], entries ?? [])
            ])
    }

    /// Logs a second run, at 11:00, that moves the photo on to `京都/夕陽.jpg`.
    func logSecondRun() throws {
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: "aaaaaaaa-0000-4000-8000-000000000012", time: at("11:00"),
                    moves: [
                        loggedMove(
                            "旅行/海邊.jpg", to: "京都/夕陽.jpg", size: 1200, modified: shot, record: newRecord)
                    ])
            ])
    }

    /// The record that the first run gave the photo, with this filename.
    func newRecord(as filename: String) -> [String: Any] {
        newRecord.merging(["filename": filename]) { $1 }
    }

    /// The library in which that run was cut off between the photo and its record.
    func cutOff(rating: Int? = 5) throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(rating: rating)
    }

    /// Expects the record of a photo with these values, with the field that the core does not recognize, and none in
    /// `匯入` unless the photo is there.
    func expectRecord(
        of photo: PhotoPath, _ values: RecordValues, changed: Date, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let expected = Record(filename: photo.filename, size: 1200, values: values, changed: changed)
        #expect(try folder.library().record(of: photo) == expected, sourceLocation: sourceLocation)
        #expect(
            number(folder.writtenRecord(photo)?["x-agent"], "run") == 3, "the unknown field",
            sourceLocation: sourceLocation)
        if photo.folder != "匯入" {
            #expect(folder.writtenRecords(in: "匯入").isEmpty, "the old record", sourceLocation: sourceLocation)
        }
    }

    @Test(arguments: [5, nil])
    func RECORDS_23_5_repairsARunThatWasCutOffBeforeTheRecord(rating: Int?) throws {
        try cutOff(rating: rating)
        let logs = folder.files(under: "_photocase/logs")

        try folder.bringUpToDate(as: iPhone)

        try expectRecord(
            of: "旅行/海邊.jpg", RecordValues(tags: ["地點|京都"], rating: rating ?? 0),
            changed: rating == nil ? at("08:00") : at("10:00"))
        #expect(folder.files(under: "_photocase/logs") == logs)
        let numbers = folder.fileNumbers
        try folder.bringUpToDate(as: macBook)
        #expect(folder.fileNumbers == numbers)
    }

    @Test(arguments: [false, true])
    func RECORDS_23_5_keepsTheRecordWithAPhotoThatTheDriveBringsLater(movedAgain: Bool) throws {
        let photo: PhotoPath = movedAgain ? "京都/夕陽.jpg" : "旅行/海邊.jpg"
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: photo.folder, [newRecord(as: photo.filename)])
        try folder.writeTagFile(in: "匯入", [])
        try logRun()
        if movedAgain { try logSecondRun() }
        let values = RecordValues(tags: ["地點|京都"], rating: 5)

        try folder.bringUpToDate(as: iPhone)
        try expectRecord(of: "匯入/IMG_0001.jpg", values, changed: at("10:00"))
        #expect(folder.writtenRecords(in: photo.folder).isEmpty)

        try folder.move("匯入/IMG_0001.jpg", to: photo.path)
        try folder.bringUpToDate(as: iPhone)
        try expectRecord(of: photo, values, changed: at("10:00"))
    }

    @Test func RECORDS_23_5_restoresARecordThatTheDriveDropped() throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/b.jpg", bytes: 800)
        let other = written("b.jpg", size: 800, changed: at("09:00"), ["title": "夜景"])
        try folder.writeTagFile(in: "旅行", [other])
        try folder.writeTagFile(in: "匯入", [])
        try logRun()

        try folder.bringUpToDate(as: iPhone)

        try expectRecord(of: "旅行/海邊.jpg", RecordValues(tags: ["地點|京都"], rating: 5), changed: at("10:00"))
        #expect(
            try folder.library().record(of: "旅行/b.jpg")
                == Record(filename: "b.jpg", size: 800, values: RecordValues(title: "夜景"), changed: at("09:00")))
    }

    @Test func RECORDS_23_5_takesAwayAnOldRecordThatTheDriveBringsBack() throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot)
        try folder.photo("匯入/IMG_0002.jpg", bytes: 1200, modified: utc("2026-08-15T08:00:00.000Z"))
        try folder.writeTagFile(in: "旅行", [newRecord])
        try folder.writeTagFile(in: "匯入", [])
        try logRun()
        let drive = TestCloudDrive(folder)
        drive.keep(jsonText(["records": [record]]), asVersion: "v1", of: "匯入/_photocase.json")

        let report = try folder.bringUpToDate(as: iPhone, in: drive)

        #expect(drive.versions(of: "匯入/_photocase.json") == [])
        try expectRecord(of: "旅行/海邊.jpg", RecordValues(tags: ["地點|京都"], rating: 5), changed: at("10:00"))
        #expect(report.notMoved == [])
    }

    @Test(arguments: [false, true])
    func RECORDS_23_5_takesAChangeThatAnotherDeviceMadeUnderTheOldName(movedAgain: Bool) throws {
        let photo: PhotoPath = movedAgain ? "京都/夕陽.jpg" : "旅行/海邊.jpg"
        try folder.photo(photo.path, bytes: 1200, modified: shot)
        try logRun()
        if movedAgain { try logSecondRun() }
        try folder.writeTagFile(in: photo.folder, [newRecord(as: photo.filename)])
        // The tag file of the old folder came from the `iPhone`, with the change that its log holds.
        let title: [String: Any] = ["tags": ["地點|京都"], "title": "清水寺"]
        try folder.writeTagFile(
            in: "匯入",
            [written("IMG_0001.jpg", size: 1200, changed: at("10:30"), title.merging(["x-agent": ["run": 3]]) { $1 })])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "bbbbbbbb-0000-4000-8000-000000000001", time: at("10:30"),
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: at("10:30"),
                            before: ["tags": ["地點|京都"]], after: title)
                    ])
            ])

        try folder.bringUpToDate(as: iPhone)

        try expectRecord(of: photo, RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 5), changed: at("10:30"))
        #expect(folder.writtenRecords(in: "旅行").count == (movedAgain ? 0 : 1))
    }

    @Test func RECORDS_23_5_takesAChangeUnderTheOldNameFromTheLogAlone() throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "旅行", [newRecord])
        try logRun()
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "bbbbbbbb-0000-4000-8000-000000000001", time: at("10:30"),
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, changed: at("10:30"), before: ["tags": ["地點|京都"]],
                            after: ["tags": ["地點|京都"], "title": "清水寺"])
                    ])
            ])

        try folder.bringUpToDate(as: macBook)

        try expectRecord(
            of: "旅行/海邊.jpg", RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 5), changed: at("10:30"))
    }

    @Test func RECORDS_23_5_restoresTheRecordOfAPhotoWhoseRunWasUndone() throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try logRun()
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: undoID, time: at("11:00"), undoes: runID,
                    moves: [
                        loggedMove("旅行/海邊.jpg", to: "匯入/IMG_0001.jpg", size: 1200, modified: shot, record: newRecord)
                    ],
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, changed: at("11:00"),
                            before: ["tags": ["地點|京都"], "rating": 5], after: ["tags": ["地點|京都"]])
                    ])
            ])

        try folder.bringUpToDate(as: iPhone)

        try expectRecord(of: "匯入/IMG_0001.jpg", RecordValues(tags: ["地點|京都"]), changed: at("11:00"))
        #expect(folder.writtenRecords(in: "旅行").isEmpty)
        #expect(folder.originalFilename("匯入/IMG_0001.jpg") == nil)
    }

    @Test(arguments: [5, nil])
    func RECORDS_23_5_comesBeforeAChange(rating: Int?) throws {
        try cutOff(rating: rating)

        try folder.library(as: iPhone).set("旅行/海邊.jpg", at: at("11:00")) { $0.title = "清水寺" }

        for _ in 1...2 {
            #expect(
                try folder.library().record(of: "旅行/海邊.jpg")
                    == Record(
                        filename: "海邊.jpg", size: 1200,
                        values: RecordValues(tags: ["地點|京都"], title: "清水寺", rating: rating ?? 0),
                        changed: at("11:00")))
            try folder.bringUpToDate()
        }
        try expectRecord(
            of: "旅行/海邊.jpg", RecordValues(tags: ["地點|京都"], title: "清水寺", rating: rating ?? 0), changed: at("11:00"))
    }

    @Test(arguments: [5, nil])
    func RECORDS_23_5_comesBeforeATagIsRenamed(rating: Int?) throws {
        try folder.setTags(["地點|京都"])
        try cutOff(rating: rating)
        var library = try folder.library(as: iPhone)
        var tags = library.tagList
        try tags.rename("地點|京都", to: "Kyoto")

        try library.save(tags, at: at("11:00"))
        try folder.bringUpToDate()

        try expectRecord(
            of: "旅行/海邊.jpg", RecordValues(tags: ["地點|Kyoto"], rating: rating ?? 0), changed: at("11:00"))
    }
}
