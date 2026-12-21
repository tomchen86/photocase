import Foundation
import PhotocaseCore
import Testing

/// Opening a folder as a library, and the library's own files.
@Suite struct LibraryFilesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - Any folder opens as a library

    @Test func LIBRARY_1_1_opensAFolderThatWasNeverALibraryAndWritesNothing() throws {
        try folder.write("a photo", to: "IMG_0001.jpg")
        try folder.write("a photo", to: "旅行/IMG_0002.jpg")

        let library = try Library.open(folder.url)

        #expect(library.rules == defaultRules)
        #expect(library.tagList.categories.isEmpty)
        #expect(library.tagList.tags.isEmpty)
        #expect(try library.templateNames().isEmpty)
        #expect(folder.files == ["IMG_0001.jpg", "旅行/IMG_0002.jpg"])
    }

    @Test func LIBRARY_1_1_writesItsFirstFileAtTheFirstChange() throws {
        try folder.write("a photo", to: "IMG_0001.jpg")
        var library = try Library.open(folder.url)

        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)

        #expect(folder.files == ["IMG_0001.jpg", "_photocase/settings.json"])
    }

    @Test func LIBRARY_1_1_opensSettingsWithoutATagList() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)

        let library = try Library.open(folder.url)

        #expect(library.rules.folderRule == "{yyyy}")
        #expect(library.tagList.categories.isEmpty)
        #expect(library.tagList.tags.isEmpty)
        #expect(folder.files == ["_photocase/settings.json"])
    }

    // MARK: - Where the files are

    @Test func LIBRARY_2_1_readsSettingsAndATagListWrittenByHand() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: "_photocase/settings.json")
        try folder.write(
            #"{"categories": [{"name": "人物", "tags": ["家人"]}], "tags": ["待整理"]}"#,
            to: "_photocase/tag-list.json"
        )

        let library = try Library.open(folder.url)

        #expect(library.rules.folderRule == "{yyyy}")
        #expect(library.tagList.categories == ["人物"])
        #expect(Set(library.tagList.tags) == ["人物|家人", "待整理"])
    }

    @Test func LIBRARY_2_1_writesChangesAsJSONToTheSameFiles() throws {
        var library = try Library.open(folder.url)

        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        var tags = library.tagList
        try tags.addCategory("人物", in: nil)
        try tags.addTag("家人", in: "人物")
        try library.save(tags)

        #expect(folder.json("_photocase/settings.json") != nil)
        #expect(folder.json("_photocase/tag-list.json") != nil)
        let reopened = try Library.open(folder.url)
        #expect(reopened.rules.folderRule == "{yyyy}")
        #expect(reopened.tagList.tags == ["人物|家人"])
    }

    @Test func LIBRARY_2_1_readsATemplateWrittenByHand() throws {
        try folder.write(
            #"{"tagList": {"categories": [{"name": "地點", "tags": ["京都"]}]}, "rules": {"folderRule": "{yyyy}/{event}"}}"#,
            to: "_photocase/templates/旅行.json"
        )
        let library = try Library.open(folder.url)

        #expect(try library.templateNames() == ["旅行"])
        let template = try library.template(named: "旅行")
        #expect(template.tagList.tags == ["地點|京都"])
        #expect(template.rules.folderRule == "{yyyy}/{event}")
    }

    @Test func LIBRARY_2_1_countsOnlyJSONFilesAsTemplates() throws {
        try folder.write(#"{"tagList": {}, "rules": {}}"#, to: "_photocase/templates/旅行.json")
        try folder.write("", to: "_photocase/templates/.DS_Store")
        try folder.write("這個資料夾放範本。", to: "_photocase/templates/說明.txt")

        let library = try Library.open(folder.url)

        #expect(try library.templateNames() == ["旅行"])
    }

    // MARK: - Fields the core does not recognize

    @Test func LIBRARY_3_1_keepsUnrecognizedFieldsInTheSettings() throws {
        try folder.write(
            #"{"folderRule": "{yyyy}", "x-agent": {"lastRun": "2026-12-01", "count": 3}}"#,
            to: settingsFile
        )
        var library = try Library.open(folder.url)

        var rules = library.rules
        rules.folderRule = "{yyyy}/{mm}"
        try library.save(rules)

        let written = try #require(folder.json(settingsFile))
        #expect(written["folderRule"] as? String == "{yyyy}/{mm}")
        #expect(written["x-agent"] as? NSDictionary == ["lastRun": "2026-12-01", "count": 3])
    }

    @Test func LIBRARY_3_1_keepsUnrecognizedFieldsInTheTagListAndInACategory() throws {
        try folder.write(
            #"{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}"#,
            to: tagListFile
        )
        var library = try Library.open(folder.url)

        var tags = library.tagList
        try tags.addTag("朋友", in: "人物")
        try library.save(tags)

        let written = try #require(folder.json(tagListFile))
        #expect(written["x-note"] as? String == "手動整理過")
        let categories = try #require(written["categories"] as? [[String: Any]])
        #expect(categories.count == 1)
        let category = try #require(categories.first)
        #expect(category["name"] as? String == "人物")
        #expect(category["x-sort"] as? String == "manual")
        #expect(Set(category["tags"] as? [String] ?? []) == ["家人", "朋友"])
    }

    @Test func LIBRARY_3_1_keepsUnrecognizedFieldsInATemplateSavedAgain() throws {
        try folder.write(#"{"x-author": "小明", "tagList": {}, "rules": {}}"#, to: "_photocase/templates/旅行.json")
        var library = try Library.open(folder.url)
        var tags = library.tagList
        try tags.addTag("京都", in: nil)
        try library.save(tags)

        try library.saveAsTemplate(named: "旅行")

        let written = try #require(folder.json("_photocase/templates/旅行.json"))
        #expect(written["x-author"] as? String == "小明")
        #expect(try library.template(named: "旅行").tagList.tags == ["京都"])
    }

    // MARK: - A file that cannot be read

    @Test(arguments: [settingsFile, tagListFile])
    func LIBRARY_4_1_reportsAFileThatIsNotJSONAndLeavesIt(file: String) throws {
        try folder.write(#"{"folderRule": "#, to: file)

        #expect(throws: LibraryError.unreadable(file: file)) {
            try Library.open(folder.url)
        }
        #expect(folder.text(file) == #"{"folderRule": "#)
        #expect(folder.files == [file])
    }

    @Test(arguments: [
        (settingsFile, #"{"renaming": "yes"}"#),
        (settingsFile, #"["folderRule", "{yyyy}"]"#),
        (tagListFile, #"{"categories": "人物"}"#),
        (tagListFile, #"{"categories": [{"name": "人物", "tags": [1, 2]}]}"#),
    ])
    func LIBRARY_4_1_reportsAValueOfTheWrongKindAndLeavesTheFile(file: String, content: String) throws {
        try folder.write(content, to: file)

        #expect(throws: LibraryError.unreadable(file: file)) {
            try Library.open(folder.url)
        }
        #expect(folder.text(file) == content)
        #expect(folder.files == [file])
    }

    @Test func LIBRARY_4_1_reportsATemplateThatIsNotJSONAndStillReadsTheOthers() throws {
        try folder.write("not json", to: "_photocase/templates/壞掉的.json")
        try folder.write(#"{"tagList": {"tags": ["京都"]}, "rules": {}}"#, to: "_photocase/templates/旅行.json")

        let library = try Library.open(folder.url)

        #expect(throws: LibraryError.unreadable(file: "_photocase/templates/壞掉的.json")) {
            try library.template(named: "壞掉的")
        }
        #expect(folder.text("_photocase/templates/壞掉的.json") == "not json")
        #expect(try library.template(named: "旅行").tagList.tags == ["京都"])
    }
}
