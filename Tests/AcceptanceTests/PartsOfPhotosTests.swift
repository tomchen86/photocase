import Foundation
import PhotocaseCore
import Testing

/// The raw and the video of a private photo: beside it, and parted from it, for which one step in Finder is enough.
@Suite struct PartsOfPhotosTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"
    let place: TagPath = "地點|京都"

    /// All of the category is restricted.
    init() throws {
        folder = try TestFolder()
        try folder.setRules { $0.restrictedTags = ["分級"] }
    }

    /// What somebody does in Finder with a photo and the raw or the video beside it.
    enum Parting: CaseIterable { case copiesIt, movesIt, copiesItAndDeletesTheFolder, deletesThePhoto, movesThePhoto }

    /// A photo with its raw, and a Live Photo with its video.
    static let pairs = [["旅行/a.jpg", "旅行/a.CR2"], ["旅行/a.HEIC", "旅行/a.MOV"]]

    /// Writes a photo and what is beside it, and a public photo.
    private func makePair(_ pair: [String] = pairs[0]) throws {
        try folder.photo(pair[0], bytes: 700)
        try folder.photo(pair[1], bytes: 2100)
        try folder.photo("b.jpg", bytes: 900)
    }

    /// Parts the two, and returns where the raw or the video is alone then.
    private func part(_ pair: [String], _ parting: Parting) throws -> String {
        let elsewhere = pair.map { "匯出/\(PhotoPath($0).filename)" }
        switch parting {
        case .copiesIt: try folder.copy(pair[1], to: elsewhere[1])
        case .movesIt: try folder.move(pair[1], to: elsewhere[1])
        case .copiesItAndDeletesTheFolder:
            try folder.copy(pair[1], to: elsewhere[1])
            try folder.remove("旅行")
        case .deletesThePhoto: try folder.remove(pair[0])
        case .movesThePhoto: try folder.move(pair[0], to: elsewhere[0])
        }
        return [.deletesThePhoto, .movesThePhoto].contains(parting) ? pair[1] : elsewhere[1]
    }

    /// The items that a refresh lists, and those of them that show while restricted ones are hidden.
    private func refresh(as device: Device = macBook) async throws -> (all: [String], shown: [String]) {
        let list = try await folder.refresh(as: device).list
        let filter = PhotoFilter(hiddenTags: [restricted])
        return (list.paths, sorted(list.items.filter(filter.matches)))
    }

    /// The tags of every record that has any.
    private func tags() throws -> [String: [TagPath]] {
        try folder.allValues().mapValues(\.tags).filter { !$0.value.isEmpty }
    }

    // MARK: - It has the tag

    /// Of two raws, one is the main file of the item, and private like a photo.
    @Test(arguments: Parting.allCases, pairs + [["旅行/a.CR2", "旅行/a.DNG"]])
    func RECORDS_56_1_hidesWhatIsPartedFromAPrivatePhoto(parting: Parting, pair: [String]) async throws {
        try makePair(pair)
        try folder.library().set(PhotoPath(pair[0]), at: at("09:00")) { $0.tags = [restricted] }
        #expect(try await refresh() == (all: ["b.jpg", pair[0]], shown: ["b.jpg"]))

        let alone = try part(pair, parting)
        for device in [macBook, iPhone] {
            let (all, shown) = try await refresh(as: device)
            #expect(all.contains(alone))
            #expect(shown == ["b.jpg"])
        }
    }

    /// The tag file is as an app without this rule, or another program, left it. Nobody does a thing but open the library once.
    @Test(arguments: Parting.allCases, ["08:00", nil])
    func RECORDS_56_1_holdsForAPhotoThatWasPrivateBefore(parting: Parting, changed: String?) async throws {
        try makePair()
        try folder.writeTagFile(
            in: "旅行",
            [written("a.jpg", size: 700, changed: changed.map(at), ["tags": [restricted.text, place.text]])])
        let list = try await folder.refresh().list
        #expect(try tags() == ["旅行/a.jpg": [restricted, place], "旅行/a.CR2": [restricted]])
        #expect(folder.writtenRecord("旅行/a.CR2")?["changed"] as? String == changed.map { stamp(at($0)) })
        #expect(list.paths == ["b.jpg", "旅行/a.jpg"])
        #expect(list["旅行/a.jpg"]?.otherTags == [])
        #expect(try folder.logLines(macBook).isEmpty)

        let alone = try part(Self.pairs[0], parting)
        let (all, shown) = try await refresh()
        #expect(all.contains(alone))
        #expect(shown == ["b.jpg"])
    }

    /// A drive brings the raw later, and does not download it, so nobody can read it.
    @Test func RECORDS_56_1_holdsForARawThatComesLaterAndIsNotDownloaded() async throws {
        let drive = TestCloudDrive(folder)
        try folder.photo("旅行/a.jpg", bytes: 700)
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        try folder.photo("旅行/a.CR2", bytes: 2100)
        try folder.setRights(0o000, of: "旅行/a.CR2")
        drive.setNotDownloaded(["旅行/a.CR2"])

        try await folder.refresh(in: drive)
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])
        try folder.remove("旅行/a.jpg")
        let items = try await folder.refresh(in: drive).list.items
        #expect(items.map(\.photo) == ["旅行/a.CR2"])
        #expect(items.filter(PhotoFilter(hiddenTags: [restricted]).matches).isEmpty)
    }

    /// The HEIC of an iPhone, the JPEG that somebody made of it, and the video, which is one item with the HEIC.
    @Test func RECORDS_56_1_givesAVideoTheTagsOfNoOtherPhotoOfItsName() async throws {
        for (ending, bytes) in [("HEIC", 700), ("jpg", 800), ("MOV", 2100)] {
            try folder.photo("旅行/a.\(ending)", bytes: bytes)
        }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        #expect(try tags() == ["旅行/a.jpg": [restricted]])
        #expect(try await refresh() == (all: ["旅行/a.HEIC", "旅行/a.jpg"], shown: ["旅行/a.HEIC"]))

        try folder.library().set("旅行/a.HEIC", at: at("09:05")) { $0.tags = [restricted] }
        try folder.library().set("旅行/a.jpg", at: at("09:10")) { $0.tags = [] }
        #expect(try await refresh().shown == ["旅行/a.jpg"])
        #expect(try tags() == ["旅行/a.HEIC": [restricted], "旅行/a.MOV": [restricted]])
    }

    /// A library that is watched starts no refresh for what the app writes itself, so it cannot wait for the next one.
    @Test func RECORDS_56_1_writesItWithTheChangeAndLogsNothingOfIt() throws {
        try makePair()
        try folder.photo("旅行/a.MOV", bytes: 3000)
        var library = try folder.library()
        try library.set("旅行/a.jpg", at: at("09:00")) {
            $0.tags = [place, restricted]
            $0.rating = 4
        }

        for (part, size) in [("旅行/a.CR2", 2100), ("旅行/a.MOV", 3000)] {
            #expect(try folder.allValues()[part] == RecordValues(tags: [restricted]))
            #expect(folder.writtenRecord(PhotoPath(part))?["size"] as? Int == size)
            #expect(folder.writtenRecord(PhotoPath(part))?["changed"] as? String == stamp(at("09:00")))
        }
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect(entries(lines.first).map { $0["filename"] as? String } == ["a.jpg"])

        let files = folder.allFiles
        for device in [macBook, iPhone] { try folder.bringUpToDate(as: device) }
        #expect(folder.allFiles == files)
    }

    /// The clock of another device can be ahead, and the time of a record never goes back. The raw can also have got its
    /// record in another folder, and no refresh has seen it beside the photo yet.
    @Test(arguments: [["07:00", "09:00"], ["11:00", "11:00"]], ["旅行", "匯入"])
    func RECORDS_56_1_keepsWhatTheRecordHas(changed: [String], in first: String) throws {
        try makePair()
        try folder.setModified("旅行/a.CR2", at("06:00"))
        let values: [String: Any] = [
            "modified": stamp(at("06:00")), "tags": ["相機|RAW"], "rating": 3, "x-agent": ["run": 3],
        ]
        try folder.writeTagFile(in: first, [written("a.CR2", size: 2100, changed: at(changed[0]), values)])
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }

        #expect(
            try folder.allValues() == [
                "旅行/a.jpg": RecordValues(tags: [restricted]),
                "旅行/a.CR2": RecordValues(tags: ["相機|RAW", restricted], rating: 3),
            ])
        #expect((folder.writtenRecord("旅行/a.CR2")?["x-agent"] as? [String: Int]) == ["run": 3])
        #expect(folder.writtenRecord("旅行/a.CR2")?["changed"] as? String == stamp(at(changed[1])))
    }

    // MARK: - It loses the tag

    @Test(arguments: [Parting.copiesIt, .movesIt, .deletesThePhoto, .movesThePhoto])
    func RECORDS_57_1_showsWhatIsPartedFromAPhotoThatIsNoLongerPrivate(parting: Parting) async throws {
        try makePair()
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted, place] }
        try folder.library().set("旅行/a.jpg", at: at("09:05")) { $0.rating = 2 }
        #expect(try tags()["旅行/a.CR2"] == [restricted])

        try folder.library().set("旅行/a.jpg", at: at("10:00")) { $0.tags = [place] }
        #expect(try tags() == ["旅行/a.jpg": [place]])
        #expect(entries(try folder.logLines(macBook).last).count == 1)
        #expect(try await refresh() == (all: ["b.jpg", "旅行/a.jpg"], shown: ["b.jpg", "旅行/a.jpg"]))

        let alone = try part(Self.pairs[0], parting)
        let (all, shown) = try await refresh()
        #expect(all.contains(alone))
        #expect(shown == all)
    }

    @Test func RECORDS_57_1_losesItWithAnUndo() async throws {
        try makePair()
        var library = try folder.library()
        let change = try #require(try library.set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] })
        #expect(try tags().count == 2)

        let undone = try library.undo(change.id, at: at("09:10"))
        #expect(try tags().isEmpty)
        #expect(try await refresh().shown == ["b.jpg", "旅行/a.jpg"])
        try library.undo(try #require(undone.undo).id, at: at("09:20"))
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])
    }

    /// The iPhone has an app without this rule, which takes the tag off the photo alone.
    private func takeOffOnTheIPhone() throws {
        var records = folder.writtenRecords(in: "旅行")
        for index in records.indices where records[index]["filename"] as? String == "a.jpg" {
            records[index]["tags"] = [place.text]
            records[index]["changed"] = stamp(at("10:00"))
        }
        try folder.writeTagFile(in: "旅行", records)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/a.jpg", size: 700, changed: at("10:00"),
                            before: ["tags": [restricted.text, place.text]], after: ["tags": [place.text]])
                    ])
            ])
    }

    @Test func RECORDS_57_1_losesWhatAnotherAppTookOffThePhoto() async throws {
        try makePair()
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted, place] }
        #expect(try tags()["旅行/a.CR2"] == [restricted])
        try takeOffOnTheIPhone()

        #expect(try await refresh().shown == ["b.jpg", "旅行/a.jpg"])
        #expect(try tags() == ["旅行/a.jpg": [place]])
    }

    /// The iPhone gives the tag, and the Mac, which has not heard of it, changes the photo after that (RECORDS-39.2). Or a
    /// person changes the photo, and another program then writes the tag into its record.
    @Test(arguments: [false, true])
    func RECORDS_57_1_losesATagOfWhichTheLastChangeSaysNothing(isOfAnotherProgram: Bool) async throws {
        try makePair(Self.pairs[1])
        let phone = try folder.copyOfLibrary()
        try folder.library().set("旅行/a.HEIC", at: at("10:00")) { $0.rating = 5 }
        if isOfAnotherProgram {
            var records = folder.writtenRecords(in: "旅行")
            records[0]["tags"] = [restricted.text]
            try folder.writeTagFile(in: "旅行", records)
        } else {
            try phone.library(as: iPhone).set("旅行/a.HEIC", at: at("09:55")) { $0.tags = [restricted] }
            try folder.take(iPhone, from: phone)
        }
        #expect(try await refresh().shown == ["b.jpg"])
        #expect(try tags() == ["旅行/a.HEIC": [restricted], "旅行/a.MOV": [restricted]])

        try folder.library().set("旅行/a.HEIC", at: at("11:00")) { $0.tags = [] }
        #expect(try tags().isEmpty)
        #expect(try await refresh().shown == ["b.jpg", "旅行/a.HEIC"])
    }

    /// The record of a raw that was deleted stays, and no person sees it. With the tag, it could still hide a copy.
    @Test(arguments: [true, false])
    func RECORDS_57_1_losesItWhereTheRawWasDeleted(byThisApp: Bool) async throws {
        try makePair()
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted, place] }
        try folder.remove("旅行/a.CR2")
        try await folder.refresh()
        #expect(try tags() == ["旅行/a.jpg": [restricted, place], "旅行/a.CR2": [restricted]])

        if byThisApp {
            try folder.library().set("旅行/a.jpg", at: at("10:00")) { $0.tags = [place] }
        } else {
            try takeOffOnTheIPhone()
            try await folder.refresh()
        }
        #expect(try tags() == ["旅行/a.jpg": [place]])
    }

    /// Another program gave one raw another private tag, and one the same as the photo gets, and says when, or does not.
    @Test(arguments: [nil, "08:00"])
    func RECORDS_57_1_keepsATagOfItsOwn(changed: String?) async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級", "私人"] }
        try makePair()
        try makePair(["旅行/c.jpg", "旅行/c.CR2"])
        try folder.writeTagFile(
            in: "旅行",
            [
                written("a.CR2", size: 2100, changed: changed.map(at), ["tags": ["私人", "相機|RAW"]]),
                written("c.CR2", size: 2100, changed: changed.map(at), ["tags": [restricted.text]]),
            ])
        var library = try folder.library()
        try library.change(["旅行/a.jpg", "旅行/c.jpg"], at: at("09:00")) { _, values in values.tags = [restricted] }
        #expect(try tags()["旅行/a.CR2"] == ["私人", "相機|RAW", restricted])
        #expect(try tags()["旅行/c.CR2"] == [restricted])

        try library.change(["旅行/a.jpg", "旅行/c.jpg"], at: at("10:00")) { _, values in values.tags = [] }
        for _ in 1...2 {
            #expect(try tags() == ["旅行/a.CR2": ["私人", "相機|RAW"], "旅行/c.CR2": [restricted]])
            try await folder.refresh()
        }
    }

    /// The first record of each of the two is read from the file that Lightroom wrote. That of the raw must not be read again.
    @Test func RECORDS_57_1_doesNotReadTheTagAgainFromAnXMPFile() async throws {
        try makePair()
        try folder.write(lightroomXMP(Carried(hierarchical: [restricted.text])), to: "旅行/a.xmp")
        try await folder.refresh()
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])

        try folder.library().set("旅行/a.jpg", at: at("10:00")) { $0.tags = [] }
        for _ in 1...2 {
            #expect(try tags().isEmpty)
            #expect(try await refresh().shown == ["b.jpg", "旅行/a.jpg"])
        }
    }

    /// The run moves both files, or gives the photo a tag where it is. The app can be closed, so nothing waits for a refresh.
    @Test(arguments: ["京都", "旅行"])
    func RECORDS_57_1_followsAPhotoInARunAndInItsUndo(new: String) async throws {
        try makePair()
        try folder.setTags([restricted])
        let report = try await folder.organize([["path": "旅行/a.jpg", "folder": new, "tags": [restricted.text]]])
        let secret = ["\(new)/a.jpg": [restricted], "\(new)/a.CR2": [restricted]]
        #expect(try tags() == secret)
        #expect(entries(try folder.logLines(macBook).last).count == 1)
        #expect(try await refresh() == (all: ["b.jpg", "\(new)/a.jpg"], shown: ["b.jpg"]))
        #expect(try tags() == secret)

        try folder.undo(try #require(report.run).id)
        #expect(try tags().isEmpty)
        #expect(try await refresh() == (all: ["b.jpg", "旅行/a.jpg"], shown: ["b.jpg", "旅行/a.jpg"]))
        #expect(try tags().isEmpty)
    }

    // MARK: - The tag list changes

    enum TagChange: CaseIterable { case renamed, merged, deleted }

    /// Writes a private photo and what is beside it, in a library in which nothing but its tag is restricted. The new path of
    /// that one is only restricted because the old one is.
    private func makePairWithATagToChange(_ pair: [String], isRawFirst: Bool = false) throws {
        try makePair(pair)
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.setTags([restricted, "分級|私人", place])
        if isRawFirst { try folder.library().set(PhotoPath(pair[1]), at: at("08:00")) { $0.tags = [restricted] } }
        try folder.library().set(PhotoPath(pair[0]), at: at("09:00")) { $0.tags = [restricted, place] }
    }

    /// Changes the tag in the tag list, and expects the photo and the other file to have what it is now. In the log, and so
    /// in the history that the app shows, the two are one.
    private func make(_ change: TagChange, _ pair: [String]) throws {
        var library = try folder.library()
        try library.editTagList(at: at("10:00")) { list in
            switch change {
            case .renamed: try list.rename(restricted, to: "秘密")
            case .merged: try list.merge(restricted, into: "分級|私人")
            case .deleted: try list.delete(restricted)
            }
        }
        let new: [TagPath] = change == .deleted ? [] : [change == .renamed ? "分級|秘密" : "分級|私人"]
        #expect(try tags()[pair[0]] == new + [place])
        #expect(try tags()[pair[1]] == (new.isEmpty ? nil : new))
        #expect(entries(try folder.logLines(macBook).last).count == 1)
    }

    @Test(arguments: TagChange.allCases, pairs)
    func RECORDS_60_1_followsThePhotoWhereTheTagChanges(change: TagChange, pair: [String]) async throws {
        try makePairWithATagToChange(pair)
        #expect(try tags()[pair[1]] == [restricted])
        try make(change, pair)

        // As before, it goes with the photo's.
        try folder.library().set(PhotoPath(pair[0]), at: at("11:00")) { $0.tags = [place] }
        #expect(try tags() == [pair[0]: [place]])
        let files = folder.allFiles
        for device in [macBook, iPhone] { try folder.bringUpToDate(as: device) }
        #expect(folder.allFiles == files)
    }

    /// A person gave the raw the tag before its photo got it.
    @Test(arguments: TagChange.allCases)
    func RECORDS_60_1_followsThePhotoWhereTheRawHadTheTagFirst(change: TagChange) async throws {
        try makePairWithATagToChange(Self.pairs[0], isRawFirst: true)
        try make(change, Self.pairs[0])
        let changed = try tags()
        for _ in 1...2 { try await folder.refresh() }
        #expect(try tags() == changed)
    }

    @Test(arguments: TagChange.allCases)
    func RECORDS_60_1_followsThePhotoWhereTheRawWasDeleted(change: TagChange) async throws {
        try makePairWithATagToChange(Self.pairs[0])
        try folder.remove("旅行/a.CR2")
        try await folder.refresh()
        #expect(try tags()["旅行/a.CR2"] == [restricted])
        try make(change, Self.pairs[0])
    }

    /// The raw is an item of its own then, and its change one of the log like every other, which can be undone.
    @Test func RECORDS_60_1_logsTheChangeOfARawWhosePhotoIsGone() async throws {
        try makePairWithATagToChange(Self.pairs[0])
        try folder.remove("旅行/a.jpg")
        try await folder.refresh()
        var library = try folder.library()
        try library.editTagList(at: at("10:00")) { try $0.delete(restricted) }
        #expect(try tags()["旅行/a.CR2"] == nil)

        try folder.undo(try #require(try folder.library().loggedChanges().last).id, at: at("10:10"))
        #expect(try tags()["旅行/a.CR2"] == [restricted])
    }

    /// No refresh comes in between, so the raw still has a tag that its photo has lost.
    @Test func RECORDS_60_1_renamesNoTagThatAnotherAppTookOffThePhoto() async throws {
        try makePair()
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.setTags([restricted, place])
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted, place] }
        #expect(try tags()["旅行/a.CR2"] == [restricted])
        try takeOffOnTheIPhone()

        var library = try folder.library()
        try library.editTagList(at: at("10:10")) { try $0.rename(restricted, to: "秘密") }

        #expect(try tags() == ["旅行/a.jpg": [place]])
        let list = try await folder.refresh().list
        let filter = PhotoFilter(hiddenTags: try folder.library().rules.restrictedTags)
        #expect(filter.hiddenTags.contains("分級|秘密"))
        #expect(sorted(list.items.filter(filter.matches)) == ["b.jpg", "旅行/a.jpg"])
    }

    // MARK: - It keeps what is its own

    /// What a raw or a video has of its own, with a private tag that is not the photo's.
    static let own = RecordValues(tags: ["相機|RAW", "私人"], title: "清水寺", rating: 3)

    /// Writes these values into the tag file, as another program or a conversion does, so that no log tells of them.
    private func writeOwn(_ part: PhotoPath) throws {
        let values: [String: Any] = [
            "tags": Self.own.tags.map(\.text), "title": Self.own.title, "rating": 3, "x-agent": ["run": 3],
        ]
        try folder.writeTagFile(in: part.folder, [written(part.filename, size: 2100, changed: at("08:00"), values)])
    }

    /// Expects on both devices, each time after two refreshes, this record of the raw or the video, and only these log lines.
    private func expect(
        _ values: RecordValues, changed: String, at path: String, on phone: TestFolder, lines: (mac: Int, phone: Int)
    ) async throws {
        for (library, device) in [(phone, iPhone), (folder, macBook)] {
            for _ in 1...2 {
                let list = try await library.refresh(as: device).list
                let shown = sorted(list.items.filter(PhotoFilter(hiddenTags: [restricted]).matches))
                #expect(shown.contains(path) != values.tags.contains(restricted) || list[path] == nil)
            }
            let record = try library.library(as: device).record(of: PhotoPath(path))
            #expect(record?.values == values)
            #expect(record?.changed == at(changed))
            #expect(try library.logLines(macBook).count == lines.mac)
            #expect(try library.logLines(iPhone).count == lines.phone)
        }
    }

    /// What the drive brings after the tag file of the old folder: the tag file of the new one, and last the raw. Or the raw, and
    /// last the tag file, as another version of the one that the device has written by then.
    enum Rest: CaseIterable { case tagFileFirst, rawFirst }

    /// Somebody moves the raw or the video alone in Finder, which is one step, or also gives it another name. The other device
    /// then has it beside its photo for a while, and no record of it. The photo can lose its tag there meanwhile.
    @Test(arguments: pairs + [["旅行/a.CR2", "旅行/a.MOV"]], Rest.allCases.flatMap { [($0, false), ($0, true)] })
    func RECORDS_62_1_keepsWhatARawHasThatIsMovedAlone(pair: [String], how: (rest: Rest, isTakenOff: Bool)) async throws
    {
        let (photo, part) = (PhotoPath(pair[0]), PhotoPath(pair[1]))
        let moved = part.filename == "a.MOV" ? "匯出/a.MOV" : "匯出/夜景.CR2"
        let (old, new) = (folder.tagFile(in: "旅行"), folder.tagFile(in: "匯出"))
        try makePair(pair)
        try folder.setRules { $0.restrictedTags = ["分級", "私人"] }
        try writeOwn(part)
        try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set(photo, at: at("09:30")) { $0.rating = 4 }
        let phone = try folder.copyOfLibrary()
        let drive = TestCloudDrive(phone)
        try folder.move(pair[1], to: moved)
        try await folder.refresh()

        try phone.write(try #require(folder.text(old)), to: old)
        try await phone.refresh(as: iPhone)
        #expect(try phone.allValues()[pair[1]] == RecordValues(tags: [restricted]))
        if how.isTakenOff { try phone.library(as: iPhone).set(photo, at: at("10:00")) { $0.tags = [] } }
        switch how.rest {
        case .tagFileFirst:
            try phone.write(try #require(folder.text(new)), to: new)
            try await phone.refresh(as: iPhone)
            try phone.move(pair[1], to: moved)
        case .rawFirst:
            try phone.move(pair[1], to: moved)
            try await phone.refresh(as: iPhone)
            drive.keep(try #require(folder.text(new)), asVersion: "v1", of: new)
        }
        try await phone.refresh(as: iPhone, in: drive)

        if how.isTakenOff { try folder.take(iPhone, from: phone) }
        for file in [old, new] { try folder.write(try #require(phone.text(file)), to: file) }
        var values = Self.own
        if !how.isTakenOff { values.tags.append(restricted) }
        try await expect(
            values, changed: how.isTakenOff ? "10:00" : "09:30", at: moved, on: phone,
            lines: (2, how.isTakenOff ? 1 : 0))
        for library in [phone, folder] {
            let agent = library.writtenRecord(PhotoPath(moved))?["x-agent"] as? [String: Any]
            #expect(agent?["run"] as? Int == 3)
        }
    }

    /// Somebody moves the raw from a folder of its own beside its private photo. The drive brings the other device the new file
    /// before it takes the old one away, and the library is refreshed while both are there.
    @Test(arguments: [true, false], [true, false])
    func RECORDS_62_1_keepsWhatARawHasThatIsMovedToItsPhoto(isFromTheApp: Bool, isOldFileGoneFirst: Bool) async throws {
        let (from, part) = (PhotoPath("匯出/a.CR2"), PhotoPath("旅行/a.CR2"))
        let (old, new) = (folder.tagFile(in: "匯出"), folder.tagFile(in: "旅行"))
        try makePair(["旅行/a.jpg", from.path])
        try folder.setRules { $0.restrictedTags = ["分級", "私人"] }
        if isFromTheApp {
            try folder.library().set(from, at: at("08:00")) { $0 = Self.own }
        } else {
            try writeOwn(from)
        }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        let phone = try folder.copyOfLibrary()
        let drive = TestCloudDrive(phone)
        try folder.move(from.path, to: part.path)
        try await folder.refresh()

        try phone.copy(from.path, to: part.path)
        try await phone.refresh(as: iPhone)
        #expect(try phone.allValues()[part.path] == RecordValues(tags: [restricted]))
        if isOldFileGoneFirst {
            try phone.remove(from.path)
            try await phone.refresh(as: iPhone)
        }
        try phone.write(try #require(folder.text(old)), to: old)
        drive.keep(try #require(folder.text(new)), asVersion: "v1", of: new)
        try await phone.refresh(as: iPhone, in: drive)
        if !isOldFileGoneFirst { try phone.remove(from.path) }
        try await phone.refresh(as: iPhone)

        for file in [old, new] { try folder.write(try #require(phone.text(file)), to: file) }
        var values = Self.own
        values.tags.append(restricted)
        try await expect(values, changed: "09:00", at: part.path, on: phone, lines: (isFromTheApp ? 2 : 1, 0))
    }

    /// What one device knows of a raw, and the other one does not: a private tag that a person gave it there, values that another
    /// program wrote, another rating than the one that both know, that besides a title which a person gave it on the other device,
    /// or that a person said of it that it is not restricted.
    enum News: CaseIterable { case aTag, aRecordWithoutALog, aRating, aRatingBesideATitle, anAnswer }

    /// The other device makes the photo private before it has heard of that. Then the log comes, or the tag file as another
    /// version.
    @Test(arguments: News.allCases)
    func RECORDS_62_1_keepsWhatAnotherDeviceKnowsOfARaw(news: News) async throws {
        let (part, tagFile) = (PhotoPath("旅行/a.CR2"), folder.tagFile(in: "旅行"))
        try makePair()
        try folder.setRules { $0.restrictedTags = ["分級", "私人"] }
        let bothKnowIt = [.aRating, .aRatingBesideATitle].contains(news)
        if bothKnowIt { try writeOwn(part) }
        let phone = try folder.copyOfLibrary()
        let drive = TestCloudDrive(phone)
        var values = Self.own
        switch news {
        case .aTag:
            values = RecordValues(tags: ["私人"])
            try folder.library().set(part, at: at("08:30")) { $0 = values }
        case .aRecordWithoutALog: try writeOwn(part)
        case .aRating, .aRatingBesideATitle:
            values.rating = 5
            try folder.library().set(part, at: at("08:30")) { $0.rating = 5 }
            guard news == .aRatingBesideATitle else { break }
            values.title = "音羽山"
            try phone.library(as: iPhone).set(part, at: at("08:40")) { $0.title = "音羽山" }
        case .anAnswer:
            try folder.library().set(part, at: at("08:30")) { $0.isNotRestricted = true }
            values = RecordValues()  // In doubt it is hidden, as where the newer record wins as a whole.
        }
        try phone.library(as: iPhone).set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try phone.library(as: iPhone).set("旅行/a.jpg", at: at("09:10")) { $0.rating = 4 }
        #expect(try phone.allValues()[part.path]?.rating == (bothKnowIt ? 3 : 0))
        try phone.writeTagFile(
            in: "旅行",
            phone.writtenRecords(in: "旅行").map { record in
                let isOfTheRaw = record["filename"] as? String == part.filename
                return isOfTheRaw ? record.merging(["x-people": ["小明"]]) { one, _ in one } : record
            })

        if news == .aRecordWithoutALog {
            drive.keep(try #require(folder.text(tagFile)), asVersion: "v1", of: tagFile)
        } else {
            try phone.take(macBook, from: folder)
        }
        try await phone.refresh(as: iPhone, in: drive)
        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])
        var both = values
        both.tags.append(restricted)
        try await expect(
            both, changed: "09:00", at: part.path, on: phone,
            lines: (news == .aRecordWithoutALog ? 0 : 1, news == .aRatingBesideATitle ? 3 : 2))
        for library in [phone, folder] { #expect(library.writtenRecord(part)?["x-people"] as? [String] == ["小明"]) }

        try folder.library().set("旅行/a.jpg", at: at("10:00")) { $0.tags = [] }
        #expect(try folder.library().values(of: part) == values)
    }

    /// A person gives the raw a private tag of its own, and another device, which has not heard of it, a rating. The drive brings
    /// the tag file of that device as another version, and its log only later.
    @Test(arguments: [false, true])
    func RECORDS_62_1_keepsAPrivateTagUntilTheLogHasCome(isTakenOffThePhoto: Bool) async throws {
        let (photo, part, tagFile) = (PhotoPath("旅行/a.jpg"), PhotoPath("旅行/a.CR2"), folder.tagFile(in: "旅行"))
        try makePair()
        try folder.setRules { $0.restrictedTags = ["分級", "私人"] }
        let (phone, drive) = (try folder.copyOfLibrary(), TestCloudDrive(folder))
        try folder.library().set(part, at: at("08:30")) { $0.tags = ["私人"] }
        try phone.library(as: iPhone).set(part, at: at("08:40")) { $0.rating = 3 }
        try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }

        drive.keep(try #require(phone.text(tagFile)), asVersion: "v1", of: tagFile)
        for _ in 1...2 { try await folder.refresh(in: drive) }
        if isTakenOffThePhoto { try folder.library().set(photo, at: at("10:00")) { $0.tags = [] } }
        var values = RecordValues(tags: isTakenOffThePhoto ? ["私人"] : ["私人", restricted])
        func expectThem() throws {
            let record = try folder.library().record(of: part)
            #expect(record?.values == values)
            #expect(record?.changed == at(isTakenOffThePhoto ? "10:00" : "09:00"))
        }
        try expectThem()

        try folder.take(iPhone, from: phone)
        for _ in 1...2 { try await folder.refresh() }
        values.rating = 3
        try expectThem()
    }

    /// A person clears the raw, and then the photo gets the tag. The drive keeps an old version of the tag file, with all that
    /// the raw had. Or it brings another device, which knows what the raw had, the new tag file, and the log only after a refresh.
    /// Or that device gives the photo the tag, and then the log comes.
    enum Late: CaseIterable { case anOldVersion, theLog, theLogAfterItsOwnTag }

    @Test(arguments: Late.allCases)
    func RECORDS_62_1_bringsNothingBackThatAPersonTookOffARaw(late: Late) async throws {
        let (part, tagFile) = (PhotoPath("旅行/a.CR2"), folder.tagFile(in: "旅行"))
        try makePair()
        try folder.setRules { $0.restrictedTags = ["分級", "私人"] }
        try folder.library().set(part, at: at("08:00")) { $0 = Self.own }
        let phone = try folder.copyOfLibrary()
        let (drive, old) = (TestCloudDrive(phone), try #require(phone.text(tagFile)))
        try folder.library().set(part, at: at("08:30")) { $0 = RecordValues() }
        if late == .theLogAfterItsOwnTag {
            try phone.library(as: iPhone).set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        } else {
            try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
            try phone.write(try #require(folder.text(tagFile)), to: tagFile)
        }

        if late == .theLog { try await phone.refresh(as: iPhone) }
        try phone.take(macBook, from: folder)
        if late == .anOldVersion { drive.keep(old, asVersion: "v1", of: tagFile) }
        for _ in 1...2 { try await phone.refresh(as: iPhone, in: drive) }
        let record = try phone.library(as: iPhone).record(of: part)
        #expect(record?.values == RecordValues(tags: [restricted]))
        #expect(record?.changed == at("09:00"))
    }

    /// What a drive keeps as other versions of the tag file, while the raw has a record that only follows its photo: the values of
    /// the raw, where nothing states a time; these, and a record that only followed the photo before; these, where a person gave
    /// the raw one of them while it had the tag already; or the values of another raw, which was at this place before.
    enum Kept: CaseIterable { case valuesWithoutATime, alsoWhatFollowedBefore, valuesOfAPrivateRaw, valuesOfAnotherRaw }

    @Test(arguments: Kept.allCases)
    func RECORDS_62_1_takesWhatIsOfThisRawAndDoesNotFollow(kept: Kept) async throws {
        let (photo, part, tagFile) = (PhotoPath("旅行/a.jpg"), PhotoPath("旅行/a.CR2"), folder.tagFile(in: "旅行"))
        let (old, drive) = (try TestFolder(), TestCloudDrive(folder))
        let own: [String: Any] = ["tags": ["相機|RAW"], "title": "清水寺", "rating": 3]
        var values = RecordValues(tags: ["相機|RAW", restricted], title: "清水寺", rating: 3)
        try makePair()
        try folder.setRules { $0.restrictedTags = ["分級"] }
        switch kept {
        case .valuesWithoutATime:
            try old.writeTagFile(in: "旅行", [written(part.filename, size: 2100, own)])
            try folder.writeTagFile(in: "旅行", [written(photo.filename, size: 700, ["tags": [restricted.text]])])
            try await folder.refresh()
        case .alsoWhatFollowedBefore:
            try old.writeTagFile(in: "旅行", [written(part.filename, size: 2100, changed: at("08:00"), own)])
            try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }
            drive.keep(try #require(folder.text(tagFile)), asVersion: "v2", of: tagFile)
            try folder.library().set(photo, at: at("09:30")) { $0.tags = [restricted, "分級|私人"] }
            values.tags.append("分級|私人")
        case .valuesOfAPrivateRaw:
            try old.writeTagFile(in: "旅行", [written(part.filename, size: 2100, changed: at("08:30"), own)])
            try folder.library().set(photo, at: at("08:00")) { $0.tags = [restricted] }
            try folder.library().set(part, at: at("08:10")) { $0.rating = 3 }
            try folder.library().set(photo, at: at("09:30")) { $0.tags = [restricted, "分級|私人"] }
            values.tags.append("分級|私人")
        case .valuesOfAnotherRaw:
            try old.photo(part.path, bytes: 3000)
            try old.library(as: iPhone).set(part, at: at("08:00")) { $0 = values }
            try folder.library().set(photo, at: at("09:30")) { $0.tags = [restricted] }
            values = RecordValues(tags: [restricted])
        }
        #expect(try folder.library().values(of: part)?.title == "")

        drive.keep(try #require(old.text(tagFile)), asVersion: "v1", of: tagFile)
        for _ in 1...2 { try await folder.refresh(in: drive) }
        let record = try folder.library().record(of: part)
        #expect(record?.values == values)
        #expect(record?.changed == (kept == .valuesWithoutATime ? nil : at("09:30")))
    }

    /// What another program does with the record of a raw that got its values in the app: it takes the title off, and then the
    /// photo gets the tag; or the photo has it, and the program leaves the raw this tag alone, at a time of its own; or it takes
    /// all off a raw whose photo was never private, and gives both files one time.
    enum Edit: CaseIterable { case takesTheTitleOff, leavesTheTagAlone, givesBothOneTime }

    @Test(arguments: Edit.allCases)
    func RECORDS_62_1_leavesARecordThatAnotherProgramWrote(edit: Edit) async throws {
        try makePair()
        try folder.library().set("旅行/a.CR2", at: at("08:00")) { $0 = Self.own }
        func write(_ raw: RecordValues, at time: String, _ others: [[String: Any]] = []) throws {
            let values: [String: Any] = ["tags": raw.tags.map(\.text), "rating": raw.rating]
            try folder.writeTagFile(in: "旅行", others + [written("a.CR2", size: 2100, changed: at(time), values)])
        }
        var (values, changed) = (RecordValues(), "09:00")
        switch edit {
        case .takesTheTitleOff:
            values = RecordValues(tags: Self.own.tags, rating: 3)
            try write(values, at: "08:30")
            try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
            values.tags.append(restricted)
        case .leavesTheTagAlone:
            try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
            (values.tags, changed) = ([restricted], "09:30")
            try write(values, at: changed, [try #require(folder.writtenRecord("旅行/a.jpg"))])
        case .givesBothOneTime:
            try write(values, at: changed, [written("a.jpg", size: 700, changed: at(changed), ["tags": [place.text]])])
        }

        for _ in 1...2 { try await folder.refresh() }
        let record = try folder.library().record(of: "旅行/a.CR2")
        #expect(record?.values == values)
        #expect(record?.changed == at(changed))
    }

    // MARK: - Its record is gone

    /// Somebody copied the raw, looked, and then deleted the first one, so that the copy has its record now. Or another
    /// program takes the tag off the photo, and deletes the other record.
    @Test(arguments: [false, true])
    func PHOTOLIST_37_3_knowsAPhotoWhoseRawHasNoRecordAnyMore(byAnotherProgram: Bool) async throws {
        try makePair()
        if !byAnotherProgram { try folder.copy("旅行/a.CR2", to: "桌面/a.CR2") }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])

        if byAnotherProgram {
            try folder.writeTagFile(
                in: "旅行", [written("a.jpg", size: 700, changed: at("10:00"), ["tags": [place.text]])])
        } else {
            try folder.remove("旅行/a.CR2")
        }
        for _ in 1...2 {
            let list = try await folder.refresh().list
            #expect(list["旅行/a.jpg"]?.record == .values(RecordValues(tags: [byAnotherProgram ? place : restricted])))
            #expect(
                try tags()
                    == (byAnotherProgram
                        ? ["旅行/a.jpg": [place]] : ["旅行/a.jpg": [restricted], "桌面/a.CR2": [restricted]]))
        }
    }

    /// The drive brings a tag file without the record of the raw, which somebody has moved away by then.
    @Test func PHOTOLIST_37_3_doesNotKnowARawThatIsAwayWithoutItsRecord() async throws {
        try makePair()
        let photo = written("a.jpg", size: 700, changed: at("08:00"), ["tags": [restricted.text]])
        try folder.writeTagFile(in: "旅行", [photo])
        try await folder.refresh()
        #expect(try tags()["旅行/a.CR2"] == [restricted])

        try folder.move("旅行/a.CR2", to: "匯出/a.CR2")
        try folder.writeTagFile(in: "旅行", [photo])
        for _ in 1...2 { #expect(try await refresh().shown == ["b.jpg"]) }
    }

    /// Another device moves the raw away from its photo. The drive brings first that it is gone from there, and that its record
    /// is, at once or with a refresh in between, then the raw, and its record last.
    @Test(arguments: pairs, [true, false])
    func PHOTOLIST_37_3_doesNotKnowARawWhoseRecordComesAfterIt(pair: [String], isGoneAtOnce: Bool) async throws {
        let (moved, isPrivate) = ("京都/\(PhotoPath(pair[1]).filename)", RecordValues(tags: [restricted]))
        try makePair(pair)
        try folder.library().set(PhotoPath(pair[0]), at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        let phone = try folder.copyOfLibrary()
        try phone.move(pair[1], to: moved)
        try await phone.refresh(as: iPhone)

        func expect(_ raw: ItemRecord?) async throws {
            for _ in 1...2 {
                let list = try await folder.refresh().list
                #expect(list[pair[0]]?.record == .values(isPrivate))
                #expect(list[moved]?.record == raw)
            }
        }
        try folder.remove(pair[1])
        if !isGoneAtOnce { try await expect(nil) }
        try folder.write(try #require(phone.text(phone.tagFile(in: "旅行"))), to: folder.tagFile(in: "旅行"))
        try await expect(nil)
        try phone.move(moved, away: folder)
        try await expect(.unreadable)
        try folder.write(try #require(phone.text(phone.tagFile(in: "京都"))), to: folder.tagFile(in: "京都"))
        try await expect(.values(isPrivate))

        try folder.library().set(PhotoPath(pair[0]), at: at("10:00")) { $0.tags = [] }
        #expect(try await refresh().shown == ["b.jpg", pair[0]])
    }

    /// A drive brings a move file by file, the old raw goes last, and a refresh comes before that. The raw at the new place has
    /// the tag from its photo by then, so the old record stays, with a tag that nobody can take off.
    @Test(arguments: pairs)
    func PHOTOLIST_39_2_looksLikeARawThatIsGoneOnlyByItsMainFile(pair: [String]) async throws {
        try makePair(pair)
        let new = pair.map { "匯出/\(PhotoPath($0).filename)" }
        try folder.library().set(PhotoPath(pair[0]), at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        try folder.move(pair[0], to: new[0])
        try folder.copy(pair[1], to: new[1])
        try await folder.refresh()
        try folder.remove(pair[1])
        #expect(try await refresh() == (all: ["b.jpg", new[0]], shown: ["b.jpg"]))

        try folder.library().set(PhotoPath(new[0]), at: at("10:00")) { $0.tags = [] }
        for _ in 1...2 { #expect(try await refresh().shown == ["b.jpg", new[0]]) }
    }

    // MARK: - Its photo is gone

    /// Somebody deleted the photo while no app had this rule. Its record is still there, and the raw or the video can have a
    /// first record, which was read from an `.xmp` file and states no time.
    @Test(arguments: [false, true], pairs)
    func RECORDS_59_1_hidesARawWhosePhotoIsGone(hasFirstRecord: Bool, pair: [String]) async throws {
        let (photo, part) = (PhotoPath(pair[0]), PhotoPath(pair[1]))
        try folder.setTags([restricted])
        try folder.photo(pair[1], bytes: 2100)
        try folder.writeTagFile(
            in: "旅行",
            [written(photo.filename, size: 700, changed: at("08:00"), ["tags": [restricted.text]])]
                + (hasFirstRecord ? [written(part.filename, size: 2100, changed: nil, ["rating": 3])] : []))
        #expect(try await refresh() == (all: [pair[1]], shown: []))
        #expect(try folder.library().values(of: part)?.rating == (hasFirstRecord ? 3 : 0))

        // A person can show it, for good, also where the record of the photo is the later one again.
        try folder.library().set(part, at: at("09:00")) { $0.tags = [] }
        for _ in 1...2 { #expect(try await refresh().shown == [pair[1]]) }
        var library = try folder.library()
        try library.editTagList(at: at("10:00")) { try $0.rename(restricted, to: "秘密") }
        try await folder.refresh()
        #expect(try tags() == [pair[0]: ["分級|秘密"]])
    }

    /// A drive brings the tag file first, then the raw, and the photo last.
    @Test func RECORDS_59_1_hidesARawThatComesBeforeItsPhoto() async throws {
        let mac = try TestFolder()
        try mac.setRules { $0.restrictedTags = ["分級"] }
        try mac.photo("旅行/a.jpg", bytes: 700)
        try mac.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        for file in ["旅行/_photocase.json", mac.logFile(macBook)] {
            try folder.write(try #require(mac.text(file)), to: file)
        }

        try folder.photo("旅行/a.CR2", bytes: 2100)
        #expect(try await refresh(as: iPhone) == (all: ["旅行/a.CR2"], shown: []))
        try folder.photo("旅行/a.jpg", bytes: 700)
        #expect(try await refresh(as: iPhone) == (all: ["旅行/a.jpg"], shown: []))
        try folder.library().set("旅行/a.jpg", at: at("10:00")) { $0.tags = [] }
        #expect(try await refresh() == (all: ["旅行/a.jpg"], shown: ["旅行/a.jpg"]))
        #expect(try tags().isEmpty)
    }
}
