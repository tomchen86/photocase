import Foundation
import Testing

@testable import PhotocaseCore

/// The names of one tag, in the cases that take several rare things at once: worked out from logs written by hand.
@Suite struct TagNamesTests {
    let folder: URL
    static let phone = "11111111-1111-4111-8111-111111111111"
    static let mac = "22222222-2222-4222-8222-222222222222"

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The settings hold `restricted`, and each device's log its lines, as `renamed` and `restrictions` write them.
    func library(restricted: [String] = [], phone: [String] = [], mac: [String] = []) throws -> Library {
        for (device, lines) in [(Self.phone, phone), (Self.mac, mac)] where !lines.isEmpty {
            let log = folder.appendingPathComponent("_photocase/logs/\(device)/2026-12-20.jsonl")
            try FileManager.default.createDirectory(
                at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: log)
        }
        var library = try Library.open(folder)
        var rules = library.rules
        rules.restrictedTags = restricted.map { TagPath($0) }
        try library.save(rules)
        return library
    }

    func renamed(_ from: String, to: String, at time: String) -> String {
        #"{"id": "\#(UUID().uuidString)", "time": "2026-12-20T\#(time)Z", "records": [], "#
            + #""tagChanges": [{"from": "\#(from)", "to": "\#(to)"}]}"#
    }

    func restrictions(added: [String] = [], removed: [String] = [], at time: String) -> String {
        func list(_ tags: [String]) -> String { tags.map { "\"\($0)\"" }.joined(separator: ", ") }
        return #"{"id": "\#(UUID().uuidString)", "time": "2026-12-20T\#(time)Z", "records": [], "#
            + #""restrictedTags": {"changed": "2026-12-20T\#(time)Z", "#
            + #""added": [\#(list(added))], "removed": [\#(list(removed))]}}"#
    }

    /// The Mac takes 私人|日記 out of the list while 私人 still hides it. The iPhone, which does not know the other name,
    /// then takes 私人 off: only that shows 私人|日記, and it says nothing of 其他|日記, which is still restricted.
    @Test func aNameInsideACategoryThatStaysRestrictedWasNotTakenOff() throws {
        var library = try library(
            phone: [
                restrictions(added: ["私人"], at: "08:00:00.000"), restrictions(removed: ["私人"], at: "10:00:00.000"),
            ],
            mac: [
                renamed("私人|日記", to: "其他|日記", at: "09:00:00.000"),
                restrictions(added: ["其他|日記", "私人|日記"], at: "09:10:00.000"),
                restrictions(added: ["其他|日記"], removed: ["私人|日記"], at: "09:20:00.000"),
            ])

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["其他|日記", "私人|日記"])
    }

    /// The device that took the category off did not know of the tag in it, or it would have stated that too.
    @Test func aNameIsNotTakenOffWithItsCategoryAlone() throws {
        var library = try library(
            restricted: ["私人"],
            mac: [
                renamed("私人|日記", to: "其他|日記", at: "09:00:00.000"),
                restrictions(added: ["其他|日記"], removed: ["私人"], at: "09:20:00.000"),
            ])

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["其他|日記", "私人|日記"])
    }

    /// 私人|札記 has another name, and none that stays restricted as far as the device knows that takes 私人 off. So its line says
    /// nothing of that tag, and what the iPhone restricted before, which this device had not heard of, stays.
    @Test func aTagWithoutAnotherRestrictedNameIsNotTakenOffWithItsCategory() throws {
        _ = try library(restricted: ["私人"], mac: [renamed("私人|日記", to: "私人|札記", at: "08:00:00.000")])
        let install = folder.appendingPathExtension("install")
        defer { try? FileManager.default.removeItem(at: install) }
        var library = try Library.open(folder, as: Device.ofInstall(keptIn: install, name: "iPad"))
        var rules = library.rules
        rules.restrictedTags = []
        try library.save(rules, at: JSONValue.string("2026-12-20T10:00:00.000Z").date())
        #expect(try library.loggedChanges().last?.restrictedTags?.removed == ["私人"])

        library = try self.library(phone: [restrictions(added: ["私人|札記"], at: "09:30:00.000")])
        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["私人|札記", "私人|日記"])
    }

    /// Neither change is the later one, so the name stays hidden.
    @Test(arguments: [("09:00:00.000", "09:00:00.000"), ("08:00:00.000", "09:00:00.000")])
    func aNameIsNotTakenOffByAChangeOfTheSameTimeAsTheOneThatGaveIt(first: String, second: String) throws {
        var library = try library(
            restricted: ["分級|限制級"],
            phone: [
                renamed("分級|限制級", to: "分級|R18", at: first),
                renamed("分級|R18", to: "分級|限制級", at: second),
            ],
            mac: [restrictions(added: ["分級|R18"], removed: ["分級|限制級"], at: second)])

        try library.bringUpToDate()

        #expect(Set(library.rules.restrictedTags) == ["分級|R18", "分級|限制級"])
    }

    /// A person with an editor can leave one tag there twice, written in two ways.
    @Test(arguments: [("08:00:00.000", "10:00:00.000"), ("10:00:00.000", "08:00:00.000")])
    func theLaterOfTwoTimesCountsThatTheSettingsStateForOneTag(first: String, second: String) throws {
        var library = try library(phone: [restrictions(removed: ["分級|限制級"], at: "09:00:00.000")])
        let settings = """
            {"restrictedTags": ["分級|限制級"], "restrictedTagsSince":
            {"分級|限制級": "2026-12-20T\(first)Z", "分級|限制级": "2026-12-20T\(second)Z"}}
            """
        try Data(settings.utf8).write(to: folder.appendingPathComponent(Library.settingsFile))

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["分級|限制級"])
    }

    @Test func aLineWhoseChangesOfNamesCannotBeReadIsReported() throws {
        let line = renamed("分級|限制級", to: "分級|R18", at: "09:00:00.000")
        var library = try library(
            restricted: ["分級|限制級"],
            mac: [
                line.replacingOccurrences(of: #""to": "分級|R18""#, with: #""to": 5"#),
                line.replacingOccurrences(of: #"[{"from": "分級|限制級", "to": "分級|R18"}]"#, with: "null"),
                renamed("分級|限制級", to: "分級|成人", at: "09:10:00.000"),
            ])

        let report = try library.bringUpToDate()

        #expect(report.unreadable == ["_photocase/logs/\(Self.mac)/2026-12-20.jsonl"])
        #expect(library.rules.restrictedTags == ["分級|限制級", "分級|成人"])
    }
}
