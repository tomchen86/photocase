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
        // A value would keep it from what it carries.
        await #expect(throws: PlanError.self) {
            try await folder.organize([["path": photo.path, "rating": 5]], in: drive)
        }

        drive.setNotDownloaded([])
        try folder.bringUpToDate(in: drive)
        #expect(try folder.library().values(of: photo) == carriedByTaggedFiles)
        #expect(folder.originalFilename(photo) == "IMG_0003.jpg")
    }

    /// The record that the run makes for the name says nothing of what the `.xmp` file holds.
    @Test func RECORDS_40_1_doesNotKnowTheRecordWhereTheDriveCannotFetchTheXMPFile() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.nameBy("{keywords}")
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.image("a.png")
        try folder.write(lightroomXMP(Carried(hierarchical: [restricted.text])), to: "a.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.xmp", "海邊.xmp"])
        try folder.setReadable("a.xmp", false)

        try await folder.organize([["path": "a.png", "keywords": "海邊"]], in: drive)

        #expect(folder.originalFilename("海邊.png") == "a.png")
        let list = try await folder.refresh(in: drive).list
        #expect(list["海邊.png"]?.record == .unreadable)
        #expect(!list.items.contains(where: PhotoFilter(hiddenTags: [restricted]).matches))
        let error = await #expect(throws: PlanError.self) {
            try await folder.organize([["path": "海邊.png", "rating": 5]], in: drive, restricted: .everything)
        }
        #expect(error?.mistakes.map(\.field) == ["path"])

        drive.setNotDownloaded([])
        try folder.setReadable("海邊.xmp", true)
        #expect(
            try await folder.refresh(in: drive).list["海邊.png"]?.record == .values(RecordValues(tags: [restricted])))
        #expect(folder.originalFilename("海邊.png") == "a.png")
    }

    /// What the core takes out of a tag file itself is not a lost record, which would hide the photo for good.
    @Test(arguments: [true, false])
    func RECORDS_40_1_losesNoRecordOfAPhotoThatOnlyGotAName(isUndone: Bool) async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.nameBy("{keywords}")
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.image("a.png", .red)
        try folder.image("b.png", .blue)
        let run = try #require(
            try await folder.organize([["path": "a.png", "keywords": "海邊"], ["path": "b.png", "keywords": "夜景"]]).run)
        #expect(try await folder.refresh().list.items.map(\.record) == [.none, .none])

        if isUndone {
            try folder.undo(run.id, at: at("12:00"))
        } else {
            try folder.remove("_photocase.json")
        }

        for _ in 1...2 {
            let items = try await folder.refresh().list.items
            #expect(Set(items.map(\.photo.path)) == (isUndone ? ["a.png", "b.png"] : ["海邊.png", "夜景.png"]))
            #expect(items.map(\.record) == [.none, .none])
            #expect(items.count(where: PhotoFilter(hiddenTags: [restricted]).matches) == 2)
        }
    }

    /// A record that another program wrote, or a first record, states no time either, and is all that says that the photo
    /// is private.
    @Test(arguments: [true, false])
    func RECORDS_40_1_takesTheRecordThatComesLater(isAnotherVersion: Bool) async throws {
        let restricted: TagPath = "分級|限制級"
        let drive = TestCloudDrive(folder)
        try folder.nameBy("{keywords}")
        try folder.setRules { $0.restrictedTags = [restricted] }
        let size = try folder.image("匯入/a.png")
        try await folder.organize([["path": "匯入/a.png", "folder": "旅行", "keywords": "海邊"]])
        try #require(folder.originalFilename("旅行/海邊.png") == "a.png")
        let name = isAnotherVersion ? "海邊.png" : "a.png"
        let record = written(name, size: size, ["tags": [restricted.text]])
        if isAnotherVersion {
            drive.keep(jsonText(["records": [record]]), asVersion: "v1", of: "旅行/_photocase.json")
        } else {
            try folder.writeTagFile(in: "匯入", [record])
        }

        let items = try await folder.refresh(in: drive).list.items

        #expect(items.map(\.photo.path) == ["旅行/海邊.png"])
        #expect(items.map(\.record) == [.values(RecordValues(tags: [restricted]))])
        #expect(folder.originalFilename("旅行/海邊.png") == "a.png")
    }

    /// Which of the two gets the name from before is nothing that a person has to settle first.
    @Test func RECORDS_40_1_keepsNoPlanFromAPhotoWhoseCopyCouldHaveItsName() async throws {
        try folder.nameBy("{keywords}")
        try folder.image("a.png")
        try await folder.organize([["path": "a.png", "keywords": "海邊"]])
        try #require(folder.originalFilename("海邊.png") == "a.png")
        try folder.copy("海邊.png", to: "b.png")
        try folder.move("海邊.png", to: "c.png")

        try await folder.organize([["path": "b.png", "rating": 5]], at: at("11:00"))

        #expect(Set(folder.photoFiles.keys) == ["b.png", "c.png"])
        #expect(try folder.allValues()["b.png"] == RecordValues(rating: 5))
        #expect(try folder.allValues()["c.png"] ?? RecordValues() == RecordValues())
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

    // MARK: - A name that a change states

    static let names: [PhotoPath: String] = [
        "旅行/海邊.jpg": "IMG_0001.jpg", "旅行/夕陽.jpg": "IMG_0002.jpg", "旅行/IMG_0003.jpg": "IMG_0003.HEIC",
    ]

    /// Gives three photos the names that they had in an older library, and one of them a title. The second carries values
    /// of its own.
    func giveNames() throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200)
        try folder.fixture("tagged.jpg", to: "旅行/夕陽.jpg")
        try folder.photo("旅行/IMG_0003.jpg", bytes: 700)
        try folder.library().change(Array(Self.names.keys), at: at("09:00"), originalFilenames: Self.names) {
            if $0 == "旅行/海邊.jpg" { $1.title = "海邊" }
        }
    }

    /// Expects the records that these photos have before what they carry was read.
    func expectNames(
        changed: String = "09:00", _ values: RecordValues = RecordValues(title: "海邊"),
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let records = try folder.allRecords()
        #expect(records["旅行/海邊.jpg"]?.values == values, sourceLocation: sourceLocation)
        #expect(records["旅行/海邊.jpg"]?.changed == at(changed), sourceLocation: sourceLocation)
        #expect(folder.originalFilename("旅行/海邊.jpg") == "IMG_0001.jpg", sourceLocation: sourceLocation)
        #expect(folder.originalFilename("旅行/夕陽.jpg") == "IMG_0002.jpg", sourceLocation: sourceLocation)
        // It has this name but for what comes after the dot.
        #expect(records["旅行/IMG_0003.jpg"] == nil, sourceLocation: sourceLocation)
    }

    @Test func RECORDS_54_1_statesTheNamesThatAChangeGives() throws {
        try giveNames()

        try expectNames()
        let second = try folder.library().record(of: "旅行/夕陽.jpg")
        #expect(second?.values == RecordValues())
        #expect(second?.changed == at("09:00"))
        #expect(folder.writtenRecord("旅行/夕陽.jpg")?["noRecord"] as? Bool == true)
        #expect(folder.writtenRecord("旅行/海邊.jpg")?["noRecord"] == nil)
        let entries = entries(try folder.logLines(macBook).last)
        #expect(Set(entries.compactMap { $0["filename"] as? String }) == ["海邊.jpg", "夕陽.jpg"])
        let stated = entries.compactMap { ($0["after"] as? [String: Any])?["originalFilename"] as? String }
        #expect(stated.sorted() == ["IMG_0001.jpg", "IMG_0002.jpg"])
        for entry in entries {
            let after = entry["after"] as? [String: Any]
            #expect((after?["noRecord"] as? Bool ?? false) == (entry["filename"] as? String == "夕陽.jpg"))
        }

        for _ in 1...2 {
            try folder.bringUpToDate()
            try expectNames()
            #expect(try folder.library().values(of: "旅行/夕陽.jpg") == carriedByTaggedFiles)
        }

        // Whoever undoes the change takes back the title, and not where the photos came from.
        try folder.undo(try #require(try folder.logLines(macBook).last?["id"] as? String), at: at("10:00"))
        for _ in 1...2 {
            try expectNames(changed: "10:00", RecordValues())
            try folder.remove("旅行/_photocase.json")
            try folder.bringUpToDate()
        }
    }

    /// What the tag file has of the photo when only the log has come.
    enum TagFile: CaseIterable { case none, sameTime, later }

    @Test(arguments: TagFile.allCases)
    func RECORDS_54_1_givesTheNamesWhereOnlyTheLogHasCome(tagFile: TagFile) throws {
        try giveNames()
        try folder.remove("旅行/_photocase.json")
        if tagFile != .none {
            let time = tagFile == .later ? "10:00" : "09:00"
            try folder.writeTagFile(
                in: "旅行", [written("海邊.jpg", size: 1200, changed: at(time), ["title": "海邊", "rating": 3])])
        }

        for _ in 1...2 {
            try folder.bringUpToDate(as: iPhone)
            try expectNames(
                changed: tagFile == .later ? "10:00" : "09:00",
                RecordValues(title: "海邊", rating: tagFile == .none ? 0 : 3))
            #expect(try folder.library().values(of: "旅行/夕陽.jpg") == carriedByTaggedFiles)
        }
    }

    @Test func RECORDS_54_1_givesAPhotoThatHasARecordItsName() throws {
        let photo: PhotoPath = "旅行/海邊.jpg"
        try folder.photo(photo.path, bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("海邊.jpg", size: 1200, changed: at("08:00"), ["rating": 4])])
        func expect(changed: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let record = Record(filename: "海邊.jpg", size: 1200, values: RecordValues(rating: 4), changed: at(changed))
            #expect(try folder.library().record(of: photo) == record, sourceLocation: sourceLocation)
            #expect(folder.originalFilename(photo) == "IMG_0001.jpg", sourceLocation: sourceLocation)
        }

        let library = try folder.library()
        let change = try library.change([photo], at: at("09:00"), originalFilenames: [photo: "IMG_0001.jpg"]) { _, _ in
        }
        try expect(changed: "09:00")
        let again = try library.change([photo], at: at("09:30"), originalFilenames: [photo: "IMG_0001.jpg"]) { _, _ in }
        #expect(again == nil)
        try expect(changed: "09:00")

        try folder.undo(try #require(change).id, at: at("10:00"))
        try expect(changed: "09:00")
        try folder.bringUpToDate()
        try expect(changed: "09:00")
    }

    @Test(arguments: ["匯入/IMG_0001.jpg", ""])
    func RECORDS_54_1_refusesATextThatIsNoFilename(name: String) throws {
        try folder.photo("旅行/海邊.jpg", bytes: 1200)
        try folder.photo("旅行/夕陽.jpg", bytes: 800)

        #expect(throws: RecordsError.invalidFilename(name)) {
            try folder.library().change(
                ["旅行/夕陽.jpg", "旅行/海邊.jpg"], at: at("09:00"), originalFilenames: ["旅行/海邊.jpg": name]
            ) { $1.title = "海邊" }
        }

        #expect(folder.tagFiles.isEmpty)
        #expect(!folder.hasLogs)
    }
}
