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

    @Test func TAGS_18_1_theOtherKeepsItsNameColourAndIcon() throws {
        var tags = try makeTagList(tags: ["People|小明"], categories: ["人物"])
        try tags.setStyle(CategoryStyle(color: "blue", icon: "person.fill"), of: "People")
        try tags.setStyle(CategoryStyle(color: "orange", icon: "person.2.fill"), of: "人物")

        try tags.merge("People", into: "人物")

        #expect(tags.categories == ["人物"])
        #expect(tags.tags == ["人物|小明"])
        #expect(tags.style(of: "人物") == CategoryStyle(color: "orange", icon: "person.2.fill"))
    }

    @Test func TAGS_18_1_theOtherKeepsItsUnrecognizedFields() throws {
        let folder = try TestFolder()
        try folder.write(
            """
            {"categories": [
              {"name": "People", "x-sort": "name", "tags": ["小明"]},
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
        #expect(categories.first?["tags"] as? [String] == ["小明"])
    }
}
