import Foundation
import Testing

@testable import PhotocaseCore

/// Files that somebody else made, whatever they hold, and what is beside the templates of a library.
@Suite struct TemplatesFromElsewhereTests {
    let folder: URL
    var library: URL { folder.appendingPathComponent("library", isDirectory: true) }
    var templates: URL { library.appendingPathComponent("_photocase/templates", isDirectory: true) }

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: templates, withIntermediateDirectories: true)
    }

    private func read(_ text: String, as name: String = "旅行.json") throws -> Template {
        let file = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: file)
        return try Template.read(file)
    }

    private func contents(of folder: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted()
    }

    /// The top object and list, and two more for each category but the last, which has no list.
    private func nested(_ count: Int) -> String {
        let categories = (count - 1) / 2
        let end = count.isMultiple(of: 2) ? #", "categories": []"# : ""
        return #"{"categories": "#
            + String(repeating: #"[{"name": "a", "categories": "#, count: categories - 1)
            + #"[{"name": "a"\#(end)}]"# + String(repeating: "}]", count: categories - 1) + "}"
    }

    @Test func readsTwoHundredInEachOtherAndNoMore() throws {
        #expect(try read(nested(200)).tagList.categories.count == 99)
        #expect(throws: LibraryError.unreadable(file: "旅行.json")) { try read(nested(201)) }
    }

    /// One that lies among the library's own could end the app as well: the app reads them all.
    @Test func refusesATemplateOfTheLibraryThatIsNestedTooDeep() throws {
        let file = templates.appendingPathComponent("旅行.json")
        try Data(#"{"tagList": \#(nested(200))}"#.utf8).write(to: file)
        let library = try Library.open(library)

        #expect(throws: LibraryError.unreadable(file: "_photocase/templates/旅行.json")) {
            try library.template(named: "旅行")
        }
    }

    @Test func readsAsManyBytesAsThereIsRoomForAndNoMore() throws {
        let text = #"{"tags": ["海邊"]}"#
        let room = Template.sizeLimit - text.utf8.count

        #expect(try read(text + String(repeating: " ", count: room)).tagList.tags == ["海邊"])
        #expect(throws: LibraryError.unreadable(file: "旅行.json")) {
            try read(text + String(repeating: " ", count: room + 1))
        }
    }

    /// Nobody writes to it, so that whoever opens it waits.
    @Test(.timeLimit(.minutes(1))) func refusesAPipe() throws {
        let file = folder.appendingPathComponent("旅行.json")
        #expect(mkfifo(file.path, 0o600) == 0)

        #expect(throws: LibraryError.unreadable(file: "旅行.json")) { try Template.read(file) }
    }

    @Test(arguments: [("旅行.JSON", "旅行"), ("旅行.json.json", "旅行.json"), ("旅行", "旅行"), ("旅行.txt", "旅行.txt")])
    func callsATemplateLikeItsFile(filename: String, name: String) throws {
        #expect(try read(#"{"tags": []}"#, as: filename).name == name)
    }

    /// As many keys, or tags, as a file has room for: comparing each with each would take an hour.
    @Test(.timeLimit(.minutes(2)), arguments: ["keys", "tags", "categories"])
    func takesAFileWithManyOfOneKind(kind: String) throws {
        let names = (0..<50_000).map { String($0, radix: 36) }
        let quoted = names.map { "\"\($0)\"" }
        let text =
            switch kind {
            case "keys": #"{"tags": [], \#(quoted.map { "\($0):1" }.joined(separator: ","))}"#
            case "tags": #"{"tags": [\#(quoted.joined(separator: ","))]}"#
            default: #"{"categories": [\#(quoted.map { "{\"name\":\($0)}" }.joined(separator: ","))]}"#
            }
        let template = try read(text)
        #expect(template.tagList.tags.count + template.tagList.categories.count == (kind == "keys" ? 0 : 50_000))

        var library = try Library.open(library)
        let name = try library.add(template)
        try library.apply(try library.template(named: name), replacingRules: true)
        try library.apply(template, replacingRules: false)

        #expect(library.tagList.tags == template.tagList.tags)
        #expect(library.tagList.categories == template.tagList.categories)
    }

    /// A folder, a link that leads nowhere, and a link out of the library are no templates, and no place for one.
    @Test func replacesNothingThatIsNoTemplate() throws {
        let outside = folder.appendingPathComponent("outside.json")
        try Data("outside".utf8).write(to: outside)
        try FileManager.default.createDirectory(
            at: templates.appendingPathComponent("旅行.json"), withIntermediateDirectories: true)
        let library = try Library.open(library)
        let template = Template(name: "旅行", tagList: TagList(), rules: .defaults)

        #expect(try library.add(template) == "旅行 2")

        try FileManager.default.createSymbolicLink(
            at: templates.appendingPathComponent("旅行 3.json"), withDestinationURL: outside)
        #expect(throws: LibraryError.unreadable(file: "_photocase/templates/旅行 3.json")) { try library.add(template) }
        #expect(try String(contentsOf: outside, encoding: .utf8) == "outside")
        #expect(try contents(of: templates) == ["旅行 2.json", "旅行 3.json", "旅行.json"].sorted())
    }

    @Test func joinsNamesHoweverTheyAreWritten() throws {
        var list = TagList()
        try list.addCategory("類型", in: nil)
        try list.addTag("Cosplay", in: "類型")
        var other = TagList()
        try other.addCategory("类型", in: nil)
        try other.addTag("cosplay", in: "类型")
        try other.addTag("插畫", in: "类型")

        try list.addMissing(from: other)
        #expect(list.tags == ["類型|Cosplay", "類型|插畫"] && list.categories == ["類型"])

        var taken = TagList()
        try taken.addTag("類型", in: nil)
        #expect(throws: TagListError.nameTaken(by: TagListItem(.category, "類型"))) { try list.addMissing(from: taken) }
        #expect(throws: TagListError.nameTaken(by: TagListItem(.tag, "類型"))) { try taken.addMissing(from: list) }
        #expect(taken.tags == ["類型"] && taken.categories.isEmpty)
    }
}
