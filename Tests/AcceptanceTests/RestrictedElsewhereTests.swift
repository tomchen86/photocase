import Foundation
import PhotocaseCore
import Testing

/// Restricted tags follow the tag list wherever they are restricted: in the library that saves it, in the settings as
/// another device left them, or only in a log.
@Suite struct RestrictedElsewhereTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// Writes a tag list with these tags and categories, through a library of its own.
    func writeTagList(tags: [TagPath], categories: [TagPath] = []) throws {
        var library = try folder.library(as: nil)
        try library.save(try makeTagList(tags: tags, categories: categories))
    }

    /// Expects these restricted tags, in this order, in the library and in the folder opened again: now, and once the
    /// library is brought up to date.
    func expectRestricted(
        _ expected: [TagPath],
        in library: inout Library,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(library.rules.restrictedTags == expected, sourceLocation: sourceLocation)
        #expect(try folder.library().rules.restrictedTags == expected, sourceLocation: sourceLocation)
        try library.bringUpToDate()
        #expect(library.rules.restrictedTags == expected, "up to date", sourceLocation: sourceLocation)
        #expect(try folder.library().rules.restrictedTags == expected, "up to date", sourceLocation: sourceLocation)
    }

    // MARK: - Restricted by another device after this library was opened

    @Test func LIBRARY_17_3_aTagThatAnotherDeviceRestrictedFollowsItsNewName() throws {
        try writeTagList(tags: ["人物|家人", "地點|京都"])
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["人物|家人"], at: at("09:00"))

        try mac.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }

        try expectRestricted(["人物|家人", "人物|親人"], in: &mac)
    }

    @Test func LIBRARY_17_3_whatIsInACategoryThatAnotherDeviceRestrictedFollows() throws {
        try writeTagList(tags: ["角色|原神|胡桃", "人物|家人"])
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["角色|原神", "人物|家人", "角色|原神|胡桃"], at: at("09:00"))

        try mac.editTagList(at: at("10:00")) { try $0.rename("角色|原神", to: "Genshin") }

        let restricted = mac.rules.restrictedTags
        #expect(restricted.prefix(3) == ["角色|原神", "人物|家人", "角色|原神|胡桃"])
        #expect(Set(restricted.dropFirst(3)) == ["角色|Genshin", "角色|Genshin|胡桃"])
        try expectRestricted(restricted, in: &mac)
    }

    @Test(arguments: [true, false])
    func LIBRARY_17_3_aTagThatAnotherDeviceRestrictedFollowsAMoveAndAMerge(moved: Bool) throws {
        try writeTagList(tags: ["人物|家人", "朋友|阿明", "地點|京都"], categories: ["私人"])
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["人物|家人", "地點|京都"], at: at("09:00"))

        try mac.editTagList(at: at("10:00")) { tags in
            if moved {
                try tags.move("人物|家人", to: "私人")
            } else {
                try tags.merge("人物|家人", into: "朋友|阿明")
            }
        }

        try expectRestricted(["人物|家人", "地點|京都", moved ? "私人|家人" : "朋友|阿明"], in: &mac)
    }

    // MARK: - Restricted only in the settings

    @Test func LIBRARY_17_3_aRestrictionThatOnlyTheSettingsHoldFollows() throws {
        try writeTagList(tags: ["人物|家人"])
        var mac = try folder.library(as: macBook)
        // By hand, after the library was opened: neither the library nor a log has it.
        try folder.write(#"{"restrictedTags": ["人物|家人"]}"#, to: settingsFile)

        try mac.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }

        try expectRestricted(["人物|家人", "人物|親人"], in: &mac)
    }

    // MARK: - A name that the tag list does not have

    @Test(arguments: [true, false])
    func LIBRARY_17_3_aRestrictedNameThatTheTagListDoesNotHaveFollows(added: Bool) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["分級|輔導級"], categories: ["其他"])
        var mac = try folder.library(as: macBook)
        try mac.restrict(["分級|限制級"], at: at("08:00"))
        try mac.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }

        // For one of the two changes, the tag list has a tag of that name, and the record follows it (RECORDS-26.1).
        try mac.editTagList(at: at("09:00")) { tags in
            if added {
                try tags.addTag("限制級", in: "分級")
                try tags.rename("分級|限制級", to: "R18")
            } else {
                try tags.rename("分級|輔導級", to: "限制級")
                try tags.move("分級", to: "其他")
            }
        }

        let path: TagPath = added ? "分級|R18" : "其他|分級|限制級"
        #expect(try mac.values(of: "旅行/IMG_0001.jpg")?.tags == [path])
        try expectRestricted(["分級|限制級", path], in: &mac)
    }

    @Test func LIBRARY_17_3_aTagThatGetsBackANameIsRestrictedThoughAnotherDeviceTookThatNameOff() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["分級|限制級"])
        var mac = try folder.library(as: macBook)
        try mac.restrict(["分級|限制級"], at: at("08:00"))
        try mac.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try mac.editTagList(at: at("10:00")) { try $0.rename("分級|R18", to: "限制級") }

        // Between the two, a person took the old name off on the iPhone. That arrives only now.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:30"), [],
                    restrictedTags: loggedRestricted(changed: at("09:30"), removed: ["分級|限制級"]))
            ]
        )

        try expectRestricted(["分級|限制級", "分級|R18"], in: &mac)
        #expect(try mac.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
    }

    // MARK: - Restricted only in a log

    @Test func LIBRARY_17_3_aRestrictionThatOnlyALogHoldsFollows() throws {
        try writeTagList(tags: ["人物|家人"])
        // The iPhone restricted 人物|家人 at 09:00; then older settings replaced the file.
        try folder.write(
            #"{"restrictedTags": ["私人"], "restrictedTagsChanged": "2026-12-20T08:00:00.000Z"}"#, to: settingsFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["人物|家人"]))
            ]
        )
        var mac = try folder.library(as: macBook)

        try mac.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }

        try expectRestricted(["私人", "人物|家人", "人物|親人"], in: &mac)
    }

    @Test(arguments: [true, false])
    func LIBRARY_17_3_aTagThatLeavesACategoryRestrictedElsewhereIsRestricted(onlyInALog: Bool) throws {
        try writeTagList(tags: ["私人|小明"], categories: ["人物"])
        // Without a device, no log holds what the library restricts.
        var library = try folder.library(as: onlyInALog ? macBook : nil)
        if onlyInALog {
            let restricted = loggedRestricted(changed: at("09:00"), added: ["私人"])
            try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [], restrictedTags: restricted)])
        } else {
            try library.restrict(["私人"], at: at("09:00"))
        }
        try folder.write(#"{"restrictedTags": ["分級|限制級"]}"#, to: settingsFile)

        try library.editTagList(at: at("10:00")) { try $0.move("私人|小明", to: "人物") }

        #expect(library.rules.restrictedTags == ["分級|限制級", "人物|小明"])
        #expect(try folder.library().rules.restrictedTags == ["分級|限制級", "人物|小明"])
    }

    @Test func LIBRARY_17_3_aRestrictionThatALogTookBackDoesNotFollow() throws {
        try writeTagList(tags: ["人物|家人"])
        let settings = #"{"restrictedTags": ["私人"],   "restrictedTagsChanged": "2026-12-20T09:00:00.000Z"}"#
        try folder.write(settings, to: settingsFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("08:00"), [],
                    restrictedTags: loggedRestricted(changed: at("08:00"), added: ["人物|家人"])),
                logLine(
                    id: "p2", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), removed: ["人物|家人"])),
            ]
        )
        var mac = try folder.library(as: macBook)

        try mac.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }

        #expect(mac.tagList.tags == ["人物|親人"])
        #expect(folder.text(settingsFile) == settings)
        try expectRestricted(["私人"], in: &mac)
    }

    // MARK: - Restricted only in the library that saves

    @Test func LIBRARY_17_3_aRestrictionThatOnlyThisLibraryHasFollows() throws {
        try writeTagList(tags: ["人物|家人"])
        // Without a device, so that no log holds the restriction.
        var library = try folder.library(as: nil)
        try library.restrict(["人物|家人"], at: at("09:00"))
        try folder.write(#"{"restrictedTags": ["私人"]}"#, to: settingsFile)

        try library.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }

        try expectRestricted(["私人", "人物|家人", "人物|親人"], in: &library)
    }
}
