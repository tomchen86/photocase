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

        try expectRestricted(["人物|親人"], in: &mac)
    }

    @Test func LIBRARY_17_3_whatIsInACategoryThatAnotherDeviceRestrictedFollows() throws {
        try writeTagList(tags: ["角色|原神|胡桃", "人物|家人"])
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["角色|原神", "人物|家人", "角色|原神|胡桃"], at: at("09:00"))

        try mac.editTagList(at: at("10:00")) { try $0.rename("角色|原神", to: "Genshin") }

        try expectRestricted(["角色|Genshin", "人物|家人", "角色|Genshin|胡桃"], in: &mac)
    }

    enum Change: CaseIterable, Sendable {
        case moved, merged, deleted
    }

    @Test(arguments: Change.allCases)
    func LIBRARY_17_3_aTagThatAnotherDeviceRestrictedFollowsAMoveAMergeAndADeletion(change: Change) throws {
        try writeTagList(tags: ["人物|家人", "朋友|阿明", "地點|京都"], categories: ["私人"])
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["人物|家人", "地點|京都"], at: at("09:00"))

        try mac.editTagList(at: at("10:00")) { tags in
            switch change {
            case .moved: try tags.move("人物|家人", to: "私人")
            case .merged: try tags.merge("人物|家人", into: "朋友|阿明")
            case .deleted: try tags.delete("人物|家人")
            }
        }

        switch change {
        case .moved: try expectRestricted(["私人|家人", "地點|京都"], in: &mac)
        case .merged: try expectRestricted(["朋友|阿明", "地點|京都"], in: &mac)
        case .deleted: try expectRestricted(["地點|京都"], in: &mac)
        }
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

        try expectRestricted(["私人", "人物|親人"], in: &mac)
    }

    @Test func LIBRARY_17_3_aRestrictionThatOnlyALogHoldsIsKeptOnceWithTheTagItIsMergedInto() throws {
        try writeTagList(tags: ["人物|家人", "朋友|阿明"])
        try folder.write(
            #"{"restrictedTags": ["朋友|阿明", "私人"], "restrictedTagsChanged": "2026-12-20T08:00:00.000Z"}"#,
            to: settingsFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["人物|家人"]))
            ]
        )
        var mac = try folder.library(as: macBook)

        try mac.editTagList(at: at("10:00")) { try $0.merge("人物|家人", into: "朋友|阿明") }

        try expectRestricted(["朋友|阿明", "私人"], in: &mac)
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

        try expectRestricted(["私人", "人物|親人"], in: &library)
    }
}
