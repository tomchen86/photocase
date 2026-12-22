import Foundation
import PhotocaseCore
import Testing

/// The restricted tags in the settings, when the tag list changes.
@Suite struct RestrictedTagsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A library with these tags and categories, whose rules all differ from the defaults and whose restricted tags
    /// are these.
    private func makeLibrary(
        tags: [TagPath],
        categories: [TagPath] = [],
        restricted: [TagPath]
    ) throws -> Library {
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: tags, categories: categories))
        try library.save(rules(restricted: restricted))
        return library
    }

    private func rules(restricted: [TagPath]) -> OrganizingRules {
        var rules = rulesOfTheirOwn
        rules.restrictedTags = restricted
        return rules
    }

    /// Expects these restricted tags, and every other rule as `makeLibrary` set it: in the library, in the folder
    /// opened again, and as texts in the settings.
    private func expectRestricted(
        _ expected: [String],
        in library: Library,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let rules = rules(restricted: expected.map { TagPath($0) })
        #expect(library.rules == rules, sourceLocation: sourceLocation)
        #expect(try Library.open(folder.url).rules == rules, sourceLocation: sourceLocation)
        #expect(
            folder.json(settingsFile)?["restrictedTags"] as? [String] == expected,
            sourceLocation: sourceLocation
        )
    }

    // MARK: - Renamed

    @Test func LIBRARY_17_3_aRestrictedTagFollowsItsRenamedTag() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人"])
        var tags = library.tagList

        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)

        try expectRestricted(["分級|限制級", "人物|家人", "分級|R18"], in: library)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|R18", "人物|家人"])
    }

    @Test func LIBRARY_17_3_keepsTheOtherRulesAndUnrecognizedFieldsOfTheSettings() throws {
        try folder.write(
            #"{"restrictedTags": ["分級|限制級"], "folderRule": "{yyyy}", "renaming": true, "x-note": "mine"}"#,
            to: settingsFile
        )
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["分級|限制級"]))
        var tags = library.tagList

        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)

        var expected = defaultRules
        expected.folderRule = "{yyyy}"
        expected.renaming = true
        expected.restrictedTags = ["分級|限制級", "分級|R18"]
        #expect(library.rules == expected)
        #expect(try Library.open(folder.url).rules == expected)
        let written = folder.json(settingsFile)
        #expect(written?["restrictedTags"] as? [String] == ["分級|限制級", "分級|R18"])
        #expect(written?["folderRule"] as? String == "{yyyy}")
        #expect(written?["renaming"] as? Bool == true)
        #expect(written?["x-note"] as? String == "mine")
    }

    @Test func LIBRARY_17_3_restrictedTagsFollowARenamedCategoryAndWhatIsInIt() throws {
        var library = try makeLibrary(
            tags: ["角色|原神|胡桃", "人物|家人"],
            restricted: ["角色|原神", "角色|原神|胡桃", "人物|家人"]
        )
        var tags = library.tagList

        try tags.rename("角色|原神", to: "Genshin")
        try library.save(tags)

        let restricted = library.rules.restrictedTags
        #expect(restricted.prefix(3) == ["角色|原神", "角色|原神|胡桃", "人物|家人"])
        #expect(Set(restricted.dropFirst(3)) == ["角色|Genshin", "角色|Genshin|胡桃"])
        #expect(restricted.count == 5)
        try expectRestricted(restricted.map(\.text), in: library)
    }

    // MARK: - Moved

    @Test func LIBRARY_17_3_aRestrictedTagFollowsItsMovedTag() throws {
        var library = try makeLibrary(
            tags: ["人物|家人", "分級|限制級"],
            categories: ["私人"],
            restricted: ["人物|家人", "分級|限制級"]
        )
        var tags = library.tagList

        try tags.move("人物|家人", to: "私人")
        try library.save(tags)

        try expectRestricted(["人物|家人", "分級|限制級", "私人|家人"], in: library)
    }

    @Test func LIBRARY_17_3_aRestrictedTagInsideAMovedCategoryFollows() throws {
        var library = try makeLibrary(
            tags: ["分級|成人|限制級", "人物|家人"],
            categories: ["其他"],
            restricted: ["分級|成人|限制級", "人物|家人"]
        )
        var tags = library.tagList

        try tags.move("分級", to: "其他")
        try library.save(tags)

        try expectRestricted(["分級|成人|限制級", "人物|家人", "其他|分級|成人|限制級"], in: library)
    }

    // MARK: - Merged

    @Test func LIBRARY_17_3_twoRestrictedTagsThatMergeBothStay() throws {
        var library = try makeLibrary(
            tags: ["分級|R18", "人物|家人", "分級|限制級"],
            restricted: ["分級|R18", "人物|家人", "分級|限制級"]
        )
        var tags = library.tagList

        try tags.merge("分級|R18", into: "分級|限制級")
        try library.save(tags)

        try expectRestricted(["分級|R18", "人物|家人", "分級|限制級"], in: library)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|限制級", "人物|家人"])
    }

    @Test func LIBRARY_17_3_restrictedTagsFollowAMergedCategoryAndWhatIsInIt() throws {
        var library = try makeLibrary(
            tags: ["角色|Genshin|雷电将军", "角色|Genshin|鍾離", "角色|原神|雷電將軍"],
            restricted: ["角色|Genshin|鍾離", "角色|Genshin", "角色|原神|雷電將軍", "角色|Genshin|雷电将军", "角色|原神"]
        )
        var tags = library.tagList

        try tags.merge("角色|Genshin", into: "角色|原神")
        try library.save(tags)

        try expectRestricted(
            ["角色|Genshin|鍾離", "角色|Genshin", "角色|原神|雷電將軍", "角色|Genshin|雷电将军", "角色|原神", "角色|原神|鍾離"], in: library)
    }

    // MARK: - Out of a restricted category

    @Test(arguments: [true, false])
    func LIBRARY_17_3_aTagThatLeavesARestrictedCategoryIsRestricted(moved: Bool) throws {
        var library = try makeLibrary(
            tags: ["私人|小明", "朋友|阿明", "分級|限制級"], categories: ["人物"], restricted: ["私人", "分級|限制級"])
        var tags = library.tagList

        if moved {
            try tags.move("私人|小明", to: "人物")
        } else {
            try tags.merge("私人|小明", into: "朋友|阿明")
        }
        try library.save(tags)

        try expectRestricted(["私人", "分級|限制級", moved ? "人物|小明" : "朋友|阿明"], in: library)
    }

    @Test func LIBRARY_17_3_aCategoryThatLeavesARestrictedCategoryIsRestrictedOnce() throws {
        var library = try makeLibrary(
            tags: ["私人|家|爸爸", "私人|家|媽媽"], categories: ["人物"], restricted: ["私人"])
        var tags = library.tagList

        try tags.move("私人|家", to: "人物")
        try library.save(tags)

        // What is in the category is restricted with it.
        try expectRestricted(["私人", "人物|家"], in: library)
        #expect(library.tagList.tags == ["人物|家|爸爸", "人物|家|媽媽"])
    }

    /// Changes after which the tag is still inside a restricted category.
    enum Inside: CaseIterable {
        case renamed, movedDeeper, movedToAnother

        func change(_ tags: inout TagList) throws {
            switch self {
            case .renamed: try tags.rename("私人|小明", to: "阿明")
            case .movedDeeper: try tags.move("私人|小明", to: "私人|朋友")
            case .movedToAnother: try tags.move("私人|小明", to: "秘密")
            }
        }
    }

    @Test(arguments: Inside.allCases)
    func LIBRARY_17_3_leavesTheSettingsWhenATagStaysInsideARestrictedCategory(change: Inside) throws {
        var library = try makeLibrary(
            tags: ["私人|小明"], categories: ["私人|朋友", "秘密"], restricted: ["私人", "秘密"])
        let settings = try #require(folder.data(settingsFile))
        let number = try #require(folder.fileNumber(settingsFile))
        var tags = library.tagList

        try change.change(&tags)
        try library.save(tags)

        #expect(folder.data(settingsFile) == settings)
        #expect(folder.fileNumber(settingsFile) == number)
        try expectRestricted(["私人", "秘密"], in: library)
    }

    // MARK: - More than one change, and other ways to write a name

    @Test func LIBRARY_17_3_followsTwoChangesSavedAtOnce() throws {
        var library = try makeLibrary(
            tags: ["分級|限制級", "人物|家人"],
            categories: ["其他"],
            restricted: ["分級|限制級", "人物|家人"]
        )
        var tags = library.tagList

        try tags.rename("分級|限制級", to: "R18")
        try tags.move("分級", to: "其他")
        try library.save(tags)

        try expectRestricted(["分級|限制級", "人物|家人", "其他|分級|R18"], in: library)
    }

    @Test func LIBRARY_17_3_onlyTheNewNameFollowsTheChangeOfALaterSave() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)

        tags = library.tagList
        try tags.rename("分級", to: "Rating")
        try library.save(tags)

        // Nothing is called 分級|限制級 any more, so nothing of that name goes into Rating.
        try expectRestricted(["分級|限制級", "分級|R18", "Rating|R18"], in: library)
    }

    @Test func LIBRARY_17_3_aRestrictedTagWrittenAnotherWayFollowsAndTakesTheTagListsNames() throws {
        try folder.write(#"{"restrictedTags": ["分級|限制级"]}"#, to: settingsFile)
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["分級|限制級"]))
        var tags = library.tagList

        try tags.rename("分級", to: "Rating")
        try library.save(tags)

        #expect(library.rules.restrictedTags == ["分級|限制级", "Rating|限制級"])
        #expect(try Library.open(folder.url).rules.restrictedTags == ["分級|限制级", "Rating|限制級"])
        #expect(folder.json(settingsFile)?["restrictedTags"] as? [String] == ["分級|限制级", "Rating|限制級"])
    }

    // MARK: - A change follows once

    @Test func LIBRARY_17_3_aSavedChangeIsNotAppliedAgainToTheTagListSavedBefore() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)
        try tags.addTag("限制級", in: "分級")
        try library.save(tags)
        try library.save(rules(restricted: ["分級|限制級"]))

        try tags.addTag("朋友", in: "人物")
        try library.save(tags)

        try expectRestricted(["分級|限制級"], in: library)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|R18", "分級|限制級", "人物|家人", "人物|朋友"])
    }

    @Test func LIBRARY_17_3_aSavedChangeIsNotAppliedAgainToTheTagListTheLibraryHas() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)
        tags = library.tagList
        try tags.addTag("限制級", in: "分級")
        try library.save(tags)
        try library.save(rules(restricted: ["分級|限制級"]))

        tags = library.tagList
        try tags.addTag("朋友", in: "人物")
        try library.save(tags)

        try expectRestricted(["分級|限制級"], in: library)
    }

    @Test func LIBRARY_17_3_aChangeFollowsWhenALibraryOpenedAfterItSavesTheTagList() throws {
        let first = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        var tags = first.tagList
        try tags.rename("分級|限制級", to: "R18")

        var second = try Library.open(folder.url)
        try second.save(tags)

        try expectRestricted(["分級|限制級", "分級|R18"], in: second)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|R18", "人物|家人"])
    }

    @Test func LIBRARY_17_3_aChangeOneLibrarySavedIsNotAppliedAgainByAnother() throws {
        var first = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        var tags = first.tagList
        try tags.rename("分級|限制級", to: "R18")
        try first.save(tags)
        try tags.addTag("限制級", in: "分級")
        try first.save(tags)
        try first.save(rules(restricted: ["分級|限制級"]))

        var second = try Library.open(folder.url)
        try tags.addTag("朋友", in: "人物")
        try second.save(tags)

        try expectRestricted(["分級|限制級"], in: second)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|R18", "分級|限制級", "人物|家人", "人物|朋友"])
    }

    @Test func LIBRARY_17_3_followsAChangeOfACopyAfterAnotherCopyWasSaved() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        var first = library.tagList
        var second = library.tagList
        try first.rename("分級|限制級", to: "R18")
        try second.rename("人物|家人", to: "親人")

        try library.save(second)
        try library.save(first)

        try expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test func LIBRARY_17_3_aSavedChangeIsNotAppliedLaterToATagRestrictedUnderTheOldName() throws {
        // No tag is restricted when the rename is saved.
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: [])
        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        try library.save(tags)
        try tags.addTag("限制級", in: "分級")
        try library.save(tags)
        try library.save(rules(restricted: ["分級|限制級"]))

        try tags.addTag("朋友", in: "人物")
        try library.save(tags)

        try expectRestricted(["分級|限制級"], in: library)
        #expect(try Library.open(folder.url).tagList.tags == ["分級|R18", "分級|限制級", "人物|家人", "人物|朋友"])
    }

    // MARK: - The restricted tags that do not change

    @Test func LIBRARY_17_3_leavesTheOtherRestrictedTagsAsTheyAreWritten() throws {
        try folder.write(#"{"restrictedTags": ["分級|限制级", "舊的|標籤", "人物|家人"]}"#, to: settingsFile)
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["分級|限制級", "人物|家人"]))
        var tags = library.tagList

        try tags.rename("人物|家人", to: "親人")
        try library.save(tags)

        let expected = ["分級|限制级", "舊的|標籤", "人物|家人", "人物|親人"]
        #expect(library.rules.restrictedTags == expected.map { TagPath($0) })
        #expect(try Library.open(folder.url).rules.restrictedTags == expected.map { TagPath($0) })
        #expect(folder.json(settingsFile)?["restrictedTags"] as? [String] == expected)
    }

    @Test func LIBRARY_17_3_keepsOnlyTheFirstOfTwoThatNameOneTagWhenAnotherFollows() throws {
        try folder.write(#"{"restrictedTags": ["分級|限制级", "人物|家人", "分級|限制級"]}"#, to: settingsFile)
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["分級|限制級", "人物|家人"]))
        var tags = library.tagList

        try tags.rename("人物|家人", to: "親人")
        try library.save(tags)

        #expect(folder.json(settingsFile)?["restrictedTags"] as? [String] == ["分級|限制级", "人物|家人", "人物|親人"])
        #expect(library.rules.restrictedTags == ["分級|限制级", "人物|家人", "人物|親人"])
    }

    // MARK: - Nothing to follow

    @Test func LIBRARY_17_3_aChangeThatNamesNoRestrictedTagLeavesTheSettingsAlone() throws {
        let settings = #"{"restrictedTags": ["分級|限制级", "舊的|標籤"],   "folderRule": "{yyyy}"}"#
        try folder.write(settings, to: settingsFile)
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["分級|限制級", "人物|家人"]))
        var tags = library.tagList

        try tags.rename("人物|家人", to: "親人")
        try library.save(tags)

        #expect(folder.text(settingsFile) == settings)
        #expect(library.rules.restrictedTags == ["分級|限制级", "舊的|標籤"])
        #expect(try Library.open(folder.url).rules.restrictedTags == ["分級|限制级", "舊的|標籤"])
        #expect(try Library.open(folder.url).tagList.tags == ["分級|限制級", "人物|親人"])
    }

    @Test func LIBRARY_17_3_writesNoSettingsForALibraryWithoutAny() throws {
        var library = try Library.open(folder.url)
        try library.save(makeTagList(tags: ["人物|家人"]))
        var tags = library.tagList

        try tags.rename("人物|家人", to: "親人")
        try library.save(tags)

        #expect(folder.contents == ["_photocase/", "_photocase/tag-list.json"])
        #expect(library.rules == defaultRules)
    }
}
