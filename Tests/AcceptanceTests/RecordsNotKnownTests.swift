import Foundation
import PhotocaseCore
import Testing

/// What a refresh says of a photo whose record goes away while it runs, or is in a file that cannot be read now.
@Suite struct RecordsNotKnownTests {
    static let restricted: TagPath = "分級|限制級"

    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// The paths of the items that stay while restricted items are hidden.
    func shown(_ list: PhotoList) -> [String] {
        sorted(list.items.filter(PhotoFilter(hiddenTags: [Self.restricted]).matches))
    }

    // MARK: - Records that go away during a refresh

    /// `change` runs in the library's folder once all items are done, and before the list is made. The record of `a.png`
    /// is new to the tag file: this refresh takes it from another device's log.
    @Test(arguments: [
        "rm 旅行/_photocase.json",
        #"printf '{"records": [{"filename": "c.png", "rating": 2}]}' > 旅行/_photocase.json"#,
        "mv 旅行 京都",
    ])
    func PHOTOLIST_6_4_keepsTheRecordsThatGoAwayDuringTheRefresh(change: String) async throws {
        try folder.image("封面.png")
        let size = try folder.image("旅行/a.png", .blue)
        try folder.image("旅行/b.jpg")
        try folder.fixture("plain.jpg", to: "旅行/b.CR2")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("旅行/b.CR2", at: at("09:00")) { $0.tags = [Self.restricted] }
        let given = logged("旅行/a.png", size: size, changed: at("09:00"), after: ["tags": [Self.restricted.text]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [given])])

        let list = try await library.refresh { [url = folder.url] step in
            guard step.done == step.total else { return }
            do { try otherProgram(in: url, change) } catch { Issue.record(error) }
        }.list

        #expect(folder.writtenRecord("旅行/a.png") == nil)
        #expect(list.paths == ["封面.png", "旅行/a.png", "旅行/b.jpg"].sorted())
        #expect(list["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list["旅行/b.jpg"]?.otherTags == [Self.restricted])
        #expect(shown(list) == ["封面.png"])
    }

    /// The record of `b.png` is cleared at the same moment: that is a record, not one that has gone.
    @Test func PHOTOLIST_6_4_keepsARecordThatMovesAndNotOneThatIsCleared() async throws {
        try folder.image("a.png")
        try folder.image("b.png", .blue)
        var library = try folder.library()
        try library.set("a.png", at: at("09:00")) { $0.tags = [Self.restricted] }
        try library.set("b.png", at: at("09:00")) { $0.tags = ["地點|京都"] }

        nonisolated(unsafe) let folder = folder
        let list = try await library.refresh { [app = library] step in
            guard step.done == step.total else { return }
            do {
                try app.set("b.png", at: at("10:00")) { $0 = RecordValues() }
                let records = folder.writtenRecords()
                try folder.writeTagFile(records.filter { $0["filename"] as? String != "a.png" })
                try folder.move("a.png", to: "旅行/a.png")
                try folder.writeTagFile(in: "旅行", records.filter { $0["filename"] as? String == "a.png" })
            } catch { Issue.record(error) }
        }.list

        #expect(list["a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list["b.png"]?.record == .values(RecordValues()))

        let next = try await folder.refresh().list
        #expect(next.paths == ["b.png", "旅行/a.png"])
        #expect(next["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(next["b.png"]?.record == .values(RecordValues()))
    }

    /// The path of the first photo is that of the restricted one by then.
    @Test func PHOTOLIST_6_4_hasTheRestrictedTagOfThePhotoThatComesToThePlace() async throws {
        try folder.image("匯入/a.png")
        try folder.image("旅行/a.png", .blue)
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("匯入/a.png", at: at("09:00")) { $0.rating = 3 }
        try library.set("旅行/a.png", at: at("09:10")) { $0.tags = [Self.restricted] }

        nonisolated(unsafe) let folder = folder
        let list = try await library.refresh { step in
            guard step.done == step.total else { return }
            do {
                let (other, own) = (folder.writtenRecords(in: "匯入"), folder.writtenRecords(in: "旅行"))
                try folder.move("匯入/a.png", to: "夜/a.png")
                try folder.move("旅行/a.png", to: "匯入/a.png")
                try folder.writeTagFile(in: "夜", other)
                try folder.writeTagFile(in: "匯入", own)
                try folder.remove("旅行/_photocase.json")
            } catch { Issue.record(error) }
        }.list

        for place in ["匯入/a.png", "旅行/a.png"] {
            #expect(list[place]?.record == .values(RecordValues(tags: [Self.restricted])), "\(place)")
        }
        #expect(shown(list) == [])

        let next = try await folder.refresh().list
        #expect(next.paths == ["匯入/a.png", "夜/a.png"])
        #expect(next["匯入/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(next["夜/a.png"]?.record == .values(RecordValues(rating: 3)))
    }

    /// The update found nothing in the file. Before the list is made, another program saves tags in it.
    @Test func PHOTOLIST_6_4_doesNotKnowTheRecordWhereAnXMPFileIsSavedAfterTheUpdate() async throws {
        let outside = try TestFolder()
        try outside.write(lightroomXMP(Carried(hierarchical: ["分級|限制級"])), to: "a.xmp")
        try folder.image("a.png")
        try folder.write(exiftoolXMP(Carried()), to: "a.xmp")
        var library = try folder.library()

        let list = try await library.refresh { [url = folder.url, other = outside.url] step in
            guard step.done == step.total else { return }
            do { try otherProgram(in: url, #"cp "$1/a.xmp" ."#, [other.path]) } catch { Issue.record(error) }
        }.list

        #expect(list["a.png"]?.record == .unreadable)
        let next = try await folder.refresh().list["a.png"]
        #expect(next?.record == .values(RecordValues(tags: [Self.restricted])))
    }

    // MARK: - Records that are gone when a refresh begins

    /// A library in which only the tag file says that `旅行/a.png`, or what is given, is restricted. The records state
    /// which photos they are about, as the core writes them, or do not, as another program can.
    func makeLibraryWithARecordInItsTagFileAlone(
        _ sizes: [String: Int]? = nil, tags: [TagPath] = [], identified: Bool = false
    ) throws -> Library {
        try folder.image("封面.png")
        let sizes = try sizes ?? ["a.png": folder.image("旅行/a.png", .blue)]
        let records = try sizes.map { name, size in
            var values: [String: Any] = ["tags": (tags + [Self.restricted]).map(\.text)]
            if identified {
                try folder.setModified("旅行/\(name)", at("07:00"))
                values["modified"] = stamp(at("07:00"))
                values["photo"] = "旅行/\(name)/\(size)/\(stamp(at("07:00")))"
            }
            return written(name, size: size, changed: at("08:00"), values)
        }
        try folder.writeTagFile(in: "旅行", records)
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        return library
    }

    @Test(arguments: [false, true])
    func PHOTOLIST_37_3_doesNotKnowARecordWhoseTagFileIsGone(couldNotBeReadBefore: Bool) async throws {
        let elsewhere = try TestFolder()
        try folder.image("旅行/b.jpg")
        var library = try makeLibraryWithARecordInItsTagFileAlone([
            "a.png": folder.image("旅行/a.png", .blue), "b.CR2": folder.fixture("plain.jpg", to: "旅行/b.CR2"),
        ])
        try await library.refresh()
        try folder.move("旅行/_photocase.json", away: elsewhere)
        if couldNotBeReadBefore {
            try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
            #expect(shown(try await library.refresh().list) == ["封面.png"])
            try folder.remove("旅行/_photocase.json")
        }

        for _ in 1...2 {
            let list = try await library.refresh().list
            #expect(list["旅行/a.png"]?.record == .unreadable)
            #expect(list["旅行/b.jpg"]?.record == .unreadable)
            #expect(shown(list) == ["封面.png"])
            #expect(try folder.library().photoList() == list)
            #expect(!folder.has("旅行/_photocase.json"))
        }

        try elsewhere.move("旅行/_photocase.json", away: folder)
        let list = try await library.refresh().list
        #expect(list["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list["旅行/b.jpg"]?.record == ItemRecord.none)
        #expect(list["旅行/b.jpg"]?.otherTags == [Self.restricted])

        try folder.remove("旅行/_photocase.json")
        try folder.remove("_photocase/cache")
        #expect(try await library.refresh().list.items.map(\.record) == [.none, .none, .none])
    }

    /// What the photo carries is not what its record held, whoever records it: an update by itself, or the refresh.
    @Test(arguments: [true, false])
    func PHOTOLIST_37_3_takesNoFirstRecordForOneThatIsGone(isUpToDate: Bool) async throws {
        let size = try folder.fixture("tagged.jpg", to: "旅行/c.jpg")
        var library = try makeLibraryWithARecordInItsTagFileAlone(["c.jpg": size], tags: carriedByTaggedFiles.tags)
        try await library.refresh()
        try folder.remove("旅行/_photocase.json")
        if isUpToDate { try library.bringUpToDate() }

        for _ in 1...2 {
            #expect(try await library.refresh().list["旅行/c.jpg"]?.record == .unreadable)
        }
        for (tags, time) in [([], at("09:00")), ([Self.restricted], at("09:30"))] {
            try library.restrict(tags, at: time)
            #expect(try await library.refresh().list["旅行/c.jpg"]?.record == .unreadable)
        }

        try library.set("旅行/c.jpg", at: at("10:00")) { $0.rating = 5 }
        var values = carriedByTaggedFiles
        values.rating = 5
        #expect(try await library.refresh().list["旅行/c.jpg"]?.record == .values(values))
    }

    @Test func PHOTOLIST_37_3_believesAnotherProgramThatStatesNoTime() async throws {
        let size = try folder.image("a.png")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        for tag in ["地點|大阪", "地點|京都"] {
            try folder.writeTagFile([["filename": "a.png", "size": size, "tags": [tag]]])
            let list = try await library.refresh().list
            #expect(list["a.png"]?.record == .values(RecordValues(tags: [TagPath(tag)])))
        }
    }

    /// What happens to `旅行/a.png` and its tag file, and where the photo is then. A tag file that is written anew still has
    /// the record, but the core cannot tell that it is the photo's. Where the folder is copied, the copy has the record,
    /// and its identifier.
    @Test(
        arguments: [
            ("mkdir 京都; mv 旅行/a.png 京都; rm -r 旅行", "京都/a.png"),
            ("mkdir 京都; mv 旅行/a.png 京都; rm -r 旅行; touch -A 02 京都/a.png", "京都/a.png"),
            (#"mkdir 京都; mv 旅行/a.png 京都; printf '{"records": [' > 旅行/_photocase.json"#, "京都/a.png"),
            ("mv 旅行/a.png 旅行/b.png; rm 旅行/_photocase.json", "旅行/b.png"),
            ("cat 封面.png >> 旅行/a.png; rm 旅行/_photocase.json", "旅行/a.png"),
            ("cp -p 旅行/a.png 旅行/b.png; cat 封面.png >> 旅行/a.png; rm 旅行/_photocase.json", "旅行/a.png"),
            (
                #"printf '{"records": [{"filename": "a.png", "tags": ["分級|限制級"]}]}' > 旅行/_photocase.json; mv 旅行/a.png 旅行/b.png"#,
                "旅行/b.png"
            ),
            ("cp -pR 旅行 備份; rm 旅行/_photocase.json", "旅行/a.png"),
            (
                "cp -pR 旅行 備份; rm 旅行/_photocase.json; cat 封面.png >> 旅行/a.png; cat 封面.png 封面.png >> 備份/a.png",
                "旅行/a.png"
            ),
            (
                #"cd 旅行; cp -p a.png a.png_original; cat ../封面.png >> a.png; sed -i '' 's/"a.png"/"a.png_original"/' _photocase.json"#,
                "旅行/a.png"
            ),
            ("cd 旅行; mv a.png b.png; cp -p b.png b.png_original; cat ../封面.png >> b.png", "旅行/b.png"),
            ("cp -p 旅行/a.png 旅行/a.png_original; cat 封面.png >> 旅行/a.png; mkdir 京都; mv 旅行/a.png* 京都", "京都/a.png"),
        ], [false, true])
    func PHOTOLIST_37_3_doesNotKnowTheRecordOfAPhotoThatGoesOnWithoutIt(
        _ what: (change: String, photo: String), identified: Bool
    ) async throws {
        var library = try makeLibraryWithARecordInItsTagFileAlone(identified: identified)
        try await library.refresh()
        try otherProgram(in: folder.url, what.change)

        for _ in 1...2 {
            #expect(try await library.refresh().list[what.photo]?.record == .unreadable)
        }
    }

    /// No file has the size that the photo had, so that only the log says which one it is. Each run moves the photo on.
    @Test(arguments: [["京都"], ["京都", "大阪"]], [false, true])
    func PHOTOLIST_37_3_doesNotKnowTheRecordOfAChangedPhotoThatIsOrganized(
        folders: [String], isUndone: Bool
    ) async throws {
        var library = try makeLibraryWithARecordInItsTagFileAlone()
        try await library.refresh()
        try otherProgram(in: folder.url, "cat 封面.png >> 旅行/a.png; rm 旅行/_photocase.json")
        var photo: PhotoPath = "旅行/a.png"
        for (index, target) in folders.enumerated() {
            let (before, item) = (photo, ["path": photo.path, "folder": target])
            let run = try #require(try await folder.organize([item], at: at("10:0\(index)")).run)
            photo = PhotoPath(folder: target, filename: "a.png")
            if isUndone, target == folders.last {
                #expect(try folder.undo(run.id).left == [])
                photo = before
            }
        }

        for _ in 1...2 {
            #expect(try await library.refresh().list[photo.path]?.record == .unreadable)
        }
    }

    /// The other file is as the photo was, but it is no photo by its name. Beside a copy, it does not make that the photo.
    @Test(arguments: [false, true])
    func PHOTOLIST_37_3_knowsTheRecordOfAPhotoBesideWhatItWas(copied: Bool) async throws {
        var library = try makeLibraryWithARecordInItsTagFileAlone(identified: true)
        try await library.refresh()
        try otherProgram(in: folder.url, "cp -p 旅行/a.png 旅行/a.png_original; cat 封面.png >> 旅行/a.png")
        if copied { try otherProgram(in: folder.url, "cp -pR 旅行 備份") }

        for _ in 1...2 {
            let list = try await library.refresh().list
            let tagged = ItemRecord.values(RecordValues(tags: [Self.restricted]))
            #expect(list["旅行/a.png"]?.record == (copied ? .unreadable : tagged))
            if copied { #expect(list["備份/a.png"]?.record == tagged) }
        }
    }

    @Test func PHOTOLIST_37_3_takesTheRecordOfACopyForNoOther() async throws {
        var library = try makeLibraryWithARecordInItsTagFileAlone(identified: true)
        try folder.copy("旅行/a.png", to: "備份/a.png")
        try library.set("備份/a.png", at: at("09:00")) { $0.rating = 4 }
        try await library.refresh()
        try otherProgram(in: folder.url, "mkdir 京都; mv 旅行/a.png 京都; rm -r 旅行; mv 備份 存檔")

        for _ in 1...2 {
            let list = try await library.refresh().list
            #expect(list["京都/a.png"]?.record == .unreadable)
            #expect(list["存檔/a.png"]?.record == .values(RecordValues(rating: 4)))
        }
    }

    @Test(arguments: ["moved", "removed", "removed with the tag file"])
    func PHOTOLIST_37_3_looksForTheRecordOfARawThatIsNoLongerBesideItsJPEG(raw: String) async throws {
        try folder.image("旅行/b.jpg")
        var library = try makeLibraryWithARecordInItsTagFileAlone([
            "b.CR2": folder.fixture("plain.jpg", to: "旅行/b.CR2")
        ])
        try library.set("旅行/b.jpg", at: at("08:30")) { $0.rating = 3 }
        try await library.refresh()
        if raw == "moved" {
            try folder.move("旅行/b.CR2", to: "京都/b.CR2")
        } else {
            try folder.remove("旅行/b.CR2")
        }

        guard raw == "removed with the tag file" else {
            let list = try await library.refresh().list
            #expect(list["旅行/b.jpg"]?.record == .values(RecordValues(rating: 3)))
            #expect(list["旅行/b.jpg"]?.otherTags == [])
            #expect(
                list["京都/b.CR2"]?.record == (raw == "moved" ? .values(RecordValues(tags: [Self.restricted])) : nil))
            return
        }
        try folder.remove("旅行/_photocase.json")
        for _ in 1...2 {
            #expect(try await library.refresh().list["旅行/b.jpg"]?.record == .unreadable)
        }
        #expect(try library.values(of: "旅行/b.jpg") == RecordValues(rating: 3))
        try library.set("旅行/b.jpg", at: at("10:00")) { $0.rating = 4 }
        #expect(try await library.refresh().list["旅行/b.jpg"]?.record == .values(RecordValues(rating: 4)))
    }

    /// Another device moved the raw, and the drive brings what it wrote one by one.
    @Test func PHOTOLIST_37_3_findsTheRecordThatComesAfterItsRaw() async throws {
        let elsewhere = try TestFolder()
        try folder.image("旅行/b.jpg")
        var library = try makeLibraryWithARecordInItsTagFileAlone([
            "b.CR2": folder.fixture("plain.jpg", to: "旅行/b.CR2")
        ])
        try library.set("旅行/b.jpg", at: at("08:30")) { $0.rating = 3 }
        try await library.refresh()

        try folder.move("旅行/b.CR2", away: elsewhere)
        let size = try #require(folder.data("旅行/b.jpg")).count
        try folder.writeTagFile(in: "旅行", [written("b.jpg", size: size, changed: at("08:30"), ["rating": 3])])
        #expect(try await library.refresh().list["旅行/b.jpg"]?.record == .unreadable)

        try elsewhere.move("旅行/b.CR2", to: "京都/b.CR2")
        try elsewhere.move("京都/b.CR2", away: folder)
        let list = try await library.refresh().list
        #expect(list["旅行/b.jpg"]?.record == .unreadable)
        #expect(list["京都/b.CR2"]?.record == .unreadable)

        let raw = try #require(folder.data("京都/b.CR2")).count
        try folder.writeTagFile(
            in: "京都", [written("b.CR2", size: raw, changed: at("08:00"), ["tags": [Self.restricted.text]])])
        for _ in 1...2 {
            let list = try await library.refresh().list
            #expect(list["旅行/b.jpg"]?.record == .values(RecordValues(rating: 3)))
            #expect(list["旅行/b.jpg"]?.otherTags == [])
            #expect(list["京都/b.CR2"]?.record == .values(RecordValues(tags: [Self.restricted])))
        }
    }

    /// What happens to `a.png`, and the photos that have no record then. In the third case only a person can tell which
    /// of the two the record is for, and it waits for that (RECORDS-25.4).
    @Test(arguments: [
        ("moved", ["a.png", "風景/d.jpg"]), ("copied", ["旅行/a.png", "風景/d.jpg"]),
        ("moved with a copy", ["京都/a.png", "旅行/a.png", "風景/d.jpg"]),
        ("moved twice, the second time with a copy", ["旅行/b.png", "旅行/c.png", "風景/d.jpg"]),
        ("moved, and copied beside it", ["旅行/c.png", "風景/d.jpg"]), ("copied with its folder", ["風景/d.jpg"]),
        ("left without tag files", ["風景/d.jpg"]),
    ])
    func PHOTOLIST_37_3_knowsWhereAPhotoLostNothing(change: String, withoutRecord: [String]) async throws {
        try folder.image("a.png", .blue)
        try folder.image("風景/d.jpg")
        let size = try folder.fixture("plain.jpg", to: "風景/d.CR2")
        try folder.writeTagFile(in: "風景", [written("d.CR2", size: size, changed: at("08:00"), ["rating": 2])])
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("a.png", at: at("08:00")) { $0.tags = [Self.restricted] }
        try await library.refresh()
        switch change {
        case "moved":
            try folder.move("a.png", to: "旅行/a.png")
            try library.bringUpToDate()
            try folder.image("a.png", bytes: 20_000)
        case "copied":
            try folder.copy("a.png", to: "旅行/a.png")
        case "moved with a copy":
            try folder.copy("a.png", to: "京都/a.png")
            try folder.move("a.png", to: "旅行/a.png")
        case "moved twice, the second time with a copy":
            try folder.move("a.png", to: "旅行/a.png")
            try library.bringUpToDate()
            try folder.copy("旅行/a.png", to: "旅行/b.png")
            try folder.move("旅行/a.png", to: "旅行/c.png")
        case "moved, and copied beside it":
            try folder.copy("a.png", to: "旅行/c.png")
            try folder.move("a.png", to: "旅行/a.png")
        case "copied with its folder":
            try folder.move("a.png", to: "旅行/a.png")
            try await library.refresh()
            try folder.copy("旅行", to: "備份")
        default:
            for file in folder.tagFiles { try folder.remove(file) }
        }

        for _ in 1...2 {
            let list = try await library.refresh().list
            #expect(sorted(list.items.filter { $0.record == ItemRecord.none }) == withoutRecord)
            #expect(sorted(list.items.filter { $0.record == .unreadable }) == [])
        }
    }

    @Test func PHOTOLIST_37_3_doesNotKnowARecordOnceItsFolderListedNothing() async throws {
        let elsewhere = try TestFolder()
        var library = try makeLibraryWithARecordInItsTagFileAlone()
        try await library.refresh()
        try folder.move("旅行/a.png", away: elsewhere)
        try folder.move("旅行/_photocase.json", away: elsewhere)
        #expect(try await library.refresh().list.paths == ["封面.png"])
        try elsewhere.move("旅行/a.png", away: folder)

        #expect(try await library.refresh().list["旅行/a.png"]?.record == .unreadable)
    }

    /// The update has a record to write into the tag file, and finds that it is gone.
    @Test func PHOTOLIST_37_3_doesNotKnowARecordWhoseTagFileGoesDuringTheUpdate() async throws {
        var library = try makeLibraryWithARecordInItsTagFileAlone()
        let size = try folder.image("旅行/b.png", width: 60, height: 80)
        let given = logged("旅行/b.png", size: size, changed: at("09:00"), after: ["rating": 4])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [given])])
        let tagFile = folder.url.appendingPathComponent("旅行/_photocase.json")

        // The refresh can start over, and then tells of its items once more.
        let list = try await library.refresh { step in
            guard step.done == 0 else { return }
            try? FileManager.default.removeItem(at: tagFile)
        }.list

        #expect(list["旅行/a.png"]?.record == .unreadable)
        #expect(list["旅行/b.png"]?.record == .values(RecordValues(rating: 4)))
    }

    /// Whoever moves a photo meanwhile, such as the command-line tool, moves its file first and then its record.
    @Test func PHOTOLIST_37_3_doesNotKnowTheRecordOfAPhotoThatIsMovedWhileTheFoldersAreListed() async throws {
        try folder.image("a.png", .blue)
        try folder.image("旅行/b.png")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("a.png", at: at("09:00")) { $0.tags = [Self.restricted] }
        let (drive, install) = (TestCloudDrive(folder), try TestFolder())
        nonisolated(unsafe) let folder = folder
        drive.whenAskedFor = { [weak drive] file in
            // The library's folder has been listed, and its tag file is about to be read.
            guard file == "_photocase.json" else { return }
            drive?.whenAskedFor = nil
            do { try folder.move("a.png", to: "旅行/a.png") } catch { Issue.record(error) }
        }
        // A device that remembers the library's own files asks the drive before it reads one.
        library = try Library.open(folder.url, as: macBook, cloudDrive: drive, keptIn: install.url)

        let list = try await library.refresh().list

        #expect(list["旅行/a.png"]?.record == .unreadable)
        #expect(shown(list) == ["旅行/b.png"])
        let next = try await library.refresh().list
        #expect(next.paths == ["旅行/a.png", "旅行/b.png"])
        #expect(next["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
    }

    /// The raw, or the video, has no record of its own, and goes on without the main file whose record is lost.
    @Test(arguments: ["b.CR2", "b.mov"], [false, true])
    func PHOTOLIST_37_3_doesNotKnowWhatWasBesideAPhotoThatIsGone(other: String, isMoved: Bool) async throws {
        try folder.image("封面.png")
        let size = try folder.image("旅行/b.jpg")
        try folder.fixture("plain.jpg", to: "旅行/\(other)")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try folder.writeTagFile(in: "旅行", [written("b.jpg", size: size, ["tags": [Self.restricted.text]])])
        #expect(try await library.refresh().list["旅行/b.jpg"]?.record == .values(RecordValues(tags: [Self.restricted])))

        try folder.remove("旅行/b.jpg")
        try folder.remove("旅行/_photocase.json")
        #expect(try await library.refresh().list["旅行/\(other)"]?.record == .unreadable)
        if isMoved { try folder.move("旅行/\(other)", to: "京都/\(other)") }
        #expect(try await library.refresh().list["\(isMoved ? "京都" : "旅行")/\(other)"]?.record == .unreadable)
    }

    /// The app gave the tag, so the log has it too. Another device moved the pair with its record, and the drive has brought
    /// the raw and not yet the photo and the new tag file.
    @Test func PHOTOLIST_37_3_doesNotKnowARawThatADriveBringsBeforeItsJPEG() async throws {
        try folder.image("封面.png")
        try folder.image("旅行/b.jpg")
        try folder.fixture("plain.jpg", to: "旅行/b.CR2")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("旅行/b.jpg", at: at("08:30")) { $0.tags = [Self.restricted] }
        try await library.refresh()
        #expect(shown(try await library.refresh().list) == ["封面.png"])

        for name in ["b.jpg", "b.CR2"] { try folder.move("旅行/\(name)", to: "京都/\(name)") }
        try library.bringUpToDate()
        #expect(folder.writtenRecord("京都/b.jpg") != nil)
        let elsewhere = try TestFolder()
        let late = ["京都/b.jpg", "京都/_photocase.json"]
        for path in late { try folder.move(path, away: elsewhere) }

        for _ in 1...2 {
            #expect(shown(try await library.refresh().list) == ["封面.png"])
        }
        for path in late {
            if folder.has(path) { try folder.remove(path) }
            try elsewhere.move(path, away: folder)
        }
        let list = try await library.refresh().list
        #expect(list["京都/b.jpg"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list.items.allSatisfy { $0.record != .unreadable })
    }

    /// Another photo, which is private too, has the old path of one whose record is lost.
    @Test(arguments: [false, true])
    func PHOTOLIST_37_3_takesTheRecordOfAPhotoAtTheOldPathForNoOther(isIdentified: Bool) async throws {
        try folder.image("封面.png")
        let size = try folder.image("匯入/a.png", .blue)
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        let record = written("a.png", size: size, ["tags": [Self.restricted.text]])
        try folder.writeTagFile(in: "匯入", [record])
        try await library.refresh()

        try folder.move("匯入/a.png", to: "旅行/a.png")
        let other = try folder.image("匯入/a.png", .red, width: 60, height: 80)
        try #require(other != size)
        var new = written("a.png", size: other, ["tags": [Self.restricted.text]])
        if isIdentified {
            try folder.setModified("匯入/a.png", at("09:00"))
            new["modified"] = stamp(at("09:00"))
            new["photo"] = "匯入/a.png/\(other)/\(stamp(at("09:00")))"
        }
        try folder.writeTagFile(in: "匯入", [new])

        for _ in 1...2 {
            let list = try await library.refresh().list
            #expect(list["旅行/a.png"]?.record == .unreadable)
            #expect(list["匯入/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        }
        try folder.writeTagFile(in: "旅行", [record])
        let list = try await library.refresh().list
        #expect(list.items.allSatisfy { $0.record != .unreadable })
        #expect(list["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
    }

    // MARK: - `.xmp` files

    @Test func PHOTOLIST_6_4_doesNotKnowTheRecordOfAPhotoWhoseXMPFileTheDriveCannotFetch() async throws {
        let xmp = lightroomXMP(Carried(hierarchical: ["分級|限制級"]))
        for path in ["a.png", "b.png", "c.png", "d.jpg"] { try folder.image(path) }
        try folder.library().set("b.png", at: at("09:00")) { $0.rating = 4 }
        try folder.write(xmp, to: "a.xmp")
        try folder.write(xmp, to: "b.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.xmp", "b.xmp", "d.jpg"])
        try folder.setReadable("a.xmp", false)

        let list = try await folder.refresh(in: drive).list

        #expect(list["a.png"]?.record == .unreadable)
        #expect(list["b.png"]?.record == .values(RecordValues(rating: 4)))
        #expect(list["c.png"]?.record == ItemRecord.none)
        #expect(list["d.jpg"]?.record == ItemRecord.none)
        #expect(shown(list) == ["b.png", "c.png", "d.jpg"])
        #expect(sorted(list.untagged) == ["b.png", "c.png", "d.jpg"])
        #expect(try folder.library(in: drive).photoList() == list)

        // The drive fetches it now.
        try folder.setReadable("a.xmp", true)
        let after = try await folder.refresh(in: drive).list
        #expect(after["a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
    }

    @Test func PHOTOLIST_6_4_doesNotKnowTheRecordOfAnItemWhoseRawWaitsForAnXMPFile() async throws {
        try folder.image("a.jpg")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("a.jpg", at: at("09:00")) { $0.rating = 4 }
        try await library.refresh()
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.write(lightroomXMP(Carried(hierarchical: [Self.restricted.text])), to: "a.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.xmp"])
        try folder.setReadable("a.xmp", false)

        let list = try await folder.refresh(in: drive).list
        #expect(list["a.jpg"]?.record == .unreadable)
        #expect(shown(list).isEmpty)

        try folder.setReadable("a.xmp", true)
        let after = try await folder.refresh(in: drive).list
        #expect(after["a.jpg"]?.record == .values(RecordValues(rating: 4)))
        #expect(after["a.jpg"]?.otherTags == [Self.restricted])
        #expect(shown(after).isEmpty)
    }

    @Test func PHOTOLIST_6_4_doesNotKnowTheRecordOfAPhotoWhoseXMPFileCannotBeRead() async throws {
        try folder.image("a.png")
        try folder.write(exiftoolXMP(Carried(rating: "3")), to: "a.xmp")
        try folder.image("c.png", .blue)
        try folder.write(exiftoolXMP(Carried()), to: "c.xmp")
        try folder.setReadable("a.xmp", false)
        let drive = TestCloudDrive(folder)
        try await folder.refresh(in: drive)
        drive.setNotDownloaded(["c.xmp"])
        try folder.markNotRead("c.xmp")

        let list = try await folder.refresh(in: drive).list

        #expect(list["a.png"]?.record == .unreadable)
        #expect(list["c.png"]?.record == ItemRecord.none)
        if TestFolder.showsReads() { #expect(!folder.wasRead("c.xmp")) }

        try folder.setReadable("a.xmp", true)
        #expect(try await folder.refresh(in: drive).list["a.png"]?.record == .values(RecordValues(rating: 3)))
    }

    @Test(arguments: ["a.xmp", "a.png"])
    func PHOTOLIST_6_4_doesNotKnowTheRecordWhereAFileIsSavedDuringTheRefresh(file: String) async throws {
        let outside = try TestFolder()
        try outside.image("a.png", .blue, width: 60, height: 80)
        try outside.write(lightroomXMP(Carried(hierarchical: ["分級|限制級"], rating: "3")), to: "a.xmp")
        try folder.image("a.png")
        try folder.write(lightroomXMP(Carried(hierarchical: ["分級|限制級"])), to: "a.xmp")
        var library = try folder.library()

        let list = try await library.refresh { [url = folder.url, other = outside.url] step in
            guard step.done == 0 else { return }
            do { try otherProgram(in: url, #"cp "$1/$2" "$2""#, [other.path, file]) } catch { Issue.record(error) }
        }.list

        #expect(list["a.png"]?.record == .unreadable)
        let next = try await folder.refresh().list["a.png"]
        #expect(next?.record == .values(RecordValues(tags: [Self.restricted], rating: file == "a.xmp" ? 3 : 0)))
    }
}
