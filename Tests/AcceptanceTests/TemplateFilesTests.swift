import Foundation
import PhotocaseCore
import Testing

/// Templates that come from elsewhere.
@Suite struct TemplateFilesTests {
    let folder: TestFolder
    let elsewhere: TestFolder

    init() throws {
        folder = try TestFolder()
        elsewhere = try TestFolder()
    }

    private func read(_ name: String) throws -> Template {
        try Template.read(elsewhere.url.appendingPathComponent(name))
    }

    @Test func LIBRARY_40_1_readsATemplateOfAnotherLibrary() throws {
        var library = try folder.library(as: macBook)
        var list = try makeTagList(tags: ["人物|家人"])
        try list.setStyle(CategoryStyle(color: "orange", icon: nil), of: "人物")
        try library.save(list, at: at("08:00"))
        var rules = library.rules
        (rules.folderRule, rules.restrictedTags) = ("{yyyy}", ["人物|家人"])
        try library.save(rules, at: at("08:10"))
        try library.saveAsTemplate(named: "我的收藏")
        let text = try #require(folder.text("_photocase/templates/我的收藏.json"))
        try elsewhere.write(text, to: "我的收藏.json")

        let template = try read("我的收藏.json")

        #expect(template.name == "我的收藏")
        #expect(template.tagList.tags == ["人物|家人"])
        #expect(template.tagList.style(of: "人物") == CategoryStyle(color: "orange", icon: nil))
        #expect(template.rules == library.rules)
        #expect(elsewhere.contents == ["我的收藏.json"])
    }

    @Test func LIBRARY_40_1_readsATagList() throws {
        try elsewhere.write(
            #"{"categories": [{"name": "地點", "tags": ["京都"]}], "pinned": ["地點|京都"]}"#, to: "標籤.json")

        let template = try read("標籤.json")

        #expect(template.name == "標籤")
        #expect(template.tagList.tags == ["地點|京都"])
        #expect(template.rules == defaultRules)
    }

    @Test(arguments: [
        "not json", "[]", "{}", #"{"photos": []}"#, #"{"tagList": []}"#, #"{"tagList": {"tags": ["地點|京都"]}}"#,
        #"{"tagList": {"tags": ["京都"], "categories": [{"name": "京都"}]}}"#, #"{"rules": {"renaming": "yes"}}"#,
        "a folder", "not there",
    ])
    func LIBRARY_40_1_refusesWhatIsNoTemplate(content: String) throws {
        switch content {
        case "a folder": try elsewhere.write("{}", to: "旅行.json/a.json")
        case "not there": break
        default: try elsewhere.write(content, to: "旅行.json")
        }

        #expect(throws: LibraryError.unreadable(file: "旅行.json")) { try read("旅行.json") }
    }

    /// A file from somebody else must not end the app: each level takes room on the stack.
    @Test(arguments: [(90, true), (240, false), (50_000, false)])
    func LIBRARY_40_1_refusesWhatIsNestedTooDeep(categories: Int, isRead: Bool) throws {
        let text =
            #"{"categories": "# + String(repeating: #"[{"name": "a", "categories": "#, count: categories) + "[]"
            + String(repeating: "}]", count: categories) + "}"
        try elsewhere.write(text, to: "旅行.json")

        if isRead {
            #expect(try read("旅行.json").tagList.categories.count == categories)
        } else {
            #expect(throws: LibraryError.unreadable(file: "旅行.json")) { try read("旅行.json") }
        }
    }

    @Test func LIBRARY_41_1_addsATemplateUnderANameThatIsFree() throws {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["待整理"]), at: at("08:00"))
        let before = folder.allFiles

        let lists = [try makeTagList(categories: ["地點"]), try makeTagList(tags: ["海邊"]), try makeTagList(tags: ["山"])]
        let names = try lists.map { try library.add(Template(name: "旅行", tagList: $0, rules: defaultRules)) }

        #expect(names == ["旅行", "旅行 2", "旅行 3"])
        #expect(try library.templateNames() == ["旅行", "旅行 2", "旅行 3"])
        let saved = try names.map { try library.template(named: $0).tagList }
        #expect(saved.map { $0.categories } == [["地點"], [], []])
        #expect(saved.map { $0.tags } == [[], ["海邊"], ["山"]])
        #expect(folder.allFiles.filter { !$0.key.hasPrefix("_photocase/templates/") } == before)
    }

    /// Most disks take both names for the same file.
    @Test func LIBRARY_41_1_replacesNoTemplateOfTheSameNameInAnotherCase() throws {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["海邊"]), at: at("08:00"))
        try library.saveAsTemplate(named: "Travel")
        let old = folder.data("_photocase/templates/Travel.json")

        let name = try library.add(
            Template(name: "travel", tagList: try makeTagList(tags: ["山"]), rules: defaultRules))

        #expect(name == "travel 2" && folder.data("_photocase/templates/Travel.json") == old)
        #expect(Set(try library.templateNames()) == ["Travel", "travel 2"])
    }

    @Test(arguments: [".旅行", "旅行/2026"])
    func LIBRARY_41_1_refusesANameThatCannotBe(name: String) throws {
        let library = try folder.library(as: macBook)
        let before = folder.contents

        #expect(throws: LibraryError.invalidTemplateName(name)) {
            try library.add(Template(name: name, tagList: TagList(), rules: defaultRules))
        }

        #expect(folder.contents == before)
    }

    // MARK: - Another name, and none

    /// A library with the templates `旅行`, whose file holds something of another program, and `Travel`.
    private func makeTemplates() throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["待整理"]), at: at("08:00"))
        try library.saveAsTemplate(named: "Travel")
        try folder.write(
            #"{"x-note": "手動整理過", "tagList": {"tags": ["海邊"]}}"#, to: "_photocase/templates/旅行.json")
        return library
    }

    @Test func LIBRARY_42_1_renamesAndDeletesATemplate() throws {
        let library = try makeTemplates()
        let content = folder.data("_photocase/templates/旅行.json")
        func others() -> [String: Data] { folder.allFiles.filter { !$0.key.hasPrefix("_photocase/templates/") } }
        let before = others()

        try library.renameTemplate("旅行", to: "出遊")
        #expect(Set(try library.templateNames()) == ["Travel", "出遊"])
        try library.renameTemplate("Travel", to: "travel")
        #expect(Set(try library.templateNames()) == ["travel", "出遊"])
        #expect(try library.template(named: "travel").tagList.tags == ["待整理"])
        try library.deleteTemplate("travel")

        #expect(try library.templateNames() == ["出遊"])
        #expect(folder.data("_photocase/templates/出遊.json") == content && others() == before)
    }

    @Test(arguments: [".旅行", "旅行/2026", "  ", "travel"])
    func LIBRARY_42_1_refusesANameThatCannotBe(name: String) throws {
        let library = try makeTemplates()
        let before = folder.allFiles

        #expect(throws: LibraryError.self) { try library.renameTemplate("旅行", to: name) }

        #expect(folder.allFiles == before)
    }

    @Test func LIBRARY_42_1_refusesATemplateThatIsNotThere() throws {
        let library = try makeTemplates()
        let before = folder.allFiles

        #expect(throws: LibraryError.noTemplate(named: "工作")) { try library.renameTemplate("工作", to: "出遊") }
        #expect(throws: LibraryError.noTemplate(named: "工作")) { try library.deleteTemplate("工作") }

        #expect(folder.allFiles == before)
    }
}
