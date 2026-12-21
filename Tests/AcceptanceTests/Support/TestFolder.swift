import Foundation

/// An empty folder of its own for one test, removed when the test ends. Paths are written from the folder, with `/`.
final class TestFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    /// Writes a file, making the folders above it.
    func write(_ text: String, to path: String) throws {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// A file's text, or nil when there is no such file.
    func text(_ path: String) -> String? {
        try? String(contentsOf: url.appendingPathComponent(path), encoding: .utf8)
    }

    /// The object in a JSON file, or nil when the file is missing or does not hold one JSON object.
    func json(_ path: String) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url.appendingPathComponent(path)) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Every file in the folder and the folders inside it, sorted.
    var files: [String] {
        let paths = (try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []
        return paths.filter { path in
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: url.appendingPathComponent(path).path, isDirectory: &isFolder)
            return !isFolder.boolValue
        }.sorted()
    }
}

/// Where a library keeps its own files.
let settingsFile = "_photocase/settings.json"
let tagListFile = "_photocase/tag-list.json"
let templatesFolder = "_photocase/templates"
