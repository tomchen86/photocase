import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// Folders by their paths.
private struct Paths: FolderAccess {
    func save(_ folder: URL) throws -> Data { Data(folder.path.utf8) }
    func open(_ saved: Data) throws -> URL { URL(fileURLWithPath: String(decoding: saved, as: UTF8.self)) }
    func close(_ folder: URL) {}
    func isOnNetworkShare(_ folder: URL) -> Bool { false }
}

/// What the library of these tests is made from, as a file.
private let templateWithAPrivateTag = """
    {"tagList": {"categories": [
       {"name": "類型", "tags": ["插畫", "漫畫"]}, {"name": "作者"}, {"name": "人物"},
       {"name": "分級", "tags": ["全年齡", "限制級"]}]},
     "rules": {"restrictedTags": ["分級|限制級"]}}
    """

/// Runs `body` with an app that has one library open.
@MainActor func withLibrary(
    _ device: Surroundings.Device = .iPhone, more files: [String] = [], drive: any CloudDrive = SystemCloudDrive(),
    photoDownloads: any PhotoDownloads = SystemPhotoDownloads(), access: (any FolderAccess)? = nil,
    clock: any Clock<Duration> = ContinuousClock(), _ body: (AppModel, URL) async throws -> Void
) async throws {
    try await withLibraryAndRestart(
        device, more: files, drive: drive, photoDownloads: photoDownloads, access: access, clock: clock
    ) { model, library, _ in
        try await body(model, library)
    }
}

/// - Parameters:
///   - files: Files beside the two that every library here has. No system can open any of them. Each holds its path, and has a
///     size of its own, since a photo that looks like the private `秘密/b.png` is hidden too.
///   - body: Also gets the library's folder, and what starts the same app once more.
@MainActor func withLibraryAndRestart(
    _ device: Surroundings.Device = .iPhone, more files: [String] = [], drive: any CloudDrive = SystemCloudDrive(),
    photoDownloads: any PhotoDownloads = SystemPhotoDownloads(), access: (any FolderAccess)? = nil,
    clock: any Clock<Duration> = ContinuousClock(),
    _ body: (AppModel, URL, _ startAgain: @MainActor () -> AppModel) async throws -> Void
) async throws {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-views-\(UUID().uuidString)", isDirectory: true)
    let library = folder.appendingPathComponent("旅遊", isDirectory: true)
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    // It restricts the tag of b.png.
    let template = folder.appendingPathComponent("範本.json")
    try Data(templateWithAPrivateTag.utf8).write(to: template)
    _ = try Library.create(in: library, from: Template(contentsOf: template))
    for (number, path) in (["旅行/a.png", "秘密/b.png"] + files).enumerated() {
        let file = library.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((path + String(repeating: "\n", count: 100 * number)).utf8).write(to: file)
    }
    try Data(#"{"records": [{"filename": "b.png", "tags": ["分級|限制級"]}]}"#.utf8)
        .write(to: library.appendingPathComponent("秘密/_photocase.json"))
    let surroundings = Surroundings(
        device: device, deviceName: "iPhone", ownFolder: folder.appendingPathComponent("own"),
        folderAccess: access ?? Paths(), cloudDrive: drive, photoDownloads: photoDownloads, clock: clock)
    let model = AppModel(surroundings)
    model.fit(width: 1000, isCompact: false)
    model.choose(library)
    await model.finishWork()
    try await body(model, library) { AppModel(surroundings) }
}
