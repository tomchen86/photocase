import Foundation
import PhotocaseCore
import Synchronization
import Testing

@testable import PhotocaseAppModel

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

/// A drive that takes long to tell whether a file is on this device, as iCloud can.
private final class SlowDrive: CloudDrive {
    private let state = Mutex((isSlow: false, questions: 0))

    var questions: Int { state.withLock { $0.questions } }
    func beginToBeSlow() { state.withLock { $0.isSlow = true } }

    func isDownloaded(_ file: URL) -> Bool {
        let isSlow = state.withLock { state in
            if state.isSlow { state.questions += 1 }
            return state.isSlow
        }
        if isSlow { Thread.sleep(forTimeInterval: 0.6) }
        return true
    }
    func otherVersions(of file: URL) throws -> [FileVersion] { [] }
    func remove(_ versions: [FileVersion], of file: URL) throws {}
    func download(_ file: URL) throws {}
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

    /// Many are asked about by their folders, and the answers are those that each of them gets alone.
    @Test(arguments: ["", "Library/CloudStorage/Drive"]) func tellsOfManyFilesWhatItTellsOfEach(place: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent(place)
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("b"), withIntermediateDirectories: true)
        let files = ["a.png", "gone.png", "b/c.png", "none/d.png"].map { folder.appendingPathComponent($0) }
        for file in [files[0], files[2]] { try Data([1]).write(to: file) }
        let drive = SystemCloudDrive()
        #expect(drive.areDownloaded(files) == [true, false, true, false])
        #expect(files.map(drive.isDownloaded) == [true, false, true, false])
    }

    // MARK: Lending

    @Test func lendsACopyAndNeverTheFileOfTheLibrary() async throws {
        try await withLibrary(.mac) { model, library in
            let file = library.appendingPathComponent(known.path)
            let dragged = model.photosToDrag(from: known)
            let copy = try #require(model.lend(dragged)[known])
            #expect(copy.lastPathComponent == "a.png")
            #expect(!copy.path.contains(library.lastPathComponent))

            // The other app can write into it.
            try Data("other".utf8).write(to: copy)
            #expect(try Data(contentsOf: file) == Data(known.path.utf8))

            // The other app still reads it after the drop. After a drag without one, nobody does.
            model.endDrag(dragged, wasDropped: true)
            #expect(isThere(copy))
            let second = model.photosToDrag(from: known)
            let unused = try #require(model.lend(second)[known])
            #expect(unused != copy)
            model.endDrag(second, wasDropped: false)
            #expect(!isThere(unused))
            #expect(model.lend(second).isEmpty)
        }
    }

    /// An app that takes only addresses would not say that it lacks a photo.
    @Test func lendsAllPhotosOfADragOrNone() async throws {
        try await withLibrary(.mac) { model, library in
            await show(true, in: model)
            for photo in [known, secret] { model.press(photo, with: .command) }
            let both = model.photosToDrag(from: known)
            let copies = model.lend(both)
            #expect(Set(copies.keys) == [known, secret])
            model.endDrag(both, wasDropped: false)
            #expect(copies.values.allSatisfy { !isThere($0) })

            // The copy of the first one is made by the time the last one turns out to be gone.
            let again = model.photosToDrag(from: known)
            try FileManager.default.removeItem(
                at: library.appendingPathComponent(try #require(again.photos.last).path))

            #expect(again.photos.count == 2)
            #expect(model.lend(again).isEmpty)
            let lent = library.deletingLastPathComponent().appendingPathComponent("own/dragged")
            let left = try FileManager.default.subpathsOfDirectory(atPath: lent.path)
            #expect(left.filter { $0.hasSuffix(".png") }.isEmpty)
        }
    }

    @Test func forgetsWhatItLentWhenItStartsAgain() async throws {
        try await withLibraryAndRestart(.mac) { model, _, startAgain in
            let dragged = model.photosToDrag(from: known)
            let copy = try #require(model.lend(dragged)[known])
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
            let copy = try #require(model.lend(early)[secret])
            let dropped = model.photosToDrag(from: secret)
            let given = try #require(model.lend(dropped)[secret])
            model.endDrag(dropped, wasDropped: true)

            await show(false, in: model)

            // Nobody has dropped it yet, so the address leads nowhere any more.
            #expect(!isThere(copy))
            #expect(model.lend(early).isEmpty)
            #expect(model.lend(late).isEmpty)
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

            #expect(model.lend(dragged).isEmpty)
        }
    }

    /// The person holds the photos under the pointer meanwhile, and the app does nothing else.
    @Test func lendsNothingWhereTheDriveTakesLongToTell() async throws {
        let drive = SlowDrive()
        try await withLibrary(.mac, more: ["旅行/c.png", "旅行/d.png", "旅行/e.png"], drive: drive) { model, _ in
            await show(false, in: model)
            model.perform(.selectAll)
            let dragged = model.photosToDrag(from: known)
            #expect(dragged.photos.count == 4)
            drive.beginToBeSlow()

            #expect(model.lend(dragged).isEmpty)

            // A refresh can ask beside it.
            #expect(drive.questions < 4)
        }
    }

    /// A drag is kept for as long as its library is open, and an iPhone begins one with each long press.
    @Test func keepsNoListOfPhotosForADrag() async throws {
        try await withLibrary { model, library in
            weak var list = model.shown
            #expect(list != nil)
            let dragged = model.photosToDrag(from: known)
            try Data("new".utf8).write(to: library.appendingPathComponent("旅行/c.png"))
            model.perform(.refresh)
            await model.finishWork()

            #expect(model.shown?.item("旅行/c.png") != nil)
            #expect(list == nil)
            #expect(try await model.fileToDrop(known, of: dragged).lastPathComponent == "a.png")
        }
    }

    @Test func lendsNothingOnAnIPad() async throws {
        try await withLibrary(.iPad) { model, _ in
            let dragged = model.photosToDrag(from: known)
            #expect(model.lend(dragged).isEmpty)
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
