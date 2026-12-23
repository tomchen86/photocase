import Foundation
import PhotocaseCore
import Testing

/// Every photo has an identifier, by which its record and the changes in the logs find it wherever it goes.
@Suite struct PhotoIdentifiersTests {
    let folder: TestFolder
    let shot = utc("2026-08-14T15:30:05.000Z")
    let another = utc("2026-09-01T08:00:00.000Z")
    let restricted: TagPath = "分級|限制級"
    /// The identifier of `匯入/IMG_0001.jpg` as it is at the beginning.
    let first = "匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"

    init() throws {
        folder = try TestFolder()
        try folder.setTags(["分級|限制級", "地點|京都"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
    }

    func expect(_ values: [String: RecordValues], sourceLocation: SourceLocation = #_sourceLocation) throws {
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == values, sourceLocation: sourceLocation)
        }
    }

    // MARK: - What records and logs state

    @Test func RECORDS_2_2_statesTheSameIdentifierWhereverThePhotoGoes() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["modified"] as? String == stamp(shot))

        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.title = "清水寺" }
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["photo"] as? String == first + "/2")
        try expect([
            "旅行/IMG_0001.jpg": RecordValues(title: "清水寺", rating: 4), "匯入/IMG_0001.jpg": RecordValues(rating: 2),
        ])
    }

    /// Half a second before 23:59:59, the last whole second is the one before that, also where time counts backwards.
    @Test func RECORDS_2_2_cutsATimeBefore1970Down() throws {
        try folder.photo("外婆.jpg", bytes: 700, modified: utc("1969-12-31T23:59:58.500Z"))
        try folder.library().set("外婆.jpg", at: at("09:00")) { $0.rating = 4 }
        #expect(folder.writtenRecord("外婆.jpg")?["modified"] as? String == "1969-12-31T23:59:58.000Z")

        try folder.move("外婆.jpg", to: "舊照/婚禮.jpg")

        try expect(["舊照/婚禮.jpg": RecordValues(rating: 4)])
        #expect(folder.writtenRecord("舊照/婚禮.jpg")?["modified"] as? String == "1969-12-31T23:59:58.000Z")
    }

    @Test func RECORDS_15_2_statesWhichPhotoAnEntryIsAbout() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let entries = try folder.logLines(macBook).flatMap { entries($0) }

        #expect(entries.map { $0["photo"] as? String } == [first, first])
        // The second time, the library holds another file that is just like it.
        #expect(entries.map { $0["hasCopy"] as? Bool ?? false } == [false, true])
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["hasCopy"] == nil)
    }

    /// A tag is renamed also in the records of files that are missing. Another program wrote one of them.
    @Test func RECORDS_15_2_statesOfAMissingFileOnlyWhatItsRecordStates() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try folder.remove("匯入/IMG_0001.jpg")
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0009.jpg", size: 1300, changed: at("08:00"), ["tags": ["地點|京都"]])])
        var library = try folder.library()
        var tags = library.tagList
        try tags.rename("地點|京都", to: "Kyoto")

        try library.save(tags, at: at("10:00"))

        let entries = entries(try folder.logLines(macBook).last)
        let photos = Dictionary(
            uniqueKeysWithValues: entries.map { ($0["filename"] as? String, $0["photo"] as? String) })
        #expect(photos == ["IMG_0001.jpg": first, "IMG_0009.jpg": nil])
        #expect(entries.allSatisfy { $0["modified"] == nil })
    }

    @Test func RECORDS_38_1_statesWhichPhotoAMoveIsAbout() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], at: at("11:00"))

        let lines = try folder.logLines(macBook)

        #expect(lines.flatMap { moves($0) }.map { $0["photo"] as? String } == [first, first])
        #expect(entries(lines.last).map { $0["photo"] as? String } == [first])
        #expect(folder.writtenRecord("京都/IMG_0001.jpg")?["photo"] as? String == first)
    }

    // MARK: - Photos that are moved by hand

    @Test func RECORDS_23_3_leavesNoRatingToTheNextPhotoOfTheName() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    @Test func RECORDS_23_3_followsPhotosOfOneSecondByTheirNames() throws {
        let names = ["DSC00001.ARW", "DSC00002.ARW", "DSC00003.ARW"]
        for (rating, name) in zip(1..., names) {
            try folder.photo("匯入/" + name, bytes: 1400, modified: shot)
            try folder.library().set(PhotoPath("匯入/" + name), at: at("09:00")) { $0.rating = rating }
        }
        for name in names { try folder.move("匯入/" + name, to: "旅行/" + name) }

        try expect([
            "旅行/DSC00001.ARW": RecordValues(rating: 1), "旅行/DSC00002.ARW": RecordValues(rating: 2),
            "旅行/DSC00003.ARW": RecordValues(rating: 3),
        ])
        #expect(folder.writtenRecords(in: "匯入").isEmpty)
    }

    /// Two seconds either way are the same time, but only where no file has the very time.
    @Test func RECORDS_23_3_followsPhotosThatAreASecondApart() throws {
        for number in 1...3 {
            let photo = "匯入/DSC0000\(number).ARW"
            try folder.photo(photo, bytes: 1400, modified: shot + Double(number))
            try folder.library().set(PhotoPath(photo), at: at("09:00")) { $0.rating = number }
        }
        for (number, name) in zip(1..., ["海邊", "夕陽", "晚餐"]) {
            try folder.move("匯入/DSC0000\(number).ARW", to: "旅行/\(name).ARW")
        }

        try expect([
            "旅行/海邊.ARW": RecordValues(rating: 1), "旅行/夕陽.ARW": RecordValues(rating: 2),
            "旅行/晚餐.ARW": RecordValues(rating: 3),
        ])
    }

    /// They go by the names that they had last, not by those that they had first, which are the same.
    @Test func RECORDS_23_3_followsPhotosOfOneSecondByTheNamesThatARunGaveThem() async throws {
        for (rating, place) in zip(1..., ["甲", "乙"]) {
            try folder.photo("\(place)/DSC00001.ARW", bytes: 1400, modified: shot)
            try folder.library().set(PhotoPath("\(place)/DSC00001.ARW"), at: at("09:00")) { $0.rating = rating }
        }
        try await folder.organize(
            [["path": "甲/DSC00001.ARW", "folder": "旅行"], ["path": "乙/DSC00001.ARW", "folder": "旅行"]], at: at("10:00"))
        for name in ["DSC00001.ARW", "DSC00001 (2).ARW"] { try folder.move("旅行/" + name, to: "京都/" + name) }

        try expect(["京都/DSC00001.ARW": RecordValues(rating: 1), "京都/DSC00001 (2).ARW": RecordValues(rating: 2)])
    }

    @Test func RECORDS_23_3_keepsTheNewestValuesOfAPhotoThatComesBack() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.tags = [restricted] }
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")
        try folder.remove("旅行/_photocase.json")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 4)])
    }

    /// No log says where it was. Its identifier does, and the copy is elsewhere.
    @Test func RECORDS_23_3_followsAPhotoBackToThePlaceInItsIdentifier() throws {
        try folder.writeTagFile(
            in: "旅行",
            [
                written(
                    "IMG_0001.jpg", size: 1200, changed: at("09:00"),
                    ["tags": ["分級|限制級"], "photo": first, "modified": stamp(shot)])
            ])
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// Somebody corrects the title by hand, and the drive brings back the record from before the run. Both have one time.
    @Test func RECORDS_18_3_takesOfTwoRecordsOfOneTimeThatAtThePhotosPlace() async throws {
        // Whichever of the two folders comes first.
        for (from, to) in [("匯入", "旅行"), ("旅行", "匯入")] {
            let folder = try TestFolder()
            try folder.photo("\(from)/IMG_0001.jpg", bytes: 1200, modified: shot)
            try folder.library().set(PhotoPath("\(from)/IMG_0001.jpg"), at: at("08:00")) { $0.title = "清水寺" }
            let old = try #require(folder.text("\(from)/_photocase.json"))
            try await folder.organize([["path": "\(from)/IMG_0001.jpg", "folder": to]], at: at("10:00"))
            var record = try #require(folder.writtenRecord(PhotoPath("\(to)/IMG_0001.jpg")))
            record["title"] = "音羽山清水寺"
            try folder.writeTagFile(in: to, [record])
            try folder.write(old, to: "\(from)/_photocase.json")

            try folder.bringUpToDate()

            #expect(try folder.allValues() == ["\(to)/IMG_0001.jpg": RecordValues(title: "音羽山清水寺")])
        }
    }

    /// The photo has no record at its own place. All devices have to take the same one of the two.
    @Test func RECORDS_18_3_takesOfTwoRecordsOfOneTimeElsewhereTheFirstByItsPath() throws {
        try #require("京都/" < "匯入/")
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        var record = try #require(folder.writtenRecord("匯入/IMG_0001.jpg"))
        record["title"] = "音羽山清水寺"
        try folder.writeTagFile(in: "京都", [record])
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")

        try expect(["旅行/IMG_0001.jpg": RecordValues(title: "音羽山清水寺")])
    }

    /// The record comes from another program. Once the core writes it, it states which photo it is of, and its time.
    @Test func RECORDS_23_3_statesWhichPhotoARecordIsOfOnceItIsWritten() throws {
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 4])])
        try folder.move("匯入/IMG_0001.jpg", to: "匯入/清水寺.jpg")

        try expect(["匯入/清水寺.jpg": RecordValues(rating: 4)])
        let record = folder.writtenRecord("匯入/清水寺.jpg")
        #expect(record?["modified"] as? String == stamp(shot))
        #expect(record?["photo"] as? String == "匯入/清水寺.jpg/1200/2026-08-14T15:30:05.000Z")
    }

    /// Another folder and another name at once, which only the modification time tells from any other file of the size.
    @Test(arguments: ["same", "another", "none"])
    func RECORDS_23_3_followsAFileToAnotherFolderAndNameByItsTime(stated: String) throws {
        let modified = ["same": stamp(shot), "another": stamp(another)][stated]
        var record = written("IMG_0009.jpg", size: 1200, changed: at("09:00"), ["rating": 4])
        record["modified"] = modified
        try folder.writeTagFile([record])

        try expect([stated == "same" ? "匯入/IMG_0001.jpg" : "IMG_0009.jpg": RecordValues(rating: 4)])
    }

    /// Nobody can say which of the two it is. The third is another photo, and its record is its own.
    @Test func RECORDS_25_3_givesNoOtherPhotoARecordThatTwoFilesCouldTake() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.remove("匯入/IMG_0001.jpg")
        for name in ["a.jpg", "b.jpg", "c.jpg"] { try folder.photo("旅行/" + name, bytes: 1200, modified: shot) }
        try folder.library().set("旅行/a.jpg", at: at("09:30")) { $0.rating = 3 }

        let report = try folder.bringUpToDate()

        #expect(report.notMoved.map(\.record) == ["匯入/IMG_0001.jpg"])
        #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/b.jpg", "旅行/c.jpg"])
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "旅行/a.jpg": RecordValues(rating: 3)])
    }

    // MARK: - Photos that another program changes

    /// Another program's record states no identifier. It is about the file there, and that is the photo that the phone made private.
    @Test func RECORDS_23_3_knowsThePhotoOfARecordThatAnotherProgramWrote() throws {
        let phone = try folder.copyOfLibrary()
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:30"), ["title": "清水寺"])])
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.tags = [restricted] }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == stamp(at("10:00")))
    }

    /// What is private stays so, also when the photo is moved later. Some programs leave a file its modification time.
    @Test(arguments: [(1500, true), (1200, true), (1500, false)])
    func RECORDS_23_3_followsAPhotoThatAnotherProgramHasChanged(bytes: Int, isLater: Bool) throws {
        let modified = isLater ? another : shot
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("匯入/IMG_0001.jpg", bytes: bytes, modified: modified)
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
        let record = folder.writtenRecord("匯入/IMG_0001.jpg")
        #expect(record?["size"] as? Int == bytes)
        #expect(record?["modified"] as? String == stamp(modified))
        #expect(record?["photo"] as? String == first)
        #expect(record?["changed"] as? String == stamp(at("09:00")))

        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
        #expect(folder.writtenRecords(in: "匯入").isEmpty)
    }

    /// The drive has dropped the tag files. So only the last change, or the last move, knows the time that the file has now.
    @Test(arguments: [false, true])
    func RECORDS_23_3_followsAPhotoByTheTimeThatTheLogStatesLast(isRun: Bool) async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.setModified("匯入/IMG_0001.jpg", another)
        if isRun {
            try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        } else {
            try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }
        }
        try folder.move(isRun ? "旅行/IMG_0001.jpg" : "匯入/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")
        for file in folder.tagFiles { try folder.remove(file) }

        try expect(["海邊/IMG_0001.jpg": RecordValues(tags: [restricted], rating: isRun ? 0 : 2)])
    }

    /// Two devices that see two times would otherwise write the record in turn. A change states what its device sees.
    @Test func RECORDS_23_3_leavesTheTimeOfARecordWhoseFileIsOlder() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        let text = folder.text("匯入/_photocase.json")
        try folder.setModified("匯入/IMG_0001.jpg", shot - 3600)

        try expect(["匯入/IMG_0001.jpg": RecordValues(rating: 4)])

        #expect(folder.text("匯入/_photocase.json") == text)

        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["modified"] as? String == stamp(shot - 3600))
    }

    // MARK: - Two devices

    @Test func RECORDS_23_3_keepsTheNewestInTheRecordOfAMissingPhoto() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.rating = 2 }
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.remove("匯入/IMG_0001.jpg")

        try folder.take(iPhone, from: phone)

        let values = ["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 2)]
        try expect(values)
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["changed"] as? String == stamp(at("09:00")))
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try expect(values)
    }

    /// Beside a copy of the photo, nothing but the name tells which of the two a change is about.
    @Test func RECORDS_23_3_knowsANameInBothItsSpellings() throws {
        let phone = try TestFolder()
        let names = ["匯入/Caf\u{E9}.jpg", "匯入/Cafe\u{301}.jpg"]
        for (library, name) in zip([folder, phone], names) {
            for photo in [names[1], "匯入/海邊.jpg"] { try library.photo(photo, bytes: 900, modified: shot) }
            // Foundation gives every file that it makes a decomposed name.
            try #require(rename(library.url.path + "/" + names[1], library.url.path + "/" + name) == 0)
            let there = try FileManager.default.contentsOfDirectory(atPath: library.url.path + "/匯入")
            try #require(there.contains { "匯入/\($0)".utf8.elementsEqual(name.utf8) })
        }
        try phone.library(as: iPhone).set(PhotoPath(names[1]), at: at("09:55")) { $0.tags = [restricted] }
        try folder.library().set(PhotoPath(names[0]), at: at("10:00")) { $0.rating = 5 }

        try folder.take(iPhone, from: phone)

        try expect([names[0]: RecordValues(tags: [restricted], rating: 5)])
    }

    @Test(arguments: ["2026-08-14T15:30:04.000Z", "2026-08-14T15:30:06.000Z"])
    func RECORDS_23_3_knowsAPhotoWhoseTimeAVolumeCut(there: String) async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.setModified("旅行/IMG_0001.jpg", utc(there))
        try folder.remove("旅行/_photocase.json")

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The `iPhone` sees that time, and has not heard of the run.
    @Test(arguments: ["2026-08-14T15:30:04.000Z", "2026-08-14T15:30:06.000Z"])
    func RECORDS_23_3_knowsAPhotoThatADeviceNamesWithATimeThatWasCut(there: String) async throws {
        let phone = try folder.copyOfLibrary()
        try phone.setModified("匯入/IMG_0001.jpg", utc(there))
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    @Test func RECORDS_23_3_keepsTheIdentifierOfAPhotoThatAnotherProgramChanges() async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: another)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.library().set("旅行/IMG_0001.jpg", at: at("11:00")) { $0.rating = 1 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(entries(try folder.logLines(macBook).last).first?["photo"] as? String == first)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 1)])
    }

    /// By its clock, the phone moved the photo on before the Mac had moved it there.
    @Test func RECORDS_23_3_followsAPhotoThroughRunsWhoseClocksDisagree() async throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        let tablet = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize(
            [["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], at: at("09:59"), as: iPhone)
        try tablet.library(as: iPad).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }

        try folder.take(iPad, from: tablet, tagFilesIn: ["匯入"])

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The other photo is gone again, its record is there before the log, and the clock behind it is an hour late.
    @Test func RECORDS_23_3_givesAPhotoNothingOfTheNextOneOfItsName() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        let phone = try folder.copyOfLibrary()
        try phone.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 1 }

        try folder.write(try #require(phone.text("匯入/_photocase.json")), to: "匯入/_photocase.json")

        try folder.bringUpToDate()
        #expect(try folder.allValues()["旅行/IMG_0001.jpg"] == RecordValues(tags: [restricted]))
    }

    @Test(arguments: [false, true])
    func RECORDS_23_3_knowsAPhotoThatTwoDevicesMoved(driveKeepsTheFirst: Bool) async throws {
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5]], at: at("10:00"))
        try await phone.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "京都", "tags": ["分級|限制級"]]], at: at("10:05"), as: iPhone)

        if !driveKeepsTheFirst { try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg") }
        try folder.take(iPhone, from: phone, tagFilesIn: ["京都"])

        try expect([
            (driveKeepsTheFirst ? "旅行" : "京都") + "/IMG_0001.jpg": RecordValues(tags: [restricted])
        ])
        #expect(folder.writtenRecords(in: driveKeepsTheFirst ? "京都" : "旅行").isEmpty)
    }

    /// The drive has the phone's photo first, and gives the Mac's another name.
    @Test func RECORDS_23_3_tellsTwoPhotosApartThatTwoDevicesGaveOneName() async throws {
        let phone = try folder.copyOfLibrary()
        try phone.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])

        try folder.move("旅行/IMG_0001.jpg", to: "旅行/IMG_0001 (1).jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001 (1).jpg": RecordValues(tags: [restricted])])
    }

    // MARK: - Copies, and photos that are like each other

    /// The photo in `旅行` has only a first record, but the log says which photo it is. So it cannot be the other one.
    @Test func RECORDS_23_3_followsTheCopyOfAPhotoThatARunMoved() async throws {
        try folder.writeTagFile(
            in: "匯入",
            [written("IMG_0001.jpg", size: 1200, ["title": "清水寺", "photo": first, "modified": stamp(shot)])])
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("備份/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.move("備份/IMG_0001.jpg", to: "大阪/IMG_0001.jpg")

        try expect([
            "旅行/IMG_0001.jpg": RecordValues(title: "清水寺"), "大阪/IMG_0001.jpg": RecordValues(tags: [restricted]),
        ])
    }

    /// Nobody can say which of the two is left, but all devices have to say the same. No line of the logs is later.
    @Test func RECORDS_23_3_takesTheFirstOfTwoPhotosAlikeThatOneFileCouldBe() async throws {
        try #require("備份/" < "匯入/")
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("備份/IMG_0001.jpg", at: at("09:30")) { $0.rating = 2 }
        try await folder.organize(
            [
                ["path": "匯入/IMG_0001.jpg", "folder": "旅行"], ["path": "備份/IMG_0001.jpg", "folder": "京都"],
            ], at: at("10:00"))
        try folder.remove("京都/IMG_0001.jpg")
        try folder.move("旅行/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")

        try expect(["海邊/IMG_0001.jpg": RecordValues(rating: 2), "旅行/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    /// The later change was to the photo, so that is the one that is left, as far as anybody can say.
    @Test func RECORDS_23_3_takesTheOneOfTwoPhotosAlikeThatTheLogIsAboutLast() throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("備份/IMG_0001.jpg", at: at("09:00")) { $0.rating = 2 }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        try folder.remove("備份/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")

        try expect(["海邊/IMG_0001.jpg": RecordValues(rating: 4), "備份/IMG_0001.jpg": RecordValues(rating: 2)])
    }

    @Test func RECORDS_23_3_givesAPhotoNothingOfADeletedOneWhoseNameItGets() async throws {
        try folder.nameBy("{keywords}")
        for name in ["DSC00001.ARW", "DSC00002.ARW"] {
            try folder.photo("匯入/" + name, bytes: 1400, modified: shot)
        }
        try folder.library().set("匯入/DSC00001.ARW", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("匯入/DSC00002.ARW", at: at("09:01")) { $0.rating = 2 }
        try await folder.organize(
            [["path": "匯入/DSC00001.ARW", "folder": "旅行", "keywords": "海邊"]], at: at("10:00"))
        try folder.remove("旅行")
        try await folder.organize(
            [["path": "匯入/DSC00002.ARW", "folder": "旅行", "keywords": "海邊"]], at: at("11:00"))

        try folder.remove("旅行/_photocase.json")

        try expect(["旅行/海邊.ARW": RecordValues(rating: 2)])
    }

    /// The `iPhone` rates the copy in the app, or with a run that also moves it.
    @Test(arguments: [false, true])
    func RECORDS_23_3_givesAPhotoNothingOfACopyThatIsDeleted(isRun: Bool) async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:50")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        if isRun {
            let item: [String: Any] = ["path": "備份/IMG_0001.jpg", "folder": "京都", "rating": 1]
            try await folder.organize([item], at: at("10:00"), as: iPhone)
        } else {
            try folder.library(as: iPhone).set("備份/IMG_0001.jpg", at: at("10:00")) { $0.rating = 1 }
        }
        let line = try folder.logLines(iPhone).last
        #expect(moves(line).count == (isRun ? 1 : 0) && entries(line).count == 1)
        #expect((moves(line) + entries(line)).allSatisfy { $0["hasCopy"] as? Bool == true })

        try folder.remove(isRun ? "京都/IMG_0001.jpg" : "備份/IMG_0001.jpg")
        try folder.remove("匯入/_photocase.json")

        try folder.bringUpToDate()
        #expect(try folder.allValues()["匯入/IMG_0001.jpg"] == RecordValues(tags: [restricted], rating: 5))
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["changed"] as? String == stamp(at("09:00")))
    }

    /// One of the two names comes before `匯入`, and one after it.
    @Test(arguments: ["備份", "複本"])
    func RECORDS_41_1_givesACopiedFolderRecordsOfItsOwn(copy: String) throws {
        try #require("備份/" < "匯入/" && "匯入/" < "複本/")
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try FileManager.default.copyItem(
            at: folder.url.appendingPathComponent("匯入"), to: folder.url.appendingPathComponent(copy))
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let rated = RecordValues(tags: [restricted], rating: 5)
        try expect(["匯入/IMG_0001.jpg": rated, copy + "/IMG_0001.jpg": RecordValues(tags: [restricted])])
        let identifiers = ["匯入/IMG_0001.jpg", copy + "/IMG_0001.jpg"].map {
            folder.writtenRecord(PhotoPath($0))?["photo"] as? String
        }
        #expect(identifiers.allSatisfy { $0 != nil } && identifiers[0] != identifiers[1])
        // The photo is the one whose path comes first.
        #expect(identifiers[copy < "匯入" ? 1 : 0] == first)

        try folder.library().set(PhotoPath(copy + "/IMG_0001.jpg"), at: at("11:00")) { $0.rating = 1 }
        try expect(["匯入/IMG_0001.jpg": rated, copy + "/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 1)])
    }

    /// The phone made the photo private before it heard of the copying. Nobody can say which of the two it had, so both are.
    @Test(arguments: ["備份", "複本"])
    func RECORDS_41_1_keepsBothPrivateWhereADeviceHadNotHeardOfTheCopy(copy: String) throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        let phone = try folder.copyOfLibrary()
        try FileManager.default.copyItem(
            at: folder.url.appendingPathComponent("匯入"), to: folder.url.appendingPathComponent(copy))
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.tags = [restricted] }

        try folder.take(iPhone, from: phone)

        let both = RecordValues(tags: [restricted], rating: 4)
        try expect(["匯入/IMG_0001.jpg": both, copy + "/IMG_0001.jpg": both])
        let times = ["匯入", copy].sorted().map {
            folder.writtenRecord(PhotoPath($0 + "/IMG_0001.jpg"))?["changed"] as? String
        }
        #expect(times == [stamp(at("10:00")), stamp(at("09:00"))])
    }

    // MARK: - What a run leaves

    @Test func RECORDS_42_1_takesBackInTheLogWhatARunLeaves() async throws {
        try folder.photo("封面.png", bytes: 700)
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("封面.png", at: at("09:55")) { $0.tags = [restricted] }
        try folder.setLocked("匯入/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("匯入/IMG_0001.jpg", false) }
        let drive = Meanwhile(before: { $0.moves("匯入/IMG_0001.jpg") }) {
            try folder.take(iPhone, from: phone, tagFilesIn: [""])
        }

        let report = try await folder.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5], ["path": "封面.png", "rating": 5]],
            onStep: { drive.add($0) })

        #expect(drive.happened)
        #expect(report.left.map(\.photo) == ["匯入/IMG_0001.jpg", "封面.png"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.last?["undoes"] as? String == report.run?.id)
        let back = moves(lines.last)
        #expect(back.map { $0["folder"] as? String } == ["旅行"] && back.map { $0["toFolder"] as? String } == ["匯入"])
        #expect(entries(lines.last).map { number($0["before"], "rating") } == [5, 5])
        #expect(entries(lines.last).map { number($0["after"], "rating") ?? 0 } == [0, 0])
        try expect(["封面.png": RecordValues(tags: [restricted])])

        try folder.setLocked("匯入/IMG_0001.jpg", false)
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("11:00"))
        #expect(folder.contents.contains("旅行/IMG_0001.jpg"))
        try expect(["封面.png": RecordValues(tags: [restricted])])
    }

    /// The app has the library open, and applies the line of the run before the run comes to its photos.
    @Test func RECORDS_42_1_takesBackWhatTheAppHasAppliedAlready() async throws {
        try folder.photo("封面.png", bytes: 700)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("封面.png", at: at("09:55")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.title = "清水寺" }
        try folder.setLocked("匯入/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("匯入/IMG_0001.jpg", false) }
        let app = Meanwhile(before: { $0 != .log }) {
            try folder.take(iPhone, from: phone, tagFilesIn: [""])
            try folder.bringUpToDate(as: iPhone)
        }

        let report = try await folder.organize(
            [
                ["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5], ["path": "封面.png", "rating": 5],
                ["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5],
            ], onStep: { app.add($0) })

        #expect(app.happened)
        #expect(report.left.map(\.photo) == ["匯入/IMG_0001.jpg", "封面.png"])
        let left = ["匯入/IMG_0001.jpg": RecordValues(title: "清水寺"), "封面.png": RecordValues(tags: [restricted])]
        try expect(left.merging(["旅行/IMG_0002.jpg": RecordValues(rating: 5)]) { $1 })

        // An undo of the run puts back the third, and says nothing of the two that the run left.
        let undo = try folder.undo(try #require(report.run).id)
        #expect(undo.left == [])
        #expect(Set(folder.photoFiles.keys) == ["匯入/IMG_0001.jpg", "封面.png", "IMG_0002.jpg"])
        try expect(left)
    }
}
