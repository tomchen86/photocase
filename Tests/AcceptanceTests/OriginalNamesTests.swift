import Foundation
import PhotocaseCore
import Testing

/// The name from before the first run that renamed a photo, which its record keeps.
@Suite struct OriginalNamesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.nameBy("{keywords} {original}")
    }

    @Test func RECORDS_40_1_keepsTheNameFromBeforeTheFirstRun() async throws {
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.writeTagFile([written("IMG_0001.HEIC", size: 1200, changed: at("08:00"), ["rating": 4])])

        try await folder.organize([["path": "IMG_0001.HEIC", "keywords": "海邊"]])

        for (name, next) in [("海邊 IMG_0001.HEIC", "夕陽"), ("夕陽 IMG_0001.HEIC", nil)] {
            #expect(Set(folder.photoFiles.keys) == [name])
            #expect(folder.originalFilename(PhotoPath(name)) == "IMG_0001.HEIC")
            #expect(
                try folder.allRecords() == [
                    name: Record(filename: name, size: 1200, values: RecordValues(rating: 4), changed: at("08:00"))
                ])
            guard let next else { continue }
            try await folder.organize([["path": name, "keywords": next]], at: at("11:00"))
        }
    }

    @Test func RECORDS_40_1_keepsTheNameOfAPhotoThatOnlyGotANumber() async throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 700)
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.photo("IMG_0002.jpg", bytes: 800)

        try await folder.organize([
            ["path": "IMG_0001.jpg", "folder": "旅行"], ["path": "IMG_0002.jpg", "folder": "旅行"],
        ])

        #expect(folder.originalFilename("旅行/IMG_0001 (2).jpg") == "IMG_0001.jpg")
        let record = try folder.library().record(of: "旅行/IMG_0001 (2).jpg")
        #expect(record == Record(filename: "IMG_0001 (2).jpg", size: 1200, values: RecordValues(), changed: nil))
        #expect(try folder.library().record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(try folder.library().record(of: "旅行/IMG_0001.jpg") == nil)
    }

    @Test func RECORDS_40_1_stillReadsTheFirstRecordOfAPhotoThatIsDownloadedLater() async throws {
        let size = try folder.fixture("tagged.jpg", to: "IMG_0003.jpg")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["IMG_0003.jpg", "海邊 IMG_0003.jpg"])

        try await folder.organize([["path": "IMG_0003.jpg", "keywords": "海邊"]], in: drive)

        let photo: PhotoPath = "海邊 IMG_0003.jpg"
        #expect(folder.originalFilename(photo) == "IMG_0003.jpg")
        #expect(
            try folder.library().record(of: photo)
                == Record(filename: "海邊 IMG_0003.jpg", size: size, values: RecordValues(), changed: nil))

        drive.setNotDownloaded([])
        try folder.bringUpToDate(in: drive)
        #expect(try folder.library().values(of: photo) == carriedByTaggedFiles)
        #expect(folder.originalFilename(photo) == "IMG_0003.jpg")
    }

    @Test func RECORDS_40_1_dropsTheNameOnceTheItemHasItAgain() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.photo("IMG_0004.jpg", bytes: 800)
        try folder.writeTagFile([written("IMG_0001.HEIC", size: 1200, changed: at("08:00"), ["rating": 4])])
        let first = try #require(
            try await folder.organize([
                ["path": "IMG_0001.HEIC", "keywords": "海邊"], ["path": "IMG_0004.jpg", "keywords": "夜景"],
            ]).run)
        let second = try #require(
            try await folder.organize([["path": "海邊.HEIC", "keywords": "夕陽"]], at: at("11:00")).run)
        #expect(folder.originalFilename("夜景.jpg") == "IMG_0004.jpg")

        try folder.undo(second.id, at: at("12:00"))
        #expect(Set(folder.photoFiles.keys) == ["海邊.HEIC", "夜景.jpg"])
        #expect(folder.originalFilename("海邊.HEIC") == "IMG_0001.HEIC")

        try folder.undo(first.id, at: at("13:00"))
        #expect(Set(folder.photoFiles.keys) == ["IMG_0001.HEIC", "IMG_0004.jpg"])
        for _ in 1...2 {
            #expect(
                try folder.allRecords() == [
                    "IMG_0001.HEIC": Record(
                        filename: "IMG_0001.HEIC", size: 1200, values: RecordValues(rating: 4), changed: at("08:00"))
                ])
            #expect(folder.originalFilename("IMG_0001.HEIC") == nil)
            try folder.bringUpToDate()
        }
    }

    @Test func RECORDS_40_1_putsTheNameBackWhereANewerRecordLacksIt() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try await folder.organize([["path": "IMG_0001.jpg", "keywords": "海邊"]])
        #expect(folder.originalFilename("海邊.jpg") == "IMG_0001.jpg")
        try folder.writeTagFile([written("海邊.jpg", size: 1200, changed: at("11:00"), ["rating": 3])])

        try folder.bringUpToDate(as: iPhone)

        #expect(folder.originalFilename("海邊.jpg") == "IMG_0001.jpg")
        #expect(
            try folder.library().record(of: "海邊.jpg")
                == Record(filename: "海邊.jpg", size: 1200, values: RecordValues(rating: 3), changed: at("11:00")))
    }

    @Test func RECORDS_40_1_statesTheNameWhereARunWasCutOffBeforeTheRecord() async throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        try folder.photo("旅行/海邊.jpg", bytes: 1200, modified: shot)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800, modified: shot)
        try folder.writeLog(
            macBook,
            [
                runLine(
                    id: "aaaaaaaa-0000-4000-8000-000000000010", time: at("10:00"),
                    moves: [
                        loggedMove("匯入/IMG_0001.jpg", to: "旅行/海邊.jpg", size: 1200, modified: shot),
                        loggedMove("匯入/IMG_0002.jpg", to: "旅行/IMG_0002.jpg", size: 800, modified: shot),
                    ])
            ])

        try folder.bringUpToDate(as: iPhone)

        #expect(folder.originalFilename("旅行/海邊.jpg") == "IMG_0001.jpg")
        #expect(
            try folder.allRecords() == [
                "旅行/海邊.jpg": Record(filename: "海邊.jpg", size: 1200, values: RecordValues(), changed: nil)
            ])
    }
}
