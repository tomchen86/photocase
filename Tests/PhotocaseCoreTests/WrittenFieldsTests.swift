import Foundation
import Testing

@testable import PhotocaseCore

/// The text that stands in the files for good, letter by letter, since a line of a log is never written again.
@Suite final class WrittenFieldsTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("written-\(UUID().uuidString)")
    private var mac: DeviceFolder
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let tagFile = "旅行/_photocase.json"

    init() throws {
        mac = try DeviceFolder(root, DeviceFolder.mac, photos: [Self.photo])
        try mac.replace(Self.photo.path, with: Data(repeating: 1, count: 100), at: at(0))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// The lines of the Mac's log, without the ids, which nobody knows before.
    private func lines() throws -> [String] {
        let ids = try mac.library.loggedChanges().map(\.id)
        var text = String(decoding: try mac.contents(DeviceFolder.mac.log), as: UTF8.self)
        #expect(text.last == "\n")
        for (number, id) in ids.enumerated() { text = text.replacingOccurrences(of: id, with: "\(number + 1)") }
        return text.split(separator: "\n").map(String.init)
    }

    /// A line about the photo at a time after 06:00 on that day.
    private static func line(_ id: Int, _ time: String, before: String, after: String, undoes: Int? = nil) -> String {
        let line =
            #"{"id": "\#(id)", "device": "Mac", "time": "2026-12-20T06:\#(time):00.000Z", "records": "#
            + #"[{"folder": "旅行", "filename": "1.jpg", "size": 100, "modified": "2026-12-20T06:00:00.000Z", "#
            + #""photo": "旅行/1.jpg/100/2026-12-20T06:00:00.000Z", "changed": "2026-12-20T06:\#(time):00.000Z", "#
            + #""before": {\#(before)}, "after": {\#(after)}}]"# + (undoes.map { #", "undoes": "\#($0)""# } ?? "") + "}"
        // A log has no spaces between its fields.
        return line.replacing(": ", with: ":").replacing(", ", with: ",")
    }

    private static func values(_ title: String = "", _ rating: Int = 0) -> String {
        #""tags": [], "title": "\#(title)", "description": "", "rating": \#(rating), "source": """#
    }

    private static func record(_ time: String, _ values: String, _ rest: String = "") -> String {
        let fields =
            #""filename": "1.jpg", "size": 100, "modified": "2026-12-20T06:00:00.000Z", "#
            + #""photo": "旅行/1.jpg/100/2026-12-20T06:00:00.000Z", \#(values), "changed": "2026-12-20T06:\#(time):00.000Z"\#(rest)"#
        let lines = fields.components(separatedBy: ", \"").enumerated().map { ($0 == 0 ? "" : "\"") + $1 }
        return "{\n  \"records\": [\n    {\n      " + lines.joined(separator: ",\n      ") + "\n    }\n  ]\n}\n"
    }

    private var text: String { get throws { String(decoding: try mac.contents(Self.tagFile), as: UTF8.self) } }

    @Test func areTheseAndNoOthers() throws {
        let first = try #require(try mac.library.change([Self.photo], at: at(10)) { $1.title = "清水寺" })
        #expect(try text == Self.record("10", Self.values("清水寺")))
        try mac.library.undo(first.id, at: at(11))
        #expect(try text == Self.record("11", Self.values(), #", "noRecord": true"#))
        try mac.library.change([Self.photo], at: at(12), originalFilenames: [Self.photo: "IMG_7.jpg"]) { _, _ in }
        #expect(try text == Self.record("12", Self.values(), #", "noRecord": true, "originalFilename": "IMG_7.jpg""#))
        try mac.library.change([Self.photo], at: at(13)) { $1.rating = 4 }
        #expect(try text == Self.record("13", Self.values("", 4), #", "originalFilename": "IMG_7.jpg""#))

        let lines = try lines()
        let expected = [
            Self.line(1, "10", before: Self.values() + #", "noRecord": true"#, after: Self.values("清水寺")),
            Self.line(
                2, "11", before: Self.values("清水寺") + #", "changed": "2026-12-20T06:10:00.000Z""#,
                after: Self.values() + #", "noRecord": true"#, undoes: 1),
            Self.line(
                3, "12", before: Self.values() + #", "changed": "2026-12-20T06:11:00.000Z", "noRecord": true"#,
                after: Self.values() + #", "originalFilename": "IMG_7.jpg", "noRecord": true"#),
            Self.line(
                4, "13", before: Self.values() + #", "changed": "2026-12-20T06:12:00.000Z", "noRecord": true"#,
                after: Self.values("", 4)),
        ]
        #expect(lines.count == expected.count)
        for (line, expected) in zip(lines, expected) { #expect(line == expected) }
        // The device reads again what it wrote, and has nothing to add.
        let files = try mac.files
        mac.library = try mac.open()
        try mac.library.bringUpToDate()
        #expect(try mac.files == files)
    }

    /// The version before this one wrote neither `noRecord` nor a time in `before`, and an empty record after an undo.
    @Test func leaveWhatTheVersionBeforeWrote() throws {
        let log =
            Self.line(1, "10", before: Self.values(), after: Self.values("清水寺")) + "\n"
            + Self.line(2, "11", before: Self.values("清水寺"), after: Self.values(), undoes: 1) + "\n"
        try mac.replace(DeviceFolder.mac.log, with: Data(log.utf8))
        try mac.replace(Self.tagFile, with: Data(Self.record("11", Self.values()).utf8))
        mac.library = try mac.open()
        let files = try mac.files
        try mac.library.bringUpToDate()

        #expect(try mac.files == files)
        #expect(try mac.library.record(of: Self.photo)?.changed == at(11))
        // Its undo can be undone, and its line stays as it is.
        try mac.library.undo("2", at: at(12))
        #expect(try text == Self.record("12", Self.values("清水寺")))
        #expect(try String(decoding: mac.contents(DeviceFolder.mac.log), as: UTF8.self).hasPrefix(log))
    }

    /// A line that is newer than the record gives the photo its own value of such a field, and leaves the other ones.
    @Test func takeTheNewestValueOfAFieldOfALaterVersion() throws {
        let older = Self.record("10", Self.values("清水寺"), #", "mood": "平靜", "weather": "晴""#)
        try mac.replace(Self.tagFile, with: Data(older.utf8))
        let line = Self.line(
            1, "20", before: Self.values("清水寺") + #", "changed": "2026-12-20T06:10:00.000Z""#,
            after: Self.values("金閣寺") + #", "mood": "開心""#)
        try mac.replace(DeviceFolder.phone.log, with: Data((line + "\n").utf8))
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(title: "金閣寺"))
        let text = try text
        #expect(text.contains(#""mood": "開心""#) && !text.contains("平靜"), "\(text)")
        #expect(text.contains(#""weather": "晴""#), "\(text)")
    }

    /// Whatever a later version adds, in a record, in the settings and in the tag list, is written as it was, also numbers
    /// and texts that this one would write in another way.
    @Test func leaveFieldsOfLaterVersionsAsTheyAre() throws {
        let field = #""mood": {"b": 1.50, "a": [1e3, null, {"c": "\u6e05 \/"}], "b2": -0}"#
        try mac.library.change([Self.photo], at: at(10)) { $1.title = "清水寺" }
        try mac.save(at: 11) { try $0.add("地點|京都") }
        try mac.restrict(["地點|京都"], at: 12)
        for file in [Self.tagFile, Library.settingsFile, Library.tagListFile] {
            var text = String(decoding: try mac.contents(file), as: UTF8.self)
            let place =
                file == Self.tagFile ? try #require(text.range(of: "{\n      ")) : try #require(text.range(of: "{"))
            text.insert(contentsOf: field + ", ", at: place.upperBound)
            try mac.replace(file, with: Data(text.utf8))
        }
        mac.library = try mac.open()
        try mac.library.change([Self.photo], at: at(20)) { $1.title = "金閣寺" }
        try mac.save(at: 21) { try $0.add("地點|大阪") }
        try mac.restrict(["地點|大阪"], at: 22)
        try mac.library.bringUpToDate()

        for file in [Self.tagFile, Library.settingsFile, Library.tagListFile] {
            let text = String(decoding: try mac.contents(file), as: UTF8.self)
            let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            #expect(words.contains(#""mood": { "b": 1.50, "a": [ 1e3, null, { "c": "清 /" } ], "b2": -0 }"#), "\(text)")
        }
    }
}
