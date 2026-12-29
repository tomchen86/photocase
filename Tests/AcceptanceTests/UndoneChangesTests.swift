import Foundation
import PhotocaseCore
import Testing

/// What an undo, or a run that left a photo, leaves of the photo's record: whether it has one, and what another device had
/// given it meanwhile.
@Suite struct UndoneChangesTests {
    let restricted: TagPath = "分級|限制級"
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// An `.xmp` file that carries the restricted tag.
    func addXMP(_ path: String) throws {
        try folder.write(lightroomXMP(Carried(hierarchical: [restricted.text])), to: path)
    }

    /// Whether a record, or one side of an entry of a log, says that the photo has no record.
    func saysNoRecord(_ object: Any?) -> Bool {
        (object as? [String: Any])?["noRecord"] as? Bool == true
    }

    /// Which entries of the MacBook's log say so in `before`, or in `after`.
    func saysNoRecord(_ side: String) throws -> [Bool] {
        try folder.logLines(macBook).flatMap { entries($0) }.map { saysNoRecord($0[side]) }
    }

    /// A run is to move a photo to 旅行 with the rating 5, and leaves it, since something takes its new name just before.
    func runThatLeaves(
        _ photo: PhotoPath, giving values: [String: Any] = ["rating": 5],
        while change: @escaping @Sendable () throws -> Void = {}
    ) async throws {
        try folder.photo(photo.path, bytes: 1200)
        try folder.photo("旅行/\(photo.filename)", bytes: 55)
        let folder = folder
        let name = photo.filename.replacing(".", with: " (2).")
        let other = Meanwhile(before: { $0.moves(photo) }) {
            try folder.photo("旅行/\(name)", bytes: 77)
            try change()
        }
        let item: [String: Any] = ["path": photo.path, "folder": "旅行"]
        let report = try await folder.organize([item.merging(values) { $1 }], onStep: { other.add($0) })
        #expect(other.happened)
        #expect(report.left.map(\.photo) == [photo])
    }

    // MARK: - A photo without a record

    @Test func RECORDS_51_1_readsWhatAPhotoCarriesOnceItsFirstChangeIsUndone() throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let change = try #require(try folder.library().set("旅行/a.png", at: at("09:00")) { $0.rating = 5 })
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))

        try folder.undo(change.id, at: at("10:00"))

        let empty = Record(filename: "a.png", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == empty)
        #expect(saysNoRecord(folder.writtenRecord("旅行/a.png")))
        #expect(try saysNoRecord("before") == [true, false])
        #expect(try saysNoRecord("after") == [false, true])

        // A later version has written something beside it.
        var record = try #require(folder.writtenRecord("旅行/a.png"))
        record["x-people"] = ["小明"]
        try folder.writeTagFile(in: "旅行", [record])
        try addXMP("旅行/a.xmp")
        for _ in 1...2 {
            try folder.bringUpToDate()
            let read = Record(
                filename: "a.png", size: 1200, values: RecordValues(tags: [restricted]), changed: at("10:00"))
            #expect(try folder.library().record(of: "旅行/a.png") == read)
            #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
            #expect(folder.writtenRecord("旅行/a.png")?["x-people"] as? [String] == ["小明"])
        }
    }

    /// The record says that there is none when the next change comes. So the undo of that one says so again, and a person who
    /// takes the rating away does not.
    @Test(arguments: [true, false])
    func RECORDS_51_1_statesItOfThePhotoThatIsChangedOnceMore(isUndone: Bool) throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let first = try #require(try folder.library().set("旅行/a.png", at: at("09:00")) { $0.rating = 5 })
        try folder.undo(first.id, at: at("10:00"))
        let second = try #require(try folder.library().set("旅行/a.png", at: at("11:00")) { $0.rating = 5 })
        if isUndone {
            try folder.undo(second.id, at: at("12:00"))
        } else {
            try folder.library().set("旅行/a.png", at: at("12:00")) { $0.rating = 0 }
        }
        #expect(try saysNoRecord("before") == [true, false, true, false])
        #expect(try saysNoRecord("after") == [false, true, false, isUndone])

        try addXMP("旅行/a.xmp")
        try folder.bringUpToDate()

        let values = isUndone ? RecordValues(tags: [restricted]) : RecordValues()
        let record = Record(filename: "a.png", size: 1200, values: values, changed: at("12:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == record)
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
    }

    /// What a run did beside the rating that it gave: it also moved the photo, moved only another one, or broke off as soon
    /// as its line was in the log.
    enum Run: CaseIterable { case movedIt, movedAnotherOne, brokeOff }

    @Test(arguments: Run.allCases)
    func RECORDS_51_1_readsWhatAPhotoCarriesOnceARunIsUndone(run: Run) async throws {
        try folder.photo("匯入/a.png", bytes: 1200)
        try folder.photo("匯入/b.png", bytes: 800)
        var item: [String: Any] = ["path": "匯入/a.png", "rating": 5]
        if run != .movedAnotherOne { item["folder"] = "旅行" }
        let log = StepLog(folder)
        let report = try await folder.organize(
            [item, ["path": "匯入/b.png", "folder": "旅行"]], onStep: { log.add($0) })
        let id = try #require(report.run?.id)
        let library = run == .brokeOff ? try #require(log.moments.first { $0.step != .log }).copy : folder
        #expect(library.contents.contains("匯入/a.png") == (run != .movedIt))

        try library.undo(id, at: at("11:00"))

        let undo = try #require(try library.logLines(macBook).last)
        #expect(entries(undo).map { saysNoRecord($0["after"]) } == [true])
        try library.write(lightroomXMP(Carried(hierarchical: [restricted.text])), to: "匯入/a.xmp")
        try library.bringUpToDate()
        #expect(try library.allValues() == ["匯入/a.png": RecordValues(tags: [restricted])])
    }

    @Test func RECORDS_51_1_readsWhatAPhotoCarriesThatARunLeft() async throws {
        try await runThatLeaves("匯入/a.png")
        #expect(try saysNoRecord("before") == [true, false])
        #expect(try saysNoRecord("after") == [false, true])
        let entries = try folder.logLines(macBook).flatMap { entries($0) }
        let until = (entries.last?["before"] as? [String: Any])?["changed"] as? String
        #expect(try #require(until) == entries.first?["changed"] as? String)

        try addXMP("匯入/a.xmp")
        try folder.bringUpToDate()
        #expect(try folder.allValues() == ["匯入/a.png": RecordValues(tags: [restricted])])
    }

    /// Somebody cleared the record, at last or before the change that is undone. Nothing is read for such a photo.
    @Test(arguments: [false, true])
    func RECORDS_51_1_readsNothingOnceSomebodyClearedTheRecord(isUndone: Bool) throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let library = try folder.library()
        try library.set("旅行/a.png", at: at("07:00")) { $0.rating = 5 }
        try library.set("旅行/a.png", at: at(isUndone ? "08:00" : "10:00")) { $0.rating = 0 }
        if isUndone {
            let change = try #require(try library.set("旅行/a.png", at: at("09:00")) { $0.rating = 5 })
            try folder.undo(change.id, at: at("10:00"))
        }

        try addXMP("旅行/a.xmp")
        try folder.bringUpToDate()

        let empty = Record(filename: "a.png", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == empty)
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
        // The first change says that there was none, and none of the later ones does.
        #expect(try saysNoRecord("before") == (isUndone ? [true, false, false, false] : [true, false]))
        #expect(try saysNoRecord("after").contains(true) == false)
    }

    /// What may carry something is the .xmp file that has come, or the photo itself, which no device has looked into. Of a
    /// photo that is not downloaded the list says that it has no record (PHOTOLIST-6.4).
    @Test(arguments: ["a.xmp", "a.png"])
    func RECORDS_51_1_doesNotKnowTheRecordWhereTheDriveCannotFetchTheFile(file: String) async throws {
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.image("a.png")
        let change = try #require(try folder.library().set("a.png", at: at("09:00")) { $0.rating = 5 })
        try folder.undo(change.id, at: at("10:00"))
        if file == "a.xmp" {
            #expect(try await folder.refresh().list["a.png"]?.record == ItemRecord.none)
            try addXMP(file)
        }

        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded([file])
        try folder.setReadable(file, false)
        defer { try? folder.setReadable(file, true) }

        let list = try await folder.refresh(in: drive).list
        #expect(list["a.png"]?.record == (file == "a.xmp" ? .unreadable : ItemRecord.none))
        #expect(list.items.contains(where: PhotoFilter(hiddenTags: [restricted]).matches) == (file == "a.png"))
        let error = await #expect(throws: PlanError.self) {
            try await folder.organize([["path": "a.png", "rating": 5]], in: drive, restricted: .everything)
        }
        #expect(error?.mistakes.map(\.field) == ["path"])
    }

    /// One device has read what the photo carries, and the other one, on which the photo is not downloaded, has not.
    @Test(arguments: [false, true])
    func RECORDS_51_1_takesTheFirstRecordOfTheOtherVersion(isHere: Bool) throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let none = written("a.png", size: 1200, changed: at("10:00"), ["noRecord": true])
        let read = written("a.png", size: 1200, changed: at("10:00"), ["tags": [restricted.text]])
        try folder.writeTagFile(in: "旅行", [isHere ? read : none])
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/a.png"])
        drive.keep(jsonText(["records": [isHere ? none : read]]), asVersion: "v1", of: "旅行/_photocase.json")

        try folder.bringUpToDate(in: drive)

        let record = Record(
            filename: "a.png", size: 1200, values: RecordValues(tags: [restricted]), changed: at("10:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == record)
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
        #expect(drive.versions(of: "旅行/_photocase.json").isEmpty)
    }

    /// Somebody moved the photo in Finder. One device had read it before, and the other one took over the empty record.
    @Test func RECORDS_51_1_takesTheFirstRecordFromTheFolderWhereThePhotoWas() throws {
        try folder.photo("旅行/a.png", bytes: 1200, modified: at("07:00"))
        let photo = "匯入/a.png/1200/\(stamp(at("07:00")))"
        func write(in place: String, _ values: [String: Any]) throws {
            let values = values.merging(["photo": photo]) { $1 }
            try folder.writeTagFile(in: place, [written("a.png", size: 1200, changed: at("10:00"), values)])
        }
        try write(in: "旅行", ["noRecord": true])
        try write(in: "匯入", ["tags": [restricted.text]])

        try folder.bringUpToDate()

        let record = Record(
            filename: "a.png", size: 1200, values: RecordValues(tags: [restricted]), changed: at("10:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == record)
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
    }

    /// The MacBook had read what the photo carries, so the record has no time. The iPhone had not, and gave the photo only the
    /// name from before, or a value that a later version knows.
    @Test(arguments: [["originalFilename": "DSC_0001.jpg"], ["x-theme": "海"]])
    func RECORDS_51_1_keepsTheFirstRecordThatWasReadBefore(given: [String: String]) throws {
        try folder.photo(Self.photo.path, bytes: 1200, modified: at("07:00"))
        let carried: [String: Any] = ["title": "稻妻的雷", "tags": [restricted.text]]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, carried)])
        let none: [String: Any] = ["noRecord": true]

        try folder.writeLog(iPhone, [line("p1", "10:00", none, since: nil, none.merging(given) { $1 })])

        try expect(RecordValues(tags: [restricted], title: "稻妻的雷"), changed: "10:00")
        let record = folder.writtenRecord(Self.photo)
        #expect(!saysNoRecord(record))
        for (key, value) in given { #expect(record?[key] as? String == value) }
    }

    /// The MacBook has read the photo since the iPhone said that it has no record. The iPhone has not heard of that, and
    /// changes the photo once more.
    @Test func RECORDS_51_1_keepsTheFirstRecord() throws {
        try folder.photo(Self.photo.path, bytes: 1200, modified: at("07:00"))
        let name = ["originalFilename": "DSC_0001.jpg"]
        let none: [String: Any] = ["noRecord": true]
        let read: [String: Any] = [
            "originalFilename": "DSC_0001.jpg", "tags": [restricted.text], "title": "稻妻的雷",
        ]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), read)])

        try folder.writeLog(
            iPhone,
            [
                line("p1", "10:00", none, since: nil, none.merging(name) { $1 }),
                line("p2", "11:00", none, since: "10:00", ["rating": 4]),
            ])

        try expect(RecordValues(tags: [restricted], title: "稻妻的雷", rating: 4), changed: "11:00")
    }

    @Test func RECORDS_51_1_bringsBackNothingThatIsOlderThanTheUndo() throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let change = try #require(try folder.library().set("旅行/a.png", at: at("09:00")) { $0.title = "夜景" })
        let before = try #require(folder.text("旅行/_photocase.json"))
        try folder.undo(change.id, at: at("10:00"))

        try folder.write(before, to: "旅行/_photocase.json")
        try folder.bringUpToDate()

        let empty = Record(filename: "a.png", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try folder.library().record(of: "旅行/a.png") == empty)
        #expect(saysNoRecord(folder.writtenRecord("旅行/a.png")))
    }

    // MARK: - What another device gave the photo meanwhile

    static let photo: PhotoPath = "旅行/IMG_0001.jpg"

    /// The MacBook gives the photo the rating 5 at 10:00 and undoes that at 11:00. The photo had `record`, if anything.
    func rateAndUndo(_ record: [String: Any]?, changed: String = "08:00") throws -> UndoReport {
        try folder.photo(Self.photo.path, bytes: 1200, modified: at("07:00"))
        if let record {
            try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at(changed), record)])
        }
        let change = try #require(try folder.library().set(Self.photo, at: at("10:00")) { $0.rating = 5 })
        return try folder.undo(change.id, at: at("11:00"))
    }

    /// The log of the iPhone comes, which gave the photo the title 清水寺.
    func takeTitle(of photo: PhotoPath = photo, at time: String, beside values: [String: Any] = [:]) throws {
        let entry = logged(
            photo, size: 1200, changed: at(time), before: values, after: values.merging(["title": "清水寺"]) { $1 })
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at(time), [entry])])
    }

    /// Expects this record, and that it stays, on either device.
    func expect(
        _ values: RecordValues, of photo: PhotoPath = photo, changed: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        for device in [macBook, iPhone, macBook] {
            try folder.bringUpToDate(as: device)
            let record = Record(filename: photo.filename, size: 1200, values: values, changed: at(changed))
            #expect(try folder.library().record(of: photo) == record, sourceLocation: sourceLocation)
        }
    }

    /// A line of the iPhone's log, which gave the photo `after`. Its record had `before` since `since`, if it had one.
    func line(
        _ id: String, _ time: String, undoes: String? = nil, _ before: [String: Any], since: String?,
        _ after: [String: Any]
    ) -> String {
        var before = before
        before["changed"] = since.map { stamp(at($0)) }
        let entry = logged(Self.photo, size: 1200, changed: at(time), before: before, after: after)
        return logLine(id: id, time: at(time), undoes: undoes, [entry])
    }

    @Test(arguments: ["09:00", "10:30", "11:00"], [true, false])
    func RECORDS_61_1_givesTheTitleThatComesAfterTheUndo(time: String, hasRecord: Bool) throws {
        let own: [String: Any]? = hasRecord ? ["rating": 2] : nil
        _ = try rateAndUndo(own)

        try takeTitle(at: time, beside: own ?? [:])

        try expect(RecordValues(title: "清水寺", rating: hasRecord ? 2 : 0), changed: "11:00")
        #expect(!saysNoRecord(folder.writtenRecord(Self.photo)))
    }

    /// Only the iPhone had read the rating that the photo carries, before the MacBook gave it the same one.
    @Test func RECORDS_61_1_keepsWhatAnotherDeviceHadFoundBefore() throws {
        _ = try rateAndUndo(nil)
        let carried: [String: Any] = ["rating": 5]

        try folder.writeLog(
            iPhone, [line("p1", "09:00", carried, since: nil, carried.merging(["title": "清水寺"]) { $1 })])

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "11:00")
    }

    @Test func RECORDS_61_1_givesTheTitleOfATagFileThatComesBeforeItsLog() throws {
        _ = try rateAndUndo(["rating": 2])
        let record = written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["title": "清水寺", "rating": 2])

        try folder.writeTagFile(in: "旅行", [record])
        try expect(RecordValues(title: "清水寺", rating: 2), changed: "11:00")

        try takeTitle(at: "09:00", beside: ["rating": 2])
        try expect(RecordValues(title: "清水寺", rating: 2), changed: "11:00")
    }

    /// The title came from another program, and only the run in which the iPhone moved the photo states it.
    @Test(arguments: [false, true])
    func RECORDS_61_1_givesTheTitleThatAMoveStates(isUndoneRun: Bool) async throws {
        if isUndoneRun {
            try folder.photo(Self.photo.path, bytes: 1200, modified: at("07:00"))
            let item: [String: Any] = ["path": Self.photo.path, "folder": "京都", "rating": 5]
            let run = try #require(try await folder.organize([item], at: at("10:00")).run)
            #expect(try folder.undo(run.id, at: at("11:00")).left == [])
        } else {
            _ = try rateAndUndo(nil)
        }
        let record = written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["title": "清水寺"])
        let move = loggedMove("匯入/IMG_0001.jpg", to: Self.photo, size: 1200, modified: at("07:00"), record: record)

        try folder.writeLog(iPhone, [runLine(id: "p1", time: at("09:00"), moves: [move])])
        try expect(RecordValues(title: "清水寺"), changed: "11:00")

        try folder.writeLog(iPhone, [line("p2", "09:30", ["title": "清水寺"], since: "08:00", ["rating": 4])])
        try expect(RecordValues(rating: 4), changed: "11:00")
    }

    @Test func RECORDS_61_1_keepsWhatIsNewerThanTheTitleThatComes() throws {
        _ = try rateAndUndo(["title": "音羽山"], changed: "09:30")
        // Not only the values from before say so, but also their time.
        let undone = entries(try folder.logLines(macBook).first).first
        #expect((undone?["before"] as? [String: Any])?["changed"] as? String == stamp(at("09:30")))

        try takeTitle(at: "09:00")

        try expect(RecordValues(title: "音羽山"), changed: "11:00")
    }

    @Test func RECORDS_61_1_givesTheTitleToAPhotoThatARunLeft() async throws {
        let photo: PhotoPath = "匯入/IMG_0001.jpg"
        try await runThatLeaves(photo)

        try takeTitle(of: photo, at: "09:00")

        try expect(RecordValues(title: "清水寺"), of: photo, changed: "10:00:00.001")
    }

    /// Where the photo is locked, the first undo leaves it, and a second one puts it back.
    @Test(arguments: [false, true])
    func RECORDS_61_1_givesTheTitleToAPhotoOfAnUndoneRun(isLocked: Bool) async throws {
        let (photo, moved): (PhotoPath, PhotoPath) = ("匯入/IMG_0001.jpg", "旅行/IMG_0001.jpg")
        try folder.photo(photo.path, bytes: 1200)
        try folder.writeTagFile(in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2])])
        let run = try #require(
            try await folder.organize([["path": photo.path, "folder": "旅行", "rating": 5]], at: at("10:00")).run)
        if isLocked { try folder.setLocked(moved.path, true) }
        let left = try folder.undo(run.id, at: at("11:00")).left
        if isLocked {
            try folder.setLocked(moved.path, false)
            #expect(left == [moved])
            #expect(try folder.undo(run.id, at: at("12:00")).left == [])
        }

        try takeTitle(of: photo, at: "09:00", beside: ["rating": 2])

        try expect(
            RecordValues(title: "清水寺", rating: 2), of: photo, changed: isLocked ? "12:00" : "11:00")
    }

    /// The iPhone had heard of the rating. It undid it too, or gave a description beside it and undid that.
    @Test(arguments: [true, false])
    func RECORDS_61_1_givesTheTitleWhereAnotherDeviceUndidSomethingToo(isTheRating: Bool) throws {
        let undone = try #require(try rateAndUndo(["rating": 2]).undo?.undoes)
        let title = line("p1", "09:00", ["rating": 2], since: "08:00", ["title": "清水寺", "rating": 2])
        let both: [String: Any] = ["description": "夜景", "rating": 5]
        let others =
            isTheRating
            ? [line("p2", "10:30", undoes: undone, ["rating": 5], since: "10:00", ["rating": 2])]
            : [
                line("p2", "10:20", ["rating": 5], since: "10:00", both),
                line("p3", "10:40", undoes: "p2", both, since: "10:20", ["rating": 5]),
            ]

        try folder.writeLog(iPhone, [title] + others)

        try expect(RecordValues(title: "清水寺", rating: 2), changed: "11:00")
    }

    /// What the undone change of the MacBook did to the values of the photo, and whether the iPhone had given it a title that
    /// the MacBook had not heard of.
    enum Undone: CaseIterable { case gaveThem, gaveThemOverATitle, tookThemAway }

    /// The iPhone has heard of the MacBook's change, and not of its undo at 11:00. Beside the tag that it gives, or the rating, its
    /// lines state what it found. Its tag file comes first, and then one line after the other.
    @Test(arguments: Undone.allCases)
    func RECORDS_61_1_leavesWhatAnotherDeviceOnlyFound(undone: Undone) throws {
        let source = "https://example.com/1"
        let all = RecordValues(
            title: "音羽山", description: "夜景", rating: 5, source: source, isNotRestricted: true)
        let stated: [String: Any] = [
            "title": "音羽山", "description": "夜景", "rating": 5, "source": source, "notRestricted": true,
        ]
        let (had, found) = undone == .tookThemAway ? (stated, [:]) : (["rating": 2], stated)
        try folder.photo(Self.photo.path, bytes: 1200, modified: at("07:00"))
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), had)])
        let change = try #require(
            try folder.library().set(Self.photo, at: at("10:00")) {
                $0 = undone == .tookThemAway ? RecordValues() : all
            })
        try folder.undo(change.id, at: at("11:00"))
        let titled = had.merging(["title": "清水寺"]) { $1 }
        let tagged = found.merging(["tags": ["地點|京都"]]) { $1 }

        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:20"), tagged)])
        var values = undone == .tookThemAway ? all : RecordValues(rating: 2)
        values.isNotRestricted = false
        try expect(values, changed: "11:00")

        let title = line("p1", "09:00", had, since: "08:00", titled)
        let tag = line("p2", "10:20", found, since: "10:00", tagged)
        try folder.writeLog(iPhone, undone == .gaveThemOverATitle ? [title, tag] : [tag])
        if undone == .gaveThemOverATitle { values.title = "清水寺" }
        values.tags = ["地點|京都"]
        try expect(values, changed: "11:00")

        var last = tagged
        for (id, since, time, rating) in [("p3", "10:20", "10:40", 4), ("p4", "10:40", "10:50", 3)] {
            let next = last.merging(["rating": rating]) { $1 }
            try folder.writeLog(iPhone, [line(id, time, last, since: since, next)])
            last = next
            values.rating = rating
            try expect(values, changed: "11:00")
        }
    }

    /// A copy of a restricted photo. The iPhone has heard that it is not restricted, and rates it.
    @Test func RECORDS_61_1_hidesAPhotoAgainWhoseAnswerIsUndone() async throws {
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.image("a.png")
        try folder.copy("a.png", to: "b.png")
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        let answer = try #require(
            try folder.library().set("b.png", at: at("10:00")) { $0.isNotRestricted = true })
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("b.png", at: at("10:20")) { $0.rating = 4 }
        try folder.undo(answer.id, at: at("11:00"))

        try folder.take(iPhone, from: phone)
        let list = try await folder.refresh().list

        #expect(list["b.png"]?.record == .values(RecordValues(rating: 4)))
        #expect(!list.items.contains(where: PhotoFilter(hiddenTags: [restricted]).matches))
    }

    /// The MacBook had heard of the title, and not that the iPhone undid it since. So nothing is left that anybody gave.
    @Test func RECORDS_61_1_takesThePhotoForOneWithoutARecord() throws {
        try folder.photo(Self.photo.path, bytes: 1200)
        let title = line("p1", "09:00", ["noRecord": true], since: nil, ["title": "清水寺"])
        try folder.writeLog(iPhone, [title])
        try folder.bringUpToDate()
        let change = try #require(try folder.library().set(Self.photo, at: at("10:00")) { $0.rating = 5 })
        try folder.undo(change.id, at: at("11:00"))
        #expect(try folder.library().values(of: Self.photo) == RecordValues(title: "清水寺"))

        let undo = line("p2", "10:30", undoes: "p1", ["title": "清水寺"], since: "09:00", ["noRecord": true])
        try folder.writeLog(iPhone, [undo])

        try expect(RecordValues(), changed: "11:00")
        #expect(saysNoRecord(folder.writtenRecord(Self.photo)))
    }

    /// Nobody undoes anything: a person takes off the only tag that the photo got. What it carries does not come into its record.
    @Test func RECORDS_61_1_keepsTheEmptyRecordOfAPhotoWhoseOnlyTagIsTakenOff() throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        try folder.library().set("旅行/a.png", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try folder.library().set("旅行/a.png", at: at("10:00")) { $0.tags = [] }
        try addXMP("旅行/a.xmp")

        try folder.bringUpToDate()
        try folder.bringUpToDate(as: iPhone)

        #expect(try folder.library().values(of: "旅行/a.png") == RecordValues())
        #expect(!saysNoRecord(folder.writtenRecord("旅行/a.png")))
    }

    /// The iPhone undoes a tag last. The MacBook, which had only heard of the tag, undid a rating before. That undo still states
    /// the tag, though nothing gives it any more.
    @Test func RECORDS_61_1_takesThePhotoForOneWithoutARecordWhereAnUndoStatesATag() throws {
        let tagged: [String: Any] = ["tags": ["地點|京都"]]
        try folder.photo(Self.photo.path, bytes: 1200)
        try folder.writeLog(iPhone, [line("p1", "09:00", ["noRecord": true], since: nil, tagged)])
        try folder.bringUpToDate()
        let change = try #require(try folder.library().set(Self.photo, at: at("10:00")) { $0.rating = 5 })
        try folder.undo(change.id, at: at("10:30"))
        #expect(try folder.library().values(of: Self.photo) == RecordValues(tags: ["地點|京都"]))

        let undo = line("p2", "11:00", undoes: "p1", tagged, since: "09:00", ["noRecord": true])
        try folder.writeLog(iPhone, [undo])

        try expect(RecordValues(), changed: "11:00")
        #expect(saysNoRecord(folder.writtenRecord(Self.photo)))
    }

    /// What comes later are all other values, or that the title was undone. The iPhone has still not heard of the MacBook.
    @Test(arguments: [false, true])
    func RECORDS_61_1_givesWhatTheOtherDeviceDidAfterTheTitle(isUndo: Bool) throws {
        _ = try rateAndUndo(["rating": 2])
        let titled: [String: Any] = ["title": "清水寺", "rating": 2]
        let title = line("p1", "09:00", ["rating": 2], since: "08:00", titled)
        try folder.writeLog(iPhone, [title])
        try expect(RecordValues(title: "清水寺", rating: 2), changed: "11:00")

        let source = "https://example.com/1"
        let all: [String: Any] = [
            "title": "清水寺", "description": "夜景", "rating": 4, "source": source, "notRestricted": true,
        ]
        let later =
            isUndo
            ? line("p2", "12:00", undoes: "p1", titled, since: "09:00", ["rating": 2])
            : line("p2", "09:30", titled, since: "09:00", all)
        try folder.writeLog(iPhone, [later])

        let values =
            isUndo
            ? RecordValues(rating: 2)
            : RecordValues(title: "清水寺", description: "夜景", rating: 4, source: source, isNotRestricted: true)
        try expect(values, changed: isUndo ? "12:00" : "11:00")
    }

    /// The change is given again, and then undone as well. The title stays each time. It makes no difference that the iPhone had
    /// undone the rating as well.
    @Test(arguments: ["12:00", "13:00"], [false, true])
    func RECORDS_61_1_givesTheUndoneChangeAgain(last: String, isUndoneThere: Bool) throws {
        let first = try #require(try rateAndUndo(["rating": 2]).undo)
        var undo = first
        for time in ["12:00", "13:00"] where time <= last {
            undo = try #require(try folder.undo(undo.id, at: at(time)).undo)
        }

        let title = line("p1", "09:00", ["rating": 2], since: "08:00", ["title": "清水寺", "rating": 2])
        let there = line("p2", "10:30", undoes: first.undoes, ["rating": 5], since: "10:00", ["rating": 2])
        try folder.writeLog(iPhone, isUndoneThere ? [title, there] : [title])

        let values = RecordValues(title: "清水寺", rating: last == "12:00" ? 5 : 2)
        try expect(values, changed: last)
    }

    /// The MacBook gives the photo its first value, `after`, at 10:00, undoes that at 11:00, and takes this back at 12:00. The
    /// iPhone has heard of the change alone. It undoes it too, takes that back, and undoes it once more at 13:00, last of all.
    func undoInTurn(_ after: [String: Any], _ edit: (inout RecordValues) -> Void) throws {
        try folder.photo(Self.photo.path, bytes: 1200)
        let change = try #require(try folder.library().set(Self.photo, at: at("10:00"), edit))
        let undo = try #require(try folder.undo(change.id, at: at("11:00")).undo)
        try folder.undo(undo.id, at: at("12:00"))
        let none: [String: Any] = ["noRecord": true]

        try folder.writeLog(
            iPhone,
            [
                line("p1", "10:30", undoes: change.id, after, since: "10:00", none),
                line("p2", "10:40", undoes: "p1", none, since: "10:30", after),
                line("p3", "13:00", undoes: "p2", after, since: "10:40", none),
            ])

        try expect(RecordValues(), changed: "13:00")
        #expect(saysNoRecord(folder.writtenRecord(Self.photo)))
    }

    @Test func RECORDS_61_1_letsTheLastOfAllLinesDecide() throws {
        try undoInTurn(["rating": 5]) { $0.rating = 5 }
    }

    /// The MacBook undid its rating, took that back, and undid it again. The title that the iPhone's log then brings goes once
    /// the iPhone has undone it.
    @Test func RECORDS_61_1_takesATitleAwayThatIsUndoneOnceItHasCome() throws {
        var undo = try #require(try rateAndUndo(["rating": 2]).undo)
        for time in ["12:00", "13:00"] { undo = try #require(try folder.undo(undo.id, at: at(time)).undo) }
        let titled: [String: Any] = ["title": "清水寺", "rating": 2]
        try folder.writeLog(iPhone, [line("p1", "09:00", ["rating": 2], since: "08:00", titled)])
        try expect(RecordValues(title: "清水寺", rating: 2), changed: "13:00")

        try folder.writeLog(iPhone, [line("p2", "09:30", undoes: "p1", titled, since: "09:00", ["rating": 2])])

        try expect(RecordValues(rating: 2), changed: "13:00")
    }

    /// The title that the undo gave back makes room for a later one, and the one that somebody wrote after it does not.
    @Test(arguments: [false, true])
    func RECORDS_61_1_keepsWhatSomebodyCorrectedByHand(isCorrected: Bool) throws {
        _ = try rateAndUndo(["title": "音羽山", "rating": 2])
        if isCorrected {
            let text = try #require(folder.text("旅行/_photocase.json"))
            try folder.write(text.replacing("音羽山", with: "音羽山清水寺"), to: "旅行/_photocase.json")
        }

        try takeTitle(at: "09:00", beside: ["title": "音羽山", "rating": 2])

        try expect(RecordValues(title: isCorrected ? "音羽山清水寺" : "清水寺", rating: 2), changed: "11:00")
    }

    /// What the photo carries: the rating that the undone change gave, or an earlier one, which was undone, too, or a tag.
    enum CarriedToo: CaseIterable { case itsRating, anEarlierRating, aRestrictedTag }

    /// A device that cannot read what the photo carries leaves it in the record.
    @Test(arguments: CarriedToo.allCases) func RECORDS_61_1_keepsWhatThePhotoCarries(what: CarriedToo) throws {
        try folder.photo("旅行/a.png", bytes: 1200)
        let library = try folder.library()
        if what == .anEarlierRating {
            let first = try #require(try library.set("旅行/a.png", at: at("07:00")) { $0.rating = 5 })
            try folder.undo(first.id, at: at("08:00"))
        }
        let change = try #require(
            try library.set("旅行/a.png", at: at("09:00")) {
                if what == .anEarlierRating { $0.title = "夜景" } else { $0.rating = 5 }
            })
        try folder.undo(change.id, at: at("10:00"))
        let isTag = what == .aRestrictedTag
        try folder.write(
            lightroomXMP(isTag ? Carried(hierarchical: [restricted.text]) : Carried(rating: "5")), to: "旅行/a.xmp")
        try folder.bringUpToDate()
        let values = isTag ? RecordValues(tags: [restricted]) : RecordValues(rating: 5)
        let read = Record(filename: "a.png", size: 1200, values: values, changed: at("10:00"))
        try #require(try folder.library().record(of: "旅行/a.png") == read)
        let text = folder.text("旅行/_photocase.json")

        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/a.png", "旅行/a.xmp"])
        for file in ["旅行/a.png", "旅行/a.xmp"] { try folder.setReadable(file, false) }
        defer { for file in ["旅行/a.png", "旅行/a.xmp"] { try? folder.setReadable(file, true) } }
        for _ in 1...2 {
            try folder.bringUpToDate(as: iPhone, in: drive)
            #expect(folder.text("旅行/_photocase.json") == text)
        }
    }

    /// The iPhone said of a copy of a restricted photo that it is not restricted (RECORDS-49.1). Here that copy is gone, and a
    /// new one has its record. On the other Mac the first copy is still there.
    @Test(arguments: zip(["b.png", "旅行/a.png"], ["a (1).png", "京都/a.png"]))
    func RECORDS_61_1_givesNoAnswerThatIsAboutAnotherFile(said: String, copy: String) throws {
        try folder.photo("a.png", bytes: 1200)
        try folder.copy("a.png", to: said)
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set(PhotoPath(said), at: at("09:10")) { $0.title = "清水寺" }
        let phone = try folder.copyOfLibrary()
        let other = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(PhotoPath(said), at: at("09:30")) { $0.isNotRestricted = true }
        try folder.remove(said)
        try folder.copy("a.png", to: copy)
        try folder.bringUpToDate()
        for (mac, photo) in [(folder, copy), (other, said)] {
            let change = try mac.library().set(PhotoPath(photo), at: at("10:00")) { $0.rating = 5 }
            try mac.undo(try #require(change).id, at: at("11:00"))
            #expect(try mac.library().values(of: PhotoPath(photo)) == RecordValues(title: "清水寺"))
            try mac.take(iPhone, from: phone)
        }

        let answered = RecordValues(title: "清水寺", isNotRestricted: true)
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: PhotoPath(copy)) == RecordValues(title: "清水寺"))
            #expect(try folder.library().values(of: "a.png") == RecordValues(tags: [restricted]))
            try other.bringUpToDate()
            #expect(try other.library().values(of: PhotoPath(said)) == answered)
        }
    }

    // MARK: - A tag that the photo also has from elsewhere

    /// What the iPhone did, of which the MacBook had not heard, or, in the last case, had.
    enum There: CaseIterable {
        case gaveTheTag, gaveItAgain, foundTheTag, foundItAndUndidTheRating, readIt
        case undidThat, tookItOff, hadItFromTheMacBook

        var isLeft: Bool { ![.undidThat, .tookItOff, .hadItFromTheMacBook].contains(self) }
        /// Whether the iPhone gave the photo a rating.
        var isRated: Bool { [.foundTheTag, .hadItFromTheMacBook].contains(self) }
    }

    /// The MacBook gives the photo a tag and undoes that. It can also give the photo a title before the iPhone's log comes, or
    /// the tag file of the iPhone, which read the tag in the photo.
    @Test(arguments: There.allCases, [false, true])
    func RECORDS_55_1_keepsATagThatThePhotoHasFromElsewhere(there: There, isTitled: Bool) throws {
        try folder.photo(Self.photo.path, bytes: 1200)
        let library = try folder.library()
        let change = try #require(try library.set(Self.photo, at: at("10:00")) { $0.tags = [restricted] })
        try folder.undo(change.id, at: at("11:00"))
        if isTitled { try library.set(Self.photo, at: at("12:00")) { $0.title = "清水寺" } }

        let (none, tagged): ([String: Any], [String: Any]) = (["noRecord": true], ["tags": [restricted.text]])
        let rated = tagged.merging(["rating": 2]) { $1 }
        let gave = line("p1", "09:00", none, since: nil, tagged)
        let lines: [String] =
            switch there {
            case .gaveTheTag: [gave]
            case .gaveItAgain:
                [
                    gave, line("p2", "09:20", undoes: "p1", tagged, since: "09:00", none),
                    line("p3", "09:40", undoes: "p2", none, since: "09:20", tagged),
                ]
            case .foundTheTag: [line("p1", "09:00", tagged, since: nil, rated)]
            case .foundItAndUndidTheRating:
                [
                    line("p1", "09:00", tagged, since: nil, rated),
                    line("p2", "09:30", undoes: "p1", rated, since: "09:00", tagged),
                ]
            case .readIt: []
            case .undidThat: [gave, line("p2", "09:30", undoes: "p1", tagged, since: "09:00", none)]
            case .tookItOff: [gave, line("p2", "09:30", tagged, since: "09:00", [:])]
            case .hadItFromTheMacBook: [line("p1", "10:30", tagged, since: "10:00", rated)]
            }
        if there == .readIt {
            try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, tagged)])
        } else {
            try folder.writeLog(iPhone, lines)
        }

        var values = RecordValues(tags: there.isLeft ? [restricted] : [], title: isTitled ? "清水寺" : "")
        if there.isRated { values.rating = 2 }
        try expect(values, changed: isTitled ? "12:00" : "11:00")
    }

    /// The log of the iPhone is there before the undo. A private photo does not show until the next update.
    @Test(arguments: [false, true])
    func RECORDS_55_1_keepsTheTagAsSoonAsAChangeIsUndone(isRated: Bool) throws {
        try folder.photo(Self.photo.path, bytes: 1200)
        let library = try folder.library()
        let change = try #require(try library.set(Self.photo, at: at("10:00")) { $0.tags = [restricted] })
        try folder.writeLog(
            iPhone, [line("p1", "09:00", ["noRecord": true], since: nil, ["tags": [restricted.text]])])
        try folder.bringUpToDate()
        if isRated { try library.set(Self.photo, at: at("10:30")) { $0.rating = 4 } }

        let report = try folder.undo(change.id, at: at("11:00"))

        #expect(report.left == [])
        #expect(entries(try folder.logLines(macBook).last).map { tagTexts($0["after"]) } == [[]])
        #expect(folder.writtenRecord(Self.photo)?["tags"] as? [String] == [restricted.text])
        try expect(RecordValues(tags: [restricted], rating: isRated ? 4 : 0), changed: "11:00")
    }

    @Test func RECORDS_55_1_letsTheLastOfAllLinesDecide() throws {
        try undoInTurn(["tags": [restricted.text]]) { $0.tags = [restricted] }
    }

    /// Both devices give the photo a second tag. The undo states the first one, so the record does not lack it for want of
    /// a line that comes late.
    @Test func RECORDS_55_1_leavesATagOutThatSomebodyTookOutOfTheTagFile() throws {
        let (own, both): ([String: Any], [String: Any]) = (
            ["tags": ["地點|京都"]], ["tags": ["地點|京都", restricted.text]]
        )
        try folder.photo(Self.photo.path, bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), own)])
        let change = try #require(
            try folder.library().set(Self.photo, at: at("10:00")) { $0.tags = ["地點|京都", restricted] })
        try folder.undo(change.id, at: at("11:00"))
        var record = try #require(folder.writtenRecord(Self.photo))
        #expect(record["tags"] as? [String] == ["地點|京都"])
        record["tags"] = [String]()
        try folder.writeTagFile(in: "旅行", [record])

        try folder.writeLog(iPhone, [line("p1", "09:00", own, since: "08:00", both)])

        try expect(RecordValues(tags: [restricted]), changed: "11:00")
    }

    /// The run was to give the photo the same tag. Another program takes another one off just then, which nobody undid.
    @Test func RECORDS_55_1_keepsATagThatARunWasToGiveToo() async throws {
        let photo: PhotoPath = "匯入/IMG_0001.jpg"
        let both = ["地點|京都", restricted.text]
        try folder.setTags(["地點|京都", restricted])
        @Sendable func write(_ tags: [String], in folder: TestFolder) throws {
            try folder.writeTagFile(
                in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": tags])])
        }
        try write(["地點|京都"], in: folder)
        let folder = folder
        try await runThatLeaves(photo, giving: ["tags": both]) { try write([], in: folder) }

        let entry = logged(
            photo, size: 1200, changed: at("09:00"),
            before: ["tags": ["地點|京都"], "changed": stamp(at("08:00"))], after: ["tags": both])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [entry])])

        try expect(RecordValues(tags: [restricted]), of: photo, changed: "10:00:00.001")
    }
}
