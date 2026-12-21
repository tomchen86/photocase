import PhotocaseCore
import Testing

/// Renaming, moving, merging, and deleting: where each tag went, and the changes the tag list refuses.
@Suite struct TagListChangesTests {
    // MARK: - Where each tag went

    @Test func TAGS_10_1_reportsARenamedTag() throws {
        var tags = try makeTagList(tags: ["角色|原神|雷电将军", "角色|原神|胡桃"])

        let report = try tags.rename("角色|原神|雷电将军", to: "雷電將軍")

        #expect(Set(tags.tags) == ["角色|原神|雷電將軍", "角色|原神|胡桃"])
        #expect(report.tagChanges == [TagChange(from: "角色|原神|雷电将军", to: "角色|原神|雷電將軍")])
    }

    @Test func TAGS_10_1_reportsEveryTagInARenamedCategory() throws {
        var tags = try makeTagList(tags: ["角色|原神|胡桃", "角色|原神|璃月|刻晴", "角色|路人"])

        let report = try tags.rename("角色|原神", to: "Genshin")

        #expect(Set(tags.tags) == ["角色|Genshin|胡桃", "角色|Genshin|璃月|刻晴", "角色|路人"])
        #expect(Set(tags.categories) == ["角色", "角色|Genshin", "角色|Genshin|璃月"])
        let expected: Set<TagChange> = [
            TagChange(from: "角色|原神|胡桃", to: "角色|Genshin|胡桃"),
            TagChange(from: "角色|原神|璃月|刻晴", to: "角色|Genshin|璃月|刻晴"),
        ]
        #expect(Set(report.tagChanges) == expected)
        #expect(report.tagChanges.count == 2)
    }

    @Test func TAGS_10_1_reportsEveryTagInAMovedCategory() throws {
        var tags = try makeTagList(tags: ["場景|夜景", "場景|戶外|海邊"], categories: ["主題"])

        let report = try tags.move("場景", to: "主題")

        #expect(Set(tags.tags) == ["主題|場景|夜景", "主題|場景|戶外|海邊"])
        #expect(Set(tags.categories) == ["主題", "主題|場景", "主題|場景|戶外"])
        let expected: Set<TagChange> = [
            TagChange(from: "場景|夜景", to: "主題|場景|夜景"),
            TagChange(from: "場景|戶外|海邊", to: "主題|場景|戶外|海邊"),
        ]
        #expect(Set(report.tagChanges) == expected)
        #expect(report.tagChanges.count == 2)
    }

    @Test func TAGS_10_1_reportsATagMovedToTheTopLevel() throws {
        var tags = try makeTagList(tags: ["人物|小明"])

        let report = try tags.move("人物|小明", to: nil)

        #expect(tags.tags == ["小明"])
        #expect(tags.categories == ["人物"])
        #expect(report.tagChanges == [TagChange(from: "人物|小明", to: "小明")])
    }

    @Test func TAGS_10_1_reportsATagMergedIntoAnother() throws {
        var tags = try makeTagList(tags: ["人物|小明", "朋友|阿明"])

        let report = try tags.merge("人物|小明", into: "朋友|阿明")

        #expect(tags.tags == ["朋友|阿明"])
        #expect(report.tagChanges == [TagChange(from: "人物|小明", to: "朋友|阿明")])
    }

    @Test func TAGS_10_1_reportsEveryTagOfACategoryMergedIntoAnother() throws {
        var tags = try makeTagList(tags: [
            "角色|Genshin|雷电将军", "角色|Genshin|鍾離", "角色|Genshin|璃月|刻晴",
            "角色|原神|雷電將軍", "角色|原神|胡桃",
        ])

        let report = try tags.merge("角色|Genshin", into: "角色|原神")

        #expect(Set(tags.categories) == ["角色", "角色|原神", "角色|原神|璃月"])
        #expect(Set(tags.tags) == ["角色|原神|雷電將軍", "角色|原神|胡桃", "角色|原神|鍾離", "角色|原神|璃月|刻晴"])
        #expect(tags.tags.count == 4)
        let expected: Set<TagChange> = [
            TagChange(from: "角色|Genshin|雷电将军", to: "角色|原神|雷電將軍"),
            TagChange(from: "角色|Genshin|鍾離", to: "角色|原神|鍾離"),
            TagChange(from: "角色|Genshin|璃月|刻晴", to: "角色|原神|璃月|刻晴"),
        ]
        #expect(Set(report.tagChanges) == expected)
        #expect(report.tagChanges.count == 3)
    }

    @Test func TAGS_10_1_reportsADeletedTagWithNoNewPath() throws {
        var tags = try makeTagList(tags: ["人物|家人", "人物|同事"])

        let report = try tags.delete("人物|同事")

        #expect(tags.tags == ["人物|家人"])
        #expect(report.tagChanges == [TagChange(from: "人物|同事", to: nil)])
    }

    @Test func TAGS_10_1_reportsEveryTagOfADeletedCategoryWithNoNewPath() throws {
        var tags = try makeTagList(tags: ["場景|夜景", "場景|戶外|海邊", "人物|家人"])

        let report = try tags.delete("場景")

        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|家人"])
        let expected: Set<TagChange> = [
            TagChange(from: "場景|夜景", to: nil),
            TagChange(from: "場景|戶外|海邊", to: nil),
        ]
        #expect(Set(report.tagChanges) == expected)
        #expect(report.tagChanges.count == 2)
    }

    // MARK: - Changes the tag list refuses

    @Test func TAGS_11_1_refusesToMoveACategoryIntoItselfOrACategoryInsideIt() throws {
        var tags = try makeTagList(tags: ["場景|戶外|海邊"])

        #expect(throws: TagListError.insideItself) {
            try tags.move("場景", to: "場景|戶外")
        }
        #expect(throws: TagListError.insideItself) {
            try tags.move("場景", to: "場景")
        }
        #expect(Set(tags.categories) == ["場景", "場景|戶外"])
        #expect(tags.tags == ["場景|戶外|海邊"])
    }

    @Test func TAGS_11_1_refusesToMergeACategoryWithItselfOrOneAboveOrBelowIt() throws {
        var tags = try makeTagList(tags: ["場景|戶外|海邊"])

        #expect(throws: TagListError.insideItself) {
            try tags.merge("場景", into: "場景|戶外")
        }
        #expect(throws: TagListError.insideItself) {
            try tags.merge("場景|戶外", into: "場景")
        }
        #expect(throws: TagListError.insideItself) {
            try tags.merge("場景", into: "場景")
        }
        #expect(Set(tags.categories) == ["場景", "場景|戶外"])
        #expect(tags.tags == ["場景|戶外|海邊"])
    }

    @Test func TAGS_12_1_refusesToMergeATagAndACategory() throws {
        var tags = try makeTagList(tags: ["作品|原神"], categories: ["角色|原神"])

        #expect(throws: TagListError.differentKinds) {
            try tags.merge("作品|原神", into: "角色|原神")
        }
        #expect(throws: TagListError.differentKinds) {
            try tags.merge("角色|原神", into: "作品|原神")
        }
        #expect(tags.tags == ["作品|原神"])
        #expect(Set(tags.categories) == ["作品", "角色", "角色|原神"])
    }

    @Test func TAGS_13_1_refusesAChangeToWhatTheTagListDoesNotHave() throws {
        var tags = try makeTagList(tags: ["人物|家人"])

        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.rename("人物|同事", to: "同學")
        }
        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.move("人物|同事", to: nil)
        }
        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.merge("人物|同事", into: "人物|家人")
        }
        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.merge("人物|家人", into: "人物|同事")
        }
        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.delete("人物|同事")
        }
        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try tags.setPins(["人物|同事"])
        }
        #expect(throws: TagListError.notInTagList("地點")) {
            try tags.setStyle(CategoryStyle(color: "red", icon: nil), of: "地點")
        }
        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|家人"])
        #expect(tags.pins == ["人物"])
    }

    @Test func TAGS_13_1_refusesToAddToOrMoveIntoACategoryTheTagListDoesNotHave() throws {
        var tags = try makeTagList(tags: ["人物|家人"])

        #expect(throws: TagListError.notInTagList("角色|原神")) {
            try tags.addTag("胡桃", in: "角色|原神")
        }
        #expect(throws: TagListError.notInTagList("角色|原神")) {
            try tags.addCategory("璃月", in: "角色|原神")
        }
        #expect(throws: TagListError.notInTagList("朋友")) {
            try tags.move("人物|家人", to: "朋友")
        }
        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|家人"])
    }
}
