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
        #expect(entries.map { $0["copies"] as? Int } == [nil, 1])
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["copies"] as? Int == 1)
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

    // MARK: - Photos that are moved by hand

    @Test func RECORDS_23_4_leavesNoRatingToTheNextPhotoOfTheName() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: another)

        try expect(["旅行/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    @Test func RECORDS_23_4_followsPhotosOfOneSecondByTheirNames() throws {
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
    @Test func RECORDS_23_4_followsPhotosThatAreASecondApart() throws {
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

    @Test func RECORDS_23_4_keepsTheNewestValuesOfAPhotoThatComesBack() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.bringUpToDate()
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:30")) { $0.tags = [restricted] }
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")
        try folder.remove("旅行/_photocase.json")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted], rating: 4)])
    }

    /// No log says where it was. Its identifier does, and the copy is elsewhere.
    @Test func RECORDS_23_4_followsAPhotoBackToThePlaceInItsIdentifier() throws {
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
    @Test func RECORDS_23_4_statesWhichPhotoARecordIsOfOnceItIsWritten() throws {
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
    func RECORDS_23_4_followsAFileToAnotherFolderAndNameByItsTime(stated: String) throws {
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
    func RECORDS_23_4_knowsThePhotoOfARecordThatAnotherProgramWrote(noIdentifier: String?) throws {
        let phone = try folder.copyOfLibrary()
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        var theirs = written("IMG_0001.jpg", size: 1200, changed: at("09:30"), ["title": "清水寺"])
        theirs["photo"] = noIdentifier
        try folder.writeTagFile(in: "旅行", [theirs])
        try phone.library(as: iPhone).set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.tags = [restricted] }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
        #expect(folder.writtenRecord("旅行/IMG_0001.jpg")?["changed"] as? String == stamp(at("10:00")))
    }

    /// What is private stays so, also when the photo is moved later. Some programs leave a file its modification time.
    @Test(arguments: [(1500, true), (1200, true), (1500, false)])
    func RECORDS_23_4_followsAPhotoThatAnotherProgramHasChanged(bytes: Int, isLater: Bool) throws {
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

    /// The copy is just like the photo until another program changes the photo. The copy came with its folder and the tag file, or
    /// alone, or there are two, or it got a rating in the app.
    @Test(arguments: ["folder", "file", "two files", "rated file"], [(1500, true), (1200, true), (1500, false)])
    func RECORDS_23_4_keepsTheRecordOfAChangedPhotoThatHasACopy(copied: String, change: (bytes: Int, isLater: Bool))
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
    func RECORDS_23_4_keepsTheRecordOfAPhotoThatExiftoolEdits(carriesTags: Bool, hasACopy: Bool) throws {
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
    @Test func RECORDS_23_4_leavesTheRecordOfAPhotoThatIsMovedRightAfterExiftoolEditedIt() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try editWithExiftool("匯入/IMG_0001.jpg", bytes: 1300, modified: another)
        for name in ["IMG_0001.jpg", "IMG_0001.jpg_original"] { try folder.move("匯入/" + name, to: "京都/" + name) }

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The iPhone gave the photo an identifier of its own. It is another name of the one photo that has this size and time.
    @Test func RECORDS_23_4_givesAPhotoTheTagOfADeviceThatHasNoRecordOfIt() throws {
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
    func RECORDS_23_4_keepsTheRecordOfAPhotoThatHasACopyUntilItsNextChangeComes(isCopyChanged: Bool) throws {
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

    /// Until the photo comes, the other one is taken for it. The record that waits tells of a later time than that one has.
    @Test(arguments: [true, false])
    func RECORDS_23_4_keepsTheRecordOfAChangedPhotoThatAnotherOneIsTakenFor(logComesFirst: Bool) throws {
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
    @Test func RECORDS_23_4_leavesARecordThatAnotherProgramWroteWithItsPhoto() throws {
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["tags": ["分級|限制級"]])])
        try folder.photo("匯入/IMG_0002.jpg", bytes: 1200, modified: utc("2026-08-20T10:00:00.000Z"))

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The copy is gone, or it is not the one that has the photo's name. The log says for good that there was one where the photo got
    /// its tag while it had it.
    @Test(arguments: [true, false], [true, false])
    func RECORDS_23_4_followsAPhotoThatHadACopyWhenAnotherOneGetsItsName(isDeleted: Bool, isLogged: Bool) throws {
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
    @Test func RECORDS_23_4_givesAnOlderPhotoNothingOfOneThatHadACopy() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()

        try folder.remove("備份/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: shot - 3600)

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    @Test func RECORDS_23_4_givesACopyNothingOfThePhotoThatIsDeleted() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()
        try folder.library().set("備份/IMG_0001.jpg", at: at("10:00")) { $0.rating = 1 }

        try folder.remove("匯入/IMG_0001.jpg")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 1)])

        try folder.photo("匯入/IMG_0001.jpg", bytes: 1500, modified: another)
        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 1)])
    }

    @Test func RECORDS_23_4_givesAPhotoNothingOfADeletedOneThatHasACopy() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1500, modified: another)
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.bringUpToDate()

        try folder.remove("匯入/IMG_0001.jpg")
        try folder.move("旅行/IMG_0001.jpg", to: "匯入/IMG_0001.jpg")

        try expect(["匯入/IMG_0001.jpg": RecordValues(tags: [restricted]), "備份/IMG_0001.jpg": RecordValues(rating: 4)])
    }

    /// Two devices that see two times would otherwise write the record in turn. A change states what its device sees.
    @Test func RECORDS_23_4_leavesTheTimeOfARecordWhoseFileIsOlder() throws {
        try folder.library().set("匯入/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 }
        let text = folder.text("匯入/_photocase.json")
        try folder.setModified("匯入/IMG_0001.jpg", shot - 3600)

        try expect(["匯入/IMG_0001.jpg": RecordValues(rating: 4)])

        #expect(folder.text("匯入/_photocase.json") == text)

        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 2 }
        #expect(folder.writtenRecord("匯入/IMG_0001.jpg")?["modified"] as? String == stamp(shot - 3600))
    }

    // MARK: - Two devices

    @Test func RECORDS_23_4_keepsTheNewestInTheRecordOfAMissingPhoto() throws {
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
    @Test func RECORDS_23_4_knowsANameInBothItsSpellings() throws {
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

    // MARK: - Copies, and photos that are like each other

    /// No time says when the record last changed, as in one that was written by hand. Another device has the run.
    @Test func RECORDS_23_4_givesTheRecordOfAPhotoToNoCopyThatARunPutsAtItsPlace() throws {
        let identifier = "京都/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"
        let values: [String: Any] = ["tags": ["分級|限制級"], "modified": stamp(shot), "photo": identifier]
        try folder.writeTagFile(in: "京都", [written("IMG_0001.jpg", size: 1200, values)])
        try folder.photo("大阪/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.move("匯入/IMG_0001.jpg", to: "京都/IMG_0001.jpg")
        let move = loggedMove("匯入/IMG_0001.jpg", to: "京都/IMG_0001.jpg", size: 1200, modified: shot)
        try folder.writeLog(iPhone, [runLine(id: "r1", time: at("10:00"), moves: [move])])

        try expect(["大阪/IMG_0001.jpg": RecordValues(tags: [restricted])])
    }

    /// The later change was to the photo, so that is the one that is left, as far as anybody can say.
    @Test func RECORDS_23_4_takesTheOneOfTwoPhotosAlikeThatTheLogIsAboutLast() throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.library().set("備份/IMG_0001.jpg", at: at("09:00")) { $0.rating = 2 }
        try folder.library().set("匯入/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }
        try folder.remove("備份/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.jpg", to: "海邊/IMG_0001.jpg")

        try expect(["海邊/IMG_0001.jpg": RecordValues(rating: 4), "備份/IMG_0001.jpg": RecordValues(rating: 2)])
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
    @Test func RECORDS_43_1_makesTheSameChangesNoThirdTime() async throws {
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
}
