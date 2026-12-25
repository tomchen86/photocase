import Foundation
import PhotocaseCore
import Testing

/// A photo without a record takes its first record from what its file, or an `.xmp` file beside it, carries.
/// The photo files are in `Fixtures`; `Fixtures/make.sh` says how they were made and what they carry.
@Suite struct FirstRecordsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A library on the MacBook whose tag list has these tags and categories.
    func library(tags: [TagPath] = [], categories: [TagPath] = [], in drive: TestCloudDrive? = nil) throws -> Library {
        var library = try folder.library(as: macBook, in: drive)
        if !tags.isEmpty || !categories.isEmpty {
            try library.save(try makeTagList(tags: tags, categories: categories))
        }
        return library
    }

    /// The first record of a file of 2,000 bytes that carries nothing itself, read from an `.xmp` file beside it.
    func firstRecord(fromXMP xmp: String, tags: [TagPath] = [], categories: [TagPath] = []) throws -> Record? {
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(xmp, to: "收藏/IMG_0002.xmp")
        var library = try library(tags: tags, categories: categories)
        try library.bringUpToDate()
        return try library.record(of: "收藏/IMG_0002.CR2")
    }

    // MARK: - From the photo's own file

    @Test(arguments: [
        "tagged.jpg", "tagged.png", "tagged.heic", "tagged.webp", "tagged.gif", "tagged.mp4", "tagged.mov",
    ])
    func RECORDS_28_4_readsTheFirstRecordFromEachKindOfFile(name: String) throws {
        let size = try folder.fixture(name, to: "收藏/\(name)")
        try folder.setModified("收藏/\(name)", utc("2026-08-14T15:30:05.000Z"))
        var library = try library()

        try library.bringUpToDate()

        let expected = Record(filename: name, size: size, values: carriedByTaggedFiles, changed: nil)
        #expect(try library.record(of: PhotoPath(folder: "收藏", filename: name)) == expected)
        let written = try #require(folder.writtenRecord(PhotoPath(folder: "收藏", filename: name)))
        #expect(written["changed"] == nil)
        #expect(number(written, "size") == size)
        #expect(written["modified"] as? String == "2026-08-14T15:30:05.000Z")
        #expect(written["photo"] as? String == "收藏/\(name)/\(size)/2026-08-14T15:30:05.000Z")
        #expect(tagTexts(written) == ["角色|原神|雷電將軍", "海邊"])
        #expect(!folder.hasLogs)
    }

    @Test func RECORDS_28_4_readsTheTitleOfAJPEGThatAlsoHasIPTCKeywords() throws {
        try folder.fixture("iptc-keywords.jpg", to: "收藏/IMG_0001.jpg")
        var library = try library()

        try library.bringUpToDate()

        // The IPTC keyword 沙灘 is not in the XMP: the core reads the XMP and nothing else.
        #expect(try library.values(of: "收藏/IMG_0001.jpg") == RecordValues(tags: ["海邊"], title: "稻妻的雷"))
    }

    @Test func RECORDS_28_4_givesNoRecordToAFileThatCarriesNothing() throws {
        try folder.fixture("plain.jpg", to: "旅行/IMG_0001.jpg")
        try folder.write("要整理的照片", to: "筆記.txt")
        try folder.fixture("tagged.jpg", to: "收藏/雷電將軍.jpg")
        try folder.fixture("tagged.jpg", to: ".隱藏/雷電將軍.jpg")
        try folder.fixture("tagged.jpg", to: "收藏/.快取/雷電將軍.jpg")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "收藏/雷電將軍.jpg") == carriedByTaggedFiles)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(try library.record(of: "筆記.txt") == nil)
        #expect(folder.tagFiles == ["收藏/_photocase.json"])
    }

    @Test func RECORDS_28_4_givesNoRecordToAFileThatIsNoPhotoByItsName() throws {
        try folder.fixture("tagged.jpg", to: "旅行/IMG_0001.jpg_original")
        var library = try library()

        try library.bringUpToDate()

        #expect(folder.tagFiles.isEmpty)
    }

    @Test func RECORDS_28_4_doesNotReadTheFilesOfALibraryInsideTheLibrary() throws {
        try folder.fixture("tagged.jpg", to: "內/b.jpg")
        try folder.fixture("tagged.jpg", to: "內/_photocase/cache/thumbnails/b.jpg")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "內/b.jpg") == carriedByTaggedFiles)
        #expect(folder.tagFiles == ["內/_photocase.json"])
    }

    @Test func RECORDS_28_4_doesNotReadTheFilesInTheOwnFolderInOtherLetters() throws {
        try folder.fixture("tagged.jpg", to: "旅行/c.jpg")
        try folder.fixture("tagged.jpg", to: "_PHOTOCASE/a.jpg")
        try folder.fixture("tagged.jpg", to: "旅行/_Photocase/b.jpg")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/c.jpg") == carriedByTaggedFiles)
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
    }

    @Test func RECORDS_28_4_doesNotReadAPhotoThatHasARecord() throws {
        try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        try folder.writeTagFile(in: "收藏", [written("IMG_0001.jpg", changed: at("09:00"), ["rating": 2])])
        try folder.fixture("tagged.png", to: "收藏/IMG_0002.png")
        var library = try library()

        try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0001.jpg", size: nil, values: RecordValues(rating: 2), changed: at("09:00"))
        #expect(try library.record(of: "收藏/IMG_0001.jpg") == expected)
        #expect(try library.values(of: "收藏/IMG_0002.png") == carriedByTaggedFiles)
    }

    @Test func RECORDS_28_4_doesNotReadAPhotoAgainOnceItsRecordWasCleared() throws {
        let size = try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        var library = try library()
        try library.bringUpToDate()
        #expect(try library.values(of: "收藏/IMG_0001.jpg") == carriedByTaggedFiles)

        try library.set("收藏/IMG_0001.jpg", at: at("10:00")) { $0 = RecordValues() }
        try library.bringUpToDate()

        let expected = Record(filename: "IMG_0001.jpg", size: size, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "收藏/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_28_4_doesNotReadAFileThatTakesTheRecordOfAFileThatWentMissing() throws {
        let size = try folder.fixture("tagged.jpg", to: "收藏/京都.jpg")
        try folder.writeTagFile(in: "收藏", [written("IMG_0001.jpg", size: size, changed: at("09:00"), ["title": "清水寺"])])
        var library = try library()

        try library.bringUpToDate()

        let expected = Record(
            filename: "京都.jpg", size: size, values: RecordValues(title: "清水寺"), changed: at("09:00"))
        #expect(try library.record(of: "收藏/京都.jpg") == expected)
    }

    @Test func RECORDS_28_4_letsAnyLoggedChangeBeNewerThanAFirstRecord() throws {
        let size = try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        var library = try library()
        try library.bringUpToDate()
        #expect(try library.record(of: "收藏/IMG_0001.jpg")?.values == carriedByTaggedFiles)
        let longAgo = utc("2020-01-01T00:00:00.000Z")
        try folder.writeLog(
            iPhone, day: "2020-01-01",
            [
                logLine(
                    id: "p1", time: longAgo,
                    [logged("收藏/IMG_0001.jpg", size: size, changed: longAgo, after: ["rating": 1])])
            ]
        )

        try library.bringUpToDate()

        // The tags that the file carries were there before (RECORDS-39.1).
        let values = RecordValues(tags: carriedByTaggedFiles.tags, rating: 1)
        let expected = Record(filename: "IMG_0001.jpg", size: size, values: values, changed: longAgo)
        #expect(try library.record(of: "收藏/IMG_0001.jpg") == expected)
    }

    // MARK: - From an `.xmp` file beside the photo

    @Test func RECORDS_29_1_readsTheFirstRecordFromAnXMPFileThatLightroomWrote() throws {
        let xmp = lightroomXMP(Carried(hierarchical: ["地點|京都"], subjects: ["京都"], rating: "3"))
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(xmp, to: "收藏/IMG_0002.xmp")
        var library = try library()

        try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0002.CR2", size: 2000, values: RecordValues(tags: ["地點|京都"], rating: 3), changed: nil)
        #expect(try library.record(of: "收藏/IMG_0002.CR2") == expected)
        #expect(try library.record(of: "收藏/IMG_0002.xmp") == nil)
        #expect(folder.writtenRecords(in: "收藏").count == 1)
    }

    @Test func RECORDS_29_1_readsAnXMPFileWhoseExtensionIsWrittenInCapitals() throws {
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(lightroomXMP(Carried(hierarchical: ["地點|京都"], rating: "3")), to: "收藏/IMG_0002.XMP")
        // Another name than the photo's, as written: not this photo's.
        try folder.photo("收藏/IMG_0003.CR2", bytes: 2100)
        try folder.write(lightroomXMP(Carried(rating: "5")), to: "收藏/img_0003.xmp")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "收藏/IMG_0002.CR2") == RecordValues(tags: ["地點|京都"], rating: 3))
        #expect(try library.record(of: "收藏/IMG_0003.CR2") == nil)
        #expect(folder.writtenRecords(in: "收藏").count == 1)
    }

    @Test func RECORDS_29_1_readsFromTheXMPFileAndNotFromThePhotoWhenBothCarrySomething() throws {
        try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        try folder.write(exiftoolXMP(Carried(rating: "2")), to: "收藏/IMG_0001.xmp")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "收藏/IMG_0001.jpg") == RecordValues(rating: 2))
    }

    @Test func RECORDS_29_1_readsAnXMPFileThatExiftoolWrote() throws {
        let xmp = exiftoolXMP(
            Carried(hierarchical: ["角色|原神|雷電將軍"], subjects: ["原神", "雷電將軍"], title: "稻妻的雷", rating: "4"))
        #expect(xmp.contains("rdf:about=''"))
        try folder.photo("收藏/影片.mkv", bytes: 3000)
        try folder.write(xmp, to: "收藏/影片.xmp")
        var library = try library()

        try library.bringUpToDate()

        let expected = RecordValues(tags: ["角色|原神|雷電將軍"], title: "稻妻的雷", rating: 4)
        #expect(try library.values(of: "收藏/影片.mkv") == expected)
    }

    @Test(arguments: [exiftoolXMP(Carried()), "not xmp"])
    func RECORDS_29_1_readsFromThePhotoWhenTheXMPFileCarriesNothing(xmp: String) throws {
        try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        try folder.write(xmp, to: "收藏/IMG_0001.xmp")
        var library = try library()

        try library.bringUpToDate()

        #expect(try library.values(of: "收藏/IMG_0001.jpg") == carriedByTaggedFiles)
        #expect(try library.record(of: "收藏/IMG_0001.xmp") == nil)
    }

    // MARK: - How what a file carries is read

    @Test func RECORDS_30_1_leavesOutTheSubjectsThatThePathsCover() throws {
        let xmp = exiftoolXMP(
            Carried(
                hierarchical: ["角色|原神|雷電將軍", "地點|京都"],
                subjects: ["原神", "雷電將軍", "京都", "海邊", "夜景"]))

        let record = try firstRecord(fromXMP: xmp)

        #expect(record?.values == RecordValues(tags: ["角色|原神|雷電將軍", "地點|京都", "海邊", "夜景"]))
    }

    @Test func RECORDS_30_1_readsAPathWithANameThatBeginsWithAJoiningCharacter() throws {
        let record = try firstRecord(
            fromXMP: exiftoolXMP(Carried(hierarchical: ["私人|\u{1F3FD}"], subjects: ["私人"])))

        #expect(record?.values == RecordValues(tags: [TagPath(names: ["私人", "\u{1F3FD}"])]))
    }

    @Test(arguments: [("3.7", 3), ("7", 5), ("5", 5)])
    func RECORDS_30_1_readsARatingAsAWholeNumberUpToFive(written: String, rating: Int) throws {
        let record = try firstRecord(fromXMP: lightroomXMP(Carried(rating: written)))

        #expect(record?.values == RecordValues(rating: rating))
    }

    @Test(arguments: ["-1", "0", "0.5"])
    func RECORDS_30_1_readsARatingBelowOneAsNoRating(written: String) throws {
        let record = try firstRecord(fromXMP: exiftoolXMP(Carried(title: "封面", rating: written)))

        #expect(record?.values == RecordValues(title: "封面"))
    }

    @Test func RECORDS_30_1_dropsTheWhiteSpaceAroundTextsAndNames() throws {
        let xmp = lightroomXMP(
            Carried(hierarchical: [" 角色 | 原神 ||雷電將軍"], title: " 稻妻的雷 ", description: "   ", source: " 官網 "))

        let record = try firstRecord(fromXMP: xmp)

        #expect(record?.values == RecordValues(tags: ["角色|原神|雷電將軍"], title: "稻妻的雷", source: "官網"))
    }

    @Test func RECORDS_30_1_givesNoRecordWhenNothingIsLeft() throws {
        try folder.fixture("tagged.jpg", to: "對照/IMG_0001.jpg")

        let record = try firstRecord(fromXMP: exiftoolXMP(Carried(title: "   ", rating: "-1")))

        #expect(record == nil)
        #expect(try folder.library().values(of: "對照/IMG_0001.jpg") == carriedByTaggedFiles)
        #expect(folder.tagFiles == ["對照/_photocase.json"])
    }

    // MARK: - A bare name

    @Test func RECORDS_31_2_recordsTheFullPathOfTheOneTagThatHasABareName() throws {
        try folder.fixture("tagged.jpg", to: "收藏/IMG_0001.jpg")
        var library = try library(tags: ["場景|海邊", "角色|原神|雷電將軍"])

        try library.bringUpToDate()

        #expect(try library.values(of: "收藏/IMG_0001.jpg")?.tags == ["角色|原神|雷電將軍", "場景|海邊"])
    }

    @Test func RECORDS_31_2_findsTheTagHoweverTheBareNameIsWritten() throws {
        let record = try firstRecord(
            fromXMP: exiftoolXMP(Carried(subjects: ["ｃｏｓｐｌａｙ"])), tags: ["類型|Cosplay"])

        #expect(record?.values.tags == ["類型|Cosplay"])
    }

    @Test func RECORDS_31_2_keepsABareNameThatTwoTagsHave() throws {
        let record = try firstRecord(
            fromXMP: exiftoolXMP(Carried(subjects: ["海邊", "夜景"])),
            tags: ["場景|海邊", "主題|海邊", "場景|夜景"])

        #expect(record?.values.tags == ["海邊", "場景|夜景"])
    }

    /// The photo is private whichever of the two it has. By its bare name it would show.
    @Test func RECORDS_31_2_takesTheFirstOfTwoTagsThatAreBothRestricted() throws {
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(exiftoolXMP(Carried(subjects: ["海邊", "夜景"])), to: "收藏/IMG_0002.xmp")
        var library = try library(tags: ["場景|海邊", "主題|海邊", "場景|夜景"])
        try library.restrict(["場景", "主題|海邊"], at: at("09:00"))

        try library.bringUpToDate()

        #expect(try library.record(of: "收藏/IMG_0002.CR2")?.values.tags == ["場景|海邊", "場景|夜景"])
    }

    @Test func RECORDS_31_2_keepsABareNameThatNoTagHas() throws {
        let record = try firstRecord(
            fromXMP: exiftoolXMP(Carried(subjects: ["海邊", "夜景", "山"])),
            tags: ["場景|山"], categories: ["海邊"])

        #expect(record?.values.tags == ["海邊", "夜景", "場景|山"])
    }

    @Test(arguments: [["場景|山"], []] as [[TagPath]])
    func RECORDS_31_2_findsARestrictedTagThatTheTagListLacks(tags: [TagPath]) throws {
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(exiftoolXMP(Carried(subjects: ["限制級", "夜景"])), to: "收藏/IMG_0002.xmp")
        var library = try library(tags: tags)
        try library.restrict(["分級|限制級"], at: at("09:00"))

        try library.bringUpToDate()

        #expect(try library.record(of: "收藏/IMG_0002.CR2")?.values.tags == ["分級|限制級", "夜景"])
    }

    /// The library that brings itself up to date can have been opened before the other device restricted the tag.
    @Test(arguments: [false, true])
    func RECORDS_31_2_takesTheTagThatAnotherDeviceHasJustRestricted(isOpenedAfter: Bool) throws {
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(exiftoolXMP(Carried(subjects: ["限制級"])), to: "收藏/IMG_0002.xmp")
        var library = try folder.library(as: macBook)
        var other = try folder.library(as: iPhone)
        try other.restrict(["分級|限制級"], at: at("09:00"))
        if isOpenedAfter { library = try folder.library(as: macBook) }

        try library.bringUpToDate()

        #expect(try library.record(of: "收藏/IMG_0002.CR2")?.values.tags == ["分級|限制級"])
    }

    /// A renamed tag stays restricted by its old name too. Recorded without a category, the photo would show.
    @Test func RECORDS_31_2_findsTheNewerNameOfARestrictedTag() throws {
        var library = try library(tags: ["分級|限制級"])
        try library.restrict(["分級|限制級"], at: at("09:00"))
        try library.editTagList(at: at("09:10")) { try $0.rename("分級", to: "Rating") }
        try folder.remove("_photocase/tag-list.json")
        try folder.photo("收藏/IMG_0002.CR2", bytes: 2000)
        try folder.write(exiftoolXMP(Carried(subjects: ["限制級"])), to: "收藏/IMG_0002.xmp")
        library = try folder.library()

        try library.bringUpToDate()

        #expect(try library.record(of: "收藏/IMG_0002.CR2")?.values.tags == ["Rating|限制級"])
    }

    @Test func RECORDS_31_2_findsATagOutsideEveryCategory() throws {
        let record = try firstRecord(fromXMP: exiftoolXMP(Carried(subjects: ["cosplay"])), tags: ["Cosplay"])

        #expect(record?.values.tags == ["Cosplay"])
    }

    @Test func RECORDS_31_2_recordsAPathOfTwoNamesAsItWasRead() throws {
        let record = try firstRecord(
            fromXMP: exiftoolXMP(Carried(hierarchical: ["場景|海邊"], subjects: ["夜景"])),
            tags: ["主題|場景|海邊", "場景|夜景"])

        #expect(record?.values.tags == ["場景|海邊", "場景|夜景"])
    }

    // MARK: - Files that are not downloaded

    @Test func RECORDS_32_2_doesNotReadAPhotoThatIsNotDownloaded() throws {
        try folder.fixture("tagged.jpg", to: "旅行/IMG_0001.jpg")
        try folder.fixture("tagged.png", to: "旅行/IMG_0002.png")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/IMG_0001.jpg"])
        var library = try library(in: drive)
        try folder.markNotRead("旅行/IMG_0001.jpg")
        try folder.markNotRead("旅行/IMG_0002.png")

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0002.png") == carriedByTaggedFiles)
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        // On a real drive, reading the file's bytes is what downloads it.
        if TestFolder.showsReads() {
            #expect(folder.wasRead("旅行/IMG_0002.png"))
            #expect(!folder.wasRead("旅行/IMG_0001.jpg"))
        }

        drive.setNotDownloaded([])
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == carriedByTaggedFiles)
    }

    @Test func RECORDS_32_2_readsAnXMPFileThatIsDownloadedBesideAPhotoThatIsNot() throws {
        try folder.photo("旅行/IMG_0002.CR2", bytes: 2000)
        try folder.write(lightroomXMP(Carried(hierarchical: ["地點|京都"])), to: "旅行/IMG_0002.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/IMG_0002.CR2"])
        var library = try library(in: drive)
        try folder.markNotRead("旅行/IMG_0002.CR2")

        try library.bringUpToDate()

        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/IMG_0002.CR2"))
        }

        let expected = Record(
            filename: "IMG_0002.CR2", size: 2000, values: RecordValues(tags: ["地點|京都"]), changed: nil)
        #expect(try library.record(of: "旅行/IMG_0002.CR2") == expected)
    }

    @Test func RECORDS_32_2_fetchesAnXMPFileThatIsNotDownloaded() throws {
        for name in ["IMG_0001", "IMG_0002", "IMG_0003"] { try folder.fixture("tagged.jpg", to: "旅行/\(name).jpg") }
        for (name, rating) in [("IMG_0001", "2"), ("IMG_0002", "3"), ("IMG_0003", "5")] {
            try folder.write(exiftoolXMP(Carried(rating: rating)), to: "旅行/\(name).xmp")
        }
        let drive = TestCloudDrive(folder)
        var library = try library(in: drive)
        try library.set("旅行/IMG_0003.jpg", at: at("09:00")) { $0.rating = 1 }
        drive.setNotDownloaded(["旅行/IMG_0001.xmp", "旅行/IMG_0002.xmp", "旅行/IMG_0003.xmp"])
        for name in ["IMG_0001", "IMG_0002", "IMG_0003"] { try folder.markNotRead("旅行/\(name).xmp") }

        // The drive cannot fetch one of them.
        try folder.withPermissions(0o000, on: "旅行/IMG_0002.xmp") {
            let report = try library.bringUpToDate()
            #expect(report == UpToDateReport())
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 2))
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(try library.values(of: "旅行/IMG_0003.jpg") == RecordValues(rating: 1))
        if TestFolder.showsReads() { #expect(!folder.wasRead("旅行/IMG_0003.xmp")) }

        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 3))
    }
}
