import Foundation
import PhotocaseCore
import Synchronization
import Testing

@testable import PhotocaseAppModel

/// Has every file, and does not say so while it is held.
private final class SlowDrive: CloudDrive {
    private let state = Mutex((isHeld: false, isAsked: false))
    /// The end of the names of the files of which it is slow to tell.
    private let ending: String

    init(_ ending: String = "") { self.ending = ending }

    var isAsked: Bool { state.withLock { $0.isAsked } }
    var isHeld: Bool {
        get { state.withLock { $0.isHeld } }
        set { state.withLock { $0 = (newValue, false) } }
    }

    func isDownloaded(_ file: URL) -> Bool {
        guard ending.isEmpty || file.path.hasSuffix(ending) else { return true }
        state.withLock { $0.isAsked = true }
        while isHeld { Thread.sleep(forTimeInterval: 0.005) }
        return true
    }
    func otherVersions(of file: URL) throws -> [FileVersion] { [] }
    func remove(_ versions: [FileVersion], of file: URL) throws {}
}

/// What the views of the open photo and the moving images ask of the model beyond the spec.
@MainActor @Suite(.timeLimit(.minutes(5))) struct ViewingTests {
    /// Hides restricted photos, which every library here has.
    private func hide(_ model: AppModel) async {
        if model.state(of: .hideRestricted).isOn == false { model.perform(.hideRestricted) }
        await model.finishWork()
    }

    private func problem(_ model: AppModel, _ photo: PhotoPath) -> PhotoDrawing.Problem? {
        if case .problem(let problem) = model.drawing(of: photo)?.kind { problem } else { nil }
    }

    /// A refresh that finds nothing but another time gives an equal list.
    @Test func drawsAFileOfWhichOnlyTheTimeHasChanged() async throws {
        try await withLibrary { model, library in
            await hide(model)
            let file = library.appendingPathComponent("旅行/a.png")
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)], ofItemAtPath: file.path)
            model.perform(.refresh)
            await model.finishWork()

            model.view("旅行/a.png")
            await model.finishWork()

            // It is not a picture, and the app says so instead of waiting for a refresh.
            #expect(problem(model, "旅行/a.png")?.text.contains("檔案壞了") == true)
        }
    }

    @Test func readsAgainWhereThePersonAsks() async throws {
        try await withLibrary { model, library in
            await hide(model)
            let file = library.appendingPathComponent("旅行/c.png")
            try Data("c".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
            model.perform(.refresh)
            await model.finishWork()
            model.view("旅行/c.png")
            await model.finishWork()
            let before = problem(model, "旅行/c.png")
            #expect(before?.text.contains("現在讀不到") == true && before?.help == .refresh)

            model.perform(.refresh)

            guard case .downloading(let text) = model.drawing(of: "旅行/c.png")?.kind else {
                Issue.record("the app does not say that it reads the file again")
                return
            }
            #expect(text.contains("正在讀取"))
            await model.finishWork()
            #expect(problem(model, "旅行/c.png") == before)
        }
    }

    /// The drive tells of the open photo only once the person is two photos further on. When they are back, that is old.
    @Test func forgetsWhatALookFindsThatWasGivenUp() async throws {
        let drive = SlowDrive()
        try await withLibrary(more: ["旅行/c.png", "旅行/d.png"], drive: drive) { model, _ in
            await hide(model)
            model.sort(by: .filename)
            drive.isHeld = true
            model.view("旅行/a.png")
            while !drive.isAsked { try await Task.sleep(for: .milliseconds(5)) }
            model.perform(.next)
            model.perform(.next)
            #expect(model.viewer?.photo == "旅行/d.png")
            drive.isHeld = false
            await model.finishWork()

            model.perform(.previous)
            model.perform(.previous)

            #expect(model.viewer?.photo == "旅行/a.png")
            #expect(model.drawing(of: "旅行/a.png")?.kind == .waiting)
            await model.finishWork()
            #expect(problem(model, "旅行/a.png")?.text.contains("檔案壞了") == true)
        }
    }

    @Test func looksAtNoImageWhileTheSwitchIsOff() async throws {
        let drive = SlowDrive()
        try await withLibrary(more: ["1.gif"], drive: drive) { model, _ in
            await hide(model)
            drive.isHeld = false
            model.see(["1.gif"])
            await model.finishWork()
            #expect(!drive.isAsked)
            model.perform(.playsAnimated)
            await model.finishWork()
            #expect(drive.isAsked && model.cell(of: "1.gif")?.moving != nil)
            model.perform(.playsAnimated)
            drive.isHeld = false
            model.see([])
            model.see(["1.gif"])
            await model.finishWork()
            #expect(!drive.isAsked && model.cell(of: "1.gif")?.moving == nil)
        }
    }

    @Test func playsTheNextOneWhereAnImageMayNotPlay() async throws {
        let images = (1...8).map { "動圖/\($0).gif" }
        try await withLibrary(more: images) { model, library in
            await hide(model)
            // It has another size now, and nobody has read it.
            try Data("another image".utf8).write(to: library.appendingPathComponent(images[0]))

            model.perform(.playsAnimated)
            model.see(images.map { PhotoPath($0) })
            await model.finishWork()

            let moving = images.filter { model.cell(of: PhotoPath($0))?.moving != nil }
            #expect(moving == Array(images[1...6]))
        }
    }

    @Test func releasesTheControlsAtAnEdgeWithoutAnArrow() async throws {
        try await withLibrary(.mac) { model, library in
            let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            try FileManager.default.copyItem(
                at: tests.appendingPathComponent("AcceptanceTests/Fixtures/phone.mov"),
                to: library.appendingPathComponent("z.mov"))
            model.perform(.refresh)
            await model.finishWork()
            model.sort(by: .filename)
            model.setFullScreen(true)
            model.view("z.mov")
            await model.finishWork()

            model.pointer(at: .right)
            model.movePointer()
            #expect(model.viewer?.next == nil && model.viewer?.arrow == nil)
            #expect(model.viewer?.showsControls == false)
            model.holdControls(true)
            #expect(model.viewer?.showsControls == true)
            model.holdControls(false)
            #expect(model.viewer?.showsControls == true)
            await model.hidingControls?.value
            #expect(model.viewer?.showsControls == false)
        }
    }

    @Test func forgetsTheEdgeOutOfFullScreen() async throws {
        try await withLibrary(.mac) { model, library in
            let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            try FileManager.default.copyItem(
                at: tests.appendingPathComponent("AcceptanceTests/Fixtures/phone.mov"),
                to: library.appendingPathComponent("z.mov"))
            model.perform(.refresh)
            await model.finishWork()
            model.sort(by: .filename)
            model.setFullScreen(true)
            model.view("z.mov")
            await model.finishWork()
            model.pointer(at: .left)
            #expect(model.viewer?.arrow == .left)

            // The pointer is still at the edge, which is a part of the photo as any other there.
            model.setFullScreen(false)
            model.movePointer()
            #expect(model.viewer?.showsControls == true)
            // Nobody knows where the pointer is until it moves.
            model.setFullScreen(true)
            #expect(model.viewer?.arrow == nil)
        }
    }

    /// The list still tells of the image that was there. Where the grid shows it anew, its file is read anew.
    @Test(arguments: [false, true])
    func playsNoOtherFileWithoutANewLook(isHidingTurnedOn: Bool) async throws {
        try await withLibrary(more: ["旅行/1.gif"]) { model, library in
            await hide(model)
            if isHidingTurnedOn { model.perform(.hideRestricted) }
            model.perform(.playsAnimated)
            model.see(["旅行/1.gif"])
            await model.finishWork()
            #expect(model.cell(of: "旅行/1.gif")?.moving != nil)
            try Data("another image".utf8).write(to: library.appendingPathComponent("旅行/1.gif"))

            if isHidingTurnedOn { model.perform(.hideRestricted) } else { model.show(.folder("旅行")) }

            #expect(model.cell(of: "旅行/1.gif")?.moving == nil)
            if !isHidingTurnedOn {
                model.see(["旅行/1.gif"])
                await model.finishWork()
                #expect(model.cell(of: "旅行/1.gif")?.moving == nil)
            }
            model.perform(.refresh)
            await model.finishWork()
            #expect(model.cell(of: "旅行/1.gif")?.moving != nil)
        }
    }

    @Test func playsAnImageThatWasReplacedOnceTheListTellsOfIt() async throws {
        try await withLibrary(more: ["1.gif"]) { model, library in
            await hide(model)
            model.perform(.playsAnimated)
            model.see(["1.gif"])
            await model.finishWork()
            try Data("another image".utf8).write(to: library.appendingPathComponent("1.gif"))

            model.perform(.refresh)
            await model.finishWork()

            #expect(model.cell(of: "1.gif")?.moving != nil)
        }
    }

    /// A drive can take a tenth of a second for each file, and a library can have thousands of animated images.
    @Test func hidesAPhotoBeforeTheDriveHasToldOfTheAnimatedImages() async throws {
        let drive = SlowDrive(".gif")
        try await withLibrary(more: ["1.gif"], drive: drive) { model, library in
            await hide(model)
            model.perform(.playsAnimated)
            await model.finishWork()
            try Data(#"{"records": [{"filename": "a.png", "tags": ["分級|限制級"]}]}"#.utf8)
                .write(to: library.appendingPathComponent("旅行/_photocase.json"))
            drive.isHeld = true
            defer { drive.isHeld = false }

            model.perform(.refresh)
            while !drive.isAsked { try await Task.sleep(for: .milliseconds(5)) }
            for _ in 0..<400 where model.cell(of: "旅行/a.png") != nil {
                try await Task.sleep(for: .milliseconds(5))
            }

            #expect(model.cell(of: "旅行/a.png") == nil && model.cell(of: "1.gif") != nil)
            drive.isHeld = false
            await model.finishWork()
        }
    }

    @Test func playsNothingBehindAnOpenPhoto() async throws {
        try await withLibrary(more: ["1.gif"]) { model, _ in
            model.perform(.playsAnimated)
            model.see(["1.gif"])
            await model.finishWork()
            #expect(model.cell(of: "1.gif")?.moving != nil)
            model.view("旅行/a.png")
            #expect(model.cell(of: "1.gif")?.moving == nil)
            model.perform(.back)
            await model.finishWork()
            #expect(model.cell(of: "1.gif")?.moving != nil)
        }
    }

    /// It is so under the system's alerts, and while somebody only looks at the other apps.
    @Test func refreshesNothingWhereTheAppWasNotAway() async throws {
        try await withLibrary { model, _ in
            model.leaveFront()
            #expect(model.isCovered)
            model.comeToFront(wasAway: false)
            #expect(!model.isCovered)
            #expect(!model.isRefreshing)
            model.leaveFront()
            model.comeToFront()
            #expect(model.isRefreshing)
            await model.finishWork()
        }
    }

    @Test func saysThatAnotherAppIsInFrontAlsoWhereNothingIsHidden() async throws {
        try await withLibrary(.mac) { model, _ in
            model.leaveFront()
            #expect(model.isAway)
            #expect(!model.isCovered)
            model.comeToFront()
            #expect(!model.isAway)
            await model.finishWork()
        }
    }

    @Test func fetchesAFileThatIsHereAtOnce() async throws {
        try await withLibrary { _, library in
            try await SystemPhotoDownloads().download(library.appendingPathComponent("旅行/a.png"))
            let download = Task {
                try await SystemPhotoDownloads().download(library.appendingPathComponent("旅行/a.png"))
            }
            download.cancel()
            // Either it was faster, or it was given up. It never hangs.
            _ = await download.result
        }
    }
}
