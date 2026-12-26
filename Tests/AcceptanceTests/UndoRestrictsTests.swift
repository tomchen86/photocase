import Foundation
import PhotocaseCore
import Testing

/// An undo restricts the tag that it gives back to a record.
@Suite struct UndoRestrictsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
    }

    /// A library on the MacBook with these tags and categories, restricted tags, and tags of `旅行/IMG_0001.jpg`.
    func makeLibrary(
        tags: [TagPath],
        categories: [TagPath] = [],
        restricted: [TagPath],
        photo: [TagPath]
    ) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories))
        if !restricted.isEmpty {
            try library.restrict(restricted, at: at("08:00"))
        }
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = photo }
        return library
    }

    /// Changes the tag list at 09:00 and saves it. Returns the `id` of the change in the log.
    func change(_ library: inout Library, _ edit: (inout TagList) throws -> Void) throws -> String {
        let report = try library.editTagList(at: at("09:00"), edit)
        return try #require(report.change).id
    }

    /// Restricts these tags at 09:20, and at 09:30 takes the older names off that this restricts too (LIBRARY-39.1).
    func restrictWithoutOlderNames(_ tags: [TagPath], in library: inout Library) throws {
        for time in ["09:20", "09:30"] { try library.restrict(tags, at: at(time)) }
    }

    func tags(_ library: Library) throws -> [TagPath]? {
        try library.values(of: "旅行/IMG_0001.jpg")?.tags
    }

    // MARK: - The tag that took its place is restricted

    @Test func LIBRARY_25_1_restrictsTheOldNameWhenTheNewOneWasRestrictedLater() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        try library.restrict(["分級|R18"], at: at("09:30"))

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
        for tagList in [library.tagList, try folder.library().tagList] {
            #expect(tagList.tags == ["分級|R18"])
        }
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsTheOldNameThatAPersonTookOffAfterTheRename() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        try library.restrict(["分級|R18"], at: at("09:30"))
        try folder.expectRestricted(["分級|R18"], in: library)

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    @Test(arguments: [false, true])
    func LIBRARY_25_1_restrictsTheOldNameWhenItIsStillRestricted(byItsCategory: Bool) throws {
        var library = try makeLibrary(
            tags: ["分級|限制級"], restricted: [byItsCategory ? "分級" : "分級|限制級"], photo: ["分級|限制級"])
        let id = try change(&library) { tags in
            if byItsCategory {
                try tags.rename("分級", to: "Rating")
            } else {
                try tags.rename("分級|限制級", to: "R18")
            }
        }

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        let expected: Set<TagPath> = byItsCategory ? ["分級", "Rating", "分級|限制級"] : ["分級|限制級", "分級|R18"]
        try folder.expectRestricted(expected, in: library)
    }

    @Test(arguments: [["分級|限制級"], ["分級|限制級", "分級|R18"]])
    func LIBRARY_25_1_restrictsTheOldNameThoughAnotherDeviceTookItOffBeforeTheUndo(takenOff: [String]) throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        try library.undo(id, at: at("10:00"))

        // Between the two, a person took the old name off on the iPhone, or both names. That arrives only now.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:30"), [],
                    restrictedTags: loggedRestricted(changed: at("09:30"), removed: takenOff))
            ]
        )
        try library.bringUpToDate()

        #expect(try tags(library) == ["分級|限制級"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test(arguments: [true, false])
    func LIBRARY_25_1_restrictsATagThatWasMovedOrMergedIntoARestrictedOne(moved: Bool) throws {
        var library = try makeLibrary(
            tags: ["人物|小明", "朋友|阿明"], categories: ["私人"], restricted: [moved ? "私人" : "朋友|阿明"],
            photo: ["人物|小明"])
        let id = try change(&library) { tags in
            if moved {
                try tags.move("人物|小明", to: "私人")
            } else {
                try tags.merge("人物|小明", into: "朋友|阿明")
            }
        }
        #expect(try tags(library) == [moved ? "私人|小明" : "朋友|阿明"])

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["人物|小明"])
        try folder.expectRestricted([moved ? "私人" : "朋友|阿明", "人物|小明"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsATagOfARenamedCategoryThatWasRestrictedLater() throws {
        var library = try makeLibrary(tags: ["角色|原神|胡桃"], restricted: [], photo: ["角色|原神|胡桃"])
        let id = try change(&library) { try $0.rename("角色|原神", to: "Genshin") }
        try library.restrict(["角色|Genshin"], at: at("09:30"))

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["角色|原神|胡桃"])
        try folder.expectRestricted(["角色|Genshin", "角色|原神|胡桃"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsATagThatTheRecordAndTheSettingsWriteAnotherWay() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制级"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        #expect(try tags(library) == ["分級|R18"])
        try library.restrict(["分級|r18"], at: at("09:30"))

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制级"])
        try library.bringUpToDate()
        for restricted in [library.rules.restrictedTags, try folder.library().rules.restrictedTags] {
            // The two ways to write 限制級 name one tag, so either will do.
            #expect(restricted.count == 2)
            #expect(restricted.contains("分級|r18"))
            #expect(restricted.contains("分級|限制级") || restricted.contains("分級|限制級"))
        }
    }

    @Test(arguments: [false, true])
    func LIBRARY_25_1_restrictsTheOldNameWhenAnotherDeviceRestrictedTheNewOne(onlyInTheLog: Bool) throws {
        var first = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["人物|家人"], photo: ["分級|限制級"])
        let id = try change(&first) { try $0.rename("分級|限制級", to: "R18") }
        let settings = try #require(folder.text(settingsFile))
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["人物|家人", "分級|R18"], at: at("09:30"))
        if onlyInTheLog {
            try folder.write(settings, to: settingsFile)
        }

        try mac.undo(id, at: at("10:00"))

        #expect(try tags(mac) == ["分級|限制級"])
        #expect(mac.rules.restrictedTags.contains("分級|限制級"))
        #expect(try folder.library().rules.restrictedTags.contains("分級|限制級"))
        try mac.bringUpToDate()
        try folder.expectRestricted(["人物|家人", "分級|R18", "分級|限制級"], in: mac)
    }

    @Test func LIBRARY_25_1_restrictsTheOldNameWhenOnlyThisLibraryRestrictsTheNewOne() throws {
        var first = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制級"])
        let id = try change(&first) { try $0.rename("分級|限制級", to: "R18") }
        // Written by hand, so that no log holds the restriction.
        try folder.write(#"{"restrictedTags": ["分級|R18"]}"#, to: settingsFile)
        var library = try folder.library(as: macBook)
        try folder.write(#"{"restrictedTags": ["私人"]}"#, to: settingsFile)

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        #expect(library.rules.restrictedTags.contains("分級|限制級"))
        #expect(try folder.library().rules.restrictedTags.contains("分級|限制級"))
    }

    @Test func LIBRARY_25_1_restrictsTheOldNameWhenOnlyTheSettingsRestrictTheNewOne() throws {
        var library = try makeLibrary(tags: ["人物|家人"], restricted: [], photo: ["人物|家人"])
        let id = try change(&library) { try $0.rename("人物|家人", to: "親人") }
        // By hand, after the library was opened: neither the library nor a log has it.
        try folder.write(#"{"restrictedTags": ["人物|親人"]}"#, to: settingsFile)

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["人物|家人"])
        try folder.expectRestricted(["人物|親人", "人物|家人"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsOnlyWhatARestrictedTagHadReplaced() throws {
        var library = try makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: [], photo: ["分級|限制級", "人物|家人"])
        let id = try change(&library) { tags in
            try tags.rename("分級|限制級", to: "R18")
            try tags.rename("人物|家人", to: "親人")
        }
        #expect(try tags(library) == ["分級|R18", "人物|親人"])
        try library.restrict(["分級|R18"], at: at("09:30"))

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級", "人物|家人"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsTheNewNameAgainWhenTheUndoIsUndone() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        let undo = try #require(try library.undo(id, at: at("10:00")).undo)
        try library.restrict(library.rules.restrictedTags.filter { $0 != "分級|R18" }, at: at("10:30"))
        try folder.expectRestricted(["分級|限制級"], in: library)

        try library.undo(undo.id, at: at("11:00"))

        #expect(try tags(library) == ["分級|R18"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsATagThatTheRecordHadBesideTheOther() throws {
        var library = try makeLibrary(
            tags: ["分級|限制級", "分級|成人"], restricted: [], photo: ["分級|限制級", "分級|成人"])
        let id = try change(&library) { try $0.merge("分級|限制級", into: "分級|成人") }
        let undo = try #require(try library.undo(id, at: at("09:10")).undo)
        #expect(try tags(library) == ["分級|限制級", "分級|成人"])
        try library.restrict(["分級|限制級"], at: at("09:20"))

        try library.undo(undo.id, at: at("09:30"))

        #expect(try tags(library) == ["分級|成人"])
        try folder.expectRestricted(["分級|限制級", "分級|成人"], in: library)
    }

    @Test(arguments: [false, true], [false, true])
    func LIBRARY_25_1_restrictsATagThatWasRemovedBeforeItWasRenamed(twice: Bool, onThePhone: Bool) throws {
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制級"])
        try library.set("旅行/IMG_0002.jpg", at: at("08:35")) { $0.tags = ["分級|限制級"] }
        let removed = try #require(try library.set("旅行/IMG_0001.jpg", at: at("08:40")) { $0.tags = [] })
        func renameAndRestrict(in library: inout Library) throws {
            if twice {
                try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "成人") }
                try library.editTagList(at: at("09:10")) { try $0.rename("分級|成人", to: "R18") }
            } else {
                try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
            }
            try restrictWithoutOlderNames(["分級|R18"], in: &library)
        }
        var phone = try folder.library(as: iPhone)
        if onThePhone { try renameAndRestrict(in: &phone) } else { try renameAndRestrict(in: &library) }

        try library.undo(removed.id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        #expect(try library.values(of: "旅行/IMG_0002.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    // MARK: - Nothing to restrict

    @Test func LIBRARY_25_1_restrictsNoTagThatAPersonReplaced() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"], photo: ["地點|京都"])
        let settings = try #require(folder.data(settingsFile))
        let replaced = try #require(try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["分級|限制級"] })

        try library.undo(replaced.id, at: at("10:00"))

        #expect(try tags(library) == ["地點|京都"])
        #expect(folder.data(settingsFile) == settings)
        #expect(library.rules.restrictedTags == ["分級|限制級"])
    }

    @Test func LIBRARY_25_1_restrictsNothingWhenTheNewNameIsNoLongerRestricted() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        try library.restrict([], at: at("09:30"))

        try library.undo(id, at: at("10:00"))

        #expect(try tags(library) == ["分級|限制級"])
        try folder.expectRestricted([], in: library)
    }

    @Test func LIBRARY_25_1_restrictsNothingWhenNoRecordGetsATagBack() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制級"])
        let id = try change(&library) { try $0.rename("分級|限制級", to: "R18") }
        try restrictWithoutOlderNames(["分級|R18"], in: &library)
        try library.set("旅行/IMG_0001.jpg", at: at("09:40")) { $0.rating = 5 }

        let report = try library.undo(id, at: at("10:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(try tags(library) == ["分級|R18"])
        try folder.expectRestricted(["分級|R18"], in: library)
    }

    @Test func LIBRARY_25_1_restrictsOnlyTheTagsThatRecordsGetBack() throws {
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        var library = try makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: [], photo: ["分級|限制級"])
        try library.set("旅行/IMG_0002.jpg", at: at("08:40")) { $0.tags = ["人物|家人"] }
        let id = try change(&library) { tags in
            try tags.rename("分級|限制級", to: "R18")
            try tags.rename("人物|家人", to: "親人")
        }
        try restrictWithoutOlderNames(["分級|R18", "人物|親人"], in: &library)
        try library.set("旅行/IMG_0001.jpg", at: at("09:40")) { $0.rating = 5 }

        let report = try library.undo(id, at: at("10:00"))

        #expect(report.left == ["旅行/IMG_0001.jpg"])
        #expect(try tags(library) == ["分級|R18"])
        #expect(try library.values(of: "旅行/IMG_0002.jpg")?.tags == ["人物|家人"])
        try folder.expectRestricted(["分級|R18", "人物|親人", "人物|家人"], in: library)
    }
}
