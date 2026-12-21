import PhotocaseCore
import Testing

/// The built-in templates, and creating a library from a template, saving one, and applying one.
@Suite struct TemplatesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A small template that does not depend on the built-in ones, and whose rules all differ from the defaults.
    func smallTemplate() throws -> Template {
        Template(name: "小範本", tagList: try makeTagList(tags: ["人物|家人"]), rules: rulesOfTheirOwn)
    }

    // MARK: - Built in

    @Test func LIBRARY_8_1_offersTwoBuiltInTemplates() {
        #expect(Template.builtIn.map(\.name) == ["生活照片", "插畫與動漫收藏"])
    }

    @Test func LIBRARY_8_1_everydayPhotosHoldsItsCategoriesTagsAndRules() throws {
        let template = try builtInTemplate("生活照片")

        #expect(topLevelCategories(of: template.tagList) == EverydayPhotos.topLevelCategories)
        for (category, style) in EverydayPhotos.styles {
            #expect(template.tagList.style(of: category) == style)
        }
        #expect(Set(template.tagList.categories) == EverydayPhotos.categories)
        #expect(Set(template.tagList.tags) == EverydayPhotos.tags)
        #expect(template.rules == EverydayPhotos.rules)
    }

    @Test func LIBRARY_8_1_illustrationAndAnimeHoldsItsCategoriesTagsAndRules() throws {
        let template = try builtInTemplate("插畫與動漫收藏")

        #expect(topLevelCategories(of: template.tagList) == IllustrationAndAnime.topLevelCategories)
        for (category, style) in IllustrationAndAnime.styles {
            #expect(template.tagList.style(of: category) == style)
        }
        #expect(Set(template.tagList.categories) == IllustrationAndAnime.categories)
        #expect(Set(template.tagList.tags) == IllustrationAndAnime.tags)
        #expect(template.rules == IllustrationAndAnime.rules)
    }

    // MARK: - Creating a library

    @Test func LIBRARY_9_1_createsALibraryFromATemplate() throws {
        try folder.write("an image", to: "封面.png")
        let template = try builtInTemplate("插畫與動漫收藏")

        let created = try Library.create(in: folder.url, from: template)

        #expect(folder.contents == ["_photocase/", "_photocase/settings.json", "_photocase/tag-list.json", "封面.png"])
        #expect(created.rules == IllustrationAndAnime.rules)
        let library = try Library.open(folder.url)
        #expect(topLevelCategories(of: library.tagList) == IllustrationAndAnime.topLevelCategories)
        for (category, style) in IllustrationAndAnime.styles {
            #expect(library.tagList.style(of: category) == style)
        }
        #expect(Set(library.tagList.categories) == IllustrationAndAnime.categories)
        #expect(Set(library.tagList.tags) == IllustrationAndAnime.tags)
        #expect(library.rules == IllustrationAndAnime.rules)
    }

    @Test func LIBRARY_9_1_createsALibraryWithEachOfTheTemplatesRules() throws {
        let created = try Library.create(in: folder.url, from: try smallTemplate())

        #expect(created.rules == rulesOfTheirOwn)
        let library = try Library.open(folder.url)
        #expect(library.rules == rulesOfTheirOwn)
        #expect(library.tagList.tags == ["人物|家人"])
    }

    @Test func LIBRARY_10_1_refusesToCreateWhereThereIsATagList() throws {
        try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
        let template = try smallTemplate()

        #expect(throws: LibraryError.alreadyALibrary) {
            try Library.create(in: folder.url, from: template)
        }
        #expect(folder.text(tagListFile) == #"{"tags": ["待整理"]}"#)
        #expect(folder.contents == ["_photocase/", "_photocase/tag-list.json"])
    }

    @Test func LIBRARY_10_1_refusesToCreateWhereThereAreSettings() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        let template = try smallTemplate()

        #expect(throws: LibraryError.alreadyALibrary) {
            try Library.create(in: folder.url, from: template)
        }
        #expect(folder.text(settingsFile) == #"{"folderRule": "{yyyy}"}"#)
        #expect(folder.contents == ["_photocase/", "_photocase/settings.json"])
    }

    // MARK: - Saving a library as a template

    /// A library with the category 人物 (orange, person.2.fill), the tags 人物|家人 and 待整理, and the folder rule {yyyy}.
    func libraryToSave() throws -> Library {
        var library = try Library.open(folder.url)
        var tags = try makeTagList(tags: ["人物|家人", "待整理"])
        try tags.setStyle(CategoryStyle(color: "orange", icon: "person.2.fill"), of: "人物")
        try library.save(tags)
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        return library
    }

    @Test func LIBRARY_11_1_savesALibraryAsOneTemplateFile() throws {
        let library = try libraryToSave()

        try library.saveAsTemplate(named: "我的收藏")

        #expect(folder.contents.contains("_photocase/templates/我的收藏.json"))
        #expect(folder.json("_photocase/templates/我的收藏.json") != nil)
        #expect(try library.templateNames() == ["我的收藏"])
        let template = try library.template(named: "我的收藏")
        #expect(template.name == "我的收藏")
        #expect(template.tagList.categories == ["人物"])
        #expect(template.tagList.style(of: "人物") == CategoryStyle(color: "orange", icon: "person.2.fill"))
        #expect(Set(template.tagList.tags) == ["人物|家人", "待整理"])
        #expect(template.rules.folderRule == "{yyyy}")
    }

    @Test func LIBRARY_11_1_savesEachOfTheSixRulesInATemplate() throws {
        var library = try Library.open(folder.url)
        try library.save(rulesOfTheirOwn)

        try library.saveAsTemplate(named: "我的規則")

        #expect(try library.template(named: "我的規則").rules == rulesOfTheirOwn)
    }

    @Test func LIBRARY_11_1_leavesTheLibrarysUnrecognizedFieldsOutOfATemplate() throws {
        try folder.write(#"{"folderRule": "{yyyy}", "x-agent": 1}"#, to: settingsFile)
        try folder.write(
            #"{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}"#,
            to: tagListFile
        )
        let library = try Library.open(folder.url)

        try library.saveAsTemplate(named: "我的收藏")

        let written = try #require(folder.text("_photocase/templates/我的收藏.json"))
        #expect(written.contains("家人"))
        #expect(!written.contains("x-agent"))
        #expect(!written.contains("x-note"))
        #expect(!written.contains("x-sort"))
    }

    @Test func LIBRARY_11_1_savingUnderTheSameNameReplacesTheTemplate() throws {
        var library = try libraryToSave()
        try library.saveAsTemplate(named: "我的收藏")

        var tags = library.tagList
        try tags.addTag("朋友", in: "人物")
        try library.save(tags)
        try library.saveAsTemplate(named: "我的收藏")

        #expect(try library.templateNames() == ["我的收藏"])
        #expect(Set(try library.template(named: "我的收藏").tagList.tags) == ["人物|家人", "人物|朋友", "待整理"])
    }

    @Test func LIBRARY_11_1_leavesThePinsOutOfATemplate() throws {
        var library = try libraryToSave()
        var tags = library.tagList
        try tags.setPins(["人物|家人"])
        try library.save(tags)
        try library.saveAsTemplate(named: "我的收藏")

        let other = try TestFolder()
        let created = try Library.create(in: other.url, from: try library.template(named: "我的收藏"))

        #expect(created.tagList.pins == ["人物"])
    }

    @Test(arguments: ["", "   ", ".旅行", "旅行/2026"])
    func LIBRARY_12_1_refusesATemplateNameThatCannotBeAFileName(name: String) throws {
        let library = try Library.open(folder.url)

        #expect(throws: LibraryError.invalidTemplateName(name)) {
            try library.saveAsTemplate(named: name)
        }
        #expect(folder.contents.isEmpty)
    }

    @Test func LIBRARY_16_1_reportsATemplateTheLibraryDoesNotHave() throws {
        let library = try libraryToSave()
        try library.saveAsTemplate(named: "我的收藏")
        let before = folder.contents

        #expect(throws: LibraryError.noTemplate(named: "旅行")) {
            try library.template(named: "旅行")
        }
        #expect(before.contains("_photocase/templates/我的收藏.json"))
        #expect(folder.contents == before)
    }

    // MARK: - Applying a template

    /// A library with the category 我的最愛, the category 類型 holding the tags cosplay and 照片, the tag
    /// 角色|原神|刻晴, and the folder rule {yyyy}.
    func libraryToApplyTo() throws -> Library {
        var library = try Library.open(folder.url)
        let tags = try makeTagList(tags: ["類型|cosplay", "類型|照片", "角色|原神|刻晴"], categories: ["我的最愛"])
        try library.save(tags)
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        return library
    }

    @Test func LIBRARY_13_1_addsWhatTheLibraryLacksAndKeepsItsRules() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與動漫收藏"), replacingRules: false)

        let categories = IllustrationAndAnime.categories.union(["我的最愛"])
        let tags = IllustrationAndAnime.tags.subtracting(["類型|Cosplay"])
            .union(["類型|cosplay", "類型|照片", "角色|原神|刻晴"])
        var rules = defaultRules
        rules.folderRule = "{yyyy}"
        for applied in [library, try Library.open(folder.url)] {
            #expect(Set(applied.tagList.categories) == categories)
            #expect(applied.tagList.categories.count == categories.count)
            #expect(Set(applied.tagList.tags) == tags)
            #expect(applied.tagList.tags.count == tags.count)
            #expect(applied.rules == rules)
        }
    }

    @Test func LIBRARY_13_1_addsAfterWhatTheLibraryHasInTheTemplatesOrder() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與動漫收藏"), replacingRules: false)

        for applied in [library, try Library.open(folder.url)] {
            #expect(
                topLevelCategories(of: applied.tagList)
                    == ["我的最愛", "類型", "角色", "作品", "作者", "人物", "服裝", "主題", "分級"]
            )
            #expect(
                applied.tagList.tags.filter { parent(of: $0) == TagPath("類型") }
                    == ["類型|cosplay", "類型|照片", "類型|插畫", "類型|漫畫", "類型|寫真", "類型|影片", "類型|動圖", "類型|設定集"]
            )
            #expect(
                applied.tagList.tags.filter { parent(of: $0) == TagPath("角色|原神") }
                    == ["角色|原神|刻晴", "角色|原神|雷電將軍", "角色|原神|胡桃"]
            )
        }
    }

    @Test func LIBRARY_13_1_givesTheCategoriesItAddsTheirColoursAndIcons() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與動漫收藏"), replacingRules: false)

        for applied in [library, try Library.open(folder.url)] {
            #expect(applied.tagList.style(of: "作品") == CategoryStyle(color: "purple", icon: "books.vertical.fill"))
            #expect(applied.tagList.style(of: "類型") == noStyle)
        }
    }

    @Test func LIBRARY_13_1_addsTheTagsOutsideEveryCategory() throws {
        var library = try Library.open(folder.url)
        try library.save(try makeTagList(tags: ["待整理", "人物|朋友"]))
        let template = Template(
            name: "小範本",
            tagList: try makeTagList(tags: ["待整理", "精選", "人物|家人"]),
            rules: defaultRules
        )

        try library.apply(template, replacingRules: false)

        for applied in [library, try Library.open(folder.url)] {
            #expect(Set(applied.tagList.tags) == ["待整理", "人物|朋友", "精選", "人物|家人"])
            #expect(applied.tagList.tags.count == 4)
            #expect(applied.tagList.categories == ["人物"])
        }
    }

    @Test func LIBRARY_13_1_replacesEachOfTheRulesWhenAskedTo() throws {
        var library = try libraryToApplyTo()

        try library.apply(try smallTemplate(), replacingRules: true)

        #expect(library.rules == rulesOfTheirOwn)
        #expect(try Library.open(folder.url).rules == rulesOfTheirOwn)
    }

    @Test func LIBRARY_14_1_refusesATemplateWhoseCategoryMeetsATagOfTheLibrary() throws {
        var library = try Library.open(folder.url)
        try library.save(try makeTagList(tags: ["角色|原神"]))
        let template = Template(
            name: "角色",
            tagList: try makeTagList(tags: ["作品|原神", "角色|原神|胡桃"]),
            rules: rulesOfTheirOwn
        )
        let before = folder.text(tagListFile)

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "角色|原神"))) {
            try library.apply(template, replacingRules: true)
        }
        #expect(library.tagList.categories == ["角色"])
        #expect(library.tagList.tags == ["角色|原神"])
        #expect(library.rules == defaultRules)
        #expect(before != nil)
        #expect(folder.text(tagListFile) == before)
        #expect(folder.contents == ["_photocase/", "_photocase/tag-list.json"])
    }

    @Test func LIBRARY_14_1_refusesATemplateWhoseTagMeetsACategoryOfTheLibrary() throws {
        var library = try Library.open(folder.url)
        try library.save(try makeTagList(tags: ["角色|原神|胡桃"]))
        let template = Template(
            name: "作品",
            tagList: try makeTagList(tags: ["作品|原神", "角色|原神"]),
            rules: rulesOfTheirOwn
        )

        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "角色|原神"))) {
            try library.apply(template, replacingRules: false)
        }
        for refused in [library, try Library.open(folder.url)] {
            #expect(Set(refused.tagList.categories) == ["角色", "角色|原神"])
            #expect(refused.tagList.tags == ["角色|原神|胡桃"])
        }
    }
}
