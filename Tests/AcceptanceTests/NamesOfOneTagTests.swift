import Foundation
import PhotocaseCore
import Testing

/// Where the logs say that one tag took the place of another, the two are names of one tag: when one is restricted, so
/// is the other, until a person takes one of them off and leaves the other.
@Suite struct NamesOfOneTagTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"
    let otherPhoto: PhotoPath = "京都/IMG_0002.jpg"

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
    }

    /// A library on the MacBook with these tags and categories, restricted tags, and tags of `旅行/IMG_0001.jpg` and of
    /// `京都/IMG_0002.jpg`.
    func makeLibrary(
        tags: [TagPath],
        categories: [TagPath] = [],
        restricted: [TagPath] = [],
        photo tagsOfPhoto: [TagPath],
        otherPhoto tagsOfOther: [TagPath] = []
    ) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories))
        if !restricted.isEmpty {
            try library.restrict(restricted, at: at("08:00"))
        }
        try library.set(photo, at: at("08:30")) { $0.tags = tagsOfPhoto }
        if !tagsOfOther.isEmpty {
            try library.set(otherPhoto, at: at("08:40")) { $0.tags = tagsOfOther }
        }
        return library
    }

    /// A line of the iPhone's log that arrives only now: a change to the restricted tags.
    func writeRestrictions(at time: Date, added: [String] = [], removed: [String] = []) throws {
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p-\(stamp(time))", time: time, [],
                    restrictedTags: loggedRestricted(changed: time, added: added, removed: removed))
            ])
    }

    /// Brings the library up to date and expects these restricted tags, in any order.
    func expectUpToDate(
        _ expected: Set<TagPath>,
        in library: inout Library,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        try library.bringUpToDate()
        try folder.expectRestricted(expected, in: library, sourceLocation: sourceLocation)
    }

    func tags(_ library: Library) throws -> [TagPath]? {
        try library.values(of: photo)?.tags
    }

    // MARK: - A name that only another one keeps restricted

    enum MadePublic: CaseIterable { case onTheIPhone, onAnIPad, afterTheMerge }

    /// `朋友|阿明` was made public, and the iPhone restricted `人物|家人`. The MacBook merged the second into the first before it
    /// heard of that, so no line says that `朋友|阿明` is private again. Its settings come to the iPhone, and its log does not.
    /// Of the iPad's change the MacBook never heard, and of the one after the merge only once it had made that.
    @Test(arguments: MadePublic.allCases, [false, true])
    func LIBRARY_38_1_keepsATagThatARestrictedOneWasMergedInto(by change: MadePublic, comes: Bool) throws {
        func line(_ time: String, added: [String] = [], removed: [String] = []) -> String {
            let restricted = loggedRestricted(changed: at(time), added: added, removed: removed)
            return logLine(id: "p-\(time)", time: at(time), [], restrictedTags: restricted)
        }
        let first = [
            line("09:00", added: ["朋友|阿明"]),
            line(change == .afterTheMerge ? "11:30" : "10:00", removed: ["朋友|阿明"]),
        ]
        var mac = try makeLibrary(tags: ["人物|家人", "朋友|阿明"], photo: ["人物|家人"])
        if change == .onTheIPhone { try folder.writeLog(iPhone, first) }
        try expectUpToDate([], in: &mac)
        _ = try mac.editTagList(at: at("11:00")) { try $0.merge("人物|家人", into: "朋友|阿明") }
        let last = line("10:30", added: ["人物|家人"])
        try folder.writeLog(iPhone, (change == .onAnIPad ? [] : first) + [last])
        try expectUpToDate(["人物|家人", "朋友|阿明"], in: &mac)
        #expect(try tags(mac) == ["朋友|阿明"])

        let log = try #require(folder.text(folder.logFile(macBook)))
        try folder.remove(folder.logFile(macBook))
        if change == .onAnIPad {
            try folder.writeLog(device("iPad", id: "33333333-3333-4333-8333-333333333333"), first)
        }
        var phone = try folder.library(as: iPhone)
        for _ in 1...2 { try expectUpToDate(["人物|家人", "朋友|阿明"], in: &phone) }
        if comes {
            try folder.write(log, to: folder.logFile(macBook))
            try expectUpToDate(["人物|家人", "朋友|阿明"], in: &phone)
        }
        try phone.restrict([], at: at("12:00"))
        try expectUpToDate([], in: &phone)
    }

    /// The iPhone made a tag public. The MacBook has not heard of that and renames it. Its settings come to the iPhone at once,
    /// and its log and its tag file do not, so the photo still has the old name there.
    @Test func LIBRARY_38_1_keepsTheNameThatARestrictedTagHad() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let records = try #require(folder.text("旅行/_photocase.json"))
        try mac.editTagList(at: at("11:00")) { try $0.rename("分級|限制級", to: "R18") }
        try folder.write(records, to: "旅行/_photocase.json")
        try folder.remove(folder.logFile(macBook))
        try writeRestrictions(at: at("10:00"), removed: ["分級|限制級"])

        var phone = try folder.library(as: iPhone)
        for _ in 1...2 { try expectUpToDate(["分級|限制級", "分級|R18"], in: &phone) }
        #expect(try tags(phone) == ["分級|限制級"])
    }

    /// The iPhone took a name off, and then the MacBook gives it back to a tag that is private: it renames the tag, or undoes
    /// a rename. Its settings come to the iPhone at once, and its log does not.
    @Test(arguments: [false, true])
    func LIBRARY_38_1_keepsANameThatIsGivenBackToARestrictedTag(isUndo: Bool) throws {
        let given: TagPath = isUndo ? "分級|限制級" : "分級|R18"
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        func rename(at time: String) throws -> LoggedChange {
            try #require(mac.editTagList(at: at(time)) { try $0.rename("分級|限制級", to: "R18") }.change)
        }
        let renamed = isUndo ? try rename(at: "09:00") : nil
        let kept = isUndo ? ["分級|R18"] : []
        let marks = [
            loggedRestricted(changed: at("09:30"), added: [given.text]),
            loggedRestricted(changed: at("10:00"), added: kept, removed: [given.text]),
        ]
        try folder.writeLog(
            iPhone,
            zip(["p1", "p2"], ["09:30", "10:00"]).enumerated().map { index, line in
                logLine(id: line.0, time: at(line.1), [], restrictedTags: marks[index])
            })
        try expectUpToDate([isUndo ? "分級|R18" : "分級|限制級"], in: &mac)

        if let renamed { try mac.undo(renamed.id, at: at("11:00")) } else { _ = try rename(at: "11:00") }

        #expect(try tags(mac) == [given])
        try folder.remove(folder.logFile(macBook))
        var phone = try folder.library(as: iPhone)
        for _ in 1...2 { try expectUpToDate(["分級|限制級", "分級|R18"], in: &phone) }
    }

    // MARK: - Every name of a restricted tag is restricted

    /// What a person does to the tag `人物|家人`, and the tag that a record with it then has.
    enum Change: CaseIterable, CustomTestStringConvertible {
        case renamed, moved, merged, categoryRenamed

        var result: TagPath {
            switch self {
            case .renamed: "人物|親人"
            case .moved: "朋友|家人"
            case .merged: "朋友|阿明"
            case .categoryRenamed: "People|家人"
            }
        }

        func make(in tags: inout TagList) throws {
            switch self {
            case .renamed: try tags.rename("人物|家人", to: "親人")
            case .moved: try tags.move("人物|家人", to: "朋友")
            case .merged: try tags.merge("人物|家人", into: "朋友|阿明")
            case .categoryRenamed: try tags.rename("人物", to: "People")
            }
        }

        var testDescription: String { result.text }
    }

    @Test(arguments: Change.allCases)
    func LIBRARY_32_1_restrictsTheNewNameWhenTheRestrictionArrivesLate(change: Change) throws {
        var mac = try makeLibrary(tags: ["人物|家人", "朋友|阿明"], photo: ["人物|家人"])
        try mac.editTagList(at: at("09:00")) { try change.make(in: &$0) }
        #expect(try tags(mac) == [change.result])
        try writeRestrictions(at: at("08:50"), added: ["人物|家人"])

        try expectUpToDate(["人物|家人", change.result], in: &mac)

        let files = folder.fileNumbers
        try expectUpToDate(["人物|家人", change.result], in: &mac)
        #expect(folder.fileNumbers == files)
    }

    @Test func LIBRARY_32_1_restrictsATagThatLeftACategoryWhenItsRestrictionArrivesLate() throws {
        var mac = try makeLibrary(tags: ["人物|家人"], categories: ["朋友"], photo: ["人物|家人"])
        try mac.editTagList(at: at("09:00")) { try $0.move("人物|家人", to: "朋友") }
        try writeRestrictions(at: at("08:50"), added: ["人物"])

        try expectUpToDate(["人物", "朋友|家人"], in: &mac)
    }

    @Test func LIBRARY_32_1_restrictsTheOldNameWhenTheRestrictionArrivesAfterTheUndo() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], photo: ["分級|限制級"])
        let saved = try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.undo(try #require(saved.change).id, at: at("10:00"))
        try writeRestrictions(at: at("09:30"), added: ["分級|R18"])

        try expectUpToDate(["分級|R18", "分級|限制級"], in: &mac)
        #expect(try tags(mac) == ["分級|限制級"])
    }

    @Test func LIBRARY_32_1_restrictsEveryEarlierNameOfATagThatIsRestrictedLater() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.editTagList(at: at("09:10")) { try $0.rename("分級|R18", to: "成人") }
        try mac.editTagList(at: at("09:20")) { try $0.rename("分級|成人", to: "大人") }
        try mac.restrict(["分級|大人"], at: at("09:30"))
        let everyName: Set<TagPath> = ["分級|大人", "分級|成人", "分級|R18", "分級|限制級"]

        try expectUpToDate(everyName, in: &mac)

        // The iPhone gave another photo the first name before the rename. That arrives only now.
        let late = logged(otherPhoto, size: 800, changed: at("08:50"), after: ["tags": ["分級|限制級"]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("08:50"), [late])])
        try expectUpToDate(everyName, in: &mac)
        #expect(try mac.values(of: otherPhoto)?.tags == ["分級|限制級"])
    }

    @Test(arguments: [true, false])
    func LIBRARY_32_1_restrictsTheOldNameOfATagThatMovedToARestrictedPlace(moved: Bool) throws {
        let place: TagPath = moved ? "私人" : "朋友|阿明"
        var mac = try makeLibrary(
            tags: ["人物|小明", "朋友|阿明"], categories: ["私人"], restricted: [place], photo: ["人物|小明"])
        try mac.editTagList(at: at("09:00")) { tags in
            if moved {
                try tags.move("人物|小明", to: "私人")
            } else {
                try tags.merge("人物|小明", into: "朋友|阿明")
            }
        }

        try expectUpToDate([place, "人物|小明"], in: &mac)
    }

    /// As in a library made from a template: no log says that the tag is restricted. The second way to write it is not
    /// that of the log, and names the same tag (TAGS-5.1).
    @Test(arguments: ["分級|限制級", "分級|限制级"])
    func LIBRARY_32_1_restrictsTheNewNameOfATagThatOnlyTheSettingsRestrict(written: String) throws {
        try folder.write(#"{"restrictedTags": ["\#(written)"]}"#, to: settingsFile)
        let entry = logged(
            photo, size: 1200, changed: at("09:00"), before: ["tags": ["分級|限制級"]], after: ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("09:00"), [entry], tagChanges: ["分級|限制級": "分級|R18"])])
        var mac = try folder.library(as: macBook)

        try expectUpToDate([TagPath(written), "分級|R18"], in: &mac)
        #expect(try tags(mac) == ["分級|R18"])
    }

    @Test func LIBRARY_32_1_doesNotBringBackARestrictionThatEnded() throws {
        try folder.write(#"{"restrictedTags": ["分級|限制級"]}"#, to: settingsFile)
        let entry = logged(
            photo, size: 1200, changed: at("09:00"), before: ["tags": ["分級|限制級"]], after: ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("09:00"), [entry], tagChanges: ["分級|限制級": "分級|R18"])])
        try writeRestrictions(at: at("10:00"), removed: ["分級|限制級"])
        var mac = try folder.library(as: macBook)

        try expectUpToDate([], in: &mac)
        #expect(try tags(mac) == ["分級|R18"])
    }

    // MARK: - A name that a person takes off stays off

    @Test func LIBRARY_33_2_theOldNameStaysOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.restrict(["分級|R18"], at: at("09:30"))
        try expectUpToDate(["分級|R18"], in: &mac)
        var phone = try folder.library(as: iPhone)
        try expectUpToDate(["分級|R18"], in: &phone)

        try mac.editTagList(at: at("10:00")) { try $0.rename("分級|R18", to: "成人") }

        try expectUpToDate(["分級|R18", "分級|成人"], in: &mac)
    }

    @Test(arguments: [false, true])
    func LIBRARY_33_2_theNewNameStaysOff(ofACategory: Bool) throws {
        let restricted: TagPath = ofACategory ? "分級" : "分級|限制級"
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: [restricted], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { tags in
            if ofACategory {
                try tags.rename("分級", to: "Rating")
            } else {
                try tags.rename("分級|限制級", to: "R18")
            }
        }
        try folder.expectRestricted([restricted, ofACategory ? "Rating" : "分級|R18"], in: mac)

        try mac.restrict([restricted], at: at("09:30"))

        try expectUpToDate([restricted], in: &mac)
        #expect(try tags(mac) == [ofACategory ? "Rating|限制級" : "分級|R18"])
    }

    /// The iPhone does not know the new name, so its log does not state it.
    @Test func LIBRARY_33_2_aNameThatTwoDevicesTookOffStaysOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.restrict(["分級|R18"], at: at("09:10"))
        try writeRestrictions(at: at("09:20"), removed: ["分級|限制級"])

        try expectUpToDate(["分級|R18"], in: &mac)
    }

    /// The MacBook takes the category off for the tag that it moved into it. It does not know that the iPhone moved the
    /// other one there too, so nobody took that one off.
    @Test func LIBRARY_33_2_aCategoryThatIsTakenOffLeavesATagThatTheDeviceDidNotKnowRestricted() throws {
        var mac = try makeLibrary(
            tags: ["分級|甲", "分級|乙"], categories: ["私人"], restricted: ["分級", "私人"],
            photo: ["分級|甲"], otherPhoto: ["分級|乙"])
        let away = try folder.copyOfLibrary()
        try mac.editTagList(at: at("09:00")) { try $0.move("分級|甲", to: "私人") }
        var phone = try away.library(as: iPhone)
        try phone.editTagList(at: at("09:10")) { try $0.move("分級|乙", to: "私人") }
        try mac.restrict(["分級"], at: at("09:20"))
        try folder.take(iPhone, from: away)
        try away.take(macBook, from: folder)

        try expectUpToDate(["分級", "私人|乙"], in: &mac)
        #expect(try tags(mac) == ["私人|甲"])
        #expect(try mac.values(of: otherPhoto)?.tags == ["私人|乙"])
        try phone.bringUpToDate()
        try away.expectRestricted(["分級", "私人|乙"], in: phone)

        try mac.restrict(["分級"], at: at("09:30"))
        try expectUpToDate(["分級"], in: &mac)
    }

    /// The second change states 分級|成人 again, which does not end the first.
    @Test func LIBRARY_33_2_twoOldNamesStayOffWhenTheyAreTakenOffOneAfterTheOther() throws {
        var mac = try makeLibrary(
            tags: ["分級|限制級", "分級|輔導級", "分級|成人"], restricted: ["分級|限制級", "分級|輔導級"],
            photo: ["分級|限制級"], otherPhoto: ["分級|輔導級"])
        try mac.editTagList(at: at("09:00")) { tags in
            try tags.merge("分級|限制級", into: "分級|成人")
            try tags.merge("分級|輔導級", into: "分級|成人")
        }
        try expectUpToDate(["分級|限制級", "分級|輔導級", "分級|成人"], in: &mac)

        try mac.restrict(["分級|輔導級", "分級|成人"], at: at("09:30"))
        try mac.restrict(["分級|成人"], at: at("09:40"))

        try expectUpToDate(["分級|成人"], in: &mac)
    }

    @Test func LIBRARY_33_2_aNewTagWithTheOldNameStaysOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.editTagList(at: at("09:10")) { try $0.addTag("限制級", in: "分級") }
        try mac.restrict(["分級|R18"], at: at("09:30"))
        try expectUpToDate(["分級|R18", "分級|限制級"], in: &mac)

        try mac.restrict(["分級|R18"], at: at("10:00"))

        try expectUpToDate(["分級|R18"], in: &mac)
    }

    @Test func LIBRARY_33_2_theUndoOfAMergeLeavesTheOtherTagOff() throws {
        var mac = try makeLibrary(
            tags: ["分級|限制級", "分級|成人"], restricted: ["分級|限制級"], photo: ["分級|限制級"], otherPhoto: ["分級|成人"])
        let saved = try mac.editTagList(at: at("09:00")) { try $0.merge("分級|限制級", into: "分級|成人") }
        try mac.restrict(["分級|限制級"], at: at("09:30"))

        try mac.undo(try #require(saved.change).id, at: at("10:00"))

        try expectUpToDate(["分級|限制級"], in: &mac)
        #expect(try tags(mac) == ["分級|限制級"])
        #expect(try mac.values(of: otherPhoto)?.tags == ["分級|成人"])
    }

    @Test func LIBRARY_33_2_aNameThatAPhotoGetsBackIsRestrictedAgain() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let saved = try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.restrict(["分級|R18"], at: at("09:30"))
        try expectUpToDate(["分級|R18"], in: &mac)

        // The iPhone undid the rename, and its library did not have the restriction yet. That arrives only now.
        let entry = logged(
            photo, size: 1200, changed: at("10:00"), before: ["tags": ["分級|R18"]], after: ["tags": ["分級|限制級"]])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"), undoes: try #require(saved.change).id, [entry],
                    tagChanges: ["分級|R18": "分級|限制級"])
            ])

        try expectUpToDate(["分級|R18", "分級|限制級"], in: &mac)
        #expect(try tags(mac) == ["分級|限制級"])
    }

    @Test func LIBRARY_33_2_bothNamesAreRestrictedAgainOnceBothWereTakenOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.restrict(["分級|R18"], at: at("09:10"))
        try mac.restrict([], at: at("09:20"))
        try expectUpToDate([], in: &mac)

        try mac.restrict(["分級|R18"], at: at("09:30"))

        try expectUpToDate(["分級|R18", "分級|限制級"], in: &mac)
    }

    @Test func LIBRARY_33_2_anotherDeviceRestrictsTheOldNameAfterBothWereTakenOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.restrict([], at: at("09:30"))
        try writeRestrictions(at: at("09:40"), added: ["分級|限制級"])

        try expectUpToDate(["分級|限制級", "分級|R18"], in: &mac)
        #expect(try tags(mac) == ["分級|R18"])
    }

    @Test func LIBRARY_33_2_aTagThatWasTakenOffBeforeItWasMergedIsRestrictedAgain() throws {
        var mac = try makeLibrary(
            tags: ["分級|限制級", "分級|成人"], restricted: ["分級|限制級"], photo: ["分級|限制級"], otherPhoto: ["分級|成人"])
        try mac.restrict(["分級|成人"], at: at("08:50"))

        try mac.editTagList(at: at("09:00")) { try $0.merge("分級|限制級", into: "分級|成人") }

        try expectUpToDate(["分級|成人", "分級|限制級"], in: &mac)
    }
}
