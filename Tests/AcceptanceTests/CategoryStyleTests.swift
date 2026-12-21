import PhotocaseCore
import Testing

/// The colour and the icon of a top-level category.
@Suite struct CategoryStyleTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    let orangePeople = CategoryStyle(color: "orange", icon: "person.2.fill")

    @Test func TAGS_17_1_keepsAColourAndAnIconForATopLevelCategory() throws {
        var library = try Library.open(folder.url)
        var tags = try makeTagList(categories: ["人物", "地點"])

        try tags.setStyle(orangePeople, of: "人物")
        try library.save(tags)

        #expect(tags.style(of: "人物") == orangePeople)
        #expect(tags.style(of: "地點") == noStyle)
        let reopened = try Library.open(folder.url).tagList
        #expect(reopened.style(of: "人物") == orangePeople)
        #expect(reopened.style(of: "地點") == noStyle)
    }

    @Test func TAGS_17_1_readsAColourAndAnIconWrittenByHand() throws {
        try folder.write(
            #"{"categories": [{"name": "分級", "color": "red", "icon": "exclamationmark.shield.fill"}]}"#,
            to: tagListFile
        )

        let tags = try Library.open(folder.url).tagList

        #expect(tags.style(of: "分級") == CategoryStyle(color: "red", icon: "exclamationmark.shield.fill"))
    }

    @Test func TAGS_17_1_aRenamedCategoryKeepsItsColourAndIcon() throws {
        var tags = try makeTagList(categories: ["人物"])
        try tags.setStyle(orangePeople, of: "人物")

        try tags.rename("人物", to: "People")

        #expect(tags.style(of: "People") == orangePeople)
    }

    @Test func TAGS_17_1_refusesAColourForACategoryInsideAnotherAndForATag() throws {
        var tags = try makeTagList(tags: ["人物|小明"], categories: ["人物|家人"])

        #expect(throws: TagListError.notATopLevelCategory("人物|家人")) {
            try tags.setStyle(orangePeople, of: "人物|家人")
        }
        #expect(throws: TagListError.notATopLevelCategory("人物|小明")) {
            try tags.setStyle(orangePeople, of: "人物|小明")
        }
        #expect(tags.style(of: "人物|家人") == noStyle)
        #expect(tags.style(of: "人物|小明") == noStyle)
    }

    @Test func TAGS_17_1_aCategoryMovedIntoAnotherKeepsNeitherColourNorIcon() throws {
        var tags = try makeTagList(categories: ["人物", "主題"])
        try tags.setStyle(orangePeople, of: "人物")
        #expect(tags.style(of: "人物") == orangePeople)

        try tags.move("人物", to: "主題")
        #expect(Set(tags.categories) == ["主題", "主題|人物"])
        #expect(tags.style(of: "主題|人物") == noStyle)

        try tags.move("主題|人物", to: nil)
        #expect(Set(tags.categories) == ["主題", "人物"])
        #expect(tags.style(of: "人物") == noStyle)
    }
}
