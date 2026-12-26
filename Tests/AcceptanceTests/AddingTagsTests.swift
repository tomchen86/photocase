import PhotocaseCore
import Testing

/// Tags that are added by their whole paths.
@Suite struct AddingTagsTests {
    @Test func ORGANIZE_22_1_addsTagsWithTheirCategories() throws {
        let folder = try TestFolder()
        try folder.setTags(["作品|原神"], categories: ["角色"])
        var library = try folder.library()
        var tags = library.tagList

        let report = try tags.addTags(["角色|原神|雷電將軍", "場景|海邊"])

        try library.save(tags, at: at("09:00"))
        for list in [tags, try folder.library().tagList] {
            #expect(list.tags == ["角色|原神|雷電將軍", "作品|原神", "場景|海邊"])
            #expect(list.categories == ["角色", "角色|原神", "作品", "場景"])
        }
        #expect(report.sameNameElsewhere == [TagListItem(.tag, "作品|原神")])
    }

    @Test func ORGANIZE_22_1_addsNoneWhereOneCollides() throws {
        let folder = try TestFolder()
        try folder.setTags(["類型|Cosplay"], categories: ["角色|原神"])
        let file = folder.data(tagListFile)
        var tags = try folder.library().tagList

        let error = #expect(throws: AddingTagsError.self) {
            try tags.addTags(["場景|海邊", "角色|原神", "類型|cosplay", "類型|Cosplay|服裝"])
        }

        #expect(
            error?.refused == [
                RefusedTag(tag: "角色|原神", reason: .nameTaken(by: TagListItem(.category, "角色|原神"))),
                RefusedTag(tag: "類型|cosplay", reason: .mergeInstead(item: nil, existing: "類型|Cosplay")),
                RefusedTag(tag: "類型|Cosplay|服裝", reason: .nameTaken(by: TagListItem(.tag, "類型|Cosplay"))),
            ])
        #expect(tags.tags == ["類型|Cosplay"])
        #expect(tags.categories == ["角色", "角色|原神", "類型"])
        #expect(folder.data(tagListFile) == file)
    }

    /// Another device's tag list arrives after the tags are added, and before they are saved.
    @Test(arguments: [true, false])
    func ORGANIZE_22_1_addsToTheTagListAsItIsWhenItIsSaved(fits: Bool) throws {
        let folder = try TestFolder()
        var library = try folder.library()
        var tags = library.tagList
        try tags.addTags(["場景|海邊", "類型|cosplay"])
        try folder.setTags([fits ? "地點|京都" : "類型|Cosplay"])
        let file = folder.data(tagListFile)

        if fits {
            try library.save(tags, at: at("09:00"))
            #expect(Set(try folder.library().tagList.tags) == ["地點|京都", "場景|海邊", "類型|cosplay"])
        } else {
            #expect(throws: TagListError.self) { try library.save(tags, at: at("09:00")) }
            #expect(folder.data(tagListFile) == file)
        }
    }

    @Test(arguments: ["", "場景|", "場景| |海邊"])
    func ORGANIZE_22_1_addsNoneWhereAPathHasAnEmptyName(path: String) throws {
        var tags = TagList()

        let error = #expect(throws: AddingTagsError.self) { try tags.addTags(["場景|海邊", TagPath(path)]) }

        #expect(error?.refused.map(\.tag) == [TagPath(path)])
        #expect(tags.tags.isEmpty && tags.categories.isEmpty)
    }
}
