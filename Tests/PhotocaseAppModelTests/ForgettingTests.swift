import Foundation
import PhotocaseCore
import Synchronization
import Testing

@testable import PhotocaseAppModel

/// What the app has the core keep of its libraries, where something goes wrong while it is to go.
@MainActor @Suite final class ForgettingTests {
    /// Folders by their paths, also where a test moved them.
    private final class Paths: FolderAccess {
        let moved = Mutex<[String: URL]>([:])

        func save(_ folder: URL) throws -> Data { Data(folder.path.utf8) }
        func open(_ saved: Data) throws -> URL {
            let path = String(decoding: saved, as: UTF8.self)
            return moved.withLock { $0[path] } ?? URL(fileURLWithPath: path, isDirectory: true)
        }
        func close(_ folder: URL) {}
        func isOnNetworkShare(_ folder: URL) -> Bool { false }
    }

    /// Does not answer about the files whose paths end so, until `letGo`.
    private final class Drive: CloudDrive, @unchecked Sendable {
        private let condition = NSCondition()
        private var held: String?
        private var waiting = 0

        var isHolding: Bool { condition.withLock { waiting > 0 } }

        func hold(_ file: String) { condition.withLock { held = file } }

        func letGo() {
            condition.withLock {
                held = nil
                condition.broadcast()
            }
        }

        func isDownloaded(_ file: URL) -> Bool { true }
        func otherVersions(of file: URL) throws -> [FileVersion] {
            condition.withLock {
                guard let held, file.path.hasSuffix(held) else { return }
                waiting += 1
                // A test that failed does not let go.
                let limit = Date(timeIntervalSinceNow: 60)
                while self.held != nil, condition.wait(until: limit) {}
                waiting -= 1
            }
            return []
        }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-forgetting-\(UUID().uuidString)", isDirectory: true)
    private var own: URL { folder.appendingPathComponent("own", isDirectory: true) }
    private var copies: URL { own.appendingPathComponent("library-files", isDirectory: true) }
    private let paths = Paths()
    private let drive = Drive()

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func start() -> AppModel {
        let model = AppModel(
            Surroundings(
                device: .iPhone, deviceName: "iPhone", ownFolder: own, folderAccess: paths, cloudDrive: drive))
        model.start()
        return model
    }

    private func library(_ name: String) throws -> URL {
        let library = folder.appendingPathComponent(name, isDirectory: true)
        _ = try Library.create(in: library, from: try #require(Template.builtIn.first))
        return library
    }

    /// Of how many libraries something is kept.
    private func count() -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: copies.path))?.count ?? 0
    }

    private func wait(until condition: () -> Bool) async throws {
        // Not `for … where`, which goes on asking once the condition holds.
        var turns = 0
        while !condition(), turns < 6000 {
            try await Task.sleep(for: .milliseconds(10))
            turns += 1
        }
        try #require(condition())
    }

    private func remove(_ name: String, from model: AppModel) throws {
        model.remove(try #require(model.libraries.first { $0.name == name }).id)
        model.answer(agree: true)
    }

    /// The opening can make the folder for the copies just after the removal has deleted it.
    @Test func deletesWhatAnOpeningKeepsThatEndsAfterTheRemoval() async throws {
        let library = try library("旅遊")
        let model = start()
        drive.hold("/旅遊/_photocase/settings.json")
        model.choose(library)
        try await wait { drive.isHolding }
        // An app that is ended now knows what to delete.
        #expect(Kept.read(in: own).paths == [library.path])

        try remove("旅遊", from: model)
        try await wait { count() == 0 }
        _ = try Library.open(library, as: nil, keptIn: own)
        try #require(count() == 1)
        drive.letGo()
        await model.finishWork()

        #expect(count() == 0)
    }

    /// An app that is ended while it deletes still has the library in its list, so a person can remove it again.
    @Test func keepsALibraryInTheListUntilItsCopiesAreGone() async throws {
        let library = try library("旅遊")
        let model = start()
        model.choose(library)
        await model.finishWork()
        let kept = try #require(try FileManager.default.contentsOfDirectory(atPath: copies.path).first)
        for number in 0..<3000 { try Data().write(to: copies.appendingPathComponent("\(kept)/\(number)")) }

        try remove("旅遊", from: model)
        try await wait { Kept.read(in: own).libraries.isEmpty }

        #expect(count() == 0)
        await model.finishWork()
    }

    @Test func keepsWhatAnOpeningKeepsThatEndsAfterAnotherLibraryWasOpened() async throws {
        let (library, other) = (try library("旅遊"), try library("乙"))
        let model = start()
        drive.hold("/旅遊/_photocase/settings.json")
        model.choose(library)
        try await wait { drive.isHolding }

        model.choose(other)
        try await wait { model.main == .photos }
        drive.letGo()
        await model.finishWork()

        #expect(model.libraries.map(\.name) == ["乙", "旅遊"])
        #expect(count() == 2)
    }

    /// The person sees the library go, or at its new place, also where the app cannot delete what it kept.
    @Test(arguments: [true, false]) func goesOnWhereTheDeletionFails(isRemoved: Bool) async throws {
        let library = try library("旅遊")
        let model = start()
        model.choose(library)
        await model.finishWork()
        try #require(count() == 1)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: copies.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: copies.path) }

        if isRemoved {
            try remove("旅遊", from: model)
        } else {
            let moved = folder.appendingPathComponent("遊記", isDirectory: true)
            try FileManager.default.moveItem(at: library, to: moved)
            paths.moved.withLock { $0[library.path] = moved }
            model.comeToFront()
        }
        await model.finishWork()

        try #require(count() == 1)
        for model in [model, start()] {
            await model.finishWork()
            #expect(model.libraries.map(\.name) == (isRemoved ? [] : ["遊記"]))
            #expect(model.main == (isRemoved ? .noLibrary : .photos))
        }
    }
}
