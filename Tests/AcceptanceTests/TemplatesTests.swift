import PhotocaseCore
import Testing

/// The built-in templates, and creating a library from a template, saving one, and applying one.
@Suite struct TemplatesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A small template that does not depend on the built-in ones.
    func smallTemplate() throws -> Template {
        Template(name: "小範本", tagList: try makeTagList(tags: ["人物|家人"]), rules: defaultRules)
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

        #expect(folder.files == ["_photocase/settings.json", "_photocase/tag-list.json", "封面.png"])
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

    @Test func LIBRARY_10_1_refusesToCreateWhereThereIsATagList() throws {
        try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
        let template = try smallTemplate()

        #expect(throws: LibraryError.alreadyALibrary) {
            try Library.create(in: folder.url, from: template)
        }
        #expect(folder.text(tagListFile) == #"{"tags": ["待整理"]}"#)
        #expect(folder.files == ["_photocase/tag-list.json"])
    }

    @Test func LIBRARY_10_1_refusesToCreateWhereThereAreSettings() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        let template = try smallTemplate()

        #expect(throws: LibraryError.alreadyALibrary) {
            try Library.create(in: folder.url, from: template)
        }
        #expect(folder.text(settingsFile) == #"{"folderRule": "{yyyy}"}"#)
        #expect(folder.files == ["_photocase/settings.json"])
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

        #expect(folder.files.contains("_photocase/templates/我的收藏.json"))
        #expect(folder.json("_photocase/templates/我的收藏.json") != nil)
        #expect(try library.templateNames() == ["我的收藏"])
        let template = try library.template(named: "我的收藏")
        #expect(template.name == "我的收藏")
        #expect(template.tagList.categories == ["人物"])
        #expect(template.tagList.style(of: "人物") == CategoryStyle(color: "orange", icon: "person.2.fill"))
        #expect(Set(template.tagList.tags) == ["人物|家人", "待整理"])
        #expect(template.rules.folderRule == "{yyyy}")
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

    @Test(arguments: ["", "旅行/2026"])
    func LIBRARY_12_1_refusesATemplateNameThatCannotBeAFileName(name: String) throws {
        let library = try Library.open(folder.url)

        #expect(throws: LibraryError.invalidTemplateName(name)) {
            try library.saveAsTemplate(named: name)
        }
        #expect(folder.files.isEmpty)
    }

    // MARK: - Applying a template

    /// A library with the category 類型 holding the tags cosplay and 照片, the category 我的最愛, and the folder rule {yyyy}.
    func libraryToApplyTo() throws -> Library {
        var library = try Library.open(folder.url)
        try library.save(try makeTagList(tags: ["類型|cosplay", "類型|照片"], categories: ["我的最愛"]))
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        return library
    }

    @Test func LIBRARY_13_1_addsWhatTheLibraryLacksAndKeepsItsRules() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與動漫收藏"), replacingRules: false)

        let categories = IllustrationAndAnime.categories.union(["我的最愛"])
        let tags = IllustrationAndAnime.tags.subtracting(["類型|Cosplay"]).union(["類型|cosplay", "類型|照片"])
        var rules = defaultRules
        rules.folderRule = "{yyyy}"
        for applied in [library, try Library.open(folder.url)] {
            #expect(Set(applied.tagList.categories) == categories)
            #expect(Set(applied.tagList.tags) == tags)
            #expect(applied.tagList.tags.count == tags.count)
            #expect(applied.rules == rules)
        }
    }

    @Test func LIBRARY_13_1_replacesTheRulesWhenAskedTo() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與動漫收藏"), replacingRules: true)

        #expect(library.rules == IllustrationAndAnime.rules)
        #expect(try Library.open(folder.url).rules == IllustrationAndAnime.rules)
    }

    @Test func LIBRARY_14_1_refusesATemplateWhoseCategoryMeetsATagOfTheLibrary() throws {
        var library = try Library.open(folder.url)
        try library.save(try makeTagList(tags: ["角色|原神"]))
        let template = Template(
            name: "角色",
            tagList: try makeTagList(tags: ["角色|原神|胡桃", "作品|原神"]),
            rules: defaultRules
        )
        let before = folder.text(tagListFile)

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "角色|原神"))) {
            try library.apply(template, replacingRules: true)
        }
        #expect(library.tagList.categories == ["角色"])
        #expect(library.tagList.tags == ["角色|原神"])
        #expect(before != nil)
        #expect(folder.text(tagListFile) == before)
        #expect(folder.files == ["_photocase/tag-list.json"])
    }
}
