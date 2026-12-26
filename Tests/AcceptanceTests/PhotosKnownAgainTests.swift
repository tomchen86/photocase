import Foundation
import PhotocaseCore
import Testing

/// Which file a photo is where its time, its name, or its place leaves more than one, and what other devices, other
/// programs, and old tag files say of it then.
@Suite struct PhotosKnownAgainTests {
    let folder: TestFolder
    let shot = utc("2026-08-14T15:30:05.000Z")
    let another = utc("2026-09-01T08:00:00.000Z")
    let secret = RecordValues(tags: ["分級|限制級"])
    /// The photo of these tests as it is at the beginning, and its identifier.
    let photo: PhotoPath = "匯入/IMG_0001.jpg"
    let first = "匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"

    init() throws {
        folder = try TestFolder()
        try folder.setTags(["分級|限制級"])
        try folder.photo(photo.path, bytes: 1200, modified: shot)
    }

    func expect(_ values: [String: RecordValues], sourceLocation: SourceLocation = #_sourceLocation) throws {
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == values, sourceLocation: sourceLocation)
        }
    }

    /// Gives the photo the restricted tag in the app.
    func restrict() throws {
        try folder.library().set(photo, at: at("09:00")) { $0.tags = secret.tags }
    }

    /// The photo's record with the tag, as a tag file held it before anything happened to the photo.
    func oldRecord(_ filename: String = "IMG_0001.jpg", changed: String = "09:00") -> [String: Any] {
        written(
            filename, size: 1200, changed: at(changed),
            ["photo": first, "modified": stamp(shot), "tags": secret.tags.map(\.text)])
    }

    /// The line of a run that moved one photo, this one unless another is named.
    func run(_ time: String, _ from: PhotoPath, _ to: PhotoPath, photo identifier: String? = nil) -> String {
        runLine(
            id: "run-\(time)", time: at(time),
            moves: [loggedMove(from, to: to, size: 1200, modified: shot, photo: identifier ?? first)])
    }

    // MARK: - Times

    /// It has another folder and another name too, so nothing but its size and its time says that it is the same photo.
    @Test(arguments: [-3, -2, -1, 1, 2, 3])
    func RECORDS_23_5_followsAPhotoWhoseTimeIsAtMostTwoSecondsOff(seconds: Int) throws {
        try restrict()
        try folder.move(photo.path, to: "旅行/清水寺.jpg")
        try folder.setModified("旅行/清水寺.jpg", shot + Double(seconds))

        try expect([abs(seconds) <= 2 ? "旅行/清水寺.jpg" : photo.path: secret])
    }

    /// The copy is known although its time is a second off. So two files still fit the photo, and what has its name now is
    /// another one.
    @Test func RECORDS_23_5_followsAPhotoWhoseCopyIsASecondOff() throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot + 1)
        try restrict()
        try folder.move(photo.path, to: "旅行/海邊.jpg")
        try folder.photo(photo.path, bytes: 1300, modified: another)

        try expect(["旅行/海邊.jpg": secret])
    }

    // MARK: - Records of another program, which state no time

    /// The record of `IMG_0009.jpg` states the size that the photo has now. But it is about a photo in another folder and
    /// with another name, or one whose file is there.
    @Test(arguments: ["京都", "匯入"])
    func RECORDS_23_5_keepsTheRecordOfAChangedPhotoWhoseSizeAnotherRecordStates(place: String) throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try restrict()
        if place == photo.folder { try folder.photo("匯入/IMG_0009.jpg", bytes: 1600, modified: shot) }
        let other = written("IMG_0009.jpg", size: 1500, changed: at("08:00"), ["rating": 2])
        try folder.writeTagFile(in: place, folder.writtenRecords(in: place) + [other])

        try folder.photo(photo.path, bytes: 1500, modified: another)

        try expect([photo.path: secret, "\(place)/IMG_0009.jpg": RecordValues(rating: 2)])
    }

    /// Here the other record is of the photo that is there now: the folder or the filename is the same, and its own file is
    /// gone. So the copy is what is left of the first photo.
    @Test(arguments: ["匯入/IMG_0009.jpg", "相機/IMG_0001.jpg"])
    func RECORDS_23_5_knowsAPhotoThatTakesThePlaceOfADeletedOne(old: String) throws {
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200, modified: shot)
        try restrict()
        try folder.photo(old, bytes: 1500, modified: another)
        let (place, name) = (PhotoPath(old).folder, PhotoPath(old).filename)
        let other = written(name, size: 1500, changed: at("08:00"), ["rating": 2])
        try folder.writeTagFile(in: place, folder.writtenRecords(in: place) + [other])

        try folder.remove(photo.path)
        try folder.move(old, to: photo.path)

        try expect([photo.path: RecordValues(rating: 2), "備份/IMG_0001.jpg": secret])
    }

    /// The size alone, which only the record of a missing photo states, does not say that this file is that photo.
    @Test func RECORDS_23_5_leavesARecordWithoutASizeToTheFileThere() throws {
        try folder.photo("旅行/IMG_0002.jpg", bytes: 1200, modified: shot)
        try folder.remove(photo.path)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0002.jpg", changed: at("09:00"), ["tags": secret.tags.map(\.text)]),
                written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 1]),
            ])
        let text = folder.text("旅行/_photocase.json")

        try expect(["旅行/IMG_0002.jpg": secret, "旅行/IMG_0001.jpg": RecordValues(rating: 1)])

        #expect(folder.text("旅行/_photocase.json") == text)
    }

    // MARK: - Two files that both fit

    /// The drive kept the tag file of the old folder. The photo has the name that the run gave it, and a copy the old one.
    @Test func RECORDS_23_5_followsOfTwoFilesTheOneWithTheNameThatARunGave() throws {
        try restrict()
        try folder.writeLog(macBook, [run("10:00", photo, "旅行/海邊.jpg")])
        try folder.move(photo.path, to: "京都/海邊.jpg")
        try folder.photo("大阪/IMG_0001.jpg", bytes: 1200, modified: shot)

        try expect(["京都/海邊.jpg": secret])
    }

    /// Neither record's file is there. The first record by its path gives the name, and not the newest.
    @Test func RECORDS_23_5_followsOfTwoFilesTheOneWithTheNameOfTheFirstRecord() throws {
        try folder.writeTagFile(in: "京都", [oldRecord("a.jpg", changed: "09:00")])
        try folder.writeTagFile(in: "旅行", [oldRecord("b.jpg", changed: "10:00")])
        try folder.move(photo.path, to: "大阪/a.jpg")
        try folder.photo("海邊/b.jpg", bytes: 1200, modified: shot)

        try expect(["大阪/a.jpg": secret])
    }

    /// The other file is of the photo that its own record states, by its place alone. So it could not be the missing one.
    @Test func RECORDS_25_4_namesNoFileThatIsAnotherPhoto() throws {
        try folder.writeTagFile(in: "匯入", [oldRecord()])
        try folder.remove(photo.path)
        for name in ["a.jpg", "b.jpg", "c.jpg"] { try folder.photo("旅行/" + name, bytes: 1200, modified: shot) }
        var other = written("b.jpg", size: 1500, changed: at("08:00"), ["rating": 2])
        other["photo"] = "旅行/b.jpg/1500/2026-09-01T08:00:00.000Z"
        other["modified"] = stamp(another)
        try folder.writeTagFile(in: "旅行", [other])

        for _ in 1...2 {
            let report = try folder.bringUpToDate()
            #expect(report.notMoved.map(\.record) == [photo])
            #expect(Set(report.notMoved.first?.couldTake ?? []) == ["旅行/a.jpg", "旅行/c.jpg"])
        }
        try expect([photo.path: secret, "旅行/b.jpg": RecordValues(rating: 2)])
    }

    // MARK: - Where a run had put a photo

    /// The number says that the other device had heard of the run, and so means a photo of its own, a copy that is gone since.
    @Test func RECORDS_23_5_givesAPhotoNothingOfACopyThatANumberTellsFromIt() throws {
        try restrict()
        try folder.writeLog(
            macBook,
            [run("10:00", photo, "旅行/IMG_0001.jpg"), run("10:05", "旅行/IMG_0001.jpg", "京都/IMG_0001.jpg")])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "copy", time: at("10:10"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: at("10:10"), after: ["rating": 1],
                            photo: "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z/2", copies: 1)
                    ])
            ])
        try folder.move(photo.path, to: "京都/IMG_0001.jpg")

        try expect(["京都/IMG_0001.jpg": secret])
    }

    /// Two runs put photos there that are just like each other, and the first has gone on. A device that has heard of neither
    /// gives the photo there the tag, or a program that states no identifier.
    @Test(arguments: [true, false])
    func RECORDS_23_5_givesATagToThePhotoThatTheLastRunHadPutThere(statesIdentifier: Bool) throws {
        try folder.library().set(photo, at: at("09:00")) { $0.rating = 4 }
        try folder.writeLog(
            macBook,
            [
                run("10:00", photo, "旅行/IMG_0001.jpg"), run("10:05", "旅行/IMG_0001.jpg", "京都/IMG_0001.jpg"),
                run(
                    "10:10", "備份/IMG_0001.jpg", "旅行/IMG_0001.jpg",
                    photo: "備份/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"),
            ])
        try folder.move(photo.path, to: "京都/IMG_0001.jpg")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: shot)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "tag", time: at("10:20"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: at("10:20"),
                            after: ["tags": secret.tags.map(\.text)],
                            photo: statesIdentifier ? "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z" : nil)
                    ])
            ])

        try expect(["京都/IMG_0001.jpg": RecordValues(rating: 4), "旅行/IMG_0001.jpg": secret])
    }

    /// Only what the other device wrote under a name of its own states the size and the time that the photo has now.
    @Test func RECORDS_23_5_followsAPhotoByWhatADeviceWroteThatHadNotHeardOfTheRun() throws {
        let tags: [String: Any] = ["tags": secret.tags.map(\.text)]
        let theirs = "旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z"
        try folder.writeLog(macBook, [run("10:00", photo, "旅行/IMG_0001.jpg")])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "tag", time: at("10:10"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, modified: shot, changed: at("10:10"), after: tags,
                            photo: theirs)
                    ]),
                logLine(
                    id: "rating", time: at("10:20"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1500, modified: another, changed: at("10:20"), before: tags,
                            after: tags.merging(["rating": 4]) { $1 }, photo: theirs)
                    ]),
            ])
        try folder.remove(photo.path)
        try folder.photo("海邊/清水寺.jpg", bytes: 1500, modified: another)

        try expect(["海邊/清水寺.jpg": RecordValues(tags: secret.tags, rating: 4)])
    }

    // MARK: - Old records that a drive brings back

    /// One line of the table in the scenario. Each move and each place is given by its folders.
    struct BroughtBack: CustomTestStringConvertible, Sendable {
        var moves: [(from: String, to: String)]
        /// Whether the photo was changed before the run, and not after it.
        var wasChanged = false
        var records: [String]
        var place: String
        var other: String?

        var testDescription: String { "\(moves.map { "\($0.from) → \($0.to)" }), \(records), \(place)" }
    }

    /// Neither the records nor the moves know the photo as it is now. The last move about each place says which record is old.
    @Test(arguments: [
        BroughtBack(moves: [("匯入", "旅行")], records: ["匯入", "旅行"], place: "匯入"),
        BroughtBack(moves: [("匯入", "京都"), ("京都", "旅行")], records: ["匯入", "京都"], place: "旅行", other: "京都"),
        BroughtBack(moves: [("匯入", "旅行"), ("旅行", "匯入")], records: ["匯入", "旅行"], place: "匯入", other: "旅行"),
        BroughtBack(moves: [("匯入", "旅行")], wasChanged: true, records: ["相機", "匯入"], place: "京都", other: "匯入"),
    ])
    func RECORDS_23_5_findsAChangedPhotoWhoseOldRecordsComeBack(_ story: BroughtBack) throws {
        let (size, modified) = story.wasChanged ? (1500, another) : (1200, shot)
        for (index, move) in story.moves.enumerated() {
            let (from, to) = (PhotoPath(move.from + "/IMG_0001.jpg"), PhotoPath(move.to + "/IMG_0001.jpg"))
            let entry = loggedMove(from, to: to, size: size, modified: modified, photo: first)
            try folder.writeLog(macBook, [runLine(id: "run-\(index)", time: at("10:0\(index)"), moves: [entry])])
        }
        for place in story.records { try folder.writeTagFile(in: place, [oldRecord()]) }
        try folder.remove(photo.path)
        try folder.photo(story.place + "/IMG_0001.jpg", bytes: 1500, modified: another)
        if let other = story.other { try folder.photo(other + "/IMG_0001.jpg", bytes: 1300, modified: another + 3600) }

        try expect([story.place + "/IMG_0001.jpg": secret])
    }

    /// No log names its folder, since another program wrote the record. But it is older than the photo's own.
    @Test func RECORDS_23_5_takesOutAnOlderRecordThatComesBack() throws {
        try folder.writeTagFile(in: "匯入", [oldRecord()])
        try folder.move(photo.path, to: "旅行/IMG_0001.jpg")
        try folder.library().set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 4 }

        try folder.writeTagFile(in: "匯入", [oldRecord()])

        try expect(["旅行/IMG_0001.jpg": RecordValues(tags: secret.tags, rating: 4)])
    }
}
