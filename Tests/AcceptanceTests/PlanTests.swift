import Foundation
import PhotocaseCore
import Testing

/// What a plan can say about an item, and what makes the core refuse a plan.
@Suite struct PlanTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - What a plan says

    @Test func ORGANIZE_1_1_givesAPhotoAFolderAndEveryValue() async throws {
        try folder.setTags(["地點|美國|加州", "活動|旅行"])
        try folder.photo("IMG_0001.jpg", bytes: 1200)

        try await folder.organize([
            [
                "path": "IMG_0001.jpg", "folder": "2026/2026-08 加州海岸旅行", "tags": ["地點|美國|加州", "活動|旅行"],
                "title": "大蘇爾", "description": "一號公路", "rating": 4, "source": "https://example.com/1",
            ]
        ])

        #expect(Set(folder.photoFiles.keys) == ["2026/2026-08 加州海岸旅行/IMG_0001.jpg"])
        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200,
            values: RecordValues(
                tags: ["地點|美國|加州", "活動|旅行"], title: "大蘇爾", description: "一號公路", rating: 4,
                source: "https://example.com/1"),
            changed: at("10:00"))
        #expect(try folder.allRecords() == ["2026/2026-08 加州海岸旅行/IMG_0001.jpg": expected])
    }

    /// `旅行/IMG_0001.jpg` with a record in which every value is set.
    func addPhotoWithEveryValue() throws {
        try folder.setTags(["地點|京都"])
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(
            in: "旅行",
            [
                written(
                    "IMG_0001.jpg", size: 1200, changed: at("08:00"),
                    [
                        "tags": ["地點|京都"], "title": "清水寺", "description": "清晨", "rating": 4,
                        "source": "https://example.com/1",
                    ])
            ])
    }

    @Test func ORGANIZE_1_1_leavesWhatThePlanDoesNotName() async throws {
        try addPhotoWithEveryValue()

        try await folder.organize([["path": "旅行/IMG_0001.jpg", "rating": 5]])

        let values = RecordValues(
            tags: ["地點|京都"], title: "清水寺", description: "清晨", rating: 5, source: "https://example.com/1")
        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
        #expect(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.jpg"])
    }

    @Test func ORGANIZE_1_1_clearsWhatThePlanGivesAsEmpty() async throws {
        try addPhotoWithEveryValue()

        try await folder.organize([
            [
                "path": "旅行/IMG_0001.jpg", "tags": [String](), "title": "", "description": "", "rating": 0,
                "source": "",
            ]
        ])

        #expect(try folder.library().values(of: "旅行/IMG_0001.jpg") == RecordValues())
    }

    @Test func ORGANIZE_1_1_takesTheTagsAsTheWholeSet() async throws {
        try folder.setTags(["地點|京都", "人物|家人", "活動|旅行"])
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.library().set("IMG_0001.jpg", at: at("08:00")) { $0.tags = ["地點|京都", "人物|家人"] }

        try await folder.organize([["path": "IMG_0001.jpg", "tags": ["活動|旅行", "地點|京都"]]])

        #expect(try folder.library().values(of: "IMG_0001.jpg")?.tags == ["活動|旅行", "地點|京都"])
    }

    @Test func ORGANIZE_1_1_writesATagAsTheTagListDoes() async throws {
        try folder.setTags(["類型|Cosplay"])
        try folder.photo("IMG_0001.jpg", bytes: 1200)

        try await folder.organize([["path": "IMG_0001.jpg", "tags": ["类型|ｃｏｓｐｌａｙ"]]])

        #expect(try folder.library().values(of: "IMG_0001.jpg")?.tags == ["類型|Cosplay"])
    }

    @Test func ORGANIZE_1_1_keepsATagOfThePhotoThatTheTagListDoesNotHave() async throws {
        try folder.setTags(["地點|京都"])
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.library().set("IMG_0001.jpg", at: at("08:00")) { $0.tags = ["海邊"] }

        try await folder.organize([["path": "IMG_0001.jpg", "tags": ["海邊", "地點|京都"]]])

        #expect(try folder.library().values(of: "IMG_0001.jpg")?.tags == ["海邊", "地點|京都"])
    }

    @Test func ORGANIZE_1_1_writesNothingWhereThePlanChangesNothing() async throws {
        try addPhotoWithEveryValue()
        try await folder.refresh()
        let (files, numbers) = (folder.allFiles, folder.fileNumbers)

        let same = try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "旅行", "rating": 4]])
        let empty = try await folder.organize([])

        #expect(same == OrganizingReport() && empty == OrganizingReport())
        #expect(folder.allFiles == files)
        #expect(folder.fileNumbers == numbers)
        #expect(!folder.hasLogs)

        // The same plan with another rating does change the record.
        let other = try await folder.organize([["path": "旅行/IMG_0001.jpg", "folder": "旅行", "rating": 5]])
        #expect(other.run?.records.count == 1)
    }

    // MARK: - Restricted tags

    @Test(arguments: [["活動|旅行"], []])
    func ORGANIZE_33_1_keepsARestrictedTagThatThePlanDoesNotName(tags: [String]) async throws {
        try folder.setTags(["活動|旅行", "地點|京都", "分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.jpg", bytes: 1200)
        try folder.library().set("a.jpg", at: at("09:00")) { $0.tags = ["地點|京都", "分级|限制级|血腥"] }
        let kept = tags.map { TagPath($0) } + ["分级|限制级|血腥"]

        let preview = try await folder.dryRun([["path": "a.jpg", "tags": tags]], restricted: .everything)
        try await folder.organize([["path": "a.jpg", "tags": tags]], restricted: .everything)

        #expect(preview.items.map(\.after?.tags) == [kept])
        #expect(try folder.library().values(of: "a.jpg")?.tags == kept)
    }

    @Test func ORGANIZE_33_1_takesARestrictedTagOffWithTheRunThatGaveIt() async throws {
        try folder.setTags(["分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.jpg", bytes: 1200)
        let run = try #require(try await folder.organize([["path": "a.jpg", "tags": ["分級|限制級"]]]).run)
        #expect(try folder.library().values(of: "a.jpg")?.tags == ["分級|限制級"])

        try folder.undo(run.id)

        #expect(try folder.allValues() == [:])
    }

    // MARK: - Mistakes

    /// A plan with one mistake, and what the core has to say about it.
    struct Mistake: Sendable, CustomTestStringConvertible {
        var plan: String
        var item: Int?
        var path: String?
        var field: String?
        /// What the explanation has to name.
        var names: [String]

        var testDescription: String { plan }

        /// A mistake in the plan itself.
        init(plan: String, item: Int? = nil, field: String? = nil) {
            self.plan = plan
            self.item = item
            self.field = field
            names = []
        }

        /// A mistake in a field of the only item. `fields` is what the item has beside its `path`.
        init(_ field: String, path: String? = "IMG_0001.HEIC", _ fields: String = "", names: [String] = []) {
            let stated = [path.map { #""path": "\#($0)""# }, fields.isEmpty ? nil : fields].compactMap(\.self)
            plan = #"{"items": [{\#(stated.joined(separator: ", "))}]}"#
            item = 0
            self.path = path
            self.field = field
            self.names = names
        }
    }

    /// The library that every plan with a mistake is given to.
    func addPhotos() throws {
        try folder.setTags(["地點|京都"])
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.photo("IMG_0001.MOV", bytes: 900)
        try folder.photo("封面.png", bytes: 700)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.photo(".隱藏/IMG_0004.jpg", bytes: 400)
        try folder.photo("壞/IMG_0003.jpg", bytes: 300)
        try folder.write("not json", to: "壞/_photocase.json")
        try folder.photo("相片圖庫.photoslibrary/1.jpg", bytes: 200)
        try folder.write("{\\rtf1}", to: "手稿.rtfd/TXT.rtf")
        try FileManager.default.createSymbolicLink(
            at: folder.url.appendingPathComponent("捷徑"), withDestinationURL: folder.url.appendingPathComponent("旅行"))
    }

    /// Runs a plan that the core has to refuse, and returns its mistakes. Expects that nothing changed.
    func mistakes(in plan: String, sourceLocation: SourceLocation = #_sourceLocation) async throws -> [PlanMistake] {
        let (contents, files, numbers) = (folder.contents, folder.allFiles, folder.fileNumbers)
        let error = await #expect(throws: PlanError.self, sourceLocation: sourceLocation) {
            try await folder.organize(by: Data(plan.utf8))
        }
        #expect(folder.contents == contents, sourceLocation: sourceLocation)
        #expect(folder.allFiles == files, sourceLocation: sourceLocation)
        #expect(folder.fileNumbers == numbers, sourceLocation: sourceLocation)
        return error?.mistakes ?? []
    }

    @Test(arguments: [
        Mistake(plan: #"{"items": ["#),
        Mistake(plan: "[]"),
        Mistake(plan: "{}", field: "items"),
        Mistake(plan: #"{"items": {}}"#, field: "items"),
        Mistake(plan: #"{"items": ["IMG_0001.HEIC"]}"#, item: 0),
        Mistake(plan: #"{"items": [], "note": 1}"#, field: "note"),
        Mistake("path", path: nil, #""title": "清水寺""#),
        Mistake("tag", #""tag": "地點|京都""#),
        Mistake("title", #""title": null"#),
        Mistake("tags", #""tags": null"#),
        Mistake("tags", #""tags": "地點|京都""#),
        Mistake("rating", #""rating": 2.5"#),
        Mistake("rating", #""rating": "5""#),
        Mistake("rating", #""rating": true"#),
        Mistake("folder", #""folder": null"#),
        Mistake("folder", #""folder": 5"#),
        Mistake("path", path: "IMG_0009.jpg", names: ["IMG_0009.jpg"]),
        Mistake("path", path: "img_0001.heic", names: ["img_0001.heic"]),
        Mistake("path", path: "旅行", names: ["旅行"]),
        Mistake("path", path: "../外面.jpg", names: ["../外面.jpg"]),
        Mistake("path", path: ".隱藏/IMG_0004.jpg", names: [".隱藏/IMG_0004.jpg"]),
        Mistake("path", path: "壞/IMG_0003.jpg", names: ["壞"]),
        Mistake("path", path: "相片圖庫.photoslibrary/1.jpg", names: ["相片圖庫.photoslibrary/1.jpg"]),
        Mistake("path", path: "IMG_0001.MOV", names: ["IMG_0001.MOV", "IMG_0001.HEIC"]),
        Mistake("date", #""keywords": "海邊", "date": "2026-02-30""#, names: ["2026-02-30"]),
        Mistake("date", #""keywords": "海邊", "date": "2026/08/14""#, names: ["2026/08/14"]),
        Mistake("date", #""date": "昨天""#, names: ["昨天"]),
        Mistake("tags", #""tags": ["地點|京都", "地點|大阪"]"#, names: ["地點|大阪"]),
        Mistake("tags", #""tags": ["地點"]"#, names: ["地點"]),
        Mistake("tags", #""tags": ["地點||京都"]"#, names: ["地點||京都"]),
        Mistake("tags", #""tags": [""]"#),
        Mistake("rating", #""rating": -1"#, names: ["-1"]),
        Mistake("rating", #""rating": 6"#, names: ["6"]),
    ])
    func ORGANIZE_2_1_refusesAPlanWithAMistake(mistake: Mistake) async throws {
        try addPhotos()

        let mistakes = try await mistakes(in: mistake.plan)

        #expect(mistakes.count == 1)
        let named = try #require(mistakes.first)
        #expect(named.item == mistake.item)
        #expect(named.path == mistake.path)
        #expect(named.field == mistake.field)
        #expect(mistake.names.allSatisfy { named.explanation.contains($0) }, "\(named.explanation)")
    }

    @Test(arguments: [
        "_photocase", "旅行/_PHOTOCASE", ".隱藏", "旅行/.快取", "..", "../外面", "/tmp", "旅行//京都", "旅行/", "捷徑",
        "捷徑/京都", "封面.png", "壞", "相片圖庫.photoslibrary", "旅行/新的.photoslibrary", "手稿.rtfd/圖", "新的.rtfd",
    ])
    func ORGANIZE_2_1_refusesAFolderThatCannotHoldPhotos(name: String) async throws {
        try addPhotos()

        let mistakes = try await mistakes(in: jsonText(["items": [["path": "IMG_0001.HEIC", "folder": name]]]))

        #expect(mistakes.map(\.item) == [0])
        #expect(mistakes.map(\.path) == ["IMG_0001.HEIC"])
        #expect(mistakes.map(\.field) == ["folder"])
        #expect(mistakes.first?.explanation.contains(name) == true)
        // Nor does a photo that is there already make such a folder a good one.
        #expect(!folder.contents.contains { $0.hasPrefix("旅行/京都") })
    }

    /// A name with a dot is not yet that of a package.
    @Test func ORGANIZE_2_1_takesAFolderWithADotInItsName() async throws {
        try addPhotos()

        try await folder.organize([["path": "IMG_0001.HEIC", "folder": "2026.08 旅行"]])

        #expect(folder.contents.isSuperset(of: ["2026.08 旅行/IMG_0001.HEIC", "2026.08 旅行/IMG_0001.MOV"]))
    }

    @Test func ORGANIZE_2_1_namesEveryMistake() async throws {
        try addPhotos()

        let mistakes = try await mistakes(
            in: jsonText([
                "items": [
                    ["path": "IMG_0001.HEIC", "rating": 7, "folder": "_photocase"], ["path": "IMG_0009.jpg"],
                    ["path": "封面.png", "tags": ["地點|大阪"]], ["path": "旅行/IMG_0002.jpg", "rating": 5],
                ]
            ]))

        #expect(mistakes.count == 4)
        #expect(mistakes.map(\.item) == [0, 0, 1, 2])
        #expect(Set(mistakes.prefix(2).map(\.field)) == ["rating", "folder"])
        #expect(mistakes.dropFirst(2).map(\.field) == ["path", "tags"])
        #expect(try folder.library().record(of: "旅行/IMG_0002.jpg") == nil)
        #expect(!folder.hasLogs)
    }

    /// The iPhone renamed the tag. Its log and its tag list have arrived, and its tag file has not.
    @Test func ORGANIZE_2_1_refusesTheOldNameOfATag() async throws {
        let folder = try TestFolder()
        try folder.setTags(["人物|家人"])
        try folder.photo("a.jpg", bytes: 1200)
        try folder.library().set("a.jpg", at: at("08:00")) { $0.tags = ["人物|家人"] }
        let tagFile = try #require(folder.text("_photocase.json"))
        var phone = try folder.library(as: iPhone)
        try phone.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }
        try folder.write(tagFile, to: "_photocase.json")
        let old = [["path": "a.jpg", "tags": ["人物|家人"]] as [String: Any]]

        let error = await #expect(throws: PlanError.self) { try await folder.organize(old) }
        let preview = try await folder.dryRun(old)

        #expect(error?.mistakes.map(\.field) == ["tags"])
        #expect(preview.items.map(\.before?.tags) == [["人物|親人"]])
        #expect(preview.items.map(\.newTags) == [["人物|家人"]])
    }

    @Test func ORGANIZE_2_1_refusesAPhotoThatIsNamedTwice() async throws {
        try addPhotos()

        let mistakes = try await mistakes(
            in: jsonText(["items": [["path": "封面.png", "rating": 4], ["path": "封面.png", "title": "封面"]]]))

        #expect(mistakes.map(\.item) == [1])
        #expect(mistakes.map(\.path) == ["封面.png"])
        #expect(mistakes.map(\.field) == ["path"])
    }

    @Test func ORGANIZE_2_1_refusesValuesForAPhotoThatNobodyHasRead() async throws {
        try folder.fixture("tagged.jpg", to: "IMG_0005.jpg")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["IMG_0005.jpg", "旅行/IMG_0005.jpg"])

        let error = await #expect(throws: PlanError.self) {
            try await folder.organize([["path": "IMG_0005.jpg", "folder": "旅行", "rating": 5]], in: drive)
        }
        #expect(error?.mistakes.map(\.item) == [0])
        #expect(error?.mistakes.map(\.field) == ["path"])
        #expect(error?.mistakes.first?.explanation.contains("IMG_0005.jpg") == true)
        #expect(Set(folder.photoFiles.keys) == ["IMG_0005.jpg"])

        // Only moved, it takes its first record from its file as soon as that is here.
        try await folder.organize([["path": "IMG_0005.jpg", "folder": "旅行"]], in: drive)
        #expect(try folder.allValues() == [:])
        drive.setNotDownloaded([])
        try folder.bringUpToDate(in: drive)
        #expect(try folder.allValues() == ["旅行/IMG_0005.jpg": carriedByTaggedFiles])
    }

    @Test func ORGANIZE_2_1_refusesValuesForAPhotoWhoseXMPFileNobodyHasRead() async throws {
        try folder.photo("IMG_0005.jpg", bytes: 1200)
        try folder.write(exiftoolXMP(Carried(rating: "2")), to: "IMG_0005.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["IMG_0005.xmp"])
        try folder.setReadable("IMG_0005.xmp", false)
        let item: [String: Any] = ["path": "IMG_0005.jpg", "title": "海邊"]

        let error = await #expect(throws: PlanError.self) { try await folder.organize([item], in: drive) }
        #expect(error?.mistakes.map(\.field) == ["path"])
        #expect(try folder.allValues() == [:])

        drive.setNotDownloaded([])
        try folder.setReadable("IMG_0005.xmp", true)
        try await folder.organize([item], in: drive)
        #expect(try folder.allValues() == ["IMG_0005.jpg": RecordValues(title: "海邊", rating: 2)])
    }

    @Test func ORGANIZE_2_1_givesValuesToAPhotoThatIsKnownToCarryNothing() async throws {
        try folder.fixture("plain.jpg", to: "IMG_0005.jpg")
        try await folder.refresh()
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["IMG_0005.jpg"])

        let report = try await folder.organize([["path": "IMG_0005.jpg", "rating": 5]], in: drive)

        #expect(report.run != nil && report.left == [])
        #expect(try folder.allValues() == ["IMG_0005.jpg": RecordValues(rating: 5)])
        #expect(drive.downloads == [])
    }

    /// Expects that neither a dry run nor a run takes a plan with this one item, and returns the fields that they name with what
    /// is said of each.
    func refused(
        _ item: [String: Any], restricted: RestrictedPhotos = .placesOnly,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> [String: String] {
        let dry = await #expect(throws: PlanError.self, sourceLocation: sourceLocation) {
            try await folder.dryRun([item], restricted: restricted)
        }
        let run = await #expect(throws: PlanError.self, sourceLocation: sourceLocation) {
            try await folder.organize([item], restricted: restricted)
        }
        #expect(dry?.mistakes == run?.mistakes, sourceLocation: sourceLocation)
        #expect(run?.mistakes.allSatisfy { $0.item == 0 } == true, sourceLocation: sourceLocation)
        return Dictionary((run?.mistakes ?? []).map { ($0.field ?? "", $0.explanation) }) { "\($0) \($1)" }
    }

    /// Only the tag file says that the photo and the raw have the tag, and it is gone. `isPrivate` is whether the tag is restricted.
    @Test(arguments: [true, false])
    func ORGANIZE_2_1_givesNoValueToAPhotoWhoseRecordIsLost(isPrivate: Bool) async throws {
        if isPrivate { try folder.setRules { $0.restrictedTags = ["分級|限制級"] } }
        try folder.image("旅行/b.jpg")
        let sizes = try [
            "a.png": folder.image("旅行/a.png", .blue), "b.CR2": folder.fixture("plain.jpg", to: "旅行/b.CR2"),
        ]
        try folder.writeTagFile(
            in: "旅行", sizes.map { written($0, size: $1, changed: at("08:00"), ["tags": ["分級|限制級"]]) })
        try await folder.refresh()
        try folder.remove("旅行/_photocase.json")

        for path in ["旅行/a.png", "旅行/b.jpg"] {
            let item: [String: Any] = ["path": path, "rating": 5]
            let mistakes = try await refused(item)
            #expect(Set(mistakes.keys) == (isPrivate ? ["path", "rating"] : ["path"]))
            #expect(try await refused(item, restricted: .everything).keys.sorted() == ["path"])
            #expect(mistakes["path"].map { $0.contains(path) && isChinese($0) } == true)
        }
        try await folder.organize(["a.png", "b.jpg"].map { ["path": "旅行/" + $0, "folder": "京都"] })
        for _ in 1...2 {
            let list = try await folder.refresh().list
            #expect(list["京都/a.png"]?.record == .unreadable && list["京都/b.jpg"]?.record == .unreadable)
        }

        try folder.library().set("京都/a.png", at: at("11:00")) { $0.rating = 3 }
        try await folder.organize([["path": "京都/a.png", "rating": 5]], at: at("12:00"))
        #expect(try folder.library().values(of: "京都/a.png") == RecordValues(rating: 5))
    }

    /// Once one of the two was moved or had a value, the record would go to the other, whichever it is of.
    @Test(arguments: [true, false])
    func ORGANIZE_2_1_takesNoPhotoThatARecordCouldBeWaitingFor(isPrivate: Bool) async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        let tag: TagPath = isPrivate ? "分級|限制級" : "地點|京都"
        let size = try folder.image("旅行/a.png", modified: at("07:00"))
        try folder.copy("旅行/a.png", to: "旅行/b.png")
        let values: [String: Any] = ["tags": [tag.text], "modified": stamp(at("07:00"))]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.png", size: size, changed: at("08:00"), values)])

        let items: [[String: Any]] = [["folder": "京都"], ["rating": 5]]
        for item in items.map({ $0.merging(["path": "旅行/a.png"]) { $1 } }) {
            for restricted in [RestrictedPhotos.placesOnly, .everything] {
                let mistakes = try await refused(item, restricted: restricted)
                #expect(mistakes["path"].map { $0.contains("旅行/IMG_0001.png") && isChinese($0) } == true)
                let needsAYes = isPrivate && restricted == .placesOnly && item["rating"] != nil
                #expect(Set(mistakes.keys) == (needsAYes ? ["path", "rating"] : ["path"]))
            }
        }
        let waiting = try folder.bringUpToDate().notMoved
        #expect(waiting.map(\.record) == ["旅行/IMG_0001.png"])
        #expect(waiting.map { Set($0.couldTake) } == [["旅行/a.png", "旅行/b.png"]])

        try folder.move("旅行/b.png", to: "旅行/IMG_0001.png")
        let both: [String: Any] = ["path": "旅行/a.png", "folder": "京都", "rating": 5]
        if isPrivate { #expect(try await Set(refused(both).keys) == ["rating"]) }
        try await folder.organize([both], restricted: isPrivate ? .everything : .placesOnly)
        #expect(
            try folder.allValues() == [
                "旅行/IMG_0001.png": RecordValues(tags: [tag]), "京都/a.png": RecordValues(rating: 5),
            ])
    }

    /// A record that the run wrote there would stand in the way of the tag file that is still to come.
    @Test(arguments: ["旅行", "旅行/京都"], ["listed again", "left with a hidden file", "removed"])
    func ORGANIZE_2_1_refusesAFolderThatADriveListsAsEmpty(target: String, then: String) async throws {
        let away = try TestFolder()
        try folder.image("匯入/a.png")
        for photo in ["旅行/b.png", "旅行/京都/c.png"] as [PhotoPath] {
            let size = try folder.image(photo.path, .blue)
            let record = written(photo.filename, size: size, changed: at("08:00"), ["tags": ["地點|京都"]])
            try folder.writeTagFile(in: photo.folder, [record])
        }
        try await folder.refresh()
        let files = ["旅行/b.png", "旅行/_photocase.json", "旅行/京都"]
        for file in files { try folder.move(file, away: away) }
        let item: [String: Any] = ["path": "匯入/a.png", "folder": target, "rating": 5]

        let mistakes = try await refused(item)
        #expect(mistakes.keys.sorted() == ["folder"])
        #expect(mistakes["folder"].map { $0.contains("旅行") && isChinese($0) } == true)
        // A refresh does not tell the two apart either.
        try await folder.refresh()
        #expect(try await refused(item).keys.sorted() == ["folder"])
        #expect(folder.contents.filter { $0.hasPrefix("旅行") } == ["旅行/"])

        switch then {
        case "listed again": for file in files { try away.move(file, away: folder) }
        case "removed": try folder.remove("旅行")
        default: try folder.write("1", to: "旅行/.DS_Store")
        }
        try await folder.organize([item])
        var values = [target + "/a.png": RecordValues(rating: 5)]
        if then == "listed again" {
            for path in ["旅行/b.png", "旅行/京都/c.png"] { values[path] = RecordValues(tags: ["地點|京都"]) }
        }
        #expect(try folder.allValues() == values)
    }

    @Test func ORGANIZE_2_1_givesARestrictedPhotoNoValueUnlessAsked() async throws {
        try folder.nameBy("{keywords}")
        try folder.setTags(["活動|旅行", "分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        let had = RecordValues(tags: ["分級|限制級|血腥"], rating: 4)
        try folder.library().set("a.jpg", at: at("09:00")) { $0 = had }
        let values: [String: Any] = [
            "tags": ["活動|旅行"], "title": "夜景", "description": "", "rating": 4, "source": "https://example.com/1",
        ]
        let item = values.merging(["path": "a.jpg", "folder": "旅行"]) { $1 }

        let dry = await #expect(throws: PlanError.self) { try await folder.dryRun([item]) }
        let mistakes = try await mistakes(in: jsonText(["items": [item]]))

        #expect(dry?.mistakes == mistakes)
        #expect(mistakes.map(\.field).compactMap(\.self).sorted() == values.keys.sorted())
        for mistake in mistakes {
            #expect(mistake.item == 0 && mistake.path == "a.jpg")
            #expect(mistake.explanation.contains("--restricted") && isChinese(mistake.explanation))
            #expect(!mistake.explanation.contains("血腥"))
        }
        // Nor does it say of a tag that the tag list does not have whether the photo has it.
        var said: [[String]] = []
        for tag in ["血腥", "裸露"] {
            let plan = jsonText(["items": [["path": "a.jpg", "tags": ["分級|限制級|" + tag]]]])
            said.append(
                try await self.mistakes(in: plan).map { $0.explanation.replacingOccurrences(of: tag, with: "") })
        }
        #expect(said[0].count == 1 && said[0] == said[1])

        try await folder.organize([["path": "a.jpg", "folder": "旅行", "keywords": "夜景"]])
        #expect(try folder.allValues() == ["旅行/夜景.jpg": had])
        let again = values.merging(["path": "旅行/夜景.jpg"]) { $1 }
        try await folder.organize([again], at: at("11:00"), restricted: .everything)
        let given = RecordValues(
            tags: ["活動|旅行", "分級|限制級|血腥"], title: "夜景", rating: 4, source: "https://example.com/1")
        #expect(try folder.allValues() == ["旅行/夜景.jpg": given])
        // A photo that the plan itself makes private is not restricted yet.
        try await folder.organize([["path": "b.jpg", "tags": ["分級|限制級"]]], at: at("12:00"))
        #expect(try folder.library().values(of: "b.jpg")?.tags == ["分級|限制級"])
    }

    @Test func ORGANIZE_2_1_movesNothingWhereARenameCouldReplaceAFile() async throws {
        let volume = try TestVolume("ExFAT")
        let folder = try TestFolder(in: volume.url)
        try folder.photo("a.jpg", bytes: 1200)
        let move: [[String: Any]] = [["path": "a.jpg", "folder": "旅行"]]

        let dry = await #expect(throws: PlanError.self) { try await folder.dryRun(move) }
        let run = await #expect(throws: PlanError.self) { try await folder.organize(move) }

        #expect(dry?.mistakes.map(\.item) == [nil] && run?.mistakes == dry?.mistakes)
        let explanation = dry?.mistakes.first?.explanation ?? ""
        #expect(explanation.contains("APFS") && explanation.contains("Mac OS") && isChinese(explanation))
        #expect(folder.contents.contains("a.jpg") && !folder.contents.contains("旅行/"))
        #expect(!folder.hasLogs)
        // What moves nothing is done there too.
        #expect(try await folder.organize([["path": "a.jpg", "rating": 5]]).left == [])
        #expect(try folder.allValues() == ["a.jpg": RecordValues(rating: 5)])
    }

    @Test func ORGANIZE_2_1_asksForADateThatItDoesNotKnow() async throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.image("IMG_0005.jpg", stating: Stated(original: "2026:08:20 12:00:00"))
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["IMG_0005.jpg", "2026-08-14 海邊 IMG_0005.jpg"])
        try folder.markNotRead("IMG_0005.jpg")

        let error = await #expect(throws: PlanError.self) {
            try await folder.organize([["path": "IMG_0005.jpg", "keywords": "海邊"]], in: drive)
        }
        #expect(error?.mistakes.map(\.item) == [0])
        #expect(error?.mistakes.map(\.field) == ["keywords"])
        #expect(Set(folder.photoFiles.keys) == ["IMG_0005.jpg"])

        try folder.markNotRead("IMG_0005.jpg")
        try await folder.organize([["path": "IMG_0005.jpg", "keywords": "海邊", "date": "2026-08-14"]], in: drive)
        #expect(folder.contents.contains("2026-08-14 海邊 IMG_0005.jpg"))
        #expect(!folder.contents.contains("IMG_0005.jpg"))
        #expect(drive.downloads == [])
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("2026-08-14 海邊 IMG_0005.jpg"))
        }
    }
}
