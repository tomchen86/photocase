import Foundation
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

    @Test func LIBRARY_8_2_offersTwoBuiltInTemplates() {
        #expect(Template.builtIn.map(\.name) == ["生活照片", "插畫與漫畫"])
    }

    @Test func LIBRARY_8_2_everydayPhotosHoldsItsCategoriesTagsAndRules() throws {
        let template = try builtInTemplate("生活照片")

        #expect(topLevelCategories(of: template.tagList) == EverydayPhotos.topLevelCategories)
        for (category, style) in EverydayPhotos.styles {
            #expect(template.tagList.style(of: category) == style)
        }
        #expect(Set(template.tagList.categories) == EverydayPhotos.categories)
        #expect(Set(template.tagList.tags) == EverydayPhotos.tags)
        #expect(template.rules == EverydayPhotos.rules)
    }

    @Test func LIBRARY_8_2_illustrationsAndComicsHoldItsCategoriesTagsAndRules() throws {
        let template = try builtInTemplate("插畫與漫畫")

        #expect(topLevelCategories(of: template.tagList) == IllustrationsAndComics.topLevelCategories)
        for (category, style) in IllustrationsAndComics.styles {
            #expect(template.tagList.style(of: category) == style)
        }
        #expect(Set(template.tagList.categories) == IllustrationsAndComics.categories)
        #expect(Set(template.tagList.tags) == IllustrationsAndComics.tags)
        #expect(template.rules == IllustrationsAndComics.rules)
    }

    // MARK: - Creating a library

    @Test func LIBRARY_9_2_createsALibraryFromATemplate() throws {
        try folder.write("an image", to: "封面.png")
        let template = try builtInTemplate("插畫與漫畫")

        let created = try Library.create(in: folder.url, from: template)

        #expect(folder.contents == ["_photocase/", "_photocase/settings.json", "_photocase/tag-list.json", "封面.png"])
        #expect(created.rules == IllustrationsAndComics.rules)
        let library = try Library.open(folder.url)
        #expect(topLevelCategories(of: library.tagList) == IllustrationsAndComics.topLevelCategories)
        for (category, style) in IllustrationsAndComics.styles {
            #expect(library.tagList.style(of: category) == style)
        }
        #expect(Set(library.tagList.categories) == IllustrationsAndComics.categories)
        #expect(Set(library.tagList.tags) == IllustrationsAndComics.tags)
        #expect(library.rules == IllustrationsAndComics.rules)
    }

    @Test func LIBRARY_9_2_createsALibraryWithEachOfTheTemplatesRules() throws {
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

    /// A library with the category 我的最愛, the category 類型 holding the tags 漫画 and 照片, the tag 主題|場景|森林, and
    /// the folder rule {yyyy}.
    func libraryToApplyTo() throws -> Library {
        var library = try Library.open(folder.url)
        let tags = try makeTagList(tags: ["類型|漫画", "類型|照片", "主題|場景|森林"], categories: ["我的最愛"])
        try library.save(tags)
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        return library
    }

    @Test func LIBRARY_13_2_addsWhatTheLibraryLacksAndKeepsItsRules() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與漫畫"), replacingRules: false)

        let categories = IllustrationsAndComics.categories.union(["我的最愛"])
        let tags = IllustrationsAndComics.tags.subtracting(["類型|漫畫"])
            .union(["類型|漫画", "類型|照片", "主題|場景|森林"])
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

    @Test func LIBRARY_13_2_addsAfterWhatTheLibraryHasInTheTemplatesOrder() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與漫畫"), replacingRules: false)

        for applied in [library, try Library.open(folder.url)] {
            #expect(
                topLevelCategories(of: applied.tagList)
                    == ["我的最愛", "類型", "主題", "作品", "角色", "作者", "人物"]
            )
            #expect(
                applied.tagList.tags.filter { parent(of: $0) == TagPath("類型") }
                    == ["類型|漫画", "類型|照片", "類型|插畫", "類型|影片", "類型|動圖", "類型|設定集"]
            )
            #expect(
                applied.tagList.tags.filter { parent(of: $0) == TagPath("主題|場景") }
                    == ["主題|場景|森林", "主題|場景|海邊", "主題|場景|教室", "主題|場景|城市", "主題|場景|夜景"]
            )
        }
    }

    @Test func LIBRARY_13_2_givesTheCategoriesItAddsTheirColoursAndIcons() throws {
        var library = try libraryToApplyTo()

        try library.apply(try builtInTemplate("插畫與漫畫"), replacingRules: false)

        for applied in [library, try Library.open(folder.url)] {
            #expect(applied.tagList.style(of: "作品") == CategoryStyle(color: "purple", icon: "books.vertical.fill"))
            #expect(applied.tagList.style(of: "類型") == noStyle)
        }
    }

    @Test func LIBRARY_13_2_addsTheTagsOutsideEveryCategory() throws {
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

    @Test func LIBRARY_13_2_addsNamesThatAreAlsoUsedElsewhere() throws {
        var library = try folder.library()
        let template = Template(
            name: "遊戲", tagList: try makeTagList(tags: ["作品|原神"], categories: ["角色|原神"]), rules: defaultRules)

        try library.apply(template, replacingRules: false)

        for applied in [library, try folder.library()] {
            #expect(applied.tagList.tags == ["作品|原神"])
            #expect(Set(applied.tagList.categories) == ["作品", "角色", "角色|原神"])
        }
    }

    @Test func LIBRARY_13_2_replacesEachOfTheRulesWhenAskedTo() throws {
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

    // MARK: - What a template does not bring

    /// The names of all fields in a JSON file, at every depth.
    func fieldNames(_ file: String, in folder: TestFolder) throws -> Set<String> {
        func names(_ value: Any) -> Set<String> {
            if let object = value as? [String: Any] {
                return object.reduce(into: Set(object.keys)) { $0.formUnion(names($1.value)) }
            }
            return (value as? [Any] ?? []).reduce(into: []) { $0.formUnion(names($1)) }
        }
        return names(try #require(folder.json(file)))
    }

    /// Writes a template by hand, with fields that the core does not recognize and with styles of inner categories, lets
    /// `bring` bring it into the library of another folder, and expects there only what a template brings.
    func expectNothingElse(_ bring: (Template, TestFolder) throws -> Void) throws {
        let file = templatesFolder + "/旅行.json"
        let text = """
            {"x-author": "小明",
             "tagList": {"x-old": 1, "categories": [{"name": "地點", "color": "red", "x-sort": "manual", "categories": [
               {"name": "日本", "color": "blue", "icon": "flag", "x-sort": "name", "tags": ["京都"]}]}]},
             "rules": {"x-old": 1, "folderRule": "{yyyy}"}}
            """
        try folder.write(text, to: file)
        let other = try TestFolder()

        try bring(try folder.library().template(named: "旅行"), other)

        let library = try other.library()
        #expect(library.tagList.categories == ["地點", "地點|日本"])
        #expect(library.tagList.tags == ["地點|日本|京都"])
        #expect(library.tagList.style(of: "地點") == CategoryStyle(color: "red", icon: nil))
        #expect(library.rules.folderRule == "{yyyy}")
        for written in [tagListFile, settingsFile] {
            #expect(try fieldNames(written, in: other).isDisjoint(with: ["x-author", "x-old", "x-sort"]))
        }
        let place = try #require((other.json(tagListFile)?["categories"] as? [[String: Any]])?.first)
        let japan = try #require((place["categories"] as? [[String: Any]])?.first)
        #expect(japan["name"] as? String == "日本")
        #expect(japan["color"] == nil)
        #expect(japan["icon"] == nil)
        #expect(folder.text(file) == text)
    }

    @Test func LIBRARY_9_2_createsNothingElseFromATemplateWrittenByHand() throws {
        try expectNothingElse { template, other in _ = try Library.create(in: other.url, from: template) }
    }

    @Test func LIBRARY_13_2_bringsNothingElseOfATemplateWrittenByHand() throws {
        try expectNothingElse { template, other in
            var library = try other.library(as: nil)
            try library.apply(template, replacingRules: true)
        }
    }

    @Test func LIBRARY_13_2_bringsNothingElseOfACategoryInsideOneThatTheLibraryHas() throws {
        let other = try TestFolder()
        try other.write(
            #"{"categories": [{"name": "地點", "categories": [{"name": "日本", "color": "blue", "x-sort": "name"}]}]}"#,
            to: tagListFile)
        let source = try other.library()
        try folder.write(#"{"categories": [{"name": "地點"}]}"#, to: tagListFile)
        var library = try folder.library(as: nil)

        try library.apply(Template(name: "拷貝", tagList: source.tagList, rules: source.rules), replacingRules: false)

        #expect(try folder.library().tagList.categories == ["地點", "地點|日本"])
        #expect(try fieldNames(tagListFile, in: folder).isDisjoint(with: ["color", "x-sort"]))
    }

    @Test func LIBRARY_9_2_leavesOutTheUnrecognizedFieldsOfTheLibraryATemplateWasMadeFrom() throws {
        try folder.write(
            #"{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}"#,
            to: tagListFile)
        let library = try folder.library()
        let other = try TestFolder()

        _ = try Library.create(
            in: other.url, from: Template(name: "拷貝", tagList: library.tagList, rules: library.rules))

        #expect(try other.library().tagList.tags == ["人物|家人"])
        #expect(try fieldNames(tagListFile, in: other).isDisjoint(with: ["x-note", "x-sort"]))
    }

    // MARK: - A templates' folder that cannot be read

    @Test func LIBRARY_30_1_reportsTheFolderWhenTheTemplatesAreListed() throws {
        try folder.write(#"{"tagList": {}, "rules": {}}"#, to: templatesFolder + "/旅行.json")
        let library = try folder.library()

        try folder.withPermissions(0o000, on: templatesFolder) {
            #expect(throws: LibraryError.unreadable(file: templatesFolder)) { try library.templateNames() }
        }
        #expect(try library.templateNames() == ["旅行"])
    }

    @Test func LIBRARY_30_1_reportsTheFolderAndStillBringsTheLibraryUpToDate() throws {
        try folder.write(#"{"tagList": {}, "rules": {}}"#, to: templatesFolder + "/旅行.json")
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try folder.withPermissions(0o000, on: templatesFolder) {
            let report = try library.bringUpToDate()
            #expect(report.unreadable == [templatesFolder])
        }

        #expect(library.rules.restrictedTags == ["私人"])
        #expect(try folder.library().rules.restrictedTags == ["私人"])
    }

    @Test func LIBRARY_30_1_reportsNothingForALibraryWithoutTemplates() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        var library = try folder.library(as: macBook)

        #expect(try library.templateNames().isEmpty)
        let report = try library.bringUpToDate()
        #expect(report.unreadable.isEmpty)
    }
}
