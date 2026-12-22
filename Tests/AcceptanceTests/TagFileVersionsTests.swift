import Foundation
import PhotocaseCore
import Testing

/// Two versions of a folder's tag file, as a cloud drive keeps them when two devices changed it.
@Suite struct TagFileVersionsTests {
    let folder: TestFolder
    let drive: TestCloudDrive
    let tagFile = "旅行/_photocase.json"

    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
    }

    /// Keeps records as an other version of the tag file of 旅行.
    func keep(_ records: [[String: Any]], asVersion id: String = "v1") {
        drive.keep(jsonText(["records": records]), asVersion: id, of: tagFile)
    }

    @Test func RECORDS_13_1_keepsTheRecordsOfBothVersions() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["tags": ["地點|京都"]])])
        keep([written("IMG_0002.jpg", changed: at("08:00"), ["rating": 5])])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|京都"]))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("09:00"))
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 5))
        #expect(try library.record(of: "旅行/IMG_0002.jpg")?.changed == at("08:00"))
        #expect(folder.writtenRecords(in: "旅行").count == 2)
        #expect(drive.versions(of: tagFile).isEmpty)
    }

    @Test func RECORDS_13_1_keepsTheWholeRecordThatChangedLater() throws {
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", changed: at("09:00"), ["tags": ["地點|京都"], "title": "清水寺"])]
        )
        keep([written("IMG_0001.jpg", changed: at("10:00"), ["tags": ["地點|奈良"]])])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["地點|奈良"]))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed == at("10:00"))
        #expect(folder.writtenRecords(in: "旅行").count == 1)
    }

    @Test func RECORDS_13_1_keepsTheTagFilesRecordWhenItChangedLater() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("10:00"), ["rating": 5])])
        let before = try #require(folder.data(tagFile))
        let number = try #require(folder.fileNumber(tagFile))
        keep([written("IMG_0001.jpg", changed: at("09:00"), ["rating": 3])])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(folder.data(tagFile) == before)
        #expect(folder.fileNumber(tagFile) == number)
        #expect(drive.versions(of: tagFile).isEmpty)
        #expect(drive.removals.map(\.ids) == [["v1"]])
    }

    @Test func RECORDS_13_1_keepsARecordThatWasClearedLater() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("10:00"))])
        keep([
            written("IMG_0001.jpg", changed: at("09:00"), ["tags": ["地點|京都"]]),
            written("IMG_0002.jpg", changed: at("09:00"), ["rating": 5]),
        ])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        let cleared = Record(filename: "IMG_0001.jpg", size: nil, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == cleared)
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 5))
    }

    @Test func RECORDS_13_1_keepsTheTagFilesRecordWhenBothChangedAtTheSameTime() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 5])])
        keep([
            written("IMG_0001.jpg", changed: at("09:00"), ["rating": 3]),
            written("IMG_0002.jpg", changed: at("09:00"), ["rating": 1]),
        ])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 1))
    }

    @Test func RECORDS_13_1_takesARecordWithoutATimeAsChangedBeforeEveryOther() throws {
        try folder.writeTagFile(
            in: "旅行",
            [written("IMG_0001.jpg", ["rating": 5]), written("IMG_0002.jpg", ["rating": 4])]
        )
        keep([
            written("IMG_0001.jpg", changed: at("09:00"), ["rating": 3]),
            written("IMG_0002.jpg", ["rating": 2]),
        ])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        let first = Record(filename: "IMG_0001.jpg", size: nil, values: RecordValues(rating: 3), changed: at("09:00"))
        let second = Record(filename: "IMG_0002.jpg", size: nil, values: RecordValues(rating: 4), changed: nil)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == first)
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == second)
    }

    @Test func RECORDS_13_1_takesTwoOtherVersionsInTheDrivesOrder() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("08:00"), ["rating": 1])])
        keep(
            [
                written("IMG_0001.jpg", changed: at("10:00"), ["rating": 2]),
                written("IMG_0002.jpg", changed: at("09:00"), ["rating": 4]),
            ],
            asVersion: "v1"
        )
        keep(
            [
                written("IMG_0001.jpg", changed: at("10:00"), ["rating": 3]),
                written("IMG_0002.jpg", changed: at("09:30"), ["rating": 5]),
            ],
            asVersion: "v2"
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 5))
        #expect(try library.record(of: "旅行/IMG_0002.jpg")?.changed == at("09:30"))
        #expect(drive.versions(of: tagFile).isEmpty)
    }

    @Test func RECORDS_13_1_addsAFieldAtTheTopThatOnlyAnOtherVersionHas() throws {
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", changed: at("10:00"), ["rating": 5])], top: ["x-folder": "mine"])
        drive.keep(
            jsonText([
                "x-folder": "theirs", "x-cover": "IMG_0001.jpg",
                "records": [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 3])],
            ]),
            asVersion: "v1", of: tagFile)
        drive.keep(
            jsonText(["x-cover": "IMG_0002.jpg", "x-note": ["n": 2], "records": [[String: Any]]()]),
            asVersion: "v2", of: tagFile)
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        let top = try #require(folder.json(tagFile))
        #expect(top["x-folder"] as? String == "mine")
        #expect(top["x-cover"] as? String == "IMG_0001.jpg")
        #expect(number(top["x-note"], "n") == 2)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(drive.versions(of: tagFile).isEmpty)
    }

    @Test func RECORDS_13_1_removesTheOtherVersionOnlyAfterTheTagFileHoldsTheResult() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["tags": ["地點|京都"]])])
        keep([written("IMG_0002.jpg", changed: at("08:00"), ["rating": 5])])
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        let removal = try #require(drive.removals.first)
        #expect(drive.removals.count == 1)
        #expect(removal.file == tagFile)
        #expect(removal.ids == ["v1"])
        let fileThen = try #require(removal.fileThen)
        let object = try JSONSerialization.jsonObject(with: Data(fileThen.utf8)) as? [String: Any]
        let filenames = (object?["records"] as? [[String: Any]])?.compactMap { $0["filename"] as? String }
        #expect(Set(filenames ?? []) == ["IMG_0001.jpg", "IMG_0002.jpg"])
    }

    @Test func RECORDS_13_1_leavesATagFileWithoutOtherVersionsAsItIs() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 5])])
        let before = try #require(folder.data(tagFile))
        try folder.photo("京都/IMG_0003.jpg", bytes: 900)
        try folder.writeTagFile(in: "京都", [written("IMG_0003.jpg", changed: at("09:00"), ["rating": 1])])
        drive.keep(
            jsonText(["records": [written("IMG_0003.jpg", changed: at("10:00"), ["rating": 2])]]),
            asVersion: "v1",
            of: "京都/_photocase.json"
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(try library.values(of: "京都/IMG_0003.jpg") == RecordValues(rating: 2))
        #expect(folder.data(tagFile) == before)
    }

    // MARK: - A version that cannot be read

    @Test func LIBRARY_21_1_keepsAndReportsAVersionOfATagFileThatCannotBeRead() throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 5])])
        let before = try #require(folder.data(tagFile))
        drive.keep(#"{"records": [{"filename": "IMG_0001.jpg", "rating": 6}]}"#, asVersion: "v1", of: tagFile)
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(report.unreadable == [tagFile])
        #expect(folder.data(tagFile) == before)
        #expect(drive.versions(of: tagFile) == ["v1"])
    }
}
