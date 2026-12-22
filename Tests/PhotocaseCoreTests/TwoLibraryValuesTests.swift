import Foundation
import Testing

@testable import PhotocaseCore

/// Restricted tags follow a change once, also when a tag list is saved through another `Library` value for the same
/// folder than the one it was read from.
@Suite struct TwoLibraryValuesTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A library with the tags 分級|限制級 and 人物|家人, and the restricted tag 分級|限制級.
    func makeLibrary() throws -> Library {
        var library = try Library.open(folder)
        var tags = library.tagList
        try tags.addCategory("分級", in: nil)
        try tags.addTag("限制級", in: "分級")
        try tags.addCategory("人物", in: nil)
        try tags.addTag("家人", in: "人物")
        try library.save(tags)
        var rules = library.rules
        rules.restrictedTags = ["分級|限制級"]
        try library.save(rules)
        return library
    }

    @Test func aChangeNoSaveAppliedFollowsThroughAValueOpenedAfterIt() throws {
        let first = try makeLibrary()
        var tags = first.tagList
        try tags.rename("分級|限制級", to: "R18")

        var second = try Library.open(folder)
        try second.save(tags)

        #expect(second.rules.restrictedTags == ["分級|限制級", "分級|R18"])
        #expect(try Library.open(folder).rules.restrictedTags == ["分級|限制級", "分級|R18"])
    }

    @Test func aChangeSavedThroughOneValueIsNotAppliedAgainThroughAnother() throws {
        var first = try makeLibrary()
        var tags = first.tagList
        try tags.rename("分級|限制級", to: "R18")
        try first.save(tags)
        try tags.addTag("限制級", in: "分級")
        try first.save(tags)

        var second = try Library.open(folder)
        try tags.addTag("朋友", in: "人物")
        try second.save(tags)

        #expect(second.tagList.tags == ["分級|R18", "分級|限制級", "人物|家人", "人物|朋友"])
        #expect(second.rules.restrictedTags == ["分級|限制級", "分級|R18"])
        #expect(try Library.open(folder).rules.restrictedTags == ["分級|限制級", "分級|R18"])
    }

    @Test func restrictedTagsInAnotherOrderAreNoChange() throws {
        var library = try makeLibrary()
        var rules = library.rules
        rules.restrictedTags = ["分級|限制級", "人物|家人"]
        try library.save(rules)
        let file = folder.appendingPathComponent("_photocase/settings.json")
        let byHand = Data(#"{"restrictedTags": ["分級|限制級",   "人物|家人"]}"#.utf8)
        try byHand.write(to: file)

        rules.restrictedTags = ["人物|家人", "分級|限制級"]
        try library.save(rules)

        #expect(try Data(contentsOf: file) == byHand)
        #expect(library.rules.restrictedTags == ["分級|限制級", "人物|家人"])
    }

    /// A tag that another library restricted is then restricted in this one too.
    @Test(arguments: [false, true])
    func rulesThatAreSavedAsTheyWereBringTheOnesInTheFile(throughATemplate: Bool) throws {
        var second = try makeLibrary()
        var first = second
        var rules = first.rules
        rules.restrictedTags.append("人物|家人")
        try first.save(rules)
        let file = folder.appendingPathComponent("_photocase/settings.json")
        let saved = try Data(contentsOf: file)

        if throughATemplate {
            let template = Template(name: "旅行", tagList: second.tagList, rules: second.rules)
            try second.apply(template, replacingRules: true)
        } else {
            try second.save(second.rules)
        }

        #expect(second.rules.restrictedTags == ["分級|限制級", "人物|家人"])
        #expect(try Data(contentsOf: file) == saved)
    }

    @Test func savingAnUnchangedTagListWritesNothing() throws {
        var library = try Library.open(folder)

        try library.save(library.tagList)
        try library.save(library.rules)

        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("_photocase").path))
    }

    @Test func movingIntoTheCategoryItIsInChangesNothing() throws {
        var tags = TagList()
        try tags.addCategory("人物", in: nil)
        try tags.addTag("家人", in: "人物")
        try tags.addTag("朋友", in: "人物")

        let report = try tags.move("人物|家人", to: "人物")

        #expect(tags.tags == ["人物|家人", "人物|朋友"])
        #expect(report == TagListReport())
    }

    @Test func mergingATagIntoItselfChangesNothing() throws {
        var library = try makeLibrary()
        var tags = library.tagList

        let report = try tags.merge("分級|限制級", into: "分級|限制级")
        try library.save(tags)

        #expect(tags.tags == ["分級|限制級", "人物|家人"])
        #expect(report == TagListReport())
        #expect(try Library.open(folder).tagList.tags == ["分級|限制級", "人物|家人"])
        #expect(library.rules.restrictedTags == ["分級|限制級"])
    }

    @Test func aTemplateFileWithoutATagListOrRulesHasNoTagsAndTheDefaultRules() throws {
        let library = try makeLibrary()
        let templates = folder.appendingPathComponent("_photocase/templates", isDirectory: true)
        try FileManager.default.createDirectory(at: templates, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: templates.appendingPathComponent("空的.json"))

        let template = try library.template(named: "空的")

        #expect(template.tagList.items.isEmpty)
        #expect(template.rules == .defaults)
    }

    @Test func aFileWhoseNameNoTemplateCanHaveIsNotListed() throws {
        let library = try makeLibrary()
        try library.saveAsTemplate(named: "旅行")
        let templates = folder.appendingPathComponent("_photocase/templates", isDirectory: true)
        try Data("{}".utf8).write(to: templates.appendingPathComponent("   .json"))

        #expect(try library.templateNames() == ["旅行"])
    }
}
