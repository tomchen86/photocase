import PhotocaseCore
import Testing

/// Which names count as the same, and what the tag list does when a name is used twice.
@Suite struct SameNamesTests {
    // MARK: - The same name

    @Test(arguments: [
        ("Cosplay", "cosplay"),
        ("Ｃｏｓｐｌａｙ", "Cosplay"),
        ("２Ｂ", "2b"),
        ("ﾐｸ", "ミク"),
        ("雷电将军", "雷電將軍"),
        ("鬼灭之刃", "鬼滅之刃"),
        ("頭髮", "頭發"),
        ("頭髮", "头发"),
        ("頭發", "头发"),
        ("之後", "之后"),
        ("皇后", "皇後"),
    ])
    func TAGS_5_1_namesThatDifferInCaseWidthOrChineseScriptAreTheSame(one: String, other: String) {
        #expect(TagList.isSameName(one, other))
        #expect(TagList.isSameName(other, one))
    }

    @Test(arguments: [("銀髮", "银发"), ("著作", "着作"), ("乾坤", "干坤")])
    func TAGS_5_1_comparesEachCharacterForItself(one: String, other: String) {
        #expect(TagList.isSameName(one, other))
        #expect(TagList.isSameName(other, one))
    }

    @Test func TAGS_5_1_comparesEachCharacterForItselfInTheTagList() throws {
        var tags = try makeTagList(tags: ["外觀|銀髮"])

        #expect(throws: TagListError.mergeInstead(item: nil, existing: "外觀|銀髮")) {
            try tags.addTag("银发", in: "外觀")
        }
        #expect(tags.tags.map(\.names) == [["外觀", "銀髮"]])
    }

    @Test(arguments: [
        ("Pokémon", "Pokemon"),
        ("ミク", "みく"),
        ("原神", "原神2"),
        ("①", "1"),
    ])
    func TAGS_5_1_namesThatDifferInAnythingElseAreDifferent(one: String, other: String) {
        #expect(TagList.isSameName(one, one))
        #expect(!TagList.isSameName(one, other))
        #expect(!TagList.isSameName(other, one))
    }

    // MARK: - A category and a tag with the same parent

    @Test func TAGS_6_1_refusesATagWhereACategoryHasTheName() throws {
        var tags = try makeTagList(categories: ["角色|原神"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神"))) {
            try tags.addTag("原神", in: "角色")
        }
        #expect(tags.tags.isEmpty)
        #expect(Set(tags.categories) == ["角色", "角色|原神"])
    }

    @Test func TAGS_6_1_refusesACategoryWhereATagHasTheNameWrittenDifferently() throws {
        var tags = try makeTagList(tags: ["類型|Cosplay"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "類型|Cosplay"))) {
            try tags.addCategory("ＣＯＳＰＬＡＹ", in: "類型")
        }
        #expect(tags.categories == ["類型"])
        #expect(tags.tags == ["類型|Cosplay"])
    }

    @Test func TAGS_6_1_refusesACategoryWhereATopLevelTagHasTheName() throws {
        var tags = try makeTagList(tags: ["待整理"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "待整理"))) {
            try tags.addCategory("待整理", in: nil)
        }
        #expect(tags.categories.isEmpty)
        #expect(tags.tags == ["待整理"])
    }

    @Test func TAGS_6_1_refusesACategoryWhoseNameHasTheSameSimplifiedFormAsATags() throws {
        var tags = try makeTagList(tags: ["時間|之後"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "時間|之後"))) {
            try tags.addCategory("之后", in: "時間")
        }
        #expect(tags.categories == ["時間"])
        #expect(tags.tags == ["時間|之後"])
    }

    @Test func TAGS_6_1_refusesARenameOfACategoryToTheNameOfATagBesideIt() throws {
        var tags = try makeTagList(tags: ["角色|路人"], categories: ["角色|原神"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "角色|路人"))) {
            try tags.rename("角色|原神", to: "路人")
        }
        #expect(Set(tags.categories) == ["角色", "角色|原神"])
        #expect(tags.tags == ["角色|路人"])
    }

    @Test func TAGS_6_1_refusesAMoveOfACategoryToWhereATagHasTheName() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色|原神"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "作品|原神"))) {
            try tags.move("角色|原神", to: "作品")
        }
        #expect(Set(tags.categories) == ["作品", "角色", "角色|原神"])
        #expect(tags.tags == ["作品|原神"])
    }

    @Test func TAGS_6_1_refusesAMergeThatWouldPutACategoryBesideATagOfItsName() throws {
        var tags = try makeTagList(tags: ["角色|原神|璃月"], categories: ["角色|Genshin|璃月"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "角色|原神|璃月"))) {
            try tags.merge("角色|Genshin", into: "角色|原神")
        }
        #expect(tags.tags == ["角色|原神|璃月"])
        #expect(Set(tags.categories) == ["角色", "角色|Genshin", "角色|Genshin|璃月", "角色|原神"])
    }

    @Test func TAGS_6_1_refusesAMergeThatWouldDoSoOneCategoryFurtherIn() throws {
        var tags = try makeTagList(tags: ["角色|Genshin|璃月|七星", "角色|Genshin|鍾離"], categories: ["角色|原神|璃月|七星"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神|璃月|七星"))) {
            try tags.merge("角色|Genshin", into: "角色|原神")
        }
        #expect(Set(tags.tags) == ["角色|Genshin|璃月|七星", "角色|Genshin|鍾離"])
        #expect(
            Set(tags.categories)
                == ["角色", "角色|Genshin", "角色|Genshin|璃月", "角色|原神", "角色|原神|璃月", "角色|原神|璃月|七星"]
        )
    }

    @Test func TAGS_6_1_refusesARenameToTheNameOfACategoryBesideIt() throws {
        var tags = try makeTagList(tags: ["角色|路人"], categories: ["角色|原神"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神"))) {
            try tags.rename("角色|路人", to: "原神")
        }
        #expect(tags.tags == ["角色|路人"])
    }

    @Test func TAGS_6_1_refusesAMoveToWhereACategoryHasTheName() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色|原神"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神"))) {
            try tags.move("作品|原神", to: "角色")
        }
        #expect(tags.tags == ["作品|原神"])
    }

    @Test func TAGS_6_1_refusesAMergeThatWouldPutATagBesideACategoryOfItsName() throws {
        var tags = try makeTagList(tags: ["角色|Genshin|璃月"], categories: ["角色|原神|璃月"])

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神|璃月"))) {
            try tags.merge("角色|Genshin", into: "角色|原神")
        }
        #expect(tags.tags == ["角色|Genshin|璃月"])
        #expect(Set(tags.categories) == ["角色", "角色|Genshin", "角色|原神", "角色|原神|璃月"])
    }

    // MARK: - Two of the same kind with the same parent

    @Test func TAGS_7_1_doesNotAddASecondTagOfTheSameName() throws {
        var tags = try makeTagList(tags: ["類型|Cosplay"])

        #expect(throws: TagListError.mergeInstead(item: nil, existing: "類型|Cosplay")) {
            try tags.addTag("cosplay", in: "類型")
        }
        #expect(tags.tags.map(\.names) == [["類型", "Cosplay"]])
    }

    @Test func TAGS_7_1_doesNotAddASecondCategoryOfTheSameName() throws {
        var tags = try makeTagList(categories: ["人物"])

        #expect(throws: TagListError.mergeInstead(item: nil, existing: "人物")) {
            try tags.addCategory("人物", in: nil)
        }
        #expect(tags.categories == ["人物"])
    }

    @Test func TAGS_7_1_reportsARenameToANeighboursNameAsAMerge() throws {
        var tags = try makeTagList(tags: ["類型|插圖", "類型|插畫"])

        #expect(throws: TagListError.mergeInstead(item: "類型|插圖", existing: "類型|插畫")) {
            try tags.rename("類型|插圖", to: "插畫")
        }
        #expect(Set(tags.tags) == ["類型|插圖", "類型|插畫"])
        #expect(tags.tags.count == 2)
    }

    @Test func TAGS_7_1_reportsAMoveToWhereAnotherCategoryHasTheNameAsAMerge() throws {
        var tags = try makeTagList(categories: ["場景|戶外", "主題|戶外"])

        #expect(throws: TagListError.mergeInstead(item: "主題|戶外", existing: "場景|戶外")) {
            try tags.move("主題|戶外", to: "場景")
        }
        #expect(Set(tags.categories) == ["場景", "場景|戶外", "主題", "主題|戶外"])
    }

    @Test func TAGS_7_1_reportsAMoveOfATagToWhereAnotherTagHasTheNameAsAMerge() throws {
        var tags = try makeTagList(tags: ["主題|海边", "場景|海邊"])

        #expect(throws: TagListError.mergeInstead(item: "主題|海边", existing: "場景|海邊")) {
            try tags.move("主題|海边", to: "場景")
        }
        #expect(Set(tags.tags) == ["主題|海边", "場景|海邊"])
        #expect(tags.tags.count == 2)
    }

    @Test func TAGS_7_1_reportsARenameOfACategoryToANeighboursNameAsAMerge() throws {
        var tags = try makeTagList(categories: ["角色|Genshin", "角色|原神"])

        #expect(throws: TagListError.mergeInstead(item: "角色|Genshin", existing: "角色|原神")) {
            try tags.rename("角色|Genshin", to: "原神")
        }
        #expect(Set(tags.categories) == ["角色", "角色|Genshin", "角色|原神"])
        #expect(tags.categories.count == 3)
    }

    @Test func TAGS_7_1_renamesATagWhoseNameIsOnlyWrittenDifferently() throws {
        var tags = try makeTagList(tags: ["類型|cosplay"])

        try tags.rename("類型|cosplay", to: "Cosplay")

        #expect(tags.tags.map(\.names) == [["類型", "Cosplay"]])
    }

    // MARK: - The same name elsewhere

    @Test func TAGS_8_1_addsATagAndReportsEveryOtherPlaceWithItsName() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色|原神", "周邊"])

        let report = try tags.addTag("原神", in: "周邊")

        #expect(Set(tags.tags) == ["作品|原神", "周邊|原神"])
        #expect(Set(report.sameNameElsewhere) == [TagListItem(.tag, "作品|原神"), TagListItem(.category, "角色|原神")])
        #expect(report.sameNameElsewhere.count == 2)
    }

    @Test func TAGS_8_1_renamesATagAndReportsTheSameNameWrittenInSimplifiedChinese() throws {
        var tags = try makeTagList(tags: ["主題|海边", "場景|沙灘"])

        let report = try tags.rename("場景|沙灘", to: "海邊")

        #expect(Set(tags.tags) == ["主題|海边", "場景|海邊"])
        #expect(report.sameNameElsewhere == [TagListItem(.tag, "主題|海边")])
    }

    @Test func TAGS_8_1_movesACategoryAndReportsEveryOtherPlaceWithItsName() throws {
        var tags = try makeTagList(tags: ["運動|戶外"], categories: ["主題|戶外", "戶外", "場景"])

        let report = try tags.move("戶外", to: "場景")

        #expect(Set(tags.categories) == ["運動", "主題", "主題|戶外", "場景", "場景|戶外"])
        #expect(Set(report.sameNameElsewhere) == [TagListItem(.category, "主題|戶外"), TagListItem(.tag, "運動|戶外")])
        #expect(report.sameNameElsewhere.count == 2)
    }

    @Test func TAGS_8_1_addsACategoryAndReportsATagWithItsName() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色"])

        let report = try tags.addCategory("原神", in: "角色")

        #expect(Set(tags.categories) == ["作品", "角色", "角色|原神"])
        #expect(report.sameNameElsewhere == [TagListItem(.tag, "作品|原神")])
    }

    @Test func TAGS_8_1_renamesACategoryAndReportsATagWithItsName() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色|Genshin"])

        let report = try tags.rename("角色|Genshin", to: "原神")

        #expect(Set(tags.categories) == ["作品", "角色", "角色|原神"])
        #expect(report.sameNameElsewhere == [TagListItem(.tag, "作品|原神")])
    }

    @Test func TAGS_8_1_movesATagAndReportsATagWithItsName() throws {
        var tags = try makeTagList(tags: ["主題|海邊", "海邊"], categories: ["場景"])

        let report = try tags.move("海邊", to: "場景")

        #expect(Set(tags.tags) == ["主題|海邊", "場景|海邊"])
        #expect(report.sameNameElsewhere == [TagListItem(.tag, "主題|海邊")])
    }

    @Test func TAGS_8_1_reportsNoPlaceWhenTheNameIsUsedNowhereElse() throws {
        var tags = try makeTagList(tags: ["角色|原神|雷電將軍", "作品|原神"])

        let report = try tags.addTag("胡桃", in: "角色|原神")

        #expect(Set(tags.tags) == ["角色|原神|雷電將軍", "角色|原神|胡桃", "作品|原神"])
        #expect(report.sameNameElsewhere.isEmpty)
    }

    // MARK: - Every shared name

    @Test func TAGS_9_1_listsEveryGroupOfCategoriesAndTagsThatShareAName() throws {
        let tags = try makeTagList(tags: ["作品|原神", "作品|原創", "主題|海邊", "場景|海边", "角色|原神|胡桃"])

        let groups = Set(tags.sameNameGroups.map { Set($0) })

        let expected: Set<Set<TagListItem>> = [
            [TagListItem(.tag, "作品|原神"), TagListItem(.category, "角色|原神")],
            [TagListItem(.tag, "主題|海邊"), TagListItem(.tag, "場景|海边")],
        ]
        #expect(groups == expected)
        #expect(tags.sameNameGroups.count == 2)
        #expect(tags.sameNameGroups.allSatisfy { $0.count == 2 })
        #expect(try makeTagList(tags: ["人物|家人", "人物|朋友"]).sameNameGroups.isEmpty)
        #expect(TagList().sameNameGroups.isEmpty)
    }

    @Test func TAGS_9_1_listsThreeWaysToWriteOneNameAsOneGroup() throws {
        let tags = try makeTagList(tags: ["外觀|頭髮", "造型|頭發", "特徵|头发"])

        let expected: Set<TagListItem> = [
            TagListItem(.tag, "外觀|頭髮"), TagListItem(.tag, "造型|頭發"), TagListItem(.tag, "特徵|头发"),
        ]
        #expect(tags.sameNameGroups.map { Set($0) } == [expected])
        #expect(tags.sameNameGroups.first?.count == 3)
    }
}
