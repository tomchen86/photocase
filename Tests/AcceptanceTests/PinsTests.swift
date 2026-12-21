import PhotocaseCore
import Testing

/// The pinned categories and tags.
@Suite struct PinsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - The list of pins

    @Test func TAGS_14_1_keepsThePinsInTheirOrder() throws {
        var library = try Library.open(folder.url)
        var tags = try makeTagList(tags: ["人物|家人"], categories: ["地點"])

        try tags.setPins(["人物|家人", "地點"])
        try library.save(tags)

        #expect(tags.pins == ["人物|家人", "地點"])
        #expect(try Library.open(folder.url).tagList.pins == ["人物|家人", "地點"])
    }

    @Test func TAGS_14_1_readsPinsWrittenByHand() throws {
        try folder.write(
            #"{"categories": [{"name": "人物", "tags": ["家人"]}, {"name": "地點"}], "pinned": ["地點", "人物|家人"]}"#,
            to: tagListFile
        )

        let tags = try Library.open(folder.url).tagList

        #expect(tags.pins == ["地點", "人物|家人"])
    }

    @Test func TAGS_14_1_keepsAnEmptyListOfPinsAsNoPins() throws {
        var library = try Library.open(folder.url)
        var tags = try makeTagList(categories: ["人物"])
        #expect(tags.pins == ["人物"])

        try tags.setPins([])
        try library.save(tags)

        #expect(tags.pins.isEmpty)
        #expect(try Library.open(folder.url).tagList.pins.isEmpty)
        #expect(try Library.open(folder.url).tagList.categories == ["人物"])
    }

    // MARK: - Without a list of pins

    @Test func TAGS_15_1_reportsTheTopLevelCategoriesAsPinnedWithoutAListOfPins() throws {
        #expect(try Library.open(folder.url).tagList.pins.isEmpty)

        try folder.write(
            #"{"categories": [{"name": "人物", "categories": [{"name": "家人"}]}, {"name": "地點"}], "tags": ["待整理"]}"#,
            to: tagListFile
        )

        #expect(try Library.open(folder.url).tagList.pins == ["人物", "地點"])
    }

    // MARK: - Pins follow what they name

    @Test func TAGS_16_1_pinsFollowARenamedCategoryAndWhatIsInIt() throws {
        var tags = try makeTagList(tags: ["角色|原神|胡桃"], categories: ["人物"])
        try tags.setPins(["角色|原神", "角色|原神|胡桃", "人物"])

        try tags.rename("角色|原神", to: "Genshin")

        #expect(tags.pins == ["角色|Genshin", "角色|Genshin|胡桃", "人物"])
    }

    @Test func TAGS_16_1_pinsFollowAMovedTag() throws {
        var tags = try makeTagList(tags: ["人物|小明"], categories: ["地點", "朋友"])
        try tags.setPins(["人物|小明", "地點"])

        try tags.move("人物|小明", to: "朋友")

        #expect(tags.pins == ["朋友|小明", "地點"])
    }

    @Test func TAGS_16_1_twoPinsThatMergeBecomeOne() throws {
        var tags = try makeTagList(tags: ["人物|小明", "朋友|阿明"], categories: ["地點"])
        try tags.setPins(["人物|小明", "地點", "朋友|阿明"])

        try tags.merge("人物|小明", into: "朋友|阿明")

        #expect(tags.pins == ["朋友|阿明", "地點"])
    }

    @Test func TAGS_16_1_pinsOfADeletedCategoryAndWhatWasInItAreRemoved() throws {
        var tags = try makeTagList(tags: ["場景|戶外|海邊"], categories: ["人物"])
        try tags.setPins(["場景", "場景|戶外|海邊", "人物"])

        try tags.delete("場景")

        #expect(tags.pins == ["人物"])
    }
}
