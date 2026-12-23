import Foundation
import PhotocaseCore
import Testing

/// What a merge does to the tag list.
@Suite struct MergeTests {
    @Test func TAGS_18_1_removesATagMergedIntoAnother() throws {
        var tags = try makeTagList(tags: ["人物|小明", "朋友|阿明", "朋友|小華"])

        try tags.merge("人物|小明", into: "朋友|阿明")

        #expect(tags.tags == ["朋友|阿明", "朋友|小華"])
        #expect(Set(tags.categories) == ["人物", "朋友"])
    }

    @Test func TAGS_18_1_joinsCategoriesAndTagsOfTheSameNameAtEveryDepth() throws {
        var tags = try makeTagList(tags: [
            "角色|Genshin|鍾離", "角色|Genshin|璃月|刻晴", "角色|Genshin|璃月|凝光",
            "角色|原神|胡桃", "角色|原神|璃月|刻晴", "角色|原神|璃月|香菱",
        ])

        let report = try tags.merge("角色|Genshin", into: "角色|原神")

        #expect(Set(tags.categories) == ["角色", "角色|原神", "角色|原神|璃月"])
        #expect(tags.categories.count == 3)
        let expectedTags: Set<TagPath> = [
            "角色|原神|胡桃", "角色|原神|鍾離", "角色|原神|璃月|刻晴", "角色|原神|璃月|香菱", "角色|原神|璃月|凝光",
        ]
        #expect(Set(tags.tags) == expectedTags)
        #expect(tags.tags.count == 5)
        let expectedChanges: Set<TagChange> = [
            TagChange(from: "角色|Genshin|鍾離", to: "角色|原神|鍾離"),
            TagChange(from: "角色|Genshin|璃月|刻晴", to: "角色|原神|璃月|刻晴"),
            TagChange(from: "角色|Genshin|璃月|凝光", to: "角色|原神|璃月|凝光"),
        ]
        #expect(Set(report.tagChanges) == expectedChanges)
        #expect(report.tagChanges.count == 3)
    }

    @Test func TAGS_18_1_joinsCategoriesOfTheSameNameTwoLevelsDown() throws {
        let folder = try TestFolder()
        var library = try Library.open(folder.url)
        var tags = try makeTagList(tags: [
            "角色|Genshin|璃月|七星|刻晴", "角色|Genshin|璃月|七星|凝光",
            "角色|原神|璃月|七星|刻晴", "角色|原神|璃月|七星|甘雨",
        ])

        let report = try tags.merge("角色|Genshin", into: "角色|原神")

        let expectedCategories: [TagPath] = ["角色", "角色|原神", "角色|原神|璃月", "角色|原神|璃月|七星"]
        let expectedTags: [TagPath] = ["角色|原神|璃月|七星|刻晴", "角色|原神|璃月|七星|甘雨", "角色|原神|璃月|七星|凝光"]
        #expect(tags.categories == expectedCategories)
        #expect(tags.tags == expectedTags)
        let expectedChanges: Set<TagChange> = [
            TagChange(from: "角色|Genshin|璃月|七星|刻晴", to: "角色|原神|璃月|七星|刻晴"),
            TagChange(from: "角色|Genshin|璃月|七星|凝光", to: "角色|原神|璃月|七星|凝光"),
        ]
        #expect(Set(report.tagChanges) == expectedChanges)
        #expect(report.tagChanges.count == 2)

        try library.save(tags)
        let opened = try Library.open(folder.url).tagList
        #expect(opened.categories == expectedCategories)
        #expect(opened.tags == expectedTags)
    }

    @Test func TAGS_1_2_putsWhatAMergeBringsAfterThoseOfItsKindAlreadyThereInItsOrder() throws {
        var tags = TagList()
        try tags.addCategory("角色", in: nil)
        try tags.addCategory("Genshin", in: "角色")
        for name in ["鍾離", "胡桃", "魈"] {
            try tags.addTag(name, in: "角色|Genshin")
        }
        for name in ["蒙德", "璃月", "須彌"] {
            try tags.addCategory(name, in: "角色|Genshin")
        }
        try tags.addCategory("原神", in: "角色")
        for name in ["胡桃", "雷電將軍"] {
            try tags.addTag(name, in: "角色|原神")
        }
        for name in ["璃月", "稻妻"] {
            try tags.addCategory(name, in: "角色|原神")
        }

        try tags.merge("角色|Genshin", into: "角色|原神")

        #expect(tags.tags == ["角色|原神|胡桃", "角色|原神|雷電將軍", "角色|原神|鍾離", "角色|原神|魈"])
        #expect(
            tags.categories == ["角色", "角色|原神", "角色|原神|璃月", "角色|原神|稻妻", "角色|原神|蒙德", "角色|原神|須彌"])
    }

    @Test func TAGS_18_1_theOtherKeepsItsNameColourAndIcon() throws {
        var tags = try makeTagList(tags: ["People|小明"], categories: ["人物"])
        try tags.setStyle(CategoryStyle(color: "blue", icon: "person.fill"), of: "People")
        try tags.setStyle(CategoryStyle(color: "orange", icon: "person.2.fill"), of: "人物")

        try tags.merge("People", into: "人物")

        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|小明"])
        #expect(tags.style(of: "人物") == CategoryStyle(color: "orange", icon: "person.2.fill"))
    }

    @Test func TAGS_18_1_theOtherTakesNeitherColourNorIconFromTheMergedOne() throws {
        var tags = try makeTagList(tags: ["People|小明"], categories: ["人物"])
        try tags.setStyle(CategoryStyle(color: "blue", icon: "person.fill"), of: "People")

        try tags.merge("People", into: "人物")

        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|小明"])
        #expect(tags.style(of: "人物") == noStyle)
    }

    @Test func TAGS_18_1_theOtherKeepsItsUnrecognizedFields() throws {
        let folder = try TestFolder()
        try folder.write(
            """
            {"categories": [
              {"name": "People", "x-sort": "name", "x-note": "old", "tags": ["小明"]},
              {"name": "人物", "x-sort": "manual"}
            ]}
            """,
            to: tagListFile
        )
        var library = try Library.open(folder.url)

        var tags = library.tagList
        try tags.merge("People", into: "人物")
        try library.save(tags)

        let written = try #require(folder.json(tagListFile))
        let categories = try #require(written["categories"] as? [[String: Any]])
        #expect(categories.count == 1)
        #expect(categories.first?["name"] as? String == "人物")
        #expect(categories.first?["x-sort"] as? String == "manual")
        #expect(categories.first?["x-note"] == nil)
        #expect(categories.first?["tags"] as? [String] == ["小明"])
    }
}
