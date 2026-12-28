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

    /// The first photo with this identifier is not known any more, only the one with the number.
    @Test func RECORDS_2_2_statesANumberThatNoOtherPhotoHas() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        let second: [String: Any] = ["photo": first + "/2", "modified": stamp(shot), "rating": 4]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), second)])

        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 2 }

        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["photo"] as? String == first + "/3")
        try expect([
            "旅行/IMG_0001.jpg": RecordValues(rating: 4), "匯入/IMG_0001.jpg": RecordValues(rating: 2),
        ])
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first + "/2")
    }

    /// Another program wrote the line, and the core writes about the photo only once it is elsewhere. Every device gives it
    /// the same identifier.
    @Test func RECORDS_2_2_statesTheIdentifierThatALineOfAnotherProgramGives() throws {
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [
                        logged(
                            "匯入/IMG_0001.jpg", size: 1200, modified: shot, changed: at("09:00"), after: ["rating": 4])
                    ])
            ])
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")

        try expect(["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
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

    @Test func RECORDS_15_3_statesWhichPhotoAnEntryIsAbout() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }

        let entries = try folder.logLines(macBook).flatMap { entries($0) }

        #expect(entries.map { $0["photo"] as? String } == [first, first])
        // The second time, the library holds another file that is just like it.
        #expect(entries.map { $0["copies"] as? Int } == [nil, 1])
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] as? Int == 1)
    }

    /// A tag is renamed also in the records of files that are missing. Another program wrote one of them.
    @Test func RECORDS_15_3_statesOfAMissingFileOnlyWhatItsRecordStates() throws {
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

    @Test func RECORDS_23_5_leavesNoRatingToTheNextPhotoOfTheName() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    @Test func RECORDS_23_5_followsPhotosOfOneSecondByTheirNames() throws {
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
    @Test func RECORDS_23_5_followsPhotosThatAreASecondApart() throws {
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
    @Test func RECORDS_23_5_followsPhotosOfOneSecondByTheNamesThatARunGaveThem() async throws {
        for (rating, place) in zip(1..., ["甲", "乙"]) {
            try folder.photo("\(place)/DSC00001.ARW", bytes: 1400, modified: shot)
            try folder.library().set(PhotoPath("\(place)/DSC00001.ARW"), at: at("09:00")) { $0.rating = rating }
        }
        try await folder.organize(
            [["path": "甲/DSC00001.ARW", "folder": "旅行"], ["path": "乙/DSC00001.ARW", "folder": "旅行"]], at: at("10:00"))
        for name in ["DSC00001.ARW", "DSC00001 (2).ARW"] { try folder.move("旅行/" + name, to: "京都/" + name) }

        try expect(["京都/DSC00001.ARW": RecordValues(rating: 1), "京都/DSC00001 (2).ARW": RecordValues(rating: 2)])
    }

    @Test func RECORDS_23_5_keepsTheNewestValuesOfAPhotoThatComesBack() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.tags = [restricted] }
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")
        try folder.remove("旅行/_photocase.json")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 4)])
    }

    /// No log says where it was. Its identifier does, and the copy is elsewhere.
    @Test func RECORDS_23_5_followsAPhotoBackToThePlaceInItsIdentifier() throws {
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
    @Test func RECORDS_23_5_statesWhichPhotoARecordIsOfOnceItIsWritten() throws {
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
    func RECORDS_23_5_followsAFileToAnotherFolderAndNameByItsTime(stated: String) throws {
        let modified = ["same": stamp(shot), "another": stamp(another)][stated]
        var record = written("IMG_0009.jpg", size: 1200, changed: at("09:00"), ["rating": 4])
        record["modified"] = modified
        try folder.writeTagFile([record])

        try expect([stated == "same" ? "匯入/IMG_0001.jpg" : "IMG_0009.jpg": RecordValues(rating: 4)])
    }

    /// Nobody can say which of the two it is. The third is another photo, and its record is its own.
    @Test func RECORDS_25_4_givesNoOtherPhotoARecordThatTwoFilesCouldTake() throws {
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
    @Test(arguments: [nil, "旅行/IMG_0001.jpg"])
    func RECORDS_23_5_knowsThePhotoOfARecordThatAnotherProgramWrote(noIdentifier: String?) throws {
        let phone = try folder.copyOfLibrary()
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        var theirs = written("IMG_0001.jpg", size: 1200, changed: at("09:30"), ["title": "清水寺"])
        theirs["photo"] = noIdentifier
        try folder.writeTagFile(in: "旅行", [theirs])
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.tags = [restricted] }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted], title: "清水寺")])
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == stamp(at("10:00")))
    }

    /// What is private stays so, also when the photo is moved later. Some programs leave a file its modification time, which
    /// a volume can then cut. `later` is in seconds.
    @Test(arguments: [(1500, 3600), (1200, 3600), (1500, 0), (1500, -2)])
    func RECORDS_23_5_followsAPhotoThatAnotherProgramHasChanged(bytes: Int, later: Int) throws {
        let modified = shot + Double(later)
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

    /// The copy is just like the photo until another program changes the photo. The copy came with its folder and the tag file, or
    /// alone, or there are two, or it got a rating in the app.
    @Test(arguments: ["folder", "file", "two files", "rated file"], [(1500, true), (1200, true), (1500, false)])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoThatHasACopy(copied: String, change: (bytes: Int, isLater: Bool))
        throws
    {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        if copied == "folder" {
            try FileManager.default.copyItem(
                at: folder.url.appendingPathComponent("匯入"), to: folder.url.appendingPathComponent("備份"))
        } else {
            try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        }
        if copied == "two files" { try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot) }
        try folder.bringUpToDate()
        if copied == "rated file" {
            try folder.library().set("備份/IMG_0001.jpg", at: at("10:00")) { $0.rating = 1 }
        }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] as? Int == (copied == "two files" ? 2 : 1))

        try folder.photo("匯入/IMG_0001.jpg", bytes: change.bytes, modified: change.isLater ? another : shot)

        var values = ["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])]
        if copied == "folder" { values["備份/IMG_0001.jpg"] = RecordValues(tags: [restricted]) }
        if copied == "rated file" { values["備份/IMG_0001.jpg"] = RecordValues(rating: 1) }
        try expect(values)

        // The copy still fits what the logs say of the photo, but no longer what its record says.
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1700, modified: another + 3600)
        try expect(values)
        for place in ["京都/IMG_0001.jpg", "京都/海邊.jpg"] {
            let old = place == "京都/海邊.jpg" ? "京都/IMG_0001.jpg" : "匯入/IMG_0001.jpg"
            try folder.move(old, to: place)
            values[place] = values.removeValue(forKey: old)
            try expect(values)
        }
    }

    /// Edits a photo as exiftool does: what it was stays beside it, unless something is there from an earlier edit.
    func editWithExiftool(_ photo: String, bytes: Int, modified: Date) throws {
        if !folder.has(photo + "_original") { try folder.move(photo, to: photo + "_original") }
        try folder.photo(photo, bytes: bytes, modified: modified)
    }

    /// Where the photo carries tags, a copy gets a first record. The file that is left gets none.
    @Test(arguments: [false, true], [false, true])
    func RECORDS_23_5_keepsTheRecordOfAPhotoThatExiftoolEdits(carriesTags: Bool, hasACopy: Bool) throws {
        if carriesTags {
            try folder.remove("匯入/IMG_0001.jpg")
            try folder.fixture("tagged.jpg", to: "匯入/IMG_0001.jpg")
            try folder.setModified("匯入/IMG_0001.jpg", shot)
        }
        if hasACopy { try folder.copy("匯入/IMG_0001.jpg", to: "備份/IMG_0001.jpg") }
        try folder.bringUpToDate()
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags.append(restricted) }
        var edited = carriesTags ? carriedByTaggedFiles : RecordValues()
        edited.tags.append(restricted)
        var values = ["匯入/IMG_0001.jpg": edited]
        if carriesTags, hasACopy { values["備份/IMG_0001.jpg"] = carriedByTaggedFiles }

        for hours in 1...2 {
            try editWithExiftool("匯入/IMG_0001.jpg", bytes: 3000 + hours, modified: another + Double(hours) * 3600)
            try expect(values)
        }
        for name in ["IMG_0001.jpg", "IMG_0001.jpg_original"] { try folder.move("匯入/" + name, to: "京都/" + name) }
        values["京都/IMG_0001.jpg"] = values.removeValue(forKey: "匯入/IMG_0001.jpg")
        try expect(values)
    }

    /// Nothing says that the edited photo is the one that was elsewhere before.
    @Test func RECORDS_23_5_leavesTheRecordOfAPhotoThatIsMovedRightAfterExiftoolEditedIt() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try editWithExiftool("匯入/IMG_0001.jpg", bytes: 1300, modified: another)
        for name in ["IMG_0001.jpg", "IMG_0001.jpg_original"] { try folder.move("匯入/" + name, to: "京都/" + name) }

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The iPhone gave the photo an identifier of its own. It is another name of the one photo that has this size and time.
    @Test func RECORDS_23_5_givesAPhotoTheTagOfADeviceThatHasNoRecordOfIt() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.copy("旅行/IMG_0001.jpg", to: "備份/IMG_0001.jpg")
        try editWithExiftool("備份/IMG_0001.jpg", bytes: 1300, modified: another)
        let given = logged(
            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: at("10:00"), after: ["tags": ["分級|限制級"]],
            photo: "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z")
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("10:00"), [given])])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted, "地點|京都"])])
    }

    /// The record says what the photo will be. Until then only the copy fits what the library says of the photo, whether the record
    /// still states a copy or not.
    @Test(arguments: [false, true])
    func RECORDS_23_5_keepsTheRecordOfAPhotoThatHasACopyUntilItsNextChangeComes(isCopyChanged: Bool) throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
        let phone = try folder.copyOfLibrary()
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1700, modified: another + 3600)
        if isCopyChanged { try folder.photo("備份/IMG_0001.jpg", bytes: 1600, modified: another + 3600) }
        try folder.bringUpToDate()
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] as? Int == (isCopyChanged ? nil : 1))

        let tagFile = folder.tagFile(in: "匯入")
        try phone.write(try #require(folder.text(tagFile)), to: tagFile)
        for hasCome in [false, true] {
            if hasCome { try phone.photo("匯入/IMG_0001.jpg", bytes: 1700, modified: another + 3600) }
            if hasCome, isCopyChanged { try phone.photo("備份/IMG_0001.jpg", bytes: 1600, modified: another + 3600) }
            for _ in 1...2 {
                try phone.bringUpToDate(as: iPhone)
                #expect(try phone.allValues() == ["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
            }
        }
    }

    /// The copy is where the photo was, as when a card is imported again. The logs name that place for the photo, or its identifier does.
    @Test(arguments: ["run", "Finder", "undone run"])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoThatIsImportedAgain(moved: String) async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        if moved == "Finder" {
            try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
            try folder.bringUpToDate()
        } else {
            let report = try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
            if moved == "undone run" { try folder.undo(try #require(report.run).id, at: at("11:00")) }
        }
        let places = ["旅行/IMG_0001.jpg", "匯入/IMG_0001.jpg"]
        let (photo, copy) = moved == "undone run" ? (places[1], places[0]) : (places[0], places[1])
        try folder.photo(copy, bytes: 1200, modified: shot)
        try expect([photo: RecordValues(tags: [restricted])])

        try folder.photo(photo, bytes: 1500, modified: another)
        try expect([photo: RecordValues(tags: [restricted])])

        // The copy is still where the logs name the photo, and fits what the photo once was.
        try folder.move(photo, to: "京都/IMG_0001.jpg")
        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The last move that the logs hold took the photo away from where it is.
    @Test(arguments: [false, true])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoThatWasMovedBackAfterARun(hasCopy: Bool) async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: utc("2026-08-20T10:00:00.000Z"))
        if hasCopy { try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot) }
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The log tells of the run later than of the photo, and the photo that the run put there is gone.
    @Test func RECORDS_23_5_keepsTheRecordOfAChangedPhotoWhereARunHadPutAnotherOne() async throws {
        try folder.photo("相機/IMG_0001.jpg", bytes: 1300, modified: utc("2026-08-20T10:00:00.000Z"))
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "相機/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.remove("旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.photo("旅行/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The tag files say where the photo will be. Were its record there taken back to where the photo still is, the tag file that
    /// comes next, without the photo, would lose it.
    @Test(arguments: [
        "moved", "changed", "tagged in the app", "moved back after a run", "moved back to where it was tagged",
    ])
    func RECORDS_23_5_keepsTheRecordOfAPhotoThatComesAfterTheTagFiles(story: String) async throws {
        let (old, new) = ("匯入/IMG_0001.jpg", "旅行/IMG_0001.jpg")
        switch story {
        case "tagged in the app":
            try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        case "moved back after a run":
            try folder.move(old, to: new)
            try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
            try await folder.organize([["path": new, "folder": "匯入"]], at: at("10:00"))
        case "moved back to where it was tagged":
            try folder.move(old, to: new)
            try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
            try folder.move(new, to: old)
            try folder.bringUpToDate()
            // Only the record in `匯入` knows of this change.
            try folder.photo(old, bytes: 1300, modified: another)
        default:
            let own: [String: Any] = ["photo": first, "modified": stamp(shot), "tags": ["分級|限制級"]]
            try folder.writeTagFile(in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), own)])
        }
        try expect([old: RecordValues(tags: [restricted])])

        let phone = try folder.copyOfLibrary()
        try phone.move(old, to: new)
        try phone.bringUpToDate(as: iPhone)
        let isChanged = !["moved", "moved back to where it was tagged"].contains(story)
        if isChanged {
            try phone.photo(new, bytes: 1500, modified: another)
            try phone.bringUpToDate(as: iPhone)
        }
        for place in ["旅行", "匯入"] {
            try folder.write(try #require(phone.text(phone.tagFile(in: place))), to: folder.tagFile(in: place))
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: "匯入/IMG_0001.jpg") == RecordValues(tags: [restricted]))
        }
        try folder.move(old, to: new)
        if isChanged { try folder.photo(new, bytes: 1500, modified: another) }

        try expect([new: RecordValues(tags: [restricted])])
    }

    /// Until the photo comes, the other one is taken for it. The record that waits tells of a later time than that one has.
    @Test(arguments: [true, false])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoThatAnotherOneIsTakenFor(logComesFirst: Bool) throws {
        let (old, new) = ("匯入/IMG_0001.jpg", "京都/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0002.jpg", bytes: 1200, modified: shot)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo(old, bytes: 1500, modified: another)
        try expect([old: RecordValues(tags: [restricted])])

        let phone = try folder.copyOfLibrary()
        try phone.move(old, to: new)
        try phone.bringUpToDate(as: iPhone)
        try phone.library(as: iPhone).set("京都/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        let (tags, log) = (folder.tagFile(in: "京都"), folder.logFile(iPhone))
        for file in [folder.tagFile(in: "匯入")] + (logComesFirst ? [log, tags] : [tags, log]) {
            try folder.write(try #require(phone.text(file)), to: file)
            try folder.bringUpToDate()
        }
        try folder.move(old, to: new)

        try expect([new: RecordValues(tags: [restricted], rating: 4)])
    }

    /// Nothing states a time for the photo, and the other file has the size that its record states.
    @Test func RECORDS_23_5_leavesARecordThatAnotherProgramWroteWithItsPhoto() throws {
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["tags": ["分級|限制級"]])])
        try folder.photo("匯入/IMG_0002.jpg", bytes: 1200, modified: utc("2026-08-20T10:00:00.000Z"))

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The photo still has the size that its record states. What has its name now has not.
    @Test func RECORDS_23_5_followsAPhotoWhoseRecordAnotherProgramWroteAgain() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:05"), ["tags": ["分級|限制級"]])])

        try folder.move("旅行/IMG_0001.jpg", to: "旅行/IMG_0001 (1).jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: another)

        try expect(["旅行/IMG_0001 (1).jpg": RecordValues(tags: [restricted])])
    }

    /// The copy is gone, or it is not the one that has the photo's name. The log says for good that there was one where the photo got
    /// its tag while it had it.
    @Test(arguments: [true, false], [true, false])
    func RECORDS_23_5_followsAPhotoThatHadACopyWhenAnotherOneGetsItsName(isDeleted: Bool, isLogged: Bool) throws {
        let copy = isDeleted ? "備份/IMG_0001.jpg" : "備份/海邊.jpg"
        if isLogged { try folder.photo(copy, bytes: 1200, modified: shot) }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        if !isLogged { try folder.photo(copy, bytes: 1200, modified: shot) }
        try folder.bringUpToDate()
        #expect(entries(try folder.logLines(macBook).first).first?["copies"] as? Int == (isLogged ? 1 : nil))
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] as? Int == 1)
        if isDeleted {
            try folder.remove(copy)
            try folder.bringUpToDate()
            #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] == nil)
        }

        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The record still states the copy. But a photo that another program has changed is not older than it was.
    @Test func RECORDS_23_5_givesAnOlderPhotoNothingOfOneThatHadACopy() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()

        try folder.remove("備份/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: shot - 3600)

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    @Test func RECORDS_23_5_givesACopyNothingOfThePhotoThatIsDeleted() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()
        try folder.library().set("備份/IMG_0001.jpg", at: at("10:00")) { $0.rating = 1 }

        try folder.remove("匯入/IMG_0001.jpg")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 1)])

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 1)])
    }

    @Test func RECORDS_23_5_givesAPhotoNothingOfADeletedOneThatHasACopy() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1500, modified: another)
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()

        try folder.remove("匯入/IMG_0001.jpg")
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    /// Where the run put the photo, there is another one now, which is neither changed nor private.
    @Test func RECORDS_23_5_keepsTheRecordOfAChangedPhotoThatWasMovedOnAfterARun() async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: utc("2026-08-20T10:00:00.000Z"))
        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.photo("京都/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    @Test(arguments: [false, true])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoWhoseOldRecordComesBack(hasCopy: Bool) async throws {
        if hasCopy { try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot) }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let old = try #require(folder.text("匯入/_photocase.json"))
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))

        try folder.write(old, to: "匯入/_photocase.json")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: another)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// A run gave the name of one photo to another. The phone had not heard of it when it gave the first its tag, and the drive
    /// brought the phone's tag file, but not yet the photo.
    @Test func RECORDS_23_5_givesAPhotoNothingOfAMissingOneWhoseNameItGot() async throws {
        try folder.photo("相機/IMG_0001.jpg", bytes: 1300, modified: another)
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize([["path": "相機/IMG_0001.jpg", "folder": "匯入"]], at: at("10:05"))
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:10")) { $0.tags = [restricted] }
        try folder.remove("旅行/IMG_0001.jpg")

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try folder.bringUpToDate()
        #expect(try folder.allValues()["匯入/IMG_0001.jpg", default: RecordValues()] == RecordValues())

        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()
        #expect(try folder.allValues()["旅行/IMG_0001.jpg"] == RecordValues(tags: [restricted]))
        #expect(try folder.allValues()["匯入/IMG_0001.jpg", default: RecordValues()] == RecordValues())
    }

    /// The drive has dropped the tag files. So only the last change, or the last move, knows the time that the file has now.
    @Test(arguments: [false, true])
    func RECORDS_23_5_followsAPhotoByTheTimeThatTheLogStatesLast(isRun: Bool) async throws {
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
    @Test func RECORDS_23_5_leavesTheTimeOfARecordWhoseFileIsOlder() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        let text = folder.text("匯入/_photocase.json")
        try folder.setModified("匯入/IMG_0001.jpg", shot - 3600)

        try expect(["匯入/IMG_0001.jpg": RecordValues(rating: 4)])

        #expect(folder.text("匯入/_photocase.json") == text)

        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["modified"] as? String == stamp(shot - 3600))
    }

    // MARK: - Two devices

    @Test func RECORDS_23_5_keepsTheNewestInTheRecordOfAMissingPhoto() throws {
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
    @Test func RECORDS_23_5_knowsANameInBothItsSpellings() throws {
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
    func RECORDS_23_5_knowsAPhotoWhoseTimeAVolumeCut(there: String) async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.setModified("旅行/IMG_0001.jpg", utc(there))
        try folder.remove("旅行/_photocase.json")

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The `iPhone` sees that time, and has not heard of the run.
    @Test(arguments: ["2026-08-14T15:30:04.000Z", "2026-08-14T15:30:06.000Z"])
    func RECORDS_23_5_knowsAPhotoThatADeviceNamesWithATimeThatWasCut(there: String) async throws {
        let phone = try folder.copyOfLibrary()
        try phone.setModified("匯入/IMG_0001.jpg", utc(there))
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// Another program wrote of a photo that is missing, and stated only its size.
    @Test func RECORDS_50_1_keepsTheRecordOfAPhotoWhoseTimeAVolumeCut() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let own = try #require(folder.writtenRecord("匯入/IMG_0001.jpg"))
        try folder.writeTagFile(in: "匯入", [written("a.jpg", size: 1200, ["title": "清水寺"]), own])
        try folder.setModified("匯入/IMG_0001.jpg", shot.addingTimeInterval(-1))

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "匯入/a.jpg": RecordValues(title: "清水寺")])
    }

    @Test func RECORDS_23_5_keepsTheIdentifierOfAPhotoThatAnotherProgramChanges() async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1300, modified: another)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])

        try folder.library().set("旅行/IMG_0001.jpg", at: at("11:00")) { $0.rating = 1 }

        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String == first)
        #expect(entries(try folder.logLines(macBook).last).first?["photo"] as? String == first)
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 1)])
    }

    /// By its clock, the phone moved the photo on before the Mac had moved it there.
    @Test func RECORDS_23_5_followsAPhotoThroughRunsWhoseClocksDisagree() async throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        let tablet = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize(
            [["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], at: at("09:59"), as: iPhone)
        try tablet.library(as: iPad).set("匯入/IMG_0001.jpg", at: at("10:05")) { $0.tags = [restricted] }

        try folder.take(iPad, from: tablet, tagFilesIn: ["匯入"])

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 5)])
    }

    /// The other photo is gone again, its record is there before the log, and the clock behind it is an hour late.
    @Test func RECORDS_23_5_givesAPhotoNothingOfTheNextOneOfItsName() async throws {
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
    func RECORDS_23_5_knowsAPhotoThatTwoDevicesMoved(driveKeepsTheFirst: Bool) async throws {
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "rating": 5]], at: at("10:00"))
        try await phone.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "京都", "tags": ["分級|限制級"]]], at: at("10:05"), as: iPhone)

        if !driveKeepsTheFirst { try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg") }
        try folder.take(iPhone, from: phone, tagFilesIn: ["京都"])

        try expect([
            (driveKeepsTheFirst ? "旅行" : "京都") + "/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 5)
        ])
        #expect(folder.writtenRecords(in: driveKeepsTheFirst ? "京都" : "旅行").isEmpty)
    }

    /// The phone has the photo where the run put it, but no log of the run. So it gives the photo another identifier.
    @Test(arguments: [("備份", ""), ("備份", "moved on"), ("備份", "undone"), ("匯入", ""), ("匯入", "moved on")])
    func RECORDS_23_5_keepsATagFromADeviceThatHasNotHeardOfTheRun(copy: String, then: String) async throws {
        if copy == "備份" { try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot) }
        let phone = try folder.copyOfLibrary()
        let run = try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try phone.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        if copy == "匯入" {
            for library in [folder, phone] { try library.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot) }
        }
        try phone.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("10:10")) { $0.tags = [restricted] }
        if then == "moved on" {
            try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "京都"]], at: at("10:20"))
        } else if then == "undone" {
            try folder.undo(try #require(run.run).id, at: at("10:20"))
        }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        let place = then == "moved on" ? "京都" : then == "undone" ? "匯入" : "旅行"
        try expect(["\(place)/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// Two runs took the photo to `旅行` and on to `京都`. What the phone has in `旅行` is a copy, whether it has heard of them or not.
    @Test(arguments: [false, true])
    func RECORDS_23_5_tellsACopyFromThePhotoThatARunHadPutThere(hasHeard: Bool) async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let before = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "京都"]], at: at("10:05"))
        let phone = hasHeard ? try folder.copyOfLibrary() : before
        for library in [folder, phone] { try library.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot) }
        try phone.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("10:10")) { $0.rating = 1 }
        #expect(
            phone.writtenRecord("旅行/IMG_0001.jpg")?["photo"] as? String
                == "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z" + (hasHeard ? "/2" : ""))

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted]), "旅行/IMG_0001.jpg": RecordValues(rating: 1)])
    }

    /// The phone gave the tag to the copy that was in `旅行` before the run. That one has been moved in Finder since.
    @Test func RECORDS_23_5_givesATagFromBeforeTheRunToThePhotoThatWasThereThen() async throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("09:50")) { $0.tags = [restricted] }
        try folder.move("旅行/IMG_0001.jpg", to: "京都/IMG_0001.jpg")
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(["京都/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The drive has the phone's photo first, and gives the Mac's another name.
    @Test func RECORDS_23_5_tellsTwoPhotosApartThatTwoDevicesGaveOneName() async throws {
        let phone = try folder.copyOfLibrary()
        try phone.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": ["分級|限制級"]]])

        try folder.move("旅行/IMG_0001.jpg", to: "旅行/IMG_0001 (1).jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001 (1).jpg": RecordValues(tags: [restricted])])
    }

    // MARK: - Copies, and photos that are like each other

    /// No time says when the record last changed, as in one that was written by hand. Another device has the run.
    @Test func RECORDS_23_5_givesTheRecordOfAPhotoToNoCopyThatARunPutsAtItsPlace() throws {
        let identifier = "京都/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"
        let values: [String: Any] = ["tags": ["分級|限制級"], "modified": stamp(shot), "photo": identifier]
        try folder.writeTagFile(in: "京都", [written("IMG_0001.jpg", size: 1200, values)])
        try folder.photo("大阪/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.move("匯入/IMG_0001.jpg", to: "京都/IMG_0001.jpg")
        let move = loggedMove("匯入/IMG_0001.jpg", to: "京都/IMG_0001.jpg", size: 1200, modified: shot)
        try folder.writeLog(iPhone, [runLine(id: "r1", time: at("10:00"), moves: [move])])

        try expect(["大阪/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The photo in `旅行` has only a first record, but the log says which photo it is. So it cannot be the other one.
    @Test func RECORDS_23_5_followsTheCopyOfAPhotoThatARunMoved() async throws {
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
    @Test func RECORDS_23_5_takesTheFirstOfTwoPhotosAlikeThatOneFileCouldBe() async throws {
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
    @Test func RECORDS_23_5_takesTheOneOfTwoPhotosAlikeThatTheLogIsAboutLast() throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("備份/IMG_0001.jpg", at: at("09:00")) { $0.rating = 2 }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        try folder.remove("備份/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")

        try expect(["海邊/IMG_0001.jpg": RecordValues(rating: 4), "備份/IMG_0001.jpg": RecordValues(rating: 2)])
    }

    /// The last move about the first photo ends where the second is, which the logs name in a later move.
    @Test(arguments: [false, true], [false, true])
    func RECORDS_23_5_tellsTwoPhotosAlikeThatTwoRunsGiveOnePlace(isCutOff: Bool, isToGoOn: Bool) async throws {
        try folder.nameBy("{keywords}")
        for name in ["DSC00001.ARW", "DSC00002.ARW"] {
            try folder.photo("匯入/" + name, bytes: 1400, modified: shot)
        }
        try folder.remove("匯入/IMG_0001.jpg")
        try folder.library().set("匯入/DSC00002.ARW", at: at("09:00")) { $0.tags = [restricted] }
        let steps = StepLog(folder)
        try await folder.organize(
            [["path": "匯入/DSC00001.ARW", "folder": "旅行", "keywords": "海邊"]], at: at("10:00"),
            onStep: { steps.add($0) })
        let moment = try #require(steps.moments.first { $0.step.moves("匯入/DSC00001.ARW") })
        let folder = isCutOff ? moment.copy : folder
        let first: PhotoPath = isCutOff ? "匯入/DSC00001.ARW" : "京都/海邊.ARW"
        if !isCutOff { try folder.move("旅行/海邊.ARW", to: first.path) }
        try await folder.organize(
            [["path": "匯入/DSC00002.ARW", "folder": "旅行", "keywords": "海邊"]], at: at("11:00"))
        var last = folder
        if isToGoOn {
            let more = StepLog(folder)
            try await folder.organize(
                [["path": "旅行/海邊.ARW", "folder": "大阪"]], at: at("11:30"), onStep: { more.add($0) })
            last = try #require(more.moments.first { $0.step.moves("旅行/海邊.ARW") }).copy
        }
        #expect(Set(last.photoFiles.keys) == [first.path, "旅行/海邊.ARW"])

        try last.library().set(first, at: at("12:00")) { $0.rating = 5 }

        for _ in 1...2 {
            try last.bringUpToDate(as: iPhone)
            #expect(
                try last.allValues() == [
                    first.path: RecordValues(rating: 5), "旅行/海邊.ARW": RecordValues(tags: [restricted]),
                ])
        }
    }

    /// The drive gives the phone's photo another name. The first one's card is imported again, and the phone's tag files say that it is
    /// still where it was.
    @Test func RECORDS_23_5_findsAPhotoWhosePlaceAnotherRunGaveToAnotherPhoto() async throws {
        try folder.photo("大阪/IMG_0001.jpg", bytes: 1300, modified: another)
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("大阪/IMG_0001.jpg", at: at("09:01")) { $0.rating = 2 }
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try await phone.organize([["path": "大阪/IMG_0001.jpg", "folder": "旅行"]], at: at("10:05"), as: iPhone)

        try folder.move("大阪/IMG_0001.jpg", to: "旅行/IMG_0001 (1).jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入", "大阪", "旅行"])

        try expect([
            "旅行/IMG_0001.jpg": RecordValues(tags: [restricted]), "旅行/IMG_0001 (1).jpg": RecordValues(rating: 2),
            "匯入/IMG_0001.jpg": RecordValues(tags: [restricted]),
        ])
    }

    /// The phone gave the photo another identifier. The last moves of both end in one place, and that is one photo, not two.
    @Test func RECORDS_23_5_findsAPhotoThatAnotherDeviceMovedBeforeItHeardOfTheRun() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let phone = try folder.copyOfLibrary()
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("10:00"))
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: shot)
        try phone.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        let run = try await phone.organize(
            [["path": "旅行/IMG_0001.jpg", "folder": "京都"]], at: at("10:05"), as: iPhone)
        try phone.undo(try #require(run.run).id, at: at("10:10"), as: iPhone)
        try folder.library().set("旅行/IMG_0001.jpg", at: at("10:20")) { $0.rating = 5 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入", "旅行"])

        try expect([
            "旅行/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 5),
            "匯入/IMG_0001.jpg": RecordValues(tags: [restricted]),
        ])
    }

    @Test func RECORDS_23_5_givesAPhotoNothingOfADeletedOneWhoseNameItGets() async throws {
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
    func RECORDS_23_5_givesAPhotoNothingOfACopyThatIsDeleted(isRun: Bool) async throws {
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
        #expect((moves(line) + entries(line)).allSatisfy { $0["copies"] as? Int == 1 })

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
        let own = copy < "匯入" ? first + "/2" : "複本/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"
        #expect(identifiers[copy < "匯入" ? 0 : 1] == own)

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

    // MARK: - Two devices that never agree

    /// Each time, the drive brings the tag file of a device that has another view of things, and so no record there. The
    /// photo stays private here whatever the file says.
    @Test func RECORDS_43_2_makesTheSameChangesNoThirdTime() async throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let theirs = #"{"records": []}"#
        var library = try folder.library()
        for time in 1...4 {
            try folder.write(theirs, to: "匯入/_photocase.json")

            let list = try await library.refresh().list

            #expect((folder.text("匯入/_photocase.json") == theirs) == (time > 2))
            #expect(list["匯入/IMG_0001.jpg"]?.record == .values(RecordValues(tags: [restricted])))
        }

        try library.set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 5 }
        #expect(try folder.allValues() == ["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 5)])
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

    /// The undo has logged that it takes the tag off, and leaves the photo. Its last line says what the photo has without that.
    @Test func RECORDS_42_1_keepsATagOfARunWhoseUndoLeavesThePhoto() async throws {
        let run = try await folder.organize(
            [["path": "匯入/IMG_0001.jpg", "folder": "旅行", "tags": [restricted.text]]], at: at("09:00"))
        try folder.setLocked("旅行/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("旅行/IMG_0001.jpg", false) }

        let undo = try folder.undo(try #require(run.run).id, at: at("10:00"))

        #expect(undo.left == ["旅行/IMG_0001.jpg"])
        #expect(try entries(folder.logLines(macBook).last).map { tagTexts($0["after"]) } == [[restricted.text]])
        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// Somebody undoes an earlier run when this one is about to log its moves. That takes the photo away, and brings one that is
    /// like it to where this run was to move the photo.
    @Test func RECORDS_42_1_takesBackTheMoveOfAPhotoThatIsGone() async throws {
        for (photo, title) in [("京都/a.jpg", "甲"), ("旅行/a.jpg", "乙")] {
            try folder.photo(photo, bytes: 900)
            try folder.library().set(PhotoPath(photo), at: at("08:00")) { $0.title = title }
        }
        let first = try await folder.organize(
            [["path": "京都/a.jpg", "folder": "匯入"], ["path": "旅行/a.jpg", "folder": "存檔"]], at: at("09:00"))
        let (folder, id) = (folder, try #require(first.run).id)
        let undo = Meanwhile(before: { $0 == .log }) {
            let undone = try folder.undo(id, at: at("10:00"))
            #expect(undone.left == [])
        }

        let report = try await folder.organize(
            [["path": "匯入/a.jpg", "folder": "旅行"]], at: at("10:01"), onStep: { undo.add($0) })

        #expect(undo.happened && report.left.map(\.photo) == ["匯入/a.jpg"])
        let last = try folder.logLines(macBook).last
        let back = moves(last)
        #expect(last?["undoes"] as? String == report.run?.id && back.count == 1)
        #expect(back.first?["folder"] as? String == "旅行" && back.first?["toFolder"] as? String == "匯入")
        try expect(["京都/a.jpg": RecordValues(title: "甲"), "旅行/a.jpg": RecordValues(title: "乙")])
    }

    /// The drive has brought the photo to the `iPhone`, but not the log of the run that moved it there.
    @Test(arguments: [true, false], [0.0, 1.0])
    func RECORDS_42_1_keepsWhatAnotherDeviceSaidMeanwhile(hasTagFile: Bool, seconds: Double) async throws {
        try await folder.organize([["path": "匯入/IMG_0001.jpg", "folder": "旅行"]], at: at("09:00"))
        let phone = try TestFolder()
        try phone.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot.addingTimeInterval(seconds))
        try phone.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("09:55")) { $0.title = "夜景" }
        try folder.setLocked("旅行/IMG_0001.jpg", true)
        let folder = folder
        defer { try? folder.setLocked("旅行/IMG_0001.jpg", false) }
        let drive = Meanwhile(before: { $0.moves("旅行/IMG_0001.jpg") }) {
            try folder.take(iPhone, from: phone, tagFilesIn: hasTagFile ? ["旅行"] : [])
        }

        let report = try await folder.organize(
            [["path": "旅行/IMG_0001.jpg", "folder": "京都", "rating": 5]], onStep: { drive.add($0) })

        #expect(drive.happened && report.left.map(\.photo) == ["旅行/IMG_0001.jpg"])
        try expect(["旅行/IMG_0001.jpg": RecordValues(title: "夜景")])
    }
}
