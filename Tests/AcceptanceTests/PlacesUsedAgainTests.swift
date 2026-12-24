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
    /// `stated` is whether the log says when the file was last modified, which it did not always.
    func useTheFolderAgain(stated: Bool = true) throws {
        let record = written("DSC00001.ARW", size: 1200, changed: at("09:00"), ["rating": 4])
        try folder.photo("旅行/DSC00001.ARW", bytes: 1200, modified: shot)
        try folder.photo("匯入/DSC00001.ARW", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [record])
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: changeID, time: at("09:00"),
                    [
                        logged(
                            "匯入/DSC00001.ARW", size: 1200, modified: stated ? shot : nil, changed: at("09:00"),
                            after: ["rating": 4])
                    ]),
                runLine(
                    id: runID, time: at("10:00"),
                    moves: [
                        loggedMove(
                            "匯入/DSC00001.ARW", to: "旅行/DSC00001.ARW", size: 1200, modified: shot, record: record)
                    ]),
            ])
    }

    @Test(arguments: [true, false])
    func RECORDS_23_5_givesANewPhotoNothingOfTheOneBefore(stated: Bool) throws {
        try useTheFolderAgain(stated: stated)

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00"))])
    }

    @Test func RECORDS_23_5_startsANewPhotoWithoutValues() throws {
        try useTheFolderAgain()

        try folder.library(as: macBook).set("匯入/DSC00001.ARW", at: at("11:00")) { $0.rating = 1 }

        let entry = try #require(entries(try folder.logLines(macBook).last).first)
        #expect(entry["modified"] as? String == stamp(another))
        #expect(number(entry["before"], "rating") ?? 0 == 0)
        #expect(number(entry["after"], "rating") == 1)
        for _ in 1...2 {
            #expect(
                try folder.allRecords() == [
                    "旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00")),
                    "匯入/DSC00001.ARW": rated("DSC00001.ARW", 1, changed: at("11:00")),
                ])
            try folder.bringUpToDate(as: iPhone)
        }
    }

    /// The record says neither which photo it is of nor when that was last modified. So it is that of the photo at its place.
    @Test func RECORDS_23_5_leavesANewPhotoTheRecordThatAnotherProgramWroteForIt() throws {
        try useTheFolderAgain()
        try folder.writeTagFile(
            in: "匯入", [written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1])])

        for _ in 1...2 {
            try folder.bringUpToDate(as: iPhone)
            #expect(
                try folder.allRecords() == [
                    "旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00")),
                    "匯入/DSC00001.ARW": rated("DSC00001.ARW", 1, changed: at("11:00")),
                ])
        }
    }

    /// The new photo in `匯入` got the rating 1 at 11:00.
    func rateTheNewPhoto() throws {
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "aaaaaaaa-0000-4000-8000-000000000002", time: at("11:00"),
                    [
                        logged(
                            "匯入/DSC00001.ARW", size: 1200, modified: another, changed: at("11:00"),
                            after: ["rating": 1])
                    ])
            ])
    }

    /// `logged` is whether the drive has brought the log of the change too, and not only the tag file.
    @Test(arguments: [true, false])
    func RECORDS_23_5_keepsTheFirstPhotosRecordWhenTheNewOneGoes(logged: Bool) throws {
        try useTheFolderAgain()
        if logged { try rateTheNewPhoto() }
        try folder.writeTagFile(
            in: "匯入",
            [written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1, "modified": stamp(another)])])
        try folder.remove("匯入/DSC00001.ARW")

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().record(of: "旅行/DSC00001.ARW") == rated("DSC00001.ARW", 4, changed: at("09:00")))
    }

    @Test func RECORDS_23_5_tellsThePhotosApartThatTwoRunsTookFromOnePlace() throws {
        try useTheFolderAgain()
        try rateTheNewPhoto()
        let record = written(
            "DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1, "modified": stamp(another)])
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
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: phoneChangeID, time: at("12:30"),
                    [
                        logged(
                            "匯入/DSC00001.ARW", size: 1200, modified: another, changed: at("12:30"),
                            before: ["rating": 1], after: ["rating": 2])
                    ])
            ])
        try folder.bringUpToDate(as: iPhone)
        #expect(
            try folder.allRecords() == [
                "旅行/DSC00001.ARW": first, "京都/DSC00001.ARW": rated("DSC00001.ARW", 2, changed: at("12:30")),
            ])
    }

    @Test func RECORDS_23_5_doesNotFollowBySizeWhatALogKnows() throws {
        // Without a log, the record in `匯入` would go to the only photo of its name and size in another folder.
        try useTheFolderAgain()
        try rateTheNewPhoto()
        try folder.writeTagFile(
            in: "匯入",
            [written("DSC00001.ARW", size: 1200, changed: at("11:00"), ["rating": 1, "modified": stamp(another)])])
        try folder.remove("匯入/DSC00001.ARW")
        try folder.writeTagFile(in: "旅行", [])

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().record(of: "旅行/DSC00001.ARW") == rated("DSC00001.ARW", 4, changed: at("09:00")))
    }

    /// Which photo the `iPhone` had as `匯入/DSC00001.ARW` when it gave that the rating 2, half an hour after a run of
    /// which it had not heard, and whether the drive brought the tag file that it wrote beside its log.
    @Test(arguments: [true, false], [true, false])
    func RECORDS_23_5_givesAChangeToThePhotoThatTheDeviceHadThere(new: Bool, withTagFile: Bool) throws {
        try useTheFolderAgain()
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: phoneChangeID, time: at("10:30"),
                    [
                        logged(
                            "匯入/DSC00001.ARW", size: 1200, modified: new ? another : shot, changed: at("10:30"),
                            before: new ? [:] : ["rating": 4], after: ["rating": 2])
                    ])
            ])
        if withTagFile {
            try folder.writeTagFile(
                in: "匯入",
                [
                    written(
                        "DSC00001.ARW", size: 1200, changed: at("10:30"),
                        ["rating": 2, "modified": stamp(new ? another : shot)])
                ])
        }

        try folder.bringUpToDate(as: macBook)

        let changed = rated("DSC00001.ARW", 2, changed: at("10:30"))
        #expect(
            try folder.allRecords()
                == (new
                    ? [
                        "旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00")),
                        "匯入/DSC00001.ARW": changed,
                    ] : ["旅行/DSC00001.ARW": changed]))
    }

    @Test func RECORDS_23_5_tellsTwoPhotosOfOneBurstApart() throws {
        // The second photo has the name that the first had, and is like it in size and in the second it was taken.
        let (firstID, secondID) = (
            "旅行/海邊.ARW/1200/\(stamp(shot))", "旅行/海邊 (2).ARW/1200/\(stamp(shot))"
        )
        let first = written("海邊.ARW", size: 1200, changed: at("09:00"), ["rating": 4, "photo": firstID])
        try folder.photo("旅行/夕陽.ARW", bytes: 1200, modified: shot)
        try folder.photo("旅行/海邊.ARW", bytes: 1200, modified: shot)
        try folder.writeTagFile(
            in: "旅行",
            [
                written(
                    "夕陽.ARW", size: 1200, changed: at("09:00"),
                    ["rating": 4, "originalFilename": "海邊.ARW", "photo": firstID]),
                written("海邊.ARW", size: 1200, ["originalFilename": "海邊 (2).ARW", "photo": secondID]),
            ])
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: changeID, time: at("09:00"),
                    [
                        logged(
                            "旅行/海邊.ARW", size: 1200, modified: shot, changed: at("09:00"), after: ["rating": 4],
                            photo: firstID, copies: 1)
                    ]),
                runLine(
                    id: runID, time: at("10:00"),
                    moves: [
                        loggedMove(
                            "旅行/海邊.ARW", to: "旅行/夕陽.ARW", size: 1200, modified: shot, record: first,
                            photo: firstID, copies: 1)
                    ]),
                runLine(
                    id: secondRunID, time: at("11:00"),
                    moves: [
                        loggedMove(
                            "旅行/海邊 (2).ARW", to: "旅行/海邊.ARW", size: 1200, modified: shot, photo: secondID,
                            copies: 1)
                    ]),
            ])

        try folder.bringUpToDate(as: iPhone)
        #expect(try folder.allValues() == ["旅行/夕陽.ARW": RecordValues(rating: 4)])

        // The `iPhone` had not heard of the runs when it changed the first photo under its old name.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: phoneChangeID, time: at("10:30"),
                    [
                        logged(
                            "旅行/海邊.ARW", size: 1200, modified: shot, changed: at("10:30"),
                            before: ["rating": 4], after: ["rating": 2], photo: firstID, copies: 1)
                    ])
            ])
        try folder.bringUpToDate(as: macBook)
        #expect(try folder.allValues() == ["旅行/夕陽.ARW": RecordValues(rating: 2)])

        // The one that is left is still the second, although the first was once there and was like it.
        try folder.remove("旅行/夕陽.ARW")
        try folder.bringUpToDate(as: iPhone)
        #expect(try folder.allValues() == ["旅行/夕陽.ARW": RecordValues(rating: 2)])
    }

    /// `stated` is whether the log says when the file was last modified, which it did not always.
    @Test(arguments: [true, false])
    func RECORDS_23_5_givesAPhotoNothingThatWasLoggedInItsPlaceBefore(stated: Bool) async throws {
        // A photo of that name was rated in `旅行`, and then renamed in Finder. It took its record along.
        try folder.photo("旅行/夕陽.ARW", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [written("夕陽.ARW", size: 1200, changed: at("09:00"), ["rating": 4])])
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: changeID, time: at("09:00"),
                    [
                        logged(
                            "旅行/DSC00001.ARW", size: 1200, modified: stated ? another : nil, changed: at("09:00"),
                            after: ["rating": 4])
                    ])
            ])
        try folder.photo("匯入/DSC00001.ARW", bytes: 1200, modified: shot)

        try await folder.organize([["path": "匯入/DSC00001.ARW", "folder": "旅行"]])

        #expect(Set(folder.photoFiles.keys) == ["旅行/夕陽.ARW", "旅行/DSC00001.ARW"])
        for _ in 1...2 {
            #expect(try folder.allRecords() == ["旅行/夕陽.ARW": rated("夕陽.ARW", 4, changed: at("09:00"))])
            try folder.bringUpToDate(as: iPhone)
        }
    }

    /// How the second of two photos got the name that the first had, and its size.
    /// `size` is that of the second photo. Without `isLogged`, both records were written by hand, with one time.
    @Test(arguments: [
        (true, 1200, true), (true, 900, true), (false, 1200, true), (false, 900, true), (true, 1200, false),
        (false, 900, false),
    ])
    func RECORDS_23_5_tellsPhotosApartThatOneChangeGaveTheSameValues(byARun: Bool, size: Int, isLogged: Bool) throws {
        try folder.photo("旅行/夕陽.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/海邊.jpg", bytes: size, modified: another)
        let first = written("海邊.jpg", size: 1200, changed: at("09:00"), ["rating": 4])
        let second = written("海邊 (2).jpg", size: size, changed: at("09:00"), ["rating": 4])
        try folder.writeTagFile(
            in: "旅行",
            [
                written("夕陽.jpg", size: 1200, changed: at("09:00"), ["rating": 4, "originalFilename": "海邊.jpg"]),
                byARun
                    ? written(
                        "海邊.jpg", size: size, changed: at("09:00"),
                        ["rating": 4, "originalFilename": "海邊 (2).jpg"]) : second,
            ])
        var lines = [
            runLine(
                id: runID, time: at("10:00"),
                moves: [loggedMove("旅行/海邊.jpg", to: "旅行/夕陽.jpg", size: 1200, modified: shot, record: first)])
        ]
        if isLogged {
            let change = logLine(
                id: changeID, time: at("09:00"),
                [
                    logged("旅行/海邊.jpg", size: 1200, modified: shot, changed: at("09:00"), after: ["rating": 4]),
                    logged(
                        "旅行/海邊 (2).jpg", size: size, modified: another, changed: at("09:00"), after: ["rating": 4]),
                ])
            lines.insert(change, at: 0)
        }
        if byARun {
            lines.append(
                runLine(
                    id: secondRunID, time: at("11:00"),
                    moves: [
                        loggedMove(
                            "旅行/海邊 (2).jpg", to: "旅行/海邊.jpg", size: size, modified: another, record: second)
                    ]))
        }
        try folder.writeLog(macBook, lines)

        for _ in 1...2 {
            try folder.bringUpToDate(as: iPhone)
            #expect(
                try folder.allRecords() == [
                    "旅行/夕陽.jpg": rated("夕陽.jpg", 4, changed: at("09:00")),
                    "旅行/海邊.jpg": Record(
                        filename: "海邊.jpg", size: size, values: RecordValues(rating: 4), changed: at("09:00")),
                ])
        }
    }

    @Test(arguments: [true, false])
    func RECORDS_23_5_takesTheValuesOfBothPhotosBackThatACutOffUndoNames(alike: Bool) async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: alike ? shot : another)
        let run = try #require(
            try await folder.organize([
                ["path": "IMG_0001.jpg", "folder": "旅行", "rating": 4], ["path": "匯入/IMG_0001.jpg", "rating": 3],
            ]).run)
        let steps = StepLog(folder)
        try folder.undo(run.id, onStep: { steps.add($0) })
        // The undo is logged, and the first photo is still in `旅行`. The other one takes the place that it left.
        let folder = try #require(steps.moments.first { $0.step.moves("旅行/IMG_0001.jpg") }).copy
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": ""]], at: at("12:00"))

        for _ in 1...2 {
            #expect(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.jpg", "IMG_0001.jpg"])
            #expect(try folder.allValues() == [:])
            try folder.bringUpToDate(as: iPhone)
        }
    }

    /// Two cards whose photos have the same names, all rated in one go. Once a run has moved those of the first, those
    /// of the second come to their folder.
    @Test(arguments: ["京都/DSC00001.ARW", "匯入/清水寺.ARW"])
    func RECORDS_23_5_leavesAPhotoWhatItGotTogetherWithTheOneBefore(next: String) async throws {
        try folder.photo("匯入/DSC00001.ARW", bytes: 1200, modified: shot)
        try folder.photo("匯入2/DSC00001.ARW", bytes: 1200, modified: another)
        try folder.library().change(["匯入/DSC00001.ARW", "匯入2/DSC00001.ARW"], at: at("09:00")) { $1.rating = 4 }
        try #require(try await folder.organize([["path": "匯入/DSC00001.ARW", "folder": "旅行"]]).run != nil)

        var place = "匯入2/DSC00001.ARW"
        for newPlace in ["匯入/DSC00001.ARW", next] {
            try folder.move(place, to: newPlace)
            place = newPlace
            for _ in 1...2 {
                try folder.bringUpToDate(as: iPhone)
                #expect(
                    try folder.allRecords() == [
                        "旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("09:00")),
                        place: rated(PhotoPath(place).filename, 4, changed: at("09:00")),
                    ])
            }
        }
    }

    // MARK: - The same photo, imported twice

    /// `匯入/IMG_0001.jpg`, which had the rating 4, went to `旅行` at 10:00 in a run that gave it the title 清水寺. Then
    /// the same photo was copied to `匯入` again, as from a card that nobody had emptied.
    func importAgain() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.rating = 4 }
        let item = ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "title": "清水寺"]
        let report = try await folder.organize([item], at: at("10:00"))
        try #require(report.run != nil)
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
    }

    /// Expects that the first of the two still has its values, and the copy these, now and once the library is brought
    /// up to date.
    func expectBoth(_ copy: String, _ values: RecordValues?, sourceLocation: SourceLocation = #_sourceLocation) throws {
        var expected = ["旅行/IMG_0001.jpg": RecordValues(title: "清水寺", rating: 4)]
        expected[copy] = values
        for device in [macBook, iPhone] {
            #expect(folder.photoFiles.keys.contains(copy), sourceLocation: sourceLocation)
            #expect(try folder.allValues() == expected, sourceLocation: sourceLocation)
            try folder.bringUpToDate(as: device)
        }
    }

    /// Whether the run that moves the copy rates it.
    @Test(arguments: [2, nil])
    func RECORDS_23_5_tellsAPhotoFromACopyThatIsOrganizedToo(rating: Int?) async throws {
        try await importAgain()
        try folder.bringUpToDate(as: iPhone)
        try expectBoth("匯入/IMG_0001.jpg", nil)
        var item: [String: Any] = ["path": "匯入/IMG_0001.jpg", "folder": "旅行"]
        item["rating"] = rating

        let run = try #require(try await folder.organize([item], at: at("12:00")).run)

        let values = rating.map { RecordValues(rating: $0) }
        try expectBoth("旅行/IMG_0001 (2).jpg", values)
        try folder.undo(run.id, at: at("13:00"))
        try expectBoth("匯入/IMG_0001.jpg", nil)
    }

    @Test func RECORDS_23_5_givesAPhotoNothingOfACopyThatIsRemoved() async throws {
        try await importAgain()
        let item: [String: Any] = ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 2]
        try await folder.organize([item], at: at("12:00"))
        try folder.remove("旅行/IMG_0001 (2).jpg")

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.library().values(of: "旅行/IMG_0001.jpg") == RecordValues(title: "清水寺", rating: 4))
    }

    @Test func RECORDS_23_5_keepsTheRecordWithBothWhereACopyComesToThePlaceOfACutOffUndo() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.rating = 4 }
        let item: [String: Any] = ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "title": "清水寺"]
        let run = try #require(try await folder.organize([item]).run)
        let steps = StepLog(folder)
        try folder.undo(run.id, onStep: { steps.add($0) })
        // The undo is logged, and the photo is still in `旅行`.
        let folder = try #require(steps.moments.first { $0.step.moves("旅行/IMG_0001.jpg") }).copy
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)

        let report = try await folder.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "京都"], ["path": "旅行/IMG_0001.jpg", "folder": "大阪"]],
            at: at("12:00"))

        #expect(report.left == [])
        for _ in 1...2 {
            #expect(Set(folder.photoFiles.keys) == ["京都/IMG_0001.jpg", "大阪/IMG_0001.jpg"])
            // The copy is where the undo was to put the photo, and is like it. The photo keeps what it came with.
            #expect(
                try folder.allValues() == [
                    "京都/IMG_0001.jpg": RecordValues(rating: 4),
                    "大阪/IMG_0001.jpg": RecordValues(title: "清水寺", rating: 4),
                ])
            try folder.bringUpToDate(as: iPhone)
        }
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

    @Test func RECORDS_23_5_givesTheOldRecordToThePhotoThatMovedAndNotToTheNewOne() throws {
        let record = written(
            "IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 4, "modified": stamp(shot)])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(record: record)

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/IMG_0001.jpg": rated("IMG_0001.jpg", 4, changed: at("08:00"))])
    }

    @Test func RECORDS_23_5_givesTheValuesOfARunToItsPhotoAndNotToTheOneInTheNewPlace() throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(record: record, rating: 5)

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "匯入/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺", rating: 5),
                    changed: at("10:00"))
            ])
    }

    @Test func RECORDS_23_5_doesNotCountTheValuesOfARunThatLeftThePhoto() throws {
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        let takenBack = at("10:00:00.001")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "旅行", [record])
        try logRun(record: record, rating: 5)
        try folder.writeLog(
            macBook,
            [
                // The run left the photo, and took back what its line says of it (RECORDS-42.1).
                runLine(
                    id: changeID, time: at("10:00"), undoes: runID,
                    moves: [loggedMove("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg", size: 1200, modified: shot)],
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: takenBack,
                            before: ["title": "清水寺", "rating": 5], after: ["title": "清水寺"])
                    ]),
                runLine(
                    id: secondRunID, time: at("11:00"),
                    moves: [
                        loggedMove(
                            "匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg", size: 1200, modified: shot, record: record)
                    ]),
            ])

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "旅行/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺"), changed: takenBack)
            ])
    }

    @Test func RECORDS_23_5_countsTheValuesOfARunThatRepeatsOneThatIsUndone() throws {
        let titled = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        let putBack = written("IMG_0001.jpg", size: 1200, changed: at("11:00"), ["title": "清水寺"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "匯入", [putBack])
        try logRun(record: titled, rating: 5)
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: "aaaaaaaa-0000-4000-8000-000000000012", time: at("11:00"), undoes: runID,
                    moves: [
                        loggedMove(
                            "旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg", size: 1200, modified: shot,
                            record: written(
                                "IMG_0001.jpg", size: 1200, changed: at("10:00"), ["title": "清水寺", "rating": 5]))
                    ],
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: at("11:00"),
                            before: ["title": "清水寺", "rating": 5], after: ["title": "清水寺"])
                    ]),
                runLine(
                    id: secondRunID, time: at("12:00"),
                    moves: [
                        loggedMove(
                            "匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg", size: 1200, modified: shot, record: putBack)
                    ],
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: at("12:00"),
                            before: ["title": "清水寺"], after: ["title": "清水寺", "rating": 5])
                    ]),
            ])

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "匯入/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1200, values: RecordValues(title: "清水寺", rating: 5),
                    changed: at("12:00"))
            ])
    }

    // MARK: - A photo that another program changes

    /// The run was cut off before it wrote the record in `旅行`. Only the log says where the photo is.
    @Test func RECORDS_23_5_findsAPhotoThatChangedAfterARunThatWasCutOff() throws {
        let record = written(
            "IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺", "modified": stamp(shot)])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: another)
        try folder.writeTagFile(in: "匯入", [record])
        try logRun(record: record, rating: 5)

        try folder.bringUpToDate(as: iPhone)

        #expect(
            try folder.allRecords() == [
                "旅行/IMG_0001.jpg": Record(
                    filename: "IMG_0001.jpg", size: 1300, values: RecordValues(title: "清水寺", rating: 5),
                    changed: at("10:00"))
            ])
    }

    /// Whether the run gave the photo a rating, and whether it was undone.
    @Test(arguments: [true, false], [true, false])
    func RECORDS_23_5_leavesAPhotoItsRecordWhenAnotherProgramChangesIt(rated: Bool, undone: Bool) throws {
        func titled(_ time: String, _ rating: Int? = nil) -> [String: Any] {
            var values: [String: Any] = ["title": "清水寺"]
            values["rating"] = rating
            return written("IMG_0001.jpg", size: 1200, changed: at(time), values)
        }
        let given = rated ? titled("10:00", 5) : titled("08:00")
        let present = undone && rated ? titled("11:00") : undone ? titled("08:00") : given
        let place: PhotoPath = undone ? "匯入/IMG_0001.jpg" : "旅行/IMG_0001.jpg"
        // The run found a file of 1,200 bytes, last modified at another time.
        try folder.photo(place.path, bytes: 1300, modified: another)
        try folder.writeTagFile(in: place.folder, [present])
        try logRun(record: titled("08:00"), rating: rated ? 5 : nil)
        if undone {
            try folder.writeLog(
                macBook,
                [
                    runLine(
                        id: "aaaaaaaa-0000-4000-8000-000000000012", time: at("11:00"), undoes: runID,
                        moves: [
                            loggedMove(
                                "旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg", size: 1200, modified: shot, record: given)
                        ],
                        rated
                            ? [
                                logged(
                                    "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: at("11:00"),
                                    before: ["title": "清水寺", "rating": 5], after: ["title": "清水寺"])
                            ] : [])
                ])
        }
        var record = try #require(try folder.allRecords()[place.path])
        record.size = 1300

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == [place.path: record])
        #expect(folder.writtenRecord(place)?["modified"] as? String == stamp(another))
    }

    /// `movedOn` is whether a run of 10:01, of which the `iPhone` had not heard, has moved the photo to `京都`.
    @Test(arguments: [false, true])
    func RECORDS_23_5_givesAPhotoAChangeOfADeviceWhoseClockIsBehind(movedOn: Bool) throws {
        // The `iPhone` saw the first run and its rating, and so gave the record a later time than its own.
        let changed = utc("2026-12-20T10:00:00.001Z")
        let place: PhotoPath = movedOn ? "京都/IMG_0001.jpg" : "旅行/IMG_0001.jpg"
        try folder.photo(place.path, bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "旅行", [])
        try logRun(record: nil, rating: 5)
        if movedOn {
            try folder.writeLog(
                macBook,
                [
                    runLine(
                        id: secondRunID, time: at("10:01"),
                        moves: [
                            loggedMove(
                                "旅行/IMG_0001.jpg", to: place, size: 1200, modified: shot,
                                record: written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 5]))
                        ])
                ])
        }
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: phoneChangeID, time: at("09:56"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: changed, before: ["rating": 5],
                            after: ["rating": 2])
                    ])
            ])

        try folder.bringUpToDate(as: macBook)

        #expect(try folder.allRecords() == [place.path: rated("IMG_0001.jpg", 2, changed: changed)])
    }

    // MARK: - Photos of one size

    @Test func RECORDS_23_5_givesTheRecordOfAPhotoThatHasNotComeYetToNoOtherOfItsSize() throws {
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

    @Test func RECORDS_23_5_givesAPhotoThatARunMovedNoRecordOfOneOfItsSizeThatIsGone() throws {
        // Without the log, the new photo would be the only one that could take the record.
        try folder.photo("旅行/DSC00009.ARW", bytes: 1200, modified: shot)
        try folder.writeTagFile(in: "旅行", [written("DSC00001.ARW", size: 1200, changed: at("08:00"), ["rating": 4])])
        try logRun("DSC00009.ARW", record: nil)

        let report = try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/DSC00001.ARW": rated("DSC00001.ARW", 4, changed: at("08:00"))])
        #expect(report == UpToDateReport())
    }

    @Test func RECORDS_23_5_followsAPhotoThatOneRunLeftAndAnotherMovedElsewhere() throws {
        try folder.photo("京都/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: changeID, time: at("09:00"),
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: at("09:00"), after: ["rating": 4])
                    ])
            ])
        // The runs state no record, so that only the change of 09:00 has the rating.
        try logRun(record: nil)
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: secondRunID, time: at("11:00"),
                    moves: [loggedMove("匯入/IMG_0001.jpg", to: "京都/IMG_0001.jpg", size: 1200, modified: shot)])
            ])

        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["京都/IMG_0001.jpg": rated("IMG_0001.jpg", 4, changed: at("09:00"))])
    }

    @Test func RECORDS_23_5_followsAPhotoThatIsRenamedInFinderAfterARun() throws {
        try folder.photo("旅行/清水寺.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/b.jpg", bytes: 1200, modified: another)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 5])])
        try logRun(record: nil, rating: 5)

        let report = try folder.bringUpToDate(as: iPhone)

        #expect(try folder.allRecords() == ["旅行/清水寺.jpg": rated("清水寺.jpg", 5, changed: at("10:00"))])
        #expect(report == UpToDateReport())
    }

    /// The last place that the logs name for it comes first. The copy is at the one that they named first.
    @Test func RECORDS_23_5_followsAPhotoBackToWhereAnEarlierRunPutIt() async throws {
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.move("旅行/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")
        try await folder.organize([["path": "海邊/IMG_0001.jpg", "folder": "京都"]], at: at("11:00"))
        try folder.move("京都/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
        }
    }
}
