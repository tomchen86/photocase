import Foundation
import PhotocaseCore
import Testing

/// Which photos have a heart: in the records and the logs, in the photo list, in what a person finds, and in the tool.
@Suite struct HeartsTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder()
    }

    /// What a record, or one side of an entry of a log, states of a heart. Nil where it has no such field.
    func stated(_ object: Any?) -> Bool? { (object as? [String: Any])?["favorite"] as? Bool }

    /// Both sides of each entry of a device's lines.
    func sides(_ device: Device) throws -> [[[Bool?]]] {
        try folder.logLines(device).map { line in
            (line["records"] as? [[String: Any]] ?? []).map { [stated($0["before"]), stated($0["after"])] }
        }
    }

    func hasHeart(_ photo: PhotoPath, as device: Device = macBook) throws -> Bool {
        try folder.library(as: device).values(of: photo)?.isFavorite == true
    }

    /// `a.png` with the rating 4, and two photos without a record.
    func threePhotos() throws {
        for (name, bytes) in [("a", 1200), ("b", 1300), ("c", 1400)] {
            try folder.photo("\(name).png", bytes: bytes, modified: at("07:00"))
        }
        try folder.writeTagFile([written("a.png", size: 1200, changed: at("08:00"), ["rating": 4])])
    }

    // MARK: - The record and the log

    @Test func RECORDS_65_1_statesAHeartInTheRecordAndInTheLog() throws {
        try threePhotos()
        let library = try folder.library()

        try library.change(["a.png", "b.png"], at: at("09:00")) { $1.isFavorite = true }
        try library.set("c.png", at: at("09:10")) { $0.rating = 3 }
        try library.set("b.png", at: at("09:20")) { $0.isFavorite = false }

        let record = folder.writtenRecord("a.png")
        #expect(number(record, "rating") == 4 && stated(record) == true)
        #expect(stated(folder.writtenRecord("b.png")) == false)
        #expect(folder.writtenRecord("c.png") != nil && folder.writtenRecord("c.png")?["favorite"] == nil)
        #expect(try sides(macBook) == [[[nil, true], [nil, true]], [[nil, nil]], [[true, false]]])
        for photo: PhotoPath in ["a.png", "b.png", "c.png"] {
            #expect(try hasHeart(photo, as: iPhone) == (photo == "a.png"), "\(photo)")
        }
    }

    @Test func RECORDS_65_1_undoesWhatAChangeDidWithAHeart() throws {
        try threePhotos()
        var library = try folder.library()
        let first = try #require(try library.change(["a.png", "b.png"], at: at("09:00")) { $1.isFavorite = true })
        try library.set("b.png", at: at("09:10")) { $0.isFavorite = false }
        try library.set("b.png", at: at("09:20")) { $0.isFavorite = true }
        try library.set("a.png", at: at("09:30")) { $0.rating = 5 }

        let undone = try library.undo(first.id, at: at("10:00"))

        #expect(undone.left == ["b.png"])
        let record = folder.writtenRecord("a.png")
        #expect(number(record, "rating") == 5 && stated(record) == false)
        #expect(stated(folder.writtenRecord("b.png")) == true)

        #expect(try library.undo(try #require(undone.undo).id, at: at("11:00")).left == [])
        #expect(number(folder.writtenRecord("a.png"), "rating") == 5)
        #expect(try hasHeart("a.png") && hasHeart("b.png"))
    }

    // MARK: - Several devices

    @Test(arguments: [false, true], ["09:55", "10:05"])
    func RECORDS_65_1_keepsWhatTheOtherDeviceDidWithAHeart(hadOne: Bool, time: String) throws {
        try folder.photo(photo.path, bytes: 1200, modified: at("07:00"))
        if hadOne { try folder.library().set(photo, at: at("08:00")) { $0.isFavorite = true } }
        let lines = hadOne ? 2 : 1

        for bringsTagFile in [true, false] {
            let (mac, phone) = (try folder.copyOfLibrary(), try folder.copyOfLibrary())
            try phone.library(as: iPhone).set(photo, at: at(time)) { $0.isFavorite = !hadOne }
            try mac.library().set(photo, at: at("10:00")) { $0.rating = 5 }

            try mac.take(iPhone, from: phone, tagFilesIn: bringsTagFile ? ["旅行"] : [])

            for device in [macBook, iPhone, macBook] {
                try mac.bringUpToDate(as: device)
                let record = try #require(try mac.library().record(of: photo))
                #expect(record.values.isFavorite == !hadOne && record.values.rating == 5, "\(bringsTagFile)")
                #expect(record.changed == at(time == "10:05" ? time : "10:00"))
            }
            #expect(try mac.logLines(macBook).count == lines && mac.logLines(iPhone).count == 1)
        }
    }

    /// One device gives the photo a heart, the other one makes it private and gives it a title, and neither has heard of the
    /// other. Then the heart is undone.
    @Test(arguments: [false, true], ["09:55", "10:05"])
    func RECORDS_65_1_takesNothingElseFromThePhoto(hadRecord: Bool, time: String) throws {
        try folder.photo(photo.path, bytes: 1200, modified: at("07:00"))
        if hadRecord { try folder.library().set(photo, at: at("08:00")) { ($0.tags, $0.rating) = (["海邊"], 2) } }
        let (mac, phone) = (try folder.copyOfLibrary(), try folder.copyOfLibrary())
        let heart = try #require(try mac.library().set(photo, at: at(time)) { $0.isFavorite = true })
        try phone.library(as: iPhone).set(photo, at: at("10:00")) {
            $0.tags.append(restricted)
            $0.title = "夜景"
        }

        for bringsTagFile in [true, false] {
            let both = try mac.copyOfLibrary()
            try both.take(iPhone, from: phone, tagFilesIn: bringsTagFile ? ["旅行"] : [])
            for isUndone in [false, true] {
                if isUndone { try both.undo(heart.id, at: at("11:00")) }
                for device in [macBook, iPhone, macBook] {
                    try both.bringUpToDate(as: device)
                    let values = try #require(try both.library().values(of: photo))
                    #expect(Set(values.tags) == (hadRecord ? ["海邊", restricted] : [restricted]))
                    #expect(values.title == "夜景" && values.rating == (hadRecord ? 2 : 0))
                    #expect(values.isFavorite == !isUndone)
                }
            }
        }
    }

    /// What the MacBook had done, and what an older version of the app on the iPhone, which does not know of hearts, had found
    /// in the record when it gave the photo a rating.
    struct Older: Sendable, CustomTestStringConvertible {
        var testDescription: String
        /// When the MacBook gave the photo a heart, or took it away. Nil undoes the change before.
        var done: [(time: String, gives: Bool?)] = []
        var found: Bool?
        /// The time of the record that the iPhone had found.
        var since: String?
        var has: Bool
    }

    @Test(arguments: [
        Older(testDescription: "given", done: [("09:00", true)], found: true, since: "09:00", has: true),
        Older(
            testDescription: "taken away since", done: [("09:00", true), ("10:00", false)], found: true,
            since: "09:00", has: false),
        Older(
            testDescription: "given again since", done: [("08:00", true), ("09:00", false), ("10:00", true)],
            found: false, since: "09:00", has: true),
        Older(
            testDescription: "undone since", done: [("09:00", true), ("10:00", nil)], found: true, since: "09:00",
            has: false),
        Older(testDescription: "not heard of", done: [("10:00", true)], has: true),
        Older(testDescription: "written by another program", found: true, since: "08:00", has: true),
    ])
    func RECORDS_65_1_goesByTheLastChangeOfAHeartAfterAnOlderVersion(row: Older) throws {
        try folder.photo(photo.path, bytes: 1200, modified: at("07:00"))
        var library = try folder.library()
        var last: LoggedChange?
        for (time, gives) in row.done {
            if let gives {
                last = try library.set(photo, at: at(time)) { $0.isFavorite = gives }
            } else {
                try library.undo(try #require(last).id, at: at(time))
            }
        }
        // It states all the values that it knows, and that there was no record where it saw none of them.
        let values: [String: Any] = ["tags": [String](), "title": "", "description": "", "rating": 0, "source": ""]
        let rated = values.merging(["rating": 5]) { $1 }
        var before = values
        if let since = row.since { before["changed"] = stamp(at(since)) }
        if row.since == nil || !row.done.isEmpty { before["noRecord"] = true }
        let (modified, identifier) = (at("07:00"), "旅行/IMG_0001.jpg/1200/\(stamp(at("07:00")))")
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "aaaaaaaa-0000-4000-8000-000000000005", time: at("10:05"),
                    [
                        logged(
                            photo, size: 1200, modified: modified, changed: at("10:05"), before: before, after: rated,
                            photo: identifier)
                    ])
            ])
        var record = written("IMG_0001.jpg", size: 1200, changed: at("10:05"), rated)
        (record["modified"], record["photo"], record["favorite"]) = (stamp(modified), identifier, row.found)
        try folder.writeTagFile(in: "旅行", [record])
        let logs = [macBook, iPhone].map { folder.text(folder.logFile($0)) }

        for device in [macBook, iPhone, macBook] {
            try folder.bringUpToDate(as: device)

            let record = try #require(try folder.library().record(of: photo))
            #expect(record.values.isFavorite == row.has)
            #expect(record.values.rating == 5 && record.changed == at("10:05"))
        }
        #expect([macBook, iPhone].map { folder.text(folder.logFile($0)) } == logs)
        // Neither does the older version bring back what is gone, nor lose what is there.
        #expect(stated(folder.writtenRecord(photo)) == row.has)
    }

    /// The iPad has the record that an older version of the app on the iPhone wrote, and no line that says who gave the heart.
    @Test func RECORDS_65_1_keepsAHeartOfWhichNoLineTells() throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        try folder.photo(photo.path, bytes: 1200, modified: at("07:00"))
        let mac = try folder.copyOfLibrary()
        try mac.library().set(photo, at: at("09:00")) { $0.isFavorite = true }
        let entry = logged(
            photo, size: 1200, modified: at("07:00"), changed: at("10:05"),
            before: ["noRecord": true, "changed": stamp(at("09:00"))], after: ["rating": 5])
        try folder.writeLog(
            iPhone, [logLine(id: "aaaaaaaa-0000-4000-8000-000000000005", time: at("10:05"), [entry])])
        let record = written("IMG_0001.jpg", size: 1200, changed: at("10:05"), ["rating": 5, "favorite": true])
        try folder.writeTagFile(in: "旅行", [record])

        try folder.library(as: iPad).set(photo, at: at("11:00")) { $0.rating = 3 }

        for hasHeardOfTheMac in [false, true] {
            if hasHeardOfTheMac { try folder.take(macBook, from: mac) }
            for device in [iPad, macBook, iPad] {
                try folder.bringUpToDate(as: device)
                let values = try #require(try folder.library().values(of: photo))
                #expect(values.isFavorite && values.rating == 3, "\(hasHeardOfTheMac)")
            }
        }
    }

    // MARK: - Nothing but a heart

    private func says(_ object: Any?, _ field: String) -> Bool { (object as? [String: Any])?[field] as? Bool == true }

    @Test func RECORDS_65_1_saysThatAPhotoHadNoRecordBesideItsHeart() throws {
        try folder.photo("a.png", bytes: 1200, modified: at("07:00"))
        try folder.library().set("a.png", at: at("09:00")) { $0.isFavorite = true }

        let after = (try folder.logLines(macBook).first?["records"] as? [[String: Any]])?.first?["after"]
        for object in [folder.writtenRecord("a.png"), after] {
            #expect(stated(object) == true && says(object, "noRecord"))
        }
        try folder.write(exiftoolXMP(Carried(hierarchical: [restricted.text], title: "清水寺")), to: "a.xmp")
        try folder.bringUpToDate()
        let values = RecordValues(tags: [restricted], title: "清水寺", favorite: true)
        let read = Record(filename: "a.png", size: 1200, values: values, changed: at("09:00"))
        #expect(try folder.library().record(of: "a.png") == read)
        #expect(folder.writtenRecord("a.png")?["noRecord"] == nil)

        try folder.library().set("a.png", at: at("09:30")) { $0.isFavorite = false }
        try folder.bringUpToDate()
        #expect(try folder.library().values(of: "a.png")?.title == "清水寺")
        #expect(try folder.library().values(of: "a.png")?.tags == [restricted] && !hasHeart("a.png"))
    }

    /// The drive cannot fetch the `.xmp` file that has come, which can carry a restricted tag.
    @Test func RECORDS_65_1_doesNotKnowTheRecordWhereTheDriveCannotFetchTheFile() async throws {
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.image("a.png")
        try folder.library().set("a.png", at: at("09:00")) { $0.isFavorite = true }
        #expect(try await folder.refresh().list["a.png"]?.record == .values(RecordValues(favorite: true)))
        try folder.write(exiftoolXMP(Carried(hierarchical: [restricted.text])), to: "a.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.xmp"])
        try folder.setReadable("a.xmp", false)
        defer { try? folder.setReadable("a.xmp", true) }

        let list = try await folder.refresh(in: drive).list

        #expect(list["a.png"]?.record == .unreadable)
        #expect(!list.items.contains(where: PhotoFilter(hiddenTags: [restricted]).matches))
    }

    /// The MacBook has read what the photo carries, and the iPhone, which had not, gave it a heart. Then the iPhone, which has
    /// not heard of that, gives it a rating, `isOlder` with a version that does not know of hearts.
    @Test(arguments: [false, true])
    func RECORDS_65_1_keepsWhatWasReadFromThePhoto(isOlder: Bool) throws {
        try folder.photo(photo.path, bytes: 1200, modified: at("07:00"))
        let phone = try folder.copyOfLibrary()
        let read: [String: Any] = ["title": "稻妻的雷", "tags": [restricted.text]]
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, read)])
        try phone.library(as: iPhone).set(photo, at: at("10:00")) { $0.isFavorite = true }

        /// Expects what was read, a heart, and what else the iPhone gave, on both devices.
        func expect(rating: Int, changed: String) throws {
            let values = RecordValues(tags: [restricted], title: "稻妻的雷", rating: rating, favorite: true)
            for device in [macBook, iPhone, macBook] {
                try folder.bringUpToDate(as: device)
                let record = Record(filename: photo.filename, size: 1200, values: values, changed: at(changed))
                #expect(try folder.library().record(of: photo) == record)
            }
            #expect(folder.writtenRecord(photo)?["noRecord"] == nil)
        }
        try folder.take(iPhone, from: phone)
        try expect(rating: 0, changed: "10:00")

        if isOlder {
            let entry = logged(
                photo, size: 1200, modified: at("07:00"), changed: at("11:00"),
                before: ["noRecord": true, "changed": stamp(at("10:00"))], after: ["rating": 4])
            try folder.writeLog(
                iPhone, [logLine(id: "aaaaaaaa-0000-4000-8000-000000000011", time: at("11:00"), [entry])])
        } else {
            try phone.library(as: iPhone).set(photo, at: at("11:00")) { $0.rating = 4 }
            try folder.take(iPhone, from: phone)
        }
        try expect(rating: 4, changed: "11:00")
    }

    @Test func RECORDS_65_1_countsAPhotoThatGetsMoreThanAHeartLikeAnyOther() throws {
        try folder.photo("a.png", bytes: 1200, modified: at("07:00"))
        let library = try folder.library()
        try library.set("a.png", at: at("09:00")) { $0.isFavorite = true }

        try library.set("a.png", at: at("09:30")) { $0.rating = 3 }

        let record = folder.writtenRecord("a.png")
        #expect(stated(record) == true && number(record, "rating") == 3 && record?["noRecord"] == nil)
    }

    // MARK: - Where the photo goes

    @Test func RECORDS_65_1_staysWithAPhotoThatIsMovedAndChanged() async throws {
        try folder.setTags([])
        try folder.photo("a.png", bytes: 1200, modified: at("07:00"))
        try folder.library().set("a.png", at: at("09:00")) { $0.isFavorite = true }

        try folder.move("a.png", to: "旅行/a.png")
        try folder.bringUpToDate()
        #expect(try hasHeart("旅行/a.png"))

        try folder.photo("旅行/a.png", bytes: 1300, modified: at("09:30"))
        try folder.bringUpToDate()
        #expect(try hasHeart("旅行/a.png"))

        let run = try await folder.organize([["path": "旅行/a.png", "folder": "京都", "title": "清水寺"]])
        #expect(run.left.isEmpty && folder.data("京都/a.png") != nil)
        #expect(try hasHeart("京都/a.png"))
        #expect(try folder.library().values(of: "京都/a.png")?.title == "清水寺")
        try folder.bringUpToDate()
        #expect(try hasHeart("京都/a.png"))

        #expect(try folder.undo(try #require(run.run).id).left.isEmpty)
        #expect(folder.data("旅行/a.png") != nil)
        #expect(try hasHeart("旅行/a.png"))
        #expect(try folder.library().values(of: "旅行/a.png")?.title == "")
        try folder.bringUpToDate()
        #expect(try hasHeart("旅行/a.png"))
    }

    // MARK: - The photo list

    /// The three items of PHOTOLIST-43.1, of which `a.jpg` has a heart.
    private func threeItems() throws {
        for name in ["a.jpg", "b.jpg", "c.png"] { try folder.image(name) }
        try folder.photo("b.CR2", bytes: 1300, modified: at("07:00"))
        let library = try folder.library()
        try library.change(["a.jpg", "b.CR2", "c.png"], at: at("09:00")) { $1.isFavorite = true }
        try library.set("c.png", at: at("09:10")) { $0.isFavorite = false }
    }

    private func liked(_ list: PhotoList?) -> [String] {
        (list?.items ?? []).filter(\.record.values.isFavorite).map(\.photo.path)
    }

    @Test func PHOTOLIST_43_1_givesEachItemTheHeartOfItsPhoto() async throws {
        try threeItems()

        let list = try await folder.refresh().list

        #expect(list.paths == ["a.jpg", "b.jpg", "c.png"])
        #expect(liked(list) == ["a.jpg"])
        #expect(liked(try folder.library(as: iPhone).photoList()) == ["a.jpg"])
    }

    @Test func PHOTOLIST_43_1_takesAListThatSaysNothingOfHearts() async throws {
        try threeItems()
        let before = try await folder.refresh().list
        /// The same without what a version that knows of no heart does not write.
        func without(_ value: Any) -> Any {
            switch value {
            case let object as [String: Any]: object.filter { $0.key != "favorite" }.mapValues(without)
            case let array as [Any]: array.map(without)
            default: value
            }
        }
        let file = try #require(folder.contents.first { $0.contains("cache/photo-list-") })
        let old = jsonText(without(try #require(folder.json(file))))
        try #require(folder.text(file)?.contains("\"favorite\"") == true)
        try folder.write(old, to: file)
        for photo in ["a.jpg", "b.jpg", "c.png"] { try folder.markNotRead(photo) }

        let list = try folder.library().photoList()
        #expect(list?.paths == before.paths && liked(list) == [])

        #expect(try await folder.refresh().list == before)
        #expect(liked(try folder.library().photoList()) == ["a.jpg"])
        if TestFolder.showsReads() {
            #expect(["a.jpg", "b.jpg", "c.png"].filter { folder.wasRead($0) } == [])
        }
    }

    // MARK: - Finding them

    static let items: [PhotoItem] = [
        item("1", record: heart()),
        item("2", kind: .video, format: "mov", record: heart(["類型|插畫"], rating: 4)),
        item("3", record: heart(["分級|限制級"])),
        item("4", record: .values(RecordValues(favorite: false))),
        item("5", record: .holding(rating: 5)),
        item("6"),
        item("7", record: .unreadable),
    ]

    private static func heart(_ tags: [TagPath] = [], rating: Int = 0) -> ItemRecord {
        .values(RecordValues(tags: tags, rating: rating, favorite: true))
    }

    @Test(arguments: [
        ("#favorite", "123"), ("#FAVORITE", "123"), ("-#favorite", "4567"), ("#favorite #rating>=3", "2"),
    ])
    func SEARCH_21_1_findsTheItemsWithAHeart(expression: String, expected: String) {
        #expect(found(expression, in: Self.items).joined() == expected)
        #expect(SearchExpression(expression).problems.isEmpty)
    }

    @Test(arguments: [
        (PhotoFilter(favoritesOnly: true), "123"),
        (PhotoFilter(kinds: [.video], favoritesOnly: true), "2"),
        (PhotoFilter(minimumRating: 3, favoritesOnly: true), "2"),
        (PhotoFilter(untaggedOnly: true, favoritesOnly: true), "1"),
        (PhotoFilter(favoritesOnly: true, hiddenTags: ["分級|限制級"]), "12"),
    ])
    func SEARCH_21_1_filtersByAHeart(filter: PhotoFilter, expected: String) {
        #expect(Self.items.filter(filter.matches).map(\.photo.path).joined() == expected)
    }

    @Test func SEARCH_21_1_countsTheItemsWithAHeart() {
        #expect(FilterCounts(of: Self.items).count(.favorite) == 3)
        #expect(FilterCounts(of: Self.items, hiddenTags: ["分級|限制級"]).count(.favorite) == 2)
    }

    // MARK: - The tool

    /// The records that `list` prints, by the paths of the photos.
    private func listed(_ tool: Tool) throws -> [String: [String: Any]] {
        let result = try tool.run(["list", "--no-places", "--no-previews"], in: folder)
        let items = result.json?["items"] as? [[String: Any]] ?? []
        return Dictionary(
            items.map { ($0["path"] as? String ?? "", $0["record"] as? [String: Any] ?? [:]) },
            uniquingKeysWith: { first, _ in first })
    }

    @Test func ORGANIZE_34_1_saysWhichPhotosHaveAHeartAndLeavesThemTheirs() throws {
        try folder.makeEmptyLibrary()
        try threePhotos()
        try folder.library().change(["a.png", "b.png"], at: at("09:00")) { $1.isFavorite = true }
        try folder.library().set("c.png", at: at("09:10")) { $0.rating = 3 }
        let tool = try Tool()

        let records = try listed(tool)
        #expect(stated(records["a.png"]) == true && stated(records["b.png"]) == true)
        #expect(number(records["c.png"], "rating") == 3 && records["c.png"]?["favorite"] == nil)
        let shown = try tool.run(["show", "b.png"], in: folder)
        #expect(shown.status == 0 && stated(shown.json?["record"]) == true)

        let plan = try tool.plan([["path": "a.png", "folder": "旅行", "title": "清水寺"]])
        let run = try tool.run(["apply", plan], in: folder)
        #expect(run.status == 0)
        // The list has only photos in no folder.
        let moved = try tool.run(["show", "旅行/a.png"], in: folder).json?["record"] as? [String: Any]
        #expect(stated(moved) == true && textValue(moved, "title") == "清水寺")
        #expect(try tool.run(["undo", try #require(run.identifier)], in: folder).status == 0)
        #expect(stated(try listed(tool)["a.png"]) == true)
    }

    @Test(
        arguments: [
            ["path": "c.png", "favorite": true], ["path": "a.png", "title": "清水寺", "favorite": false],
        ] as [[String: any Sendable]])
    func ORGANIZE_34_1_refusesAPlanThatSaysSomethingOfAHeart(entry: [String: any Sendable]) throws {
        try folder.makeEmptyLibrary()
        try threePhotos()
        try folder.library().set("a.png", at: at("09:00")) { $0.isFavorite = true }
        try #require(try hasHeart("a.png"))
        let tool = try Tool()
        let (plan, state) = (try tool.plan([entry]), folder.state)

        for options in [[], ["--dry-run"]] {
            let result = try tool.run(["apply", plan] + options, in: folder)
            #expect(result.status == 2 && result.errors.contains("favorite"))
        }
        #expect(folder.state == state)
    }
}
