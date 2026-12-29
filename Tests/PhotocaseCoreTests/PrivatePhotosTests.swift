import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import PhotocaseCore

/// Whatever the tool is asked, it prints nothing that a private photo or its record holds. Here every such photo and record
/// says one of the secret words, each in another state in which the tool can meet it, and nothing else says one.
@Suite struct PrivatePhotosTests {
    /// In every value of the records, and in the files, as `list` would print what they say.
    static let secrets = ["秘密", "SECRETCAM", "2001-02-03", "12.34", "65.43"]
    static let phone = Device(id: "22222222-2222-4222-8222-222222222222", name: "iPhone")

    /// Where the private photos are, by how the library says that they are private.
    static let photos = [
        "標籤.jpg", "同名.jpg", "記錄檔/a.jpg", "不見/a.jpg", "可能/a.jpg", "可能/b.jpg", "壞/a.jpg", "搬過/a.jpg", "影片.mp4",
    ]

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-private-\(UUID().uuidString)", isDirectory: true)
    var library: URL { folder.appendingPathComponent("library", isDirectory: true) }

    @Test func areNotInAnythingThatTheToolPrints() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try makeLibrary()
        let tool = ToolForTests(home: folder.appendingPathComponent("home", isDirectory: true), library: library)
        try FileManager.default.createDirectory(at: tool.home, withIntermediateDirectories: true)
        var asked: Set<String> = []
        /// Runs the tool, and expects that it ends as said and prints no secret, and nothing that a terminal would obey.
        @discardableResult
        func run(_ arguments: [String], ends status: Int32 = 0) throws -> String {
            asked.insert(arguments[0])
            let (text, end) = try tool.run(arguments)
            #expect(end == status, "\(arguments): \(text)")
            for secret in Self.secrets + ["\u{1B}"] { #expect(!text.contains(secret), "\(arguments): \(text)") }
            return text
        }
        func plan(_ items: [[String: Any]]) throws -> String {
            let file = tool.home.appendingPathComponent("plan-\(UUID().uuidString).json")
            try JSONSerialization.data(withJSONObject: ["items": items]).write(to: file)
            return file.path
        }
        /// Everything that says something of a photo and changes nothing.
        func look(at photos: [String]) throws {
            // Each photo that is there is private, but for one.
            for arguments in [["list", ""], ["list", "", "--untagged"], ["list"]] {
                try run(arguments + ["--no-places"])
            }
            for photo in photos { try run(["show", photo]) }
            try run(["videos"])
            try run(["history"])
        }

        // The photo list has to know what the tag file says of the photo before that is lost.
        try run(["refresh"], ends: 1)
        try FileManager.default.removeItem(at: library.appendingPathComponent("不見/_photocase.json"))
        try look(at: Self.photos)
        try run(["refresh"], ends: 1)
        try run(["use", library.path])
        try run(["create", library.path, "--template", "生活照片"], ends: 2)
        try run(["add-tags", "分級|限制級"], ends: 2)
        // Of a folder whose photos are private nothing more than its name is said, and nothing of what cannot be a set.
        let set = try #require(try run(["mark-sets", "搬過", "不見"]).identifier)
        try run(["mark-sets", "壞"], ends: 2)
        try look(at: Self.photos)
        try run(["unmark-sets", "搬過"])
        try run(["undo", set], ends: 1)
        try run(["convert", "影片.mp4", "標籤.jpg"], ends: 2)

        // Every mistake that a plan can have with such a photo.
        let values: [String: Any] = [
            "tags": ["地點|京都"], "title": "夜景", "description": "", "source": "", "rating": 5,
        ]
        let wrong: [String: Any] = ["folder": "壞", "date": "2026", "keywords": 1, "rating": 9, "tag": ""]
        for fields in [values, wrong] {
            let items = Self.photos.map { photo in fields.merging(["path": photo]) { $1 } }
            for options in [[], ["--dry-run"]] {
                let text = try run(["apply", try plan(items + [["path": Self.photos[0]]])] + options, ends: 2)
                for photo in Self.photos { #expect(text.contains(photo)) }
            }
        }

        // Runs that move them, one of which leaves a photo, and what undoes them.
        let movable = Self.photos.filter { !$0.hasPrefix("可能/") && !$0.hasPrefix("壞/") }
        let moves = try plan(movable.map { ["path": $0, "folder": "大阪", "keywords": "海邊"] })
        try run(["apply", moves, "--dry-run"])
        try setLocked("標籤.jpg", true)
        let first = try #require(try run(["apply", moves], ends: 1).identifier)
        try setLocked("標籤.jpg", false)
        try look(at: ["標籤.jpg", "大阪/海邊 a.jpg", "大阪/海邊 影片.mp4"])
        try setLocked("大阪/海邊 影片.mp4", true)
        try run(["undo", first], ends: 1)
        try setLocked("大阪/海邊 影片.mp4", false)
        try run(["undo", first])
        try look(at: Self.photos)
        // What the phone wrote gave a photo its restricted tag.
        let text = try run(["undo", Self.givesTheTag], ends: 2)
        #expect(text.contains("記錄檔/a.jpg") && text.contains("--restricted"))

        // The check sees every command, and none of the pictures was made for a private photo.
        let commands = try tool.run(["--help"]).text.matches(of: /\n {2}([a-z][a-z-]*)/).map { String($0.output.1) }
        #expect(asked == Set(commands))
        let previews = tool.home.appendingPathComponent("Library/Caches/photocase/previews")
        #expect(FileManager.default.enumerator(atPath: previews.path)?.filter { "\($0)".hasSuffix(".jpg") }.count == 1)
        // And the words are there to be found.
        let all = try tool.run(["list", "", "--no-places", "--restricted"]).text
        #expect(Self.secrets.filter { !all.contains($0) } == [])
    }

    // MARK: - The library

    static let givesTheTag = "33333333-3333-4333-8333-333333333333"

    private func makeLibrary() throws {
        for folder in ["_photocase/logs/\(Self.phone.id)", "記錄檔", "不見", "可能", "壞", "搬過", "以前"] {
            try FileManager.default.createDirectory(
                at: library.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try write(
            #"{"renaming": true, "filenameRule": "{keywords} {original}", "restrictedTags": ["分級|限制級"]}"#,
            to: "_photocase/settings.json")
        try write(
            #"{"categories": [{"name": "分級", "tags": ["限制級"]}, {"name": "地點", "tags": ["京都"]}]}"#,
            to: "_photocase/tag-list.json")

        try photo("公開.jpg", 1, saysSecrets: false)
        // One has a restricted tag in its record, one in that of the raw beside it.
        try photo("標籤.jpg", 2)
        try photo("同名.jpg", 3)
        try photo("同名.CR2", 4)
        try write("no video", to: "影片.mp4")
        try writeRecords([
            record("標籤.jpg", tag: "分級|限制級|秘密"), record("同名.jpg", tag: "地點|秘密"), record("同名.CR2", tag: "分級|限制級"),
            record("影片.mp4", tag: "分級|限制級"),
        ])
        // One has it only in the log of another device.
        try photo("記錄檔/a.jpg", 5)
        try writeLog(of: "記錄檔/a.jpg")
        // Of one the record will be lost, and of one nobody can read it.
        try photo("不見/a.jpg", 6)
        try writeRecords([record("不見/a.jpg", tag: "分級|限制級")], in: "不見")
        try photo("壞/a.jpg", 7)
        try write(#"{"records": [{"filename": "a.jpg", "title": "秘密"#, to: "壞/_photocase.json")
        // Two files could be the private photo that is missing.
        try photo("可能/a.jpg", 8)
        try FileManager.default.copyItem(
            at: library.appendingPathComponent("可能/a.jpg"), to: library.appendingPathComponent("可能/b.jpg"))
        var missing = record("可能/a.jpg", tag: "分級|限制級")
        missing["filename"] = "原本.jpg"
        try writeRecords([missing], in: "可能")
        // Somebody has moved one in Finder.
        try photo("搬過/a.jpg", 9)
        try writeRecords([record("搬過/a.jpg", tag: "分級|限制級")], in: "以前")
    }

    private func write(_ text: String, to path: String) throws {
        try Data(text.utf8).write(to: library.appendingPathComponent(path))
    }

    /// Writes a JPEG that says when, where, and with what it was taken. Each has a size of its own by its number.
    private func photo(_ path: String, _ number: Int, saysSecrets: Bool = true) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let says: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2001:02:03 04:05:06"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "SECRETCAM"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 12.3456, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 65.4321, kCGImagePropertyGPSLongitudeRef: "E",
            ],
        ]
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, try #require(context.makeImage()), (saysSecrets ? says : [:]) as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        try (data as Data + Data(repeating: 0, count: number)).write(to: library.appendingPathComponent(path))
    }

    private func record(_ path: String, tag: String) -> [String: Any] {
        let file = library.appendingPathComponent(path).path
        let size = (try? FileManager.default.attributesOfItem(atPath: file)[.size] as? Int) ?? 0
        return [
            "filename": PhotoPath(path).filename, "size": size, "tags": [tag], "title": "秘密的標題",
            "description": "秘密的說明", "rating": 3, "source": "https://example.com/秘密",
            "changed": "2026-12-01T08:00:00.000Z",
        ]
    }

    private func writeRecords(_ records: [[String: Any]], in folder: String = "") throws {
        try JSONSerialization.data(withJSONObject: ["records": records])
            .write(to: library.appendingPathComponent(folder).appendingPathComponent("_photocase.json"))
    }

    /// A change of the phone, whose tag file has not come yet.
    private func writeLog(of path: String) throws {
        let record = record(path, tag: "分級|限制級")
        let fields = ["tags", "title", "description", "rating", "source"]
        let line: [String: Any] = [
            "id": Self.givesTheTag, "device": Self.phone.name, "time": "2026-12-01T08:00:00.000Z",
            "records": [
                [
                    "folder": PhotoPath(path).folder, "filename": PhotoPath(path).filename,
                    "size": try #require(record["size"]), "changed": "2026-12-01T08:00:00.000Z",
                    "before": ["tags": [], "title": "", "description": "", "rating": 0, "source": ""],
                    "after": Dictionary(uniqueKeysWithValues: fields.map { ($0, record[$0] ?? "") }),
                ]
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: line, options: .withoutEscapingSlashes)
        // Another program wrote the second line. In a terminal its identifier would erase what `history` says of it.
        let other = #"{"id": "a\u001b[2K", "device": "iPhone", "time": "2026-12-01T09:00:00.000Z", "records": []}"#
        try (data + Data("\n\(other)\n".utf8))
            .write(to: library.appendingPathComponent("_photocase/logs/\(Self.phone.id)/2026-12-01.jsonl"))
    }

    private func setLocked(_ path: String, _ isLocked: Bool) throws {
        try FileManager.default.setAttributes(
            [.immutable: isLocked], ofItemAtPath: library.appendingPathComponent(path).path)
    }
}

extension String {
    /// The first identifier of a change in a text of the tool.
    fileprivate var identifier: String? {
        firstMatch(of: /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/).map { String($0.output.0) }
    }
}

/// The tool, with a home folder of its own.
private struct ToolForTests {
    let home: URL
    let library: URL

    /// Runs a command. All but three work on the library.
    func run(_ arguments: [String]) throws -> (text: String, status: Int32) {
        // It is built beside the bundle of the tests.
        var folder = Bundle(for: Marker.self).bundleURL
        while !isTool(folder.appendingPathComponent("photocase")), folder.path != "/" {
            folder.deleteLastPathComponent()
        }
        let process = Process()
        process.executableURL = folder.appendingPathComponent("photocase")
        let isOfLibrary = !["use", "create", "--help"].contains(arguments[0])
        process.arguments = arguments + (isOfLibrary ? ["--library", library.path] : [])
        process.environment = ["HOME": home.path, "CFFIXED_USER_HOME": home.path, "PATH": "/usr/bin:/bin"]
        let output = home.appendingPathComponent("output-\(UUID().uuidString)")
        try Data().write(to: output)
        process.standardOutput = try FileHandle(forWritingTo: output)
        process.standardError = process.standardOutput
        try process.run()
        process.waitUntilExit()
        return (try String(contentsOf: output, encoding: .utf8), process.terminationStatus)
    }

    private func isTool(_ file: URL) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder) && !isFolder.boolValue
    }
}

private final class Marker {}
