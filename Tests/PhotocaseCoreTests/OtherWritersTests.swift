import Foundation
import Testing

@testable import PhotocaseCore

/// What another program or a newer version wrote, or another device before it heard of a change, gives no photo another
/// one's record, and takes none away.
@Suite struct OtherWritersTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let taken = Date(timeIntervalSince1970: 1_780_000_020)
    private let restricted: TagPath = "分級|限制級"

    /// A move by a run of a newer version, as its log states it, and an `.xmp` file that it moved too.
    @Test func aLineThatMovesAnXMPFileCountsAsAnyOther() throws {
        try file("旅行/IMG_0002.CR2")
        try log(
            "10:00", moves: [("匯入/IMG_0002.CR2", "旅行/IMG_0002.CR2"), ("匯入/IMG_0002.xmp", "旅行/IMG_0002.xmp")],
            records: [entry("旅行/IMG_0002.CR2", photo: "匯入/IMG_0002.CR2", "10:00")])

        #expect(try update().unreadable.isEmpty)
        #expect(try tags(of: "旅行/IMG_0002.CR2") == [restricted])
    }

    /// `京都/IMG_0001.jpg` has its identifier from its record alone when a run moves a copy to that place.
    @Test func aRunThatBringsACopyToAPhotosFirstPlaceTakesNoRecord() throws {
        try file("大阪/IMG_0001.jpg")
        try file("京都/IMG_0001.jpg")
        try records("大阪", [record("IMG_0001.jpg", photo: "京都/IMG_0001.jpg", tags: [restricted], changed: "08:00")])
        try log("10:00", moves: [("匯入/IMG_0001.jpg", "京都/IMG_0001.jpg")], records: [])
        try update()

        try move("大阪/IMG_0001.jpg", "神戶/IMG_0001.jpg")
        try update()

        #expect(try tags(of: "神戶/IMG_0001.jpg") == [restricted])
        #expect(try tags(of: "京都/IMG_0001.jpg") == nil)
    }

    /// The record was written by hand, without a time of its last change. Its photo was moved in Finder, and then a run on
    /// another device put a copy at its old place.
    @Test func aCopyThatARunPutsAtItsPlaceTakesNoRecord() throws {
        try file("大阪/IMG_0001.jpg")
        try file("京都/IMG_0001.jpg")
        var own = record("IMG_0001.jpg", photo: "京都/IMG_0001.jpg", tags: [restricted], changed: "08:00")
        own["changed"] = nil
        try records("京都", [own])
        try log("10:00", moves: [("匯入/IMG_0001.jpg", "京都/IMG_0001.jpg")], records: [])
        try update()

        #expect(try tags(of: "大阪/IMG_0001.jpg") == [restricted])
        #expect(try tags(of: "京都/IMG_0001.jpg") == nil)
    }

    /// No identifier and no move names the place of the record that another program writes.
    @Test func aRecordWithoutAnIdentifierIsNoOtherPhotos() throws {
        try file("京都/IMG_0001.jpg")
        try records("京都", [record("IMG_0001.jpg", photo: "匯入/IMG_0001.jpg", tags: [restricted], changed: "08:00")])
        try records("旅行", [record("IMG_0001.jpg", photo: nil, tags: [], changed: "09:00")])
        try update()

        #expect(try tags(of: "京都/IMG_0001.jpg") == [restricted])
        #expect(try tags(of: "旅行/IMG_0001.jpg") == [])
    }

    /// The photo was changed, logged, and moved in Finder. This device still has its tag file from before, with a time or,
    /// as `main` writes it, without one.
    @Test(arguments: [true, false]) func aCopyOfWhatAPhotoWasDoesNotHideIt(_ hasTime: Bool) throws {
        try file("備份/IMG_0001.jpg")
        try file("京都/IMG_0001.jpg", 1300, after: 3600)
        try records("備份", [record("IMG_0001.jpg", photo: "備份/IMG_0001.jpg", tags: [], changed: "07:00")])
        var old = record("IMG_0001.jpg", photo: "匯入/IMG_0001.jpg", tags: [restricted], changed: "08:00")
        if !hasTime { old["modified"] = nil }
        try records("匯入", [old])
        try log(
            "09:00", moves: [],
            records: [entry("匯入/IMG_0001.jpg", 1300, after: 3600, photo: "匯入/IMG_0001.jpg", "09:00")])
        try update()

        #expect(try tags(of: "京都/IMG_0001.jpg") == [restricted])
        #expect(try tags(of: "備份/IMG_0001.jpg") == [])
    }

    /// Two identifiers are one photo, so all steps begin again (step 6), and again with all files. The one that fits the
    /// record of the changed photo comes before a copy of what this photo was.
    @Test func allFilesAreFreeWhenTheStepsBeginAgain() throws {
        try file("備份/IMG_0001.jpg")
        try file("京都/IMG_0001.jpg", 1300, after: 3600)
        let now: [String: Any] = ["size": 1300, "modified": taken.addingTimeInterval(3600).timestamp]
        try records(
            "匯入",
            [record("IMG_0001.jpg", photo: "匯入/IMG_0001.jpg", tags: [restricted], changed: "08:00", more: now)])
        try file("旅行/IMG_0002.jpg", 1500)
        let one: [String: Any] = ["size": 1500, "photo": "旅行/IMG_0002.jpg/1500/\(taken.timestamp)"]
        try records("旅行", [record("IMG_0002.jpg", photo: nil, tags: [], changed: "08:00", more: one)])
        let other = entry("匯入/IMG_0002.jpg", 1500, photo: "匯入/IMG_0002.jpg", "09:00")
            .merging(["photo": "匯入/IMG_0002.jpg/1500/\(taken.timestamp)"]) { $1 }
        try log("09:00", moves: [], records: [other])
        try update()

        #expect(try tags(of: "旅行/IMG_0002.jpg") == [restricted])
        #expect(try tags(of: "京都/IMG_0001.jpg") == [restricted])
        #expect(try tags(of: "備份/IMG_0001.jpg") == nil)
    }

    /// The missing photo has a record that `main` wrote, with a size and no time. The size alone does not say that this
    /// file is that photo, whether its own record states when it changed or not.
    @Test(arguments: ["09:00", nil]) func aRecordWithoutASizeStaysWithItsPhoto(_ changed: String?) throws {
        try file("旅行/IMG_0002.jpg")
        var own: [String: Any] = ["filename": "IMG_0002.jpg", "tags": [restricted.text], "x-agent": 7]
        own["changed"] = changed.map(text)
        let missing: [String: Any] = [
            "filename": "IMG_0001.jpg", "size": 1200, "rating": 1, "changed": text("10:00"),
        ]
        let before = try json(["records": [own, missing]])
        try write("旅行/_photocase.json", before)
        try update()

        #expect(try String(contentsOf: folder.appendingPathComponent("旅行/_photocase.json"), encoding: .utf8) == before)
    }

    /// The size and the time of the file say more than a record without a size that waits at its new place. The photo had
    /// a copy, so that step 6 does not find it.
    @Test func aPhotoThatIsMovedToSuchARecordKeepsItsOwn() throws {
        try file("旅行/IMG_0002.jpg")
        let own = record(
            "IMG_0001.jpg", photo: "匯入/IMG_0001.jpg", tags: [restricted], changed: "10:00", more: ["copies": 1])
        try records("匯入", [own])
        try write(
            "旅行/_photocase.json",
            json(["records": [["filename": "IMG_0002.jpg", "rating": 1, "changed": text("09:00")]]]))
        try update()

        #expect(try tags(of: "旅行/IMG_0002.jpg") == [restricted])
    }

    /// The newest is in the log, and states no copies. The record of the missing photo still does.
    @Test func aMissingPhotosRecordKeepsItsCopies() throws {
        try records(
            "旅行",
            [record("IMG_0001.jpg", photo: "旅行/IMG_0001.jpg", tags: [], changed: "08:00", more: ["copies": 1])])
        try log("09:00", moves: [], records: [entry("旅行/IMG_0001.jpg", photo: "旅行/IMG_0001.jpg", "09:00")])
        try update()

        #expect(try tags(of: "旅行/IMG_0001.jpg") == [restricted])
        #expect(try copies("旅行/IMG_0001.jpg") == 1)
    }

    /// What exiftool leaves of a photo that it edits has the photo's size and time from before. Another file without a
    /// photo's name is a copy only once no place with a photo's name is stated for the photo any more.
    @Test func onlyAFileThatCanBeThePhotoIsACopy() throws {
        try file("匯入/IMG_0001.jpg", 1300, after: 3600)
        try file("匯入/IMG_0001.jpg_original")
        try records("匯入", [record("IMG_0001.jpg", photo: "匯入/IMG_0001.jpg", tags: [], changed: "08:00")])
        try file("底片/IMG_0002.pef", after: 7200)
        try file("備份/IMG_0002.pef", after: 7200)
        let raw: [String: Any] = [
            "photo": "相機/IMG_0002.pef/1200/\(taken.addingTimeInterval(7200).timestamp)",
            "modified": taken.addingTimeInterval(7200).timestamp,
        ]
        try records("底片", [record("IMG_0002.pef", photo: nil, tags: [], changed: "09:00", more: raw)])
        try records("旅行", [record("IMG_0002.jpg", photo: nil, tags: [], changed: "08:00", more: raw)])
        try update()

        #expect(try copies("匯入/IMG_0001.jpg") == nil)
        #expect(try copies("底片/IMG_0002.pef") == 1)
        #expect(try tags(of: "旅行/IMG_0002.jpg") == nil)
        let before = try ["匯入", "底片"].map(tagFile)
        try update()
        #expect(try ["匯入", "底片"].map(tagFile) == before)
    }

    // MARK: - The library

    private func tagFile(_ path: String) throws -> String {
        try String(contentsOf: folder.appendingPathComponent("\(path)/_photocase.json"), encoding: .utf8)
    }

    private func copies(_ photo: PhotoPath) throws -> Int? {
        try TagFile(json: JSONObject(data: Data(tagFile(photo.folder).utf8)))[photo.filename]?.stated.copies
    }

    @discardableResult
    private func update() throws -> UpToDateReport {
        var library = try Library.open(folder, as: Device(id: "22222222-2222-4222-8222-222222222222", name: "MacBook"))
        return try library.bringUpToDate()
    }

    private func tags(of photo: PhotoPath) throws -> [TagPath]? {
        try Library.open(folder).record(of: photo)?.values.tags
    }

    private func text(_ clock: String) -> String { "2026-12-20T\(clock):00.000Z" }

    private func identifier(_ place: String) -> String { "\(place)/1200/\(taken.timestamp)" }

    private func write(_ path: String, _ text: String) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func file(_ path: String, _ size: Int = 1200, after seconds: Double = 0) throws {
        try write(path, String(repeating: "x", count: size))
        try FileManager.default.setAttributes(
            [.modificationDate: taken.addingTimeInterval(seconds)],
            ofItemAtPath: folder.appendingPathComponent(path).path)
    }

    private func move(_ from: String, _ to: String) throws {
        let target = folder.appendingPathComponent(to)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.appendingPathComponent(from), to: target)
    }

    private func record(
        _ filename: String, photo: String?, tags: [TagPath], changed: String, more: [String: Any] = [:]
    ) -> [String: Any] {
        var record: [String: Any] = [
            "filename": filename, "size": 1200, "modified": taken.timestamp, "tags": tags.map(\.text),
            "changed": text(changed),
        ]
        record["photo"] = photo.map(identifier)
        return record.merging(more) { $1 }
    }

    private func records(_ folder: String, _ records: [[String: Any]]) throws {
        try write("\(folder)/_photocase.json", json(["records": records]))
    }

    /// An entry that gives the photo the restricted tag.
    private func entry(
        _ place: String, _ size: Int = 1200, after seconds: Double = 0, photo: String, _ time: String
    ) -> [String: Any] {
        let path = PhotoPath(place)
        return [
            "folder": path.folder, "filename": path.filename, "size": size,
            "modified": taken.addingTimeInterval(seconds).timestamp, "photo": identifier(photo),
            "changed": text(time), "before": ["tags": [String]()], "after": ["tags": [restricted.text]],
        ]
    }

    private func log(_ time: String, moves: [(from: String, to: String)], records: [[String: Any]]) throws {
        let moves = moves.map { from, to -> [String: Any] in
            [
                "folder": PhotoPath(from).folder, "filename": PhotoPath(from).filename, "size": 1200,
                "modified": taken.timestamp, "photo": identifier(from), "toFolder": PhotoPath(to).folder,
                "toFilename": PhotoPath(to).filename,
            ]
        }
        let line: [String: Any] = [
            "id": time, "device": "Mac", "time": text(time), "moves": moves, "records": records,
        ]
        try write("_photocase/logs/11111111-1111-4111-8111-111111111111/2026-12-20.jsonl", json(line) + "\n")
    }

    private func json(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }
}
