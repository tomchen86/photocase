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

    @Test(arguments: Parting.allCases, pairs)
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

    /// The tag file is as an app without this rule left it. Nobody does a thing but open the library once.
    @Test(arguments: Parting.allCases)
    func RECORDS_56_1_holdsForAPhotoThatWasPrivateBefore(parting: Parting) async throws {
        try makePair()
        try folder.writeTagFile(
            in: "旅行",
            [written("a.jpg", size: 700, changed: at("08:00"), ["tags": [restricted.text, place.text]])])
        let list = try await folder.refresh().list
        #expect(try tags() == ["旅行/a.jpg": [restricted, place], "旅行/a.CR2": [restricted]])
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
    private func makePairWithATagToChange(_ pair: [String]) throws {
        try makePair(pair)
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.setTags([restricted, "分級|私人", place])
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

    @Test(arguments: TagChange.allCases)
    func RECORDS_60_1_followsThePhotoWhereTheRawWasDeleted(change: TagChange) async throws {
        try makePairWithATagToChange(Self.pairs[0])
        try folder.remove("旅行/a.CR2")
        try await folder.refresh()
        #expect(try tags()["旅行/a.CR2"] == [restricted])
        try make(change, Self.pairs[0])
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

    // MARK: - It goes where its photo goes

    /// What somebody does in Finder with a private photo and the raw beside it, both of which the library has a copy of.
    enum Step: CaseIterable { case movesBoth, renamesBoth, deletesBoth, deletesTheRaw }

    /// Writes a private photo with its raw, and a copy of both.
    private func makeCopy() throws {
        try makePair()
        for file in Self.pairs[0] { try folder.copy(file, to: "備份/\(PhotoPath(file).filename)") }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
    }

    /// Moves the private photo and its raw. The new path is without the ending.
    private func movePair(to new: String) throws {
        for ending in ["jpg", "CR2"] { try folder.move("旅行/a.\(ending)", to: "\(new).\(ending)") }
    }

    /// A person has rated the copy, or has said that it is not private. What becomes of the other photo changes nothing there.
    @Test(arguments: Step.allCases, [false, true])
    func RECORDS_58_1_givesNothingToTheRawOfACopy(step: Step, isNotRestricted: Bool) async throws {
        try makeCopy()
        try folder.library().set("備份/a.jpg", at: at("09:10")) {
            if isNotRestricted { $0.isNotRestricted = true } else { $0.rating = 2 }
        }
        try await folder.refresh()
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])

        var photo: PhotoPath? = "旅行/a.jpg"
        switch step {
        case .movesBoth:
            try movePair(to: "匯出/a")
            photo = "匯出/a.jpg"
        case .renamesBoth:
            try movePair(to: "旅行/x")
            photo = "旅行/x.jpg"
        case .deletesBoth:
            for file in Self.pairs[0] { try folder.remove(file) }
            photo = nil
        case .deletesTheRaw: try folder.remove("旅行/a.CR2")
        }
        for _ in 1...2 {
            #expect(try await folder.refresh().report.upToDate.notMoved.isEmpty)
            #expect(try await refresh().shown == (isNotRestricted ? ["b.jpg", "備份/a.jpg"] : ["b.jpg"]))
            #expect(try tags()["備份/a.CR2"] == nil)
        }

        guard let photo else { return }
        try folder.library().set(photo, at: at("10:00")) { $0.tags = [] }
        for _ in 1...2 {
            let (all, shown) = try await refresh()
            #expect(shown == all)
            #expect(try tags().isEmpty)
        }
    }

    /// Another program has rated the raw itself.
    @Test func RECORDS_58_1_takesAlongWhatTheRawHasOfItsOwn() async throws {
        try folder.writeTagFile(in: "旅行", [written("a.CR2", size: 2100, changed: at("08:00"), ["rating": 3])])
        try makeCopy()
        try folder.library().set("備份/a.jpg", at: at("09:10")) { $0.isNotRestricted = true }
        let own = RecordValues(tags: [restricted], rating: 3)
        #expect(try folder.allValues()["旅行/a.CR2"] == own)

        try movePair(to: "匯出/a")
        #expect(try await folder.refresh().report.upToDate.notMoved.isEmpty)
        #expect(try await refresh().shown == ["b.jpg", "備份/a.jpg"])
        #expect(try folder.allValues()["匯出/a.CR2"] == own)
    }

    /// Only a person can say which of the two the photo is. That is one question, and not one for each file.
    @Test(arguments: [true, false])
    func RECORDS_58_1_asksOnlyAboutThePhoto(isPrivate: Bool) async throws {
        try makeCopy()
        #expect(try tags()["旅行/a.CR2"] == [restricted])
        if !isPrivate { try folder.library().set("旅行/a.jpg", at: at("09:10")) { $0.tags = [] } }
        try await folder.refresh()
        try movePair(to: "匯出/a")

        for _ in 1...2 {
            let refreshed = try await folder.refresh()
            #expect(refreshed.report.upToDate.notMoved.map(\.record) == ["旅行/a.jpg"])
            #expect(refreshed.list.paths == ["b.jpg", "備份/a.jpg", "匯出/a.jpg"])
            #expect(refreshed.list.items.allSatisfy { $0.record == .none })
        }
    }

    /// Somebody copied the raw alone, as for another program.
    @Test func RECORDS_58_1_findsTheRawThatIsBesideItsPhoto() async throws {
        try makePair()
        try folder.copy("旅行/a.CR2", to: "桌面/a.CR2")
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])

        try movePair(to: "匯出/a")
        #expect(try await folder.refresh().report.upToDate.notMoved.isEmpty)
        #expect(try tags() == ["匯出/a.jpg": [restricted], "匯出/a.CR2": [restricted]])
    }

    /// A camera that writes every raw with one size took both photos in one second.
    private func makeBurst() throws {
        let shot = utc("2026-08-14T15:30:05.000Z")
        for (name, bytes) in [("a", 700), ("b", 701)] {
            try folder.photo("旅行/\(name).jpg", bytes: bytes, modified: shot)
            try folder.photo("旅行/\(name).CR2", bytes: 2100, modified: shot)
        }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
    }

    @Test func RECORDS_58_1_givesNothingToTheRawOfAnotherPhoto() async throws {
        try makeBurst()
        #expect(try tags() == ["旅行/a.jpg": [restricted], "旅行/a.CR2": [restricted]])

        for file in Self.pairs[0] { try folder.remove(file) }
        for _ in 1...2 {
            #expect(try await folder.refresh().report.upToDate.notMoved.isEmpty)
            #expect(try await refresh() == (all: ["旅行/b.jpg"], shown: ["旅行/b.jpg"]))
        }
        #expect(try folder.library().values(of: "旅行/b.CR2") == nil)
    }

    @Test func RECORDS_58_1_findsTheRawThatWentWithItsPhoto() async throws {
        try makeBurst()
        try movePair(to: "秘密/x")

        #expect(try await refresh() == (all: ["旅行/b.jpg", "秘密/x.jpg"], shown: ["旅行/b.jpg"]))
        #expect(try tags() == ["秘密/x.jpg": [restricted], "秘密/x.CR2": [restricted]])
        #expect(folder.writtenRecords(in: "旅行").isEmpty)
    }

    /// What is left of a photo that had both is one item, and the raw in it is no other photo.
    @Test(arguments: [true, false])
    func RECORDS_58_1_findsTheVideoBesideTheRaw(isPrivate: Bool) async throws {
        try makePair()
        try folder.photo("旅行/a.MOV", bytes: 2900)
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        if !isPrivate { try folder.library().set("旅行/a.jpg", at: at("09:10")) { $0.tags = [] } }
        try movePair(to: "匯出/x")
        try folder.move("旅行/a.MOV", to: "匯出/x.MOV")
        try folder.remove("匯出/x.jpg")

        for _ in 1...2 { #expect(try await refresh().shown == (isPrivate ? ["b.jpg"] : ["b.jpg", "匯出/x.CR2"])) }
        let parts = ["匯出/x.CR2": [restricted], "匯出/x.MOV": [restricted]]
        #expect(try tags().filter { $0.key != "旅行/a.jpg" } == (isPrivate ? parts : [:]))
    }

    /// Somebody moves the raw to where another photo has the name of its own one, such as an export. One that has a tag of its
    /// own is found wherever it is, and whatever it is called there.
    @Test(arguments: ["相機|RAW", "分級|限制級"] as [TagPath])
    func RECORDS_58_1_findsTheRawBesideAnotherPhoto(own: TagPath) async throws {
        try makePair()
        try folder.photo("旅行/c.jpg", bytes: 710)
        try folder.photo("旅行/c.CR2", bytes: 2110)
        for (name, bytes) in [("a", 800), ("d", 810)] { try folder.photo("匯出/\(name).jpg", bytes: bytes) }
        try folder.library().set("旅行/c.jpg", at: at("08:00")) { $0.rating = 2 }
        try folder.library().set("旅行/c.CR2", at: at("08:00")) { $0.tags = [own] }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.move("旅行/a.CR2", to: "匯出/a.CR2")
        try folder.move("旅行/c.CR2", to: "匯出/d.CR2")

        #expect(
            try await refresh().shown
                == (own == restricted ? ["b.jpg", "旅行/c.jpg"] : ["b.jpg", "匯出/d.jpg", "旅行/c.jpg"]))
        #expect(try tags() == ["旅行/a.jpg": [restricted], "匯出/a.CR2": [restricted], "匯出/d.CR2": [own]])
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

    /// Somebody moves the raw to another photo and gives it the name of that one. Nothing says any more whose raw it is.
    @Test func PHOTOLIST_37_3_doesNotKnowAPhotoThatGotAPrivateRaw() async throws {
        try makePair()
        try folder.photo("匯出/d.jpg", bytes: 800)
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        try folder.move("旅行/a.CR2", to: "匯出/d.CR2")

        for _ in 1...2 {
            #expect(try await folder.refresh().list["匯出/d.jpg"]?.record == .unreadable)
            #expect(try await refresh().shown == ["b.jpg"])
        }
        #expect(try folder.library().values(of: "匯出/d.CR2") == nil)
        try folder.library().set("匯出/d.jpg", at: at("10:00")) { $0.rating = 4 }
        #expect(try await refresh().shown == ["b.jpg", "匯出/d.jpg"])
    }

    // MARK: - Its photo is gone

    /// Somebody deleted the photo while no app had this rule. Its record is still there, and the raw can have a first record,
    /// which was read from an `.xmp` file and states no time.
    @Test(arguments: [false, true])
    func RECORDS_59_1_hidesARawWhosePhotoIsGone(hasFirstRecord: Bool) async throws {
        try folder.photo("旅行/a.CR2", bytes: 2100)
        try folder.writeTagFile(
            in: "旅行",
            [written("a.jpg", size: 700, changed: at("08:00"), ["tags": [restricted.text]])]
                + (hasFirstRecord ? [written("a.CR2", size: 2100, changed: nil, ["rating": 3])] : []))
        #expect(try await refresh() == (all: ["旅行/a.CR2"], shown: []))
        #expect(try folder.library().values(of: "旅行/a.CR2")?.rating == (hasFirstRecord ? 3 : 0))

        // A person can show it, for good.
        try folder.library().set("旅行/a.CR2", at: at("09:00")) { $0.tags = [] }
        for _ in 1...2 { #expect(try await refresh().shown == ["旅行/a.CR2"]) }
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
