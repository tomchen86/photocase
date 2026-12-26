import Foundation
import PhotocaseCore
import Testing

/// What a change to the tag list means for the records that carry a tag.
@Suite struct RecordsFollowTagsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
        try folder.photo("旅行/IMG_0003.jpg", bytes: 900)
    }

    /// A library on the MacBook whose tag list has these tags and categories.
    func library(tags: [TagPath], categories: [TagPath] = []) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories))
        return library
    }

    // MARK: - Renamed, moved, merged

    @Test func RECORDS_26_1_writesARenamedTagsNewPathInEveryRecordThatCarriesIt() throws {
        var library = try library(tags: ["人物|家人", "地點|京都"])
        try library.change(["旅行/IMG_0001.jpg", "京都/IMG_0002.jpg", "旅行/IMG_0003.jpg"], at: at("09:00")) {
            photo, values in
            values.tags = photo.filename == "IMG_0003.jpg" ? ["地點|京都"] : ["人物|家人", "地點|京都"]
        }

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        let report = try library.save(tags, at: at("10:00"))

        for photo in ["旅行/IMG_0001.jpg", "京都/IMG_0002.jpg"] {
            #expect(try library.values(of: PhotoPath(photo))?.tags == ["人物|親人", "地點|京都"])
            #expect(try library.record(of: PhotoPath(photo))?.changed == at("10:00"))
        }
        #expect(try library.values(of: "旅行/IMG_0003.jpg")?.tags == ["地點|京都"])
        #expect(try library.record(of: "旅行/IMG_0003.jpg")?.changed == at("09:00"))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.last?["time"] as? String == "2026-12-20T10:00:00.000Z")
        let entries = try #require(lines.last?["records"] as? [[String: Any]])
        #expect(Set(entries.compactMap { $0["filename"] as? String }) == ["IMG_0001.jpg", "IMG_0002.jpg"])
        #expect(entries.count == 2)
        for entry in entries {
            #expect(tagTexts(entry["before"]) == ["人物|家人", "地點|京都"])
            #expect(tagTexts(entry["after"]) == ["人物|親人", "地點|京都"])
        }
        #expect(report.change?.records.count == 2)
        #expect(report.unreadable.isEmpty)
        #expect(try library.loggedChanges().last == report.change)
    }

    @Test func RECORDS_26_1_followsARenamedCategory() throws {
        var library = try library(tags: ["角色|原神|胡桃", "角色|路人"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["角色|原神|胡桃", "角色|路人"] }

        var tags = library.tagList
        try tags.rename("角色|原神", to: "Genshin")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["角色|Genshin|胡桃", "角色|路人"])
    }

    @Test func RECORDS_26_1_followsAMovedTag() throws {
        var library = try library(tags: ["人物|小明"], categories: ["朋友"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|小明"] }

        var tags = library.tagList
        try tags.move("人物|小明", to: "朋友")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["朋友|小明"])
    }

    @Test func RECORDS_26_1_keepsAMergedTagOnceInARecordThatCarriedBoth() throws {
        var library = try library(tags: ["地點|京都", "人物|小明", "朋友|阿明"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都", "人物|小明", "朋友|阿明"] }
        try library.set("京都/IMG_0002.jpg", at: at("09:00")) { $0.tags = ["朋友|阿明", "人物|小明"] }

        var tags = library.tagList
        try tags.merge("人物|小明", into: "朋友|阿明")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["地點|京都", "朋友|阿明"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["朋友|阿明"])
    }

    @Test func RECORDS_26_1_followsInARecordThatWritesTheTagAnotherWay() throws {
        var library = try library(tags: ["類型|Cosplay"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["类型|cosplay"] }

        var tags = library.tagList
        try tags.rename("類型|Cosplay", to: "角色扮演")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["類型|角色扮演"])
    }

    @Test func RECORDS_26_1_leavesATagTheTagListDoesNotHave() throws {
        var library = try library(tags: ["角色|原神|胡桃"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["角色|原神|胡桃", "角色|原神|新角色"] }

        var tags = library.tagList
        try tags.rename("角色|原神", to: "Genshin")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["角色|Genshin|胡桃", "角色|原神|新角色"])
    }

    @Test(arguments: [true, false])
    func RECORDS_26_1_appliesAChangeOnce(changingTheSavedValue: Bool) throws {
        var library = try library(tags: ["人物|家人"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        try library.save(tags, at: at("10:00"))
        if !changingTheSavedValue {
            tags = library.tagList
        }
        try tags.addTag("家人", in: "人物")
        try library.save(tags, at: at("10:10"))
        try library.set("旅行/IMG_0003.jpg", at: at("10:20")) { $0.tags = ["人物|家人"] }
        if !changingTheSavedValue {
            tags = library.tagList
        }
        try tags.addTag("朋友", in: "人物")
        try library.save(tags, at: at("10:30"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|親人"])
        #expect(try library.values(of: "旅行/IMG_0003.jpg")?.tags == ["人物|家人"])
        #expect(try library.record(of: "旅行/IMG_0003.jpg")?.changed == at("10:20"))
    }

    @Test func RECORDS_26_1_logsTwoChangesOfOneSaveAsOneChange() throws {
        var library = try library(tags: ["分級|限制級"], categories: ["其他"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        try tags.move("分級", to: "其他")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["其他|分級|R18"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        let entry = try #require((lines.last?["records"] as? [[String: Any]])?.first)
        #expect(tagTexts(entry["before"]) == ["分級|限制級"])
        #expect(tagTexts(entry["after"]) == ["其他|分級|R18"])
    }

    @Test func RECORDS_26_1_followsEachChangeOfOneSaveOnce() throws {
        var library = try library(tags: ["人物|家人", "人物|朋友"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|朋友"] }
        try library.set("京都/IMG_0002.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        try tags.rename("人物|朋友", to: "家人")
        try library.save(tags, at: at("10:00"))

        // The tag that became 家人 in this save does not go on to 親人.
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|家人"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["人物|親人"])
    }

    @Test func RECORDS_26_1_followsInARecordThatOnlyALogHolds() throws {
        var library = try library(tags: ["人物|家人"])
        // The tag file lost another device's change, and the library was not brought up to date since.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"),
                            after: ["tags": ["人物|家人"], "rating": 4])
                    ])
            ]
        )

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        let report = try library.save(tags, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["人物|親人"], rating: 4),
            changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(report.change?.records.first?.before == RecordValues(tags: ["人物|家人"], rating: 4))
    }

    @Test func RECORDS_26_1_followsInTheRecordOfAFileThatIsMissingAndKeepsItsSize() throws {
        var library = try library(tags: ["人物|家人"])
        try folder.writeTagFile(
            in: "旅行",
            [
                written("不見了.jpg", size: 700, changed: at("09:00"), ["tags": ["人物|家人"]]),
                written("沒大小.jpg", changed: at("09:00"), ["tags": ["人物|家人"]]),
            ]
        )

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        let report = try library.save(tags, at: at("10:00"))

        let gone = try #require(folder.writtenRecord("旅行/不見了.jpg"))
        #expect(tagTexts(gone) == ["人物|親人"])
        #expect(number(gone, "size") == 700)
        #expect(gone["changed"] as? String == "2026-12-20T10:00:00.000Z")
        let sizeless = try #require(folder.writtenRecord("旅行/沒大小.jpg"))
        #expect(tagTexts(sizeless) == ["人物|親人"])
        #expect(sizeless["size"] == nil)
        let entries = try #require(try folder.logLines(macBook).last?["records"] as? [[String: Any]])
        let goneEntry = try #require(entries.first { $0["filename"] as? String == "不見了.jpg" })
        let sizelessEntry = try #require(entries.first { $0["filename"] as? String == "沒大小.jpg" })
        #expect(number(goneEntry, "size") == 700)
        #expect(sizelessEntry["size"] == nil)
        #expect(report.change?.records.first { $0.photo == "旅行/不見了.jpg" }?.size == 700)
        #expect(report.change?.records.contains { $0.photo == "旅行/沒大小.jpg" && $0.size == nil } == true)
    }

    @Test func RECORDS_26_1_changesNothingWhenNoRecordCarriesTheTag() throws {
        var library = try library(tags: ["人物|同事", "人物|家人"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }
        let before = try #require(folder.data("旅行/_photocase.json"))
        let number = try #require(folder.fileNumber("旅行/_photocase.json"))

        var tags = library.tagList
        try tags.rename("人物|同事", to: "同仁")
        let report = try library.save(tags, at: at("10:00"))

        #expect(report.change == nil)
        #expect(folder.data("旅行/_photocase.json") == before)
        #expect(folder.fileNumber("旅行/_photocase.json") == number)
        #expect(try folder.logLines(macBook).count == 1)

        try tags.rename("人物|家人", to: "親人")
        try library.save(tags, at: at("10:10"))
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|親人"])
        #expect(try folder.logLines(macBook).count == 2)
    }

    @Test func RECORDS_26_1_reportsATagFileThatCannotBeReadAndFollowsInTheOthers() throws {
        var library = try library(tags: ["人物|家人"])
        try library.set("京都/IMG_0002.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }
        try folder.write("not json", to: "旅行/_photocase.json")

        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        let report = try library.save(tags, at: at("10:00"))

        #expect(report.unreadable == ["旅行/_photocase.json"])
        #expect(folder.text("旅行/_photocase.json") == "not json")
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["人物|親人"])
        #expect(try folder.library().tagList.tags == ["人物|親人"])
    }

    // MARK: - Deleted

    @Test func RECORDS_27_1_removesADeletedTagFromEveryRecord() throws {
        var library = try library(tags: ["人物|同事", "地點|京都"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0 = RecordValues(tags: ["人物|同事", "地點|京都"], rating: 4)
        }
        try library.set("京都/IMG_0002.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }

        var tags = library.tagList
        try tags.delete("人物|同事")
        let report = try library.save(tags, at: at("10:00"))

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"], rating: 4),
            changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
        #expect(try library.record(of: "京都/IMG_0002.jpg")?.changed == at("09:00"))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 3)
        #expect((lines.last?["records"] as? [[String: Any]])?.count == 1)
        #expect(report.change?.records.map(\.photo) == ["旅行/IMG_0001.jpg"])
    }

    @Test func RECORDS_27_1_removesTheTagsOfADeletedCategory() throws {
        var library = try library(tags: ["場景|夜景", "場景|戶外|海邊", "人物|家人"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["場景|夜景", "場景|戶外|海邊", "人物|家人"] }

        var tags = library.tagList
        try tags.delete("場景")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|家人"])
    }

    @Test func RECORDS_27_1_keepsAnEmptyRecordWhenTheTagWasAllItHeld() throws {
        var library = try library(tags: ["人物|同事"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|同事"] }

        var tags = library.tagList
        try tags.delete("人物|同事")
        try library.save(tags, at: at("10:00"))

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_27_1_removesATagThatWasDeletedAndAddedAgainBeforeOneSave() throws {
        var library = try library(tags: ["分級|限制級"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])

        var tags = library.tagList
        try tags.delete("分級|限制級")
        try tags.addTag("限制級", in: "分級")
        try library.save(tags, at: at("10:00"))

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == [])
        #expect(library.tagList.tags == ["分級|限制級"])
    }

    // MARK: - Which tag took the place of which

    /// The `tagChanges` of the last line of the MacBook's log, or nil when the line states none.
    func loggedTagChanges() throws -> Set<[String: String]>? {
        let changes = try folder.logLines(macBook).last?["tagChanges"] as? [[String: String]]
        #expect(changes.map { Set($0).count } == changes?.count)
        return changes.map { Set($0) }
    }

    @Test func RECORDS_36_1_logsARenameAndItsUndo() throws {
        var library = try library(tags: ["人物|家人", "地點|京都"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人", "地點|京都"] }

        let saved = try library.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }
        #expect(try loggedTagChanges() == [["from": "人物|家人", "to": "人物|親人"]])

        try library.undo(try #require(saved.change).id, at: at("11:00"))
        #expect(try folder.logLines(macBook).count == 3)
        #expect(try loggedTagChanges() == [["from": "人物|親人", "to": "人物|家人"]])
    }

    @Test func RECORDS_36_1_logsTheTagsOfARenamedCategory() throws {
        var library = try library(tags: ["角色|原神|胡桃"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["角色|原神|胡桃"] }

        try library.editTagList(at: at("10:00")) { try $0.rename("角色|原神", to: "Genshin") }

        #expect(try loggedTagChanges() == [["from": "角色|原神|胡桃", "to": "角色|Genshin|胡桃"]])
    }

    @Test func RECORDS_36_1_logsWhatSeveralChangesOfOneSaveDidToTheTagsOfRecords() throws {
        var library = try library(tags: ["分級|限制級", "人物|同事", "地點|京都"], categories: ["其他"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制級", "人物|同事"] }
        // The tag list has no such tag, until the first change below.
        try library.set("京都/IMG_0002.jpg", at: at("09:10")) { $0.tags = ["分級|R18"] }

        try library.editTagList(at: at("10:00")) { tags in
            try tags.rename("分級|限制級", to: "R18")
            try tags.move("分級", to: "其他")
            try tags.delete("人物|同事")
            // No record has this tag.
            try tags.rename("地點|京都", to: "奈良")
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["其他|分級|R18"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["其他|分級|R18"])
        let expected: Set = [
            ["from": "分級|限制級", "to": "其他|分級|R18"], ["from": "分級|R18", "to": "其他|分級|R18"],
        ]
        #expect(try loggedTagChanges() == expected)
    }

    @Test func RECORDS_36_1_logsAMergeOfTwoTagsOfOneRecordAndItsUndo() throws {
        var library = try library(tags: ["分級|限制級", "分級|成人"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制級", "分級|成人"] }

        let saved = try library.editTagList(at: at("10:00")) { try $0.merge("分級|限制級", into: "分級|成人") }
        #expect(try loggedTagChanges() == [["from": "分級|限制級", "to": "分級|成人"]])

        try library.undo(try #require(saved.change).id, at: at("11:00"))
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級", "分級|成人"])
        #expect(try loggedTagChanges() == [["from": "分級|成人", "to": "分級|限制級"]])
    }

    @Test func RECORDS_36_1_logsOnlyWhatAnUndoGaveBack() throws {
        var library = try library(tags: ["人物|家人", "地點|京都"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }
        try library.set("京都/IMG_0002.jpg", at: at("09:10")) { $0.tags = ["地點|京都"] }
        let saved = try library.editTagList(at: at("10:00")) { tags in
            try tags.rename("人物|家人", to: "親人")
            try tags.rename("地點|京都", to: "奈良")
        }
        try library.set("京都/IMG_0002.jpg", at: at("10:30")) { $0.rating = 3 }

        let report = try library.undo(try #require(saved.change).id, at: at("11:00"))

        // The second record changed again, so the undo leaves it.
        #expect(report.left == ["京都/IMG_0002.jpg"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["地點|奈良"])
        #expect(try loggedTagChanges() == [["from": "人物|親人", "to": "人物|家人"]])
    }

    @Test func RECORDS_36_1_logsATagThatTheRecordWritesAnotherWay() throws {
        // The two ways to write 限制級 name one tag, so either will do in the log.
        let ways = ["分級|限制級", "分級|限制级"]
        var library = try library(tags: ["分級|限制級"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制级"] }

        let saved = try library.editTagList(at: at("10:00")) { try $0.rename("分級|限制級", to: "R18") }
        let made = try #require(try loggedTagChanges())
        #expect(made.count == 1)
        #expect(made.allSatisfy { ways.contains($0["from"] ?? "") && $0["to"] == "分級|R18" })

        try library.undo(try #require(saved.change).id, at: at("11:00"))
        let undone = try #require(try loggedTagChanges())
        #expect(undone.count == 1)
        #expect(undone.allSatisfy { $0["from"] == "分級|R18" && ways.contains($0["to"] ?? "") })
    }

    @Test func RECORDS_36_1_saysNothingOfATagThatAPersonReplaced() throws {
        let library = try library(tags: ["地點|京都", "地點|奈良"])
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }

        try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.tags = ["地點|奈良"] }

        let line = try #require(try folder.logLines(macBook).last)
        #expect(tagTexts((line["records"] as? [[String: Any]])?.first?["after"]) == ["地點|奈良"])
        #expect(line["tagChanges"] == nil)
    }

    // MARK: - How far a save is

    /// How many of three photos are written, with what the library's files hold at that moment.
    final class SaveLog: @unchecked Sendable {
        struct Step: Equatable {
            var progress: RefreshProgress
            /// Whether the log and the tag list have the new name.
            var isLogged: Bool
            /// How many tag files have it.
            var files: Int
        }
        private let lock = NSLock()
        private var all: [Step] = []
        var steps: [Step] { lock.withLock { all } }
        func add(_ step: Step) { lock.withLock { all.append(step) } }
    }

    /// Saves a tag list, and logs each report of how far that is.
    func rename(_ tags: TagList, in library: inout Library, into log: SaveLog) throws {
        let own = [folder.logFile(macBook), tagListFile].map(folder.url.appendingPathComponent)
        let tagFiles = ["旅行", "京都"].map { folder.url.appendingPathComponent(folder.tagFile(in: $0)) }
        try library.save(tags, at: at("10:00")) { progress in
            func count(_ files: [URL]) -> Int {
                files.count { (try? String(contentsOf: $0, encoding: .utf8))?.contains("親人") == true }
            }
            log.add(SaveLog.Step(progress: progress, isLogged: count(own) == 2, files: count(tagFiles)))
        }
    }

    func libraryToRename() throws -> (library: Library, tags: TagList) {
        try folder.photo("旅行/IMG_0004.jpg", bytes: 700)
        var library = try library(tags: ["人物|家人", "地點|京都"])
        for photo in ["旅行/IMG_0001.jpg", "旅行/IMG_0003.jpg", "京都/IMG_0002.jpg"] {
            try library.set(PhotoPath(photo), at: at("09:00")) { $0.tags = ["人物|家人"] }
        }
        try library.set("旅行/IMG_0004.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        return (library, tags)
    }

    @Test func RECORDS_47_1_countsTheRecordsThatASavedTagListHasWritten() throws {
        var (library, tags) = try libraryToRename()
        let log = SaveLog()

        try rename(tags, in: &library, into: log)

        #expect(log.steps.map(\.files) == [0, 1, 2])
        #expect(log.steps.map(\.isLogged) == [true, true, true])
        #expect(log.steps.map(\.progress.total) == [3, 3, 3])
        let done = log.steps.map(\.progress.done)
        #expect(done == [0, 1, 3] || done == [0, 2, 3])
    }

    @Test func RECORDS_47_1_countsWhatIsLeftWhenASaveIsMadeAgain() throws {
        var (library, tags) = try libraryToRename()
        let log = SaveLog()
        try folder.withAFileThatCannotBeReplaced(folder.tagFile(in: "京都")) {
            #expect(throws: (any Error).self) { try library.save(tags, at: at("09:30")) }
        }
        let isWritten = folder.text(folder.tagFile(in: "旅行"))?.contains("親人") == true

        try rename(tags, in: &library, into: log)

        let left = isWritten ? 1 : 3
        #expect(log.steps.first?.progress == RefreshProgress(done: 0, total: left))
        #expect(log.steps.last?.progress == RefreshProgress(done: left, total: left))
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["人物|親人"])
    }

    @Test func RECORDS_47_1_saysNothingWhereNoRecordChanges() throws {
        var (library, tags) = try libraryToRename()
        let (some, none) = (SaveLog(), SaveLog())
        try rename(tags, in: &library, into: some)
        #expect(!some.steps.isEmpty)

        var others = library.tagList
        try others.addTag("同事", in: "人物")
        try others.rename("人物|同事", to: "同仁")
        try rename(others, in: &library, into: none)

        #expect(none.steps.isEmpty)
        #expect(library.tagList.tags.contains("人物|同仁"))
    }
}
