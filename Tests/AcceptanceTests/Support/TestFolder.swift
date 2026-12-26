import Foundation
import Testing

/// An empty folder of its own for one test, removed when the test ends. Paths are written from the folder, with `/`.
final class TestFolder: Sendable {
    let url: URL
    /// What is removed at the end.
    private let whole: URL
    /// The folder that this one is after a move, which has to last as long.
    private let origin: TestFolder?

    /// `parent` is the folder in which it is made: that of the system for temporary files, unless another is named.
    init(in parent: URL = FileManager.default.temporaryDirectory) throws {
        url = parent.appendingPathComponent("photocase-test-\(UUID().uuidString)", isDirectory: true)
        whole = url
        origin = nil
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// A folder with this name, in one with the name `above`.
    init(named name: String, in above: String = "照片庫") throws {
        whole = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-test-\(UUID().uuidString)", isDirectory: true)
        url = whole.appendingPathComponent(above, isDirectory: true).appendingPathComponent(name, isDirectory: true)
        origin = nil
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Moves a folder to another place, with this name.
    init(moving folder: TestFolder, to name: String) throws {
        origin = folder
        whole = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-test-\(UUID().uuidString)", isDirectory: true)
        url = whole.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: whole, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url, to: url)
    }

    /// Gives a folder another name where it is, also one that differs only in capitals.
    init(renaming folder: TestFolder, to name: String) throws {
        origin = folder
        whole = folder.whole
        url = folder.url.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        try #require(rename(folder.url.path, url.path) == 0)
    }

    deinit {
        try? FileManager.default.removeItem(at: whole)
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

    /// Fails the test unless there is a file or a folder that it is about to change, such as one that a run was to bring.
    func require(_ path: String, sourceLocation: SourceLocation) throws {
        let item = url.appendingPathComponent(path).path
        try #require(
            (try? FileManager.default.attributesOfItem(atPath: item)) != nil, "\(path) is not there",
            sourceLocation: sourceLocation)
    }

    /// Every file and every folder inside the folder, at every depth. A folder's path ends with `/`.
    var contents: Set<String> {
        let paths = (try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []
        return Set(
            paths.map { path in
                var isFolder: ObjCBool = false
                FileManager.default.fileExists(atPath: url.appendingPathComponent(path).path, isDirectory: &isFolder)
                return isFolder.boolValue ? path + "/" : path
            }
        )
    }

    /// Whether a file or a folder is hidden, or nil when there is none at that path.
    func isHidden(_ path: String) -> Bool? {
        try? url.appendingPathComponent(path).resourceValues(forKeys: [.isHiddenKey]).isHidden
    }
}

/// Where a library keeps its own files.
let settingsFile = "_photocase/settings.json"
let tagListFile = "_photocase/tag-list.json"
let templatesFolder = "_photocase/templates"
