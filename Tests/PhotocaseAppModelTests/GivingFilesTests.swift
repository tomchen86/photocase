import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Synchronization
import Testing

/// Folders by their paths. It counts the rights that were not given back.
private final class CountingPaths: FolderAccess {
    private let counts = Mutex<[String: Int]>([:])

    func rights(to name: String) -> Int { counts.withLock { $0[name, default: 0] } }

    func save(_ folder: URL) throws -> Data { Data(folder.path.utf8) }
    func open(_ saved: Data) throws -> URL {
        let folder = URL(fileURLWithPath: String(decoding: saved, as: UTF8.self))
        counts.withLock { $0[folder.lastPathComponent, default: 0] += 1 }
        return folder
    }
    func close(_ folder: URL) { counts.withLock { $0[folder.lastPathComponent, default: 0] -= 1 } }
    func isOnNetworkShare(_ folder: URL) -> Bool { false }
}

/// How files leave the app, beyond what the spec says: the copies whose addresses are given to apps on a Mac, and the
/// right to the folder.
@MainActor @Suite(.timeLimit(.minutes(5))) struct GivingFilesTests {
    private let known: PhotoPath = "旅行/a.png"
    private let secret: PhotoPath = "秘密/b.png"

    /// Shows restricted photos, which every library here has, or hides them.
    private func show(_ isShown: Bool, in model: AppModel) async {
        if model.state(of: .hideRestricted).isOn == isShown { model.perform(.hideRestricted) }
        await model.finishWork()
    }

    private func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    // MARK: Lending

    @Test func lendsACopyAndNeverTheFileOfTheLibrary() async throws {
        try await withLibrary(.mac) { model, library in
            let file = library.appendingPathComponent(known.path)
            let dragged = model.photosToDrag(from: known)
            #expect(model.canLend(known, of: dragged))
            let copy = try #require(model.lend(known, of: dragged))
            #expect(model.lend(known, of: dragged) == copy)
            #expect(copy.lastPathComponent == "a.png")
            #expect(!copy.path.contains(library.lastPathComponent))

            // The other app can write into it.
            try Data("other".utf8).write(to: copy)
            #expect(try Data(contentsOf: file) == Data(known.path.utf8))

            // The other app still reads it after the drop. After a drag without one, nobody does.
            model.endDrag(dragged, wasDropped: true)
            #expect(isThere(copy))
            let second = model.photosToDrag(from: known)
            let unused = try #require(model.lend(known, of: second))
            #expect(unused != copy)
            model.endDrag(second, wasDropped: false)
            #expect(!isThere(unused))
            #expect(model.lend(known, of: second) == nil)
        }
    }

    @Test func forgetsWhatItLentWhenItStartsAgain() async throws {
        try await withLibraryAndRestart(.mac) { model, _, startAgain in
            let dragged = model.photosToDrag(from: known)
            let copy = try #require(model.lend(known, of: dragged))
            model.endDrag(dragged, wasDropped: true)
            await model.finishWork()

            let next = startAgain()
            next.start()
            await next.finishWork()

            #expect(!isThere(copy))
        }
    }

    @Test func lendsNoPhotoThatIsHidden() async throws {
        try await withLibrary(.mac) { model, _ in
            await show(true, in: model)
            let (early, late) = (model.photosToDrag(from: secret), model.photosToDrag(from: secret))
            let copy = try #require(model.lend(secret, of: early))
            let dropped = model.photosToDrag(from: secret)
            let given = try #require(model.lend(secret, of: dropped))
            model.endDrag(dropped, wasDropped: true)

            await show(false, in: model)

            // Nobody has dropped it yet, so the address leads nowhere any more.
            #expect(!isThere(copy))
            #expect(model.lend(secret, of: early) == nil)
            #expect(model.lend(secret, of: late) == nil)
            #expect(!model.canLend(secret, of: late))
            // What was given before stays with the other app.
            #expect(isThere(given))
        }
    }

    /// Nothing can be waited for here, so there is no refresh either.
    @Test func lendsNoFileThatIsNotTheOneInTheList() async throws {
        try await withLibrary(.mac) { model, library in
            await show(false, in: model)
            let dragged = model.photosToDrag(from: known)
            // A private photo can have been moved there since the last refresh.
            try Data("another photo".utf8).write(to: library.appendingPathComponent(known.path))

            #expect(model.lend(known, of: dragged) == nil)
        }
    }

    @Test func lendsNothingOnAnIPad() async throws {
        try await withLibrary(.iPad) { model, _ in
            let dragged = model.photosToDrag(from: known)
            #expect(!model.canLend(known, of: dragged))
            #expect(model.lend(known, of: dragged) == nil)
        }
    }

    // MARK: Until the system has the files

    /// An iPhone takes the files of a copy one after another, also after another library was opened.
    @Test func keepsTheRightToTheFolderUntilTheSystemHasTheFiles() async throws {
        let access = CountingPaths()
        try await withLibrary(access: access) { model, library in
            let other = library.deletingLastPathComponent().appendingPathComponent("別的", isDirectory: true)
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            #expect(!model.isTakingAlong)
            model.choose(.copy, on: known)
            #expect(model.isTakingAlong)
            await model.finishWork()
            let handover = try #require(model.handover)

            model.choose(other)
            await model.finishWork()
            if model.question != nil { model.answer(agree: true) }
            await model.finishWork()

            #expect(model.libraries.first(where: \.isOpen)?.name == "別的")
            #expect(model.handover == handover)
            #expect(model.isTakingAlong)
            #expect(access.rights(to: "旅遊") == 1)
            model.endHandover()
            #expect(model.handover == nil)
            #expect(!model.isTakingAlong)
            #expect(access.rights(to: "旅遊") == 0)
        }
    }

    /// The library that the photos are of decides what is hidden, also once another one is open.
    @Test func takesBackAPhotoOfALibraryThatIsNotOpenAnyMore() async throws {
        try await withLibrary { model, library in
            await show(true, in: model)
            model.choose(.copy, on: secret)
            await model.finishWork()
            #expect(model.handover?.files.map(\.lastPathComponent) == ["b.png"])
            let other = library.deletingLastPathComponent().appendingPathComponent("別的", isDirectory: true)
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            model.choose(other)
            await model.finishWork()
            if model.question != nil { model.answer(agree: true) }
            await model.finishWork()
            #expect(model.handover != nil)

            model.perform(.hideRestricted)

            #expect(model.handover == nil)
        }
    }

    /// The system asks for the files on threads of its own, which cannot wait for the main one.
    @Test func tellsEveryThreadAtOnceWhetherAFileMayBeGiven() async throws {
        try await withLibrary { model, _ in
            await show(true, in: model)
            model.perform(.select)
            for photo in [known, secret] { model.press(photo) }
            model.perform(.copy)
            await model.finishWork()
            let (stillGiven, first) = (model.stillGiven, try #require(model.handover).request)
            #expect(await Task.detached { stillGiven.has(first) }.value)

            model.perform(.hideRestricted)

            #expect(!stillGiven.has(first))
            #expect(model.handover?.files.map(\.lastPathComponent) == ["a.png"])
            #expect(model.handover.map { stillGiven.has($0.request) } == true)
            model.endHandover()
            #expect(!stillGiven.has(first + 1))
        }
    }
}
