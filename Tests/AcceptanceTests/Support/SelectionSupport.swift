import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Synchronization
import Testing

extension TestApp {
    /// The app with photos of these names, such as `a b c`, by filename and at the third size.
    static func withPhotos(
        _ names: String, in folder: TestFolder, on device: Surroundings.Device = .mac,
        tags: [String: [TagPath]] = [:], restricted: [TagPath] = []
    ) async throws -> TestApp {
        let names = names.split(separator: " ").map { "\($0).png" }
        for name in names { try folder.image(name) }
        let photos = Dictionary(uniqueKeysWithValues: tags.map { (PhotoPath($0.key + ".png"), $0.value) })
        try folder.makeLibrary(tags: restricted, restricted: restricted, photos: photos)
        let app = try TestApp(device)
        try await app.addSorted(folder)
        #expect(app.photos == names)
        return app
    }

    /// Opens a library with its photos by filename.
    func addSorted(_ folder: TestFolder) async throws {
        try await add(folder)
        model.sort(by: .filename)
        await model.finishWork()
    }

    // MARK: Selecting

    /// Selects these photos and no others, one after another: with ⌘ on a Mac, and elsewhere with taps after `選取`.
    func select(_ names: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        if device != .mac, !model.isSelecting { model.perform(.select) }
        model.perform(.selectNone)
        for photo in paths(names) { model.press(photo, with: device == .mac ? .command : []) }
        try #require(
            marked == names.split(separator: " ").sorted().joined(separator: " "), "they are not selected",
            sourceLocation: sourceLocation)
    }

    /// The selected photos in the order of the grid, such as `a c`. Every one has to be in the grid.
    var marked: String {
        let inGrid = photos.filter { model.selection.contains(PhotoPath($0)) }
        #expect(inGrid.count == model.selection.count, "photos are selected that the grid does not have")
        // The keys go on from one of them.
        #expect(model.selected.map(model.selection.contains) ?? model.selection.isEmpty)
        return inGrid.map(Self.name).joined(separator: " ")
    }

    func frame(_ names: String, with keys: SelectionKeys = []) {
        model.frame(touches: paths(names), with: keys)
    }

    /// Moves the finger that selects over these photos.
    func slide(_ names: String) {
        for photo in paths(names) { model.slide(to: photo) }
    }

    private func paths(_ names: String) -> [PhotoPath] { names.split(separator: " ").map { PhotoPath("\($0).png") } }

    /// `b` for `旅行/b.png`.
    private static func name(_ path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    // MARK: Taking along

    /// The files that are handed to the system, such as `a c`, once the app has looked at them. Nil where there are none.
    func handedOver() async -> String? {
        await model.finishWork()
        return model.handover.map { names(of: $0.files) }
    }

    /// Lets each file arrive that the app downloads, one after another or together, until it hands files over.
    func handedOverWithDownloads() async throws -> String? {
        _ = try await wait {
            if model.handover == nil { downloads.arrive() }
            return model.handover != nil
        }
        return model.handover.map { names(of: $0.files) }
    }

    /// Lets the drive fetch none of the files that the app downloads, until it says so.
    func failEveryDownload() async throws {
        #expect(
            try await wait {
                downloads.fail()
                return model.notice != nil
            })
    }

    private func names(of files: [URL]) -> String { files.map { Self.name($0.path) }.joined(separator: " ") }

    /// Drops photos that are being dragged on another app, and gives those whose file it gets, such as `a c`.
    func drop(_ dragged: DraggedPhotos) async -> String {
        var files: [URL] = []
        for photo in dragged.photos {
            if let file = try? await model.fileToDrop(photo, of: dragged) { files.append(file) }
        }
        return names(of: files)
    }
}

/// Copies that another app takes, none of which ends until `letGo`.
final class HeldCopies: Sendable {
    private let made = Mutex<[String]>([])
    private let end = DispatchSemaphore(value: 0)

    var names: [String] { made.withLock { $0 } }

    func make(of file: URL) {
        made.withLock { $0.append(file.lastPathComponent) }
        // A test that failed does not let go.
        _ = end.wait(timeout: .now() + 60)
        end.signal()
    }

    func letGo() { end.signal() }
}
