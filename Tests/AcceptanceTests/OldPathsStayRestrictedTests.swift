import Foundation
import PhotocaseCore
import Testing

/// The old path of a restricted tag stays restricted for as long as a photo may have it.
@Suite struct OldPathsStayRestrictedTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
    }

    /// A library on the MacBook with these tags and categories, restricted tags, and tags of `旅行/IMG_0001.jpg`.
    func makeLibrary(
        tags: [TagPath],
        categories: [TagPath] = [],
        restricted: [TagPath],
        photo: [TagPath] = []
    ) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories))
        if !restricted.isEmpty {
            try library.restrict(restricted, at: at("08:00"))
        }
        if !photo.isEmpty {
            try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = photo }
        }
        return library
    }

    // MARK: - A tag file that cannot be read

    @Test func LIBRARY_24_1_keepsTheOldNameWhenATagFileCannotBeRead() throws {
        var library = try makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人"], photo: ["分級|限制級"])
        let whole = try #require(folder.text("旅行/_photocase.json"))
        try folder.write("not json", to: "旅行/_photocase.json")

        let report = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }

        #expect(report.unreadable == ["旅行/_photocase.json"])
        try folder.expectRestricted(["分級|R18", "分級|限制級", "人物|家人"], in: library)
        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.added == ["分級|R18"])
        #expect(logged.removed == [])

        // The file is repaired: its record was never renamed, and must not show.
        try folder.write(whole, to: "旅行/_photocase.json")
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級", "人物|家人"], in: library)
    }

    @Test(arguments: [true, false])
    func LIBRARY_24_1_keepsTheOldPathOfAMovedAndOfAMergedTag(moved: Bool) throws {
        var library = try makeLibrary(
            tags: ["人物|家人", "朋友|阿明"], categories: ["私人"], restricted: ["人物|家人"])
        try folder.write("not json", to: "旅行/_photocase.json")

        try library.editTagList(at: at("09:00")) { tags in
            if moved {
                try tags.move("人物|家人", to: "私人")
            } else {
                try tags.merge("人物|家人", into: "朋友|阿明")
            }
        }

        try folder.expectRestricted([moved ? "私人|家人" : "朋友|阿明", "人物|家人"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted([moved ? "私人|家人" : "朋友|阿明", "人物|家人"], in: library)
    }

    @Test func LIBRARY_24_1_keepsADeletedTagWhenATagFileCannotBeRead() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try folder.write("not json", to: "旅行/_photocase.json")

        try library.editTagList(at: at("09:00")) { try $0.delete("分級|限制級") }

        #expect(library.tagList.tags.isEmpty)
        try folder.expectRestricted(["分級|限制級"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級"], in: library)
    }

    @Test(arguments: [false, true])
    func LIBRARY_24_1_keepsTheOldNameOfARenamedCategory(holdingATag: Bool) throws {
        // Whatever the category holds, a photo may have a tag in it that the tag list does not have.
        var library = try makeLibrary(
            tags: holdingATag ? ["私人|家人"] : [], categories: ["私人"], restricted: ["私人"])
        try folder.write("not json", to: "旅行/_photocase.json")

        try library.editTagList(at: at("09:00")) { try $0.rename("私人", to: "不公開") }

        #expect(library.tagList.categories == ["不公開"])
        try folder.expectRestricted(["不公開", "私人"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(["不公開", "私人"], in: library)
    }

    @Test func LIBRARY_24_1_keepsThePathFromBeforeASaveThatChangesATagTwice() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], categories: ["其他"], restricted: ["分級|限制級"])
        try folder.write("not json", to: "旅行/_photocase.json")

        try library.editTagList(at: at("09:00")) { tags in
            try tags.rename("分級|限制級", to: "R18")
            try tags.move("分級|R18", to: "其他")
        }

        // No photo can have the path between the two changes, so nothing is said about that one.
        let expected: Set<TagPath> = ["其他|R18", "分級|限制級"]
        #expect(expected.isSubset(of: library.rules.restrictedTags))
        try library.bringUpToDate()
        for library in [library, try folder.library()] {
            #expect(expected.isSubset(of: library.rules.restrictedTags))
        }
    }

    @Test func LIBRARY_24_1_keepsTheOldNameOfATagThatAnotherDeviceRestricted() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [])
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["分級|限制級"], at: at("08:40"))
        try folder.write("not json", to: "旅行/_photocase.json")

        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }

        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    @Test func LIBRARY_24_1_leavesTheSettingsWhenTheTagIsNotRestricted() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        try folder.write("not json", to: "旅行/_photocase.json")
        let settings = try #require(folder.data(settingsFile))
        let number = try #require(folder.fileNumber(settingsFile))

        try library.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }

        #expect(library.tagList.tags == ["分級|限制級", "人物|親人"])
        #expect(folder.data(settingsFile) == settings)
        #expect(folder.fileNumber(settingsFile) == number)
        #expect(library.rules.restrictedTags == ["分級|限制級"])
    }

    // MARK: - A record that keeps the old path

    @Test(arguments: [false, true])
    func LIBRARY_24_1_keepsTheOldPathThatARecordKeeps(deleted: Bool) throws {
        var library = try makeLibrary(
            tags: ["角色|原神|胡桃"], restricted: ["角色|原神"], photo: ["角色|原神|胡桃", "角色|原神|新角色"])

        try library.editTagList(at: at("09:00")) { tags in
            if deleted {
                try tags.delete("角色|原神")
            } else {
                try tags.rename("角色|原神", to: "Genshin")
            }
        }

        // The tag list has no 新角色, so that tag stays as it is in the record (RECORDS-26.1).
        let kept = try library.values(of: "旅行/IMG_0001.jpg")?.tags
        #expect(kept == (deleted ? ["角色|原神|新角色"] : ["角色|Genshin|胡桃", "角色|原神|新角色"]))
        try folder.expectRestricted(deleted ? ["角色|原神"] : ["角色|Genshin", "角色|原神"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(deleted ? ["角色|原神"] : ["角色|Genshin", "角色|原神"], in: library)
    }

    @Test func LIBRARY_24_1_doesNotKeepANameThatAnotherTagTookInTheSameSave() throws {
        var library = try makeLibrary(tags: ["人物|家人", "人物|朋友"], restricted: ["人物|家人"], photo: ["人物|家人"])
        try library.set("京都/IMG_0002.jpg", at: at("08:40")) { $0.tags = ["人物|朋友"] }

        try library.editTagList(at: at("09:00")) { tags in
            try tags.rename("人物|家人", to: "親人")
            try tags.rename("人物|朋友", to: "家人")
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|親人"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["人物|家人"])
        try folder.expectRestricted(["人物|親人"], in: library)
    }

    // MARK: - The order in which the files are written

    @Test func LIBRARY_26_1_keepsTheOldNameUntilEveryRecordHasTheNewOne() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) {
                try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
            }
            #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
            try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)

            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
            try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|R18"], in: library)
    }

    @Test func LIBRARY_26_1_keepsTheOldNameUntilAnotherDevicesRenameIsInEveryRecord() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["tags": ["分級|限制級"]],
                            after: ["tags": ["分級|R18"]])
                    ],
                    restrictedTags: loggedRestricted(changed: at("10:00"), added: ["分級|R18"], removed: ["分級|限制級"]))
            ]
        )

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["分級|限制級"])
            let restricted = try folder.library().rules.restrictedTags
            #expect(Set(restricted) == ["分級|限制級", "分級|R18"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|R18"], in: library)
    }

    @Test func LIBRARY_26_1_restrictsTheTagThatAnUndoGivesBackBeforeTheRecordGetsIt() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let saved = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        let change = try #require(saved.change)

        try folder.withLibraryFilesThatCannotBeWritten {
            #expect(throws: (any Error).self) { try library.undo(change.id, at: at("10:00")) }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["分級|R18"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }
}
