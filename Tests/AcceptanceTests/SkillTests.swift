import Foundation
import PhotocaseCore
import Testing

/// What an agent is told about the tool: it names only what is there. What else it says is for a person to read
/// (ORGANIZE-32.3).
@Suite struct SkillTests {
    static let names = ["photocase", "organize-photos"]
    static let plan: Set = [
        "items", "path", "folder", "keywords", "date", "tags", "title", "description", "source", "rating",
    ]

    /// The text of a skill, from the repository that the tests were built from.
    func skill(_ name: String = "photocase", sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = repository.appendingPathComponent("\(name)/SKILL.md")
        let text = try? String(contentsOf: file, encoding: .utf8)
        return try #require(text, "\(name)/SKILL.md is not there", sourceLocation: sourceLocation)
    }

    @Test(arguments: names) func ORGANIZE_31_2_hasAHeader(_ name: String) throws {
        let lines = try skill(name).split(separator: "\n", omittingEmptySubsequences: false)

        #expect(lines.first == "---")
        let end = try #require(lines.dropFirst().firstIndex(of: "---"))
        var fields: [String: String] = [:]
        for line in lines[1..<end] {
            let colon = try #require(line.firstIndex(of: ":"), "\(line)")
            fields[String(line[..<colon])] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        #expect(fields["name"] == name)
        #expect((1...1024).contains(fields["description"]?.count ?? 0))
        #expect(!isChinese(fields["description"] ?? ""))
    }

    @Test(arguments: names) func ORGANIZE_31_2_namesOnlyCommandsAndOptionsOfTheTool(_ name: String) throws {
        let text = try skill(name)
        let help = try Tool().run(["--help"]).output

        // Only in code marks: "the photocase command-line tool" names no command.
        let code = text.matches(of: /```[\s\S]*?```|`[^`\n]+`/).map { String($0.output) }.joined(separator: "\n")
        let commands = Set(code.matches(of: /photocase ([a-z][a-z-]*)/).map { String($0.output.1) })
        let options = Set(text.matches(of: /(?:^|[^-\w])(--[a-z][a-z-]*)/).map { String($0.output.1) })

        if name == "photocase" {
            #expect(commands.isSuperset(of: ["list", "apply", "undo", "history", "add-tags", "refresh"]))
            #expect(options.isSuperset(of: ["--library", "--limit", "--dry-run", "--restricted"]))
        }
        let known = Set(help.split { !$0.isLetter && $0 != "-" }.map(String.init))
        #expect(commands.union(options).subtracting(known) == [])
    }

    @Test(arguments: names) func ORGANIZE_31_2_namesOnlyFieldsThatAreThere(_ name: String) throws {
        let words = Set(try skill(name).matches(of: /`([A-Za-z]+)`/).map { String($0.output.1) })

        let list: Set = [
            "library", "rules", "taken", "takenFrom", "place", "coordinates", "latitude", "longitude", "camera",
            "record", "restricted", "downloaded", "preview", "noPreview", "more",
        ]
        let rules: Set = [
            "folderRule", "screenshotsFolderRule", "renaming", "filenameRule", "agentInstructions", "restrictedTags",
        ]
        let commands: Set = [
            "photocase", "create", "use", "list", "show", "apply", "undo", "history", "refresh", "videos", "convert",
        ]
        #expect(words.contains("agentInstructions"))
        if name == "photocase" { #expect(words.isSuperset(of: ["takenFrom", "restricted"])) }
        let values: Set = ["photo", "file", "true", "false", "null"]
        #expect(words.subtracting(Self.plan.union(list).union(rules).union(commands).union(values)) == [])
    }

    @Test func ORGANIZE_31_2_showsAPlanThatTheCoreTakes() async throws {
        let blocks = try skill().matches(of: /```json\n(?<json>[\s\S]*?)```/).map { String($0.output.json) }
        let example = try #require(
            blocks.first { block in
                let object = try? JSONSerialization.jsonObject(with: Data(block.utf8)) as? [String: Any]
                return object?["items"] != nil
            }, "the skill shows no plan")
        let object = try JSONSerialization.jsonObject(with: Data(example.utf8)) as? [String: Any]
        let items = try #require(object?["items"] as? [[String: Any]])
        #expect(items.reduce(into: ["items"] as Set) { $0.formUnion($1.keys) } == Self.plan)
        let folder = try TestFolder()
        for item in items {
            try folder.photo(try #require(item["path"] as? String), bytes: 1200)
        }

        let preview = try await folder.library().dryRun(of: Data(example.utf8))

        #expect(preview.items.count == items.count)
        // What the example gives a photo is what the core would record.
        for (item, planned) in zip(items, preview.items) {
            if let title = item["title"] as? String { #expect(planned.after?.title == title) }
            if let tags = item["tags"] as? [String] { #expect(planned.after?.tags.map(\.text) == tags) }
        }
    }

    @Test(arguments: names) func ORGANIZE_31_2_staysShort(_ name: String) throws {
        #expect(try skill(name).split(whereSeparator: \.isWhitespace).count <= 650)
    }
}
