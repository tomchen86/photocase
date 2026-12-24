import Foundation
import PhotocaseCore
import Testing

/// Two libraries on one folder, as two devices or as the app and the tool: a save changes the file as it is at that
/// moment, and is refused as a whole when it no longer fits.
@Suite struct SavesFromTheFilesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// Writes a tag list with these tags and categories, through a library of its own.
    func writeTagList(tags: [TagPath], categories: [TagPath] = []) throws {
        var library = try folder.library(as: nil)
        try library.save(try makeTagList(tags: tags, categories: categories))
    }

    /// The library that saved, and the folder opened again.
    func both(_ library: Library) throws -> [Library] {
        [library, try folder.library()]
    }

    // MARK: - The rules

    @Test func LIBRARY_27_2_changesOnlyTheRulesThatDiffer() throws {
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        var rules = first.rules
        rules.folderRule = "{yyyy}"
        rules.restrictedTags = ["私人"]
        try first.save(rules, at: at("09:00"))

        rules = second.rules
        rules.filenameRule = "{original}"
        try second.save(rules, at: at("09:10"))

        var expected = defaultRules
        expected.folderRule = "{yyyy}"
        expected.restrictedTags = ["私人"]
        expected.filenameRule = "{original}"
        for library in try both(second) {
            #expect(library.rules == expected)
        }
    }

    @Test func LIBRARY_27_2_addsAndTakesAwayRestrictedTagsFromAnOlderCopy() throws {
        try folder.write(#"{"restrictedTags": ["人物|家人", "分級|限制級"]}"#, to: settingsFile)
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.restrict(["人物|家人", "分級|限制級", "私人"], at: at("09:00"))

        try second.restrict(["分級|限制級", "工作"], at: at("09:10"))

        for library in try both(second) {
            #expect(library.rules.restrictedTags == ["分級|限制級", "私人", "工作"])
        }
        try second.bringUpToDate()
        for library in try both(second) {
            #expect(library.rules.restrictedTags == ["分級|限制級", "私人", "工作"])
        }
    }

    @Test func LIBRARY_27_2_restrictsATagOnceThatTwoLibrariesRestrict() throws {
        try folder.write(#"{"restrictedTags": ["人物|家人"]}"#, to: settingsFile)
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.restrict(["人物|家人", "私人"], at: at("09:00"))

        try second.restrict(["人物|家人", "私人"], at: at("09:10"))

        for library in try both(second) {
            #expect(library.rules.restrictedTags == ["人物|家人", "私人"])
        }
    }

    /// Who saves last sees `分級|R18` restricted, so the record that has it stays hidden.
    @Test func LIBRARY_27_2_keepsTheNameRestrictedThatTheLastSaveLeaves() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["分級|限制級"])
        var first = try folder.library(as: macBook)
        try first.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        try first.restrict(["分級|限制級"], at: at("08:40"))
        try first.editTagList(at: at("08:50")) { try $0.rename("分級|限制級", to: "R18") }
        var second = try folder.library(as: macBook)
        try second.restrict(["分級|限制級"], at: at("09:00"))

        try first.restrict(["分級|R18"], at: at("09:10"))

        for library in try both(first) {
            #expect(library.rules.restrictedTags == ["分級|R18"])
        }
        try first.bringUpToDate()
        for library in try both(first) {
            #expect(library.rules.restrictedTags == ["分級|R18"])
        }
    }

    // MARK: - The tag list

    @Test func LIBRARY_27_2_keepsWhatAnotherLibraryAddedAndPinned() throws {
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { tags in
            try tags.addTag("朋友", in: "人物")
            try tags.setPins(["人物|家人"])
        }

        try second.editTagList(at: at("09:10")) { tags in
            try tags.addCategory("地點", in: nil)
            try tags.addTag("京都", in: "地點")
            try tags.setStyle(CategoryStyle(color: "orange", icon: nil), of: "人物")
        }

        for library in try both(second) {
            #expect(library.tagList.tags == ["人物|家人", "人物|朋友", "地點|京都"])
            #expect(library.tagList.pins == ["人物|家人"])
            #expect(library.tagList.style(of: "人物") == CategoryStyle(color: "orange", icon: nil))
        }
    }

    @Test func LIBRARY_27_2_keepsTheChangesOfTwoCopiesOfOneTagList() throws {
        try writeTagList(tags: ["分級|限制級", "人物|家人"])
        var library = try folder.library(as: macBook)
        var first = library.tagList
        var second = library.tagList
        try first.rename("分級|限制級", to: "R18")
        try second.rename("人物|家人", to: "親人")

        try library.save(second, at: at("09:00"))
        try library.save(first, at: at("09:10"))

        for library in try both(library) {
            #expect(library.tagList.tags == ["分級|R18", "人物|親人"])
        }
    }

    @Test func LIBRARY_27_2_leavesTheTagListWhenNothingWasDoneToTheCopyThatIsSaved() throws {
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        let files = folder.allFiles

        try second.save(second.tagList, at: at("09:10"))

        #expect(folder.allFiles == files)
    }

    @Test func LIBRARY_27_2_renamesWithACategoryATagThatAnotherLibraryAddedToIt() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try second.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        try second.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0.tags = ["人物|朋友"] }

        try first.editTagList(at: at("09:20")) { try $0.rename("人物", to: "People") }

        for library in try both(first) {
            #expect(library.tagList.tags == ["People|家人", "People|朋友"])
        }
        #expect(try first.values(of: "旅行/IMG_0001.jpg")?.tags == ["People|朋友"])
    }

    @Test func LIBRARY_27_2_keepsTheFieldsThatAnotherProgramWroteMeanwhile() throws {
        try writeTagList(tags: ["人物|家人"])
        var library = try folder.library(as: macBook)
        try folder.write(
            #"{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}"#,
            to: tagListFile)

        try library.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }

        let written = try #require(folder.json(tagListFile))
        #expect(written["x-note"] as? String == "手動整理過")
        let category = try #require((written["categories"] as? [[String: Any]])?.first)
        #expect(category["x-sort"] as? String == "manual")
        #expect(category["tags"] as? [String] == ["家人", "朋友"])
    }

    // MARK: - A tag that a tag list or an undo restricts

    @Test(arguments: [false, true])
    func LIBRARY_27_2_keepsARuleThatAnotherLibraryChangedWhenATagIsRestricted(undoing: Bool) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["分級|限制級"])
        var first = try folder.library(as: macBook)
        try first.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        var renamed: String?
        if undoing {
            renamed = try first.editTagList(at: at("08:40")) { try $0.rename("分級|限制級", to: "R18") }.change?.id
        }
        try first.restrict([undoing ? "分級|R18" : "分級|限制級"], at: at("08:50"))
        var second = try folder.library(as: iPhone)
        var rules = second.rules
        rules.folderRule = "{yyyy}/{mm}"
        try second.save(rules, at: at("09:00"))

        if undoing {
            try first.undo(try #require(renamed), at: at("10:00"))
        } else {
            try first.editTagList(at: at("10:00")) { try $0.rename("分級|限制級", to: "R18") }
        }

        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: first)
        for library in try both(first) {
            #expect(library.rules.folderRule == "{yyyy}/{mm}")
        }
    }

    @Test func LIBRARY_27_2_undoesBesideATagThatWasRestrictedByHand() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["分級|限制級"])
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        let saved = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.restrict(["分級|R18"], at: at("09:30"))
        // No log holds 私人, so nothing could put it back.
        try folder.write(#"{"restrictedTags": ["分級|R18", "私人"]}"#, to: settingsFile)

        try library.undo(try #require(saved.change).id, at: at("10:00"))

        for library in try both(library) {
            #expect(library.rules.restrictedTags == ["分級|R18", "私人", "分級|限制級"])
        }
    }

    // MARK: - A template

    @Test func LIBRARY_27_2_appliesATemplateToTheFilesAsTheyAre() throws {
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        try first.restrict(["私人"], at: at("09:10"))
        var rules = defaultRules
        rules.folderRule = "{yyyy}/{mm}"
        rules.restrictedTags = ["人物|家人"]
        let template = Template(name: "旅行", tagList: try makeTagList(tags: ["地點|京都"]), rules: rules)

        try second.apply(template, replacingRules: true)

        rules.restrictedTags = ["私人", "人物|家人"]
        for library in try both(second) {
            #expect(library.tagList.tags == ["人物|家人", "人物|朋友", "地點|京都"])
            #expect(library.rules == rules)
        }
    }

    @Test func LIBRARY_14_1_refusesATemplateThatMeetsATagAnotherLibraryAddedMeanwhile() throws {
        try writeTagList(tags: ["人物|家人"], categories: ["角色"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.addTag("原神", in: "角色") }
        let files = folder.allFiles
        let template = Template(
            name: "角色", tagList: try makeTagList(tags: ["地點|京都", "角色|原神|胡桃"]), rules: rulesOfTheirOwn)

        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "角色|原神"))) {
            try second.apply(template, replacingRules: true)
        }

        #expect(folder.allFiles == files)
        #expect(second.rules == defaultRules)
    }

    @Test func LIBRARY_27_2_savesOverATemplateAsAnotherProgramLeftIt() throws {
        try writeTagList(tags: ["人物|家人"])
        let library = try folder.library(as: macBook)
        try library.saveAsTemplate(named: "旅行")
        let file = templatesFolder + "/旅行.json"
        try folder.write(#"{"x-author": "小明", "tagList": {"tags": ["待整理"]}, "rules": {}}"#, to: file)

        try library.saveAsTemplate(named: "旅行")

        #expect(folder.json(file)?["x-author"] as? String == "小明")
        #expect(try library.template(named: "旅行").tagList.tags == ["人物|家人"])
    }

    // MARK: - In one step

    @Test(arguments: [settingsFile, tagListFile, templatesFolder + "/旅行.json"])
    func LIBRARY_27_2_replacesAFileInOneStep(file: String) throws {
        try writeTagList(tags: ["人物|家人"])
        var library = try folder.library(as: macBook)
        try library.restrict(["人物|家人"], at: at("08:00"))
        try library.saveAsTemplate(named: "旅行")
        let before = try #require(folder.data(file))
        let reader = try FileHandle(forReadingFrom: folder.url.appendingPathComponent(file))
        defer { try? reader.close() }

        try library.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules, at: at("09:10"))
        try library.saveAsTemplate(named: "旅行")

        // The reader still has the whole old file, and whoever opens the file now gets the whole new one.
        #expect(try reader.readToEnd() == before)
        #expect(folder.data(file) != before)
        #expect(folder.json(file) != nil)
    }

    // MARK: - A change that no longer fits

    @Test func LIBRARY_28_1_refusesToRenameATagThatIsGone() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["人物|家人", "人物|同事"])
        var first = try folder.library(as: macBook)
        try first.restrict(["人物|家人"], at: at("08:00"))
        try first.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["人物|家人", "人物|同事"] }
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.delete("人物|家人") }
        try first.restrict(["人物|家人", "私人"], at: at("09:05"))
        let files = folder.allFiles

        #expect(throws: TagListError.notInTagList("人物|家人")) {
            try second.editTagList(at: at("09:10")) { try $0.rename("人物|家人", to: "親人") }
        }

        #expect(folder.allFiles == files)
        #expect(second.tagList.tags == ["人物|同事"])
        #expect(second.rules.restrictedTags == ["人物|家人", "私人"])
    }

    /// A change that names the tag 人物|家人, or the category 朋友, which another library deleted meanwhile.
    enum Late: CaseIterable, Sendable {
        case deletion, move, merge, mergeIntoIt, pin, style, newTag

        func change(_ tags: inout TagList) throws {
            switch self {
            case .deletion: try tags.delete("人物|家人")
            case .move: try tags.move("人物|家人", to: "私人")
            case .merge: try tags.merge("人物|家人", into: "人物|同事")
            case .mergeIntoIt: try tags.merge("人物|同事", into: "人物|家人")
            case .pin: try tags.setPins(["人物|同事", "人物|家人"])
            case .style: try tags.setStyle(CategoryStyle(color: "orange", icon: nil), of: "朋友")
            case .newTag: try tags.addTag("小明", in: "朋友")
            }
        }

        var gone: TagPath {
            switch self {
            case .deletion, .move, .merge, .mergeIntoIt, .pin: "人物|家人"
            case .style, .newTag: "朋友"
            }
        }
    }

    @Test(arguments: Late.allCases)
    func LIBRARY_28_1_refusesEveryChangeThatNamesSomethingGone(late: Late) throws {
        try writeTagList(tags: ["人物|家人", "人物|同事", "朋友|阿明"], categories: ["私人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { tags in
            try tags.delete("人物|家人")
            try tags.delete("朋友")
        }
        let files = folder.allFiles

        #expect(throws: TagListError.notInTagList(late.gone)) {
            try second.editTagList(at: at("09:10")) { try late.change(&$0) }
        }

        #expect(folder.allFiles == files)
        #expect(second.tagList.tags == ["人物|同事"])
        #expect(Set(second.tagList.categories) == ["私人", "人物"])
        #expect(second.tagList.pins == first.tagList.pins)
    }

    enum Naming: CaseIterable, Sendable {
        case aNewTag, aNewCategory, aRename

        func change(_ tags: inout TagList) throws {
            switch self {
            case .aNewTag: try tags.addTag("朋友", in: "人物")
            case .aNewCategory: try tags.addCategory("朋友", in: "人物")
            case .aRename: try tags.rename("人物|家人", to: "朋友")
            }
        }

        /// What the tag list itself says about this change where 人物|朋友 is already there.
        var refusal: TagListError {
            switch self {
            case .aNewTag: .mergeInstead(item: nil, existing: "人物|朋友")
            case .aNewCategory: .nameTaken(by: TagListItem(.tag, "人物|朋友"))
            case .aRename: .mergeInstead(item: "人物|家人", existing: "人物|朋友")
            }
        }
    }

    @Test(arguments: Naming.allCases)
    func LIBRARY_28_1_refusesANameThatIsTakenMeanwhile(naming: Naming) throws {
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        let files = folder.allFiles

        #expect(throws: naming.refusal) {
            try second.editTagList(at: at("09:10")) { try naming.change(&$0) }
        }

        #expect(folder.allFiles == files)
        #expect(second.tagList.tags == ["人物|家人", "人物|朋友"])
        #expect(second.tagList.categories == ["人物"])
    }

    /// What another library adds to the category 人物, at any depth, before this one deletes that category.
    @Test(arguments: [
        TagListItem(.tag, "人物|朋友"), TagListItem(.tag, "人物|同事|小明"), TagListItem(.category, "人物|同學"),
    ])
    func LIBRARY_28_1_refusesToDeleteACategoryThatHoldsMoreThanThisLibraryKnew(added: TagListItem) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["人物|家人", "人物|同事|小華"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        let tag: TagPath = added.kind == .tag ? added.path : "人物|同學|小明"
        try first.editTagList(at: at("09:00")) { tags in
            switch added.path {
            case "人物|朋友": try tags.addTag("朋友", in: "人物")
            case "人物|同事|小明": try tags.addTag("小明", in: "人物|同事")
            default:
                try tags.addCategory("同學", in: "人物")
                try tags.addTag("小明", in: "人物|同學")
            }
        }
        try first.set("旅行/IMG_0001.jpg", at: at("09:05")) { $0.tags = [tag] }
        let files = folder.allFiles

        try #require(throws: TagListError.holdsUnknown(added)) {
            try second.editTagList(at: at("09:10")) { try $0.delete("人物") }
        }
        #expect(folder.allFiles == files)
        #expect(Set(second.tagList.tags) == ["人物|家人", "人物|同事|小華", tag])

        // Now that library knows what the category holds.
        try second.editTagList(at: at("09:20")) { try $0.delete("人物") }
        for library in try both(second) {
            #expect(library.tagList.tags.isEmpty)
            #expect(library.tagList.categories.isEmpty)
        }
        #expect(try second.values(of: "旅行/IMG_0001.jpg")?.tags == [])
    }

    @Test func LIBRARY_28_1_deletesACategoryThatLostATagMeanwhile() throws {
        try writeTagList(tags: ["人物|家人", "人物|朋友"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.delete("人物|朋友") }

        try second.editTagList(at: at("09:10")) { try $0.delete("人物") }

        for library in try both(second) {
            #expect(library.tagList.tags.isEmpty)
            #expect(library.tagList.categories.isEmpty)
        }
    }

    @Test func LIBRARY_28_1_refusesAllChangesOfASaveWhenOneDoesNotFit() throws {
        try writeTagList(tags: ["人物|家人", "人物|同事"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.delete("人物|同事") }
        let files = folder.allFiles

        #expect(throws: TagListError.notInTagList("人物|同事")) {
            try second.editTagList(at: at("09:10")) { tags in
                try tags.addCategory("地點", in: nil)
                try tags.delete("人物|家人")
                try tags.rename("人物|同事", to: "同仁")
            }
        }

        #expect(folder.allFiles == files)
        for library in try both(second) {
            #expect(library.tagList.tags == ["人物|家人"])
            #expect(library.tagList.categories == ["人物"])
        }
    }

    @Test func LIBRARY_28_1_savesTheChangeThatIsMadeAgainAfterARefusal() throws {
        try writeTagList(tags: ["人物|家人"])
        var first = try folder.library(as: macBook)
        var second = try folder.library(as: iPhone)
        try first.editTagList(at: at("09:00")) { try $0.addTag("朋友", in: "人物") }
        #expect(throws: TagListError.mergeInstead(item: nil, existing: "人物|朋友")) {
            try second.editTagList(at: at("09:10")) { try $0.addTag("朋友", in: "人物") }
        }

        try second.editTagList(at: at("09:20")) { try $0.addTag("同事", in: "人物") }

        for library in try both(second) {
            #expect(library.tagList.tags == ["人物|家人", "人物|朋友", "人物|同事"])
        }
    }

    // MARK: - A file that can no longer be read

    @Test(arguments: [false, true])
    func LIBRARY_4_1_leavesATagListThatCanNoLongerBeRead(applyingATemplate: Bool) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["人物|家人"])
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["人物|家人"] }
        try folder.write(#"{"categories": ["#, to: tagListFile)
        let files = folder.allFiles
        let template = Template(name: "旅行", tagList: try makeTagList(tags: ["地點|京都"]), rules: rulesOfTheirOwn)

        #expect(throws: LibraryError.unreadable(file: tagListFile)) {
            if applyingATemplate {
                try library.apply(template, replacingRules: true)
            } else {
                try library.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }
            }
        }

        #expect(folder.allFiles == files)
    }

    /// What needs the settings that can no longer be read.
    enum NeedsSettings: CaseIterable {
        case rename, undo, template
    }

    @Test(arguments: NeedsSettings.allCases)
    func LIBRARY_4_1_leavesSettingsThatCanNoLongerBeRead(change: NeedsSettings) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeTagList(tags: ["人物|家人"])
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["人物|家人"] }
        var renamed: String?
        if change == .undo {
            let saved = try library.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }
            renamed = try #require(saved.change).id
        }
        let template = Template(name: "旅行", tagList: try makeTagList(tags: ["地點|京都"]), rules: rulesOfTheirOwn)
        try folder.write("not json", to: settingsFile)
        let files = folder.allFiles

        // The settings may restrict the tag, and nobody can tell.
        #expect(throws: LibraryError.unreadable(file: settingsFile)) {
            switch change {
            case .rename: try library.editTagList(at: at("10:00")) { try $0.rename("人物|家人", to: "親人") }
            case .undo: try library.undo(try #require(renamed), at: at("10:00"))
            case .template: try library.apply(template, replacingRules: true)
            }
        }

        #expect(folder.allFiles == files)
        #expect(library.tagList.tags == [change == .undo ? "人物|親人" : "人物|家人"])
    }
}
