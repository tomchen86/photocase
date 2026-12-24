import PhotocaseCore
import Testing

/// What the tag list holds, how a tag is identified, and which names it takes.
@Suite struct TagListTests {
    // MARK: - Categories and tags

    @Test func TAGS_1_2_holdsCategoriesAndTagsInACategoryAndAtTheTopLevel() throws {
        var tags = TagList()

        try tags.addCategory("角色", in: nil)
        try tags.addCategory("原神", in: "角色")
        try tags.addTag("雷電將軍", in: "角色|原神")
        try tags.addTag("路人", in: "角色")
        try tags.addTag("待整理", in: nil)

        #expect(Set(tags.categories) == ["角色", "角色|原神"])
        #expect(Set(tags.tags) == ["角色|原神|雷電將軍", "角色|路人", "待整理"])
    }

    @Test func TAGS_1_2_keepsWhatACategoryHoldsInOrder() throws {
        var tags = TagList()
        try tags.addCategory("地點", in: nil)
        try tags.addCategory("人物", in: nil)
        try tags.addCategory("主題", in: nil)
        #expect(tags.categories == ["地點", "人物", "主題"])

        try tags.rename("人物", to: "People")
        #expect(tags.categories == ["地點", "People", "主題"])

        try tags.move("地點", to: "主題")
        try tags.move("主題|地點", to: nil)
        #expect(tags.categories == ["People", "主題", "地點"])
    }

    @Test func TAGS_1_2_refusesToPutAnythingInATag() throws {
        var tags = try makeTagList(tags: ["人物|家人", "人物|朋友"])

        #expect(throws: TagListError.tagHoldsNothing("人物|家人")) {
            try tags.addTag("爸爸", in: "人物|家人")
        }
        #expect(throws: TagListError.tagHoldsNothing("人物|家人")) {
            try tags.addCategory("長輩", in: "人物|家人")
        }
        #expect(throws: TagListError.tagHoldsNothing("人物|家人")) {
            try tags.move("人物|朋友", to: "人物|家人")
        }
        #expect(tags.categories == ["人物"])
        #expect(Set(tags.tags) == ["人物|家人", "人物|朋友"])
    }

    // MARK: - Paths

    @Test func TAGS_2_1_identifiesATagByItsCategoriesOutermostFirstThenItsName() throws {
        var tags = TagList()
        try tags.addCategory("角色", in: nil)
        try tags.addCategory("原神", in: TagPath(names: ["角色"]))
        try tags.addTag("雷電將軍", in: TagPath(names: ["角色", "原神"]))

        #expect(tags.tags.count == 1)
        let tag = try #require(tags.tags.first)
        #expect(tag.names == ["角色", "原神", "雷電將軍"])
        #expect(tag.text == "角色|原神|雷電將軍")
    }

    @Test func TAGS_2_1_readsAndWritesAPathWithBarsBetweenTheNames() {
        #expect(TagPath("角色|原神|雷電將軍").names == ["角色", "原神", "雷電將軍"])
        #expect(TagPath("作品|Fate/stay night").names == ["作品", "Fate/stay night"])
        #expect(TagPath("待整理").names == ["待整理"])
        #expect(TagPath(names: ["作品", "Fate/stay night"]).text == "作品|Fate/stay night")
        #expect(TagPath(names: ["待整理"]).text == "待整理")
    }

    /// Such a character is one with the `|` before it, for a program that goes by what a reader takes for one character.
    @Test(arguments: ["\u{1F3FD}", "\u{200D}x", "\u{301}e"])
    func TAGS_2_1_readsAPathWithANameThatBeginsWithAJoiningCharacter(name: String) {
        let path = TagPath("私人|" + name)

        #expect(path.names == ["私人", name])
        #expect(path == TagPath(names: ["私人", name]))
        #expect(TagPath("人物|" + name + "|家人").names == ["人物", name, "家人"])
    }

    @Test func TAGS_2_1_keepsTheSameNameInTwoCategoriesApart() throws {
        var tags = try makeTagList(tags: ["場景|海邊", "主題|海邊"])
        #expect(Set(tags.tags) == ["場景|海邊", "主題|海邊"])

        try tags.delete("主題|海邊")

        #expect(tags.tags == ["場景|海邊"])
    }

    @Test func TAGS_19_1_aChangeFindsATagHoweverItsPathIsWritten() throws {
        var tags = try makeTagList(tags: ["類型|Cosplay"])

        let report = try tags.rename("类型|cosplay", to: "角色扮演")

        #expect(tags.tags == ["類型|角色扮演"])
        #expect(report.tagChanges == [TagChange(from: "類型|Cosplay", to: "類型|角色扮演")])
    }

    @Test func TAGS_19_1_addsToACategoryHoweverItsPathIsWritten() throws {
        var tags = try makeTagList(categories: ["類型"])

        try tags.addTag("插畫", in: "类型")

        #expect(tags.tags == ["類型|插畫"])
        #expect(tags.categories == ["類型"])
    }

    @Test func TAGS_19_1_reportsAPinAndAColourByTheNamesInTheTagList() throws {
        var tags = try makeTagList(tags: ["類型|Cosplay"])

        try tags.setPins(["類型|ｃｏｓｐｌａｙ"])
        try tags.setStyle(CategoryStyle(color: "blue", icon: nil), of: "类型")

        #expect(tags.pins == ["類型|Cosplay"])
        #expect(tags.style(of: "類型") == CategoryStyle(color: "blue", icon: nil))
        #expect(tags.style(of: "类型") == CategoryStyle(color: "blue", icon: nil))
    }

    // MARK: - Names

    @Test func TAGS_3_1_keepsANameWithoutTheWhiteSpaceAroundIt() throws {
        var tags = try makeTagList(categories: ["角色"])

        try tags.addTag(" 雷電將軍 ", in: "角色")
        try tags.rename("角色", to: "Game Characters ")
        try tags.addCategory("\u{3000}地點\u{3000}", in: nil)

        #expect(tags.tags.map(\.names) == [["Game Characters", "雷電將軍"]])
        #expect(Set(tags.categories.map(\.names)) == [["Game Characters"], ["地點"]])
    }

    @Test(arguments: ["", "   ", "A|B", "A|\u{1F3FD}"])
    func TAGS_4_1_refusesANameThatIsEmptyOrHasABar(name: String) throws {
        var tags = try makeTagList(tags: ["人物|家人"])

        #expect(throws: TagListError.invalidName(name)) {
            try tags.addTag(name, in: "人物")
        }
        #expect(throws: TagListError.invalidName(name)) {
            try tags.addCategory(name, in: nil)
        }
        #expect(throws: TagListError.invalidName(name)) {
            try tags.rename("人物|家人", to: name)
        }
        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|家人"])
    }
}
