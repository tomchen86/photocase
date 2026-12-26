import Foundation
import Observation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// For a task that a test holds up. The threads that all tasks share are as few as the processor's cores: on a machine
/// with three, three held runs leave none to the app that they wait for.
private final class OwnThreads: TaskExecutor {
    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        DispatchQueue.global().async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

/// A photo is open while the command-line tool, on the same Mac or another one, organizes the library. Each file here
/// holds the path at which it was at first, so that a test knows what the app reads in a place, and the private one has
/// another size than the one whose name it gets.
@MainActor @Suite(.timeLimit(.minutes(5))) struct OpenPhotoInARunTests {
    private static let restricted = ["分級|限制級"]
    private static let files = ["旅行/c.webm", "旅行/d.webm", "旅行/e.heic", "旅行/e.mov", "不公開/c.webm"]

    /// - Parameter body: Runs with `不公開/c.webm` restricted.
    private func withVideos(hiding: Bool = true, _ body: (AppModel, URL) async throws -> Void) async throws {
        try await withLibrary(.iPad, more: Self.files) { model, folder in
            var library = try tool(in: folder)
            try library.change(["不公開/c.webm"]) { $1.tags = [TagPath(names: ["分級", "限制級"])] }
            model.sort(by: .filename)
            if hiding != model.state(of: .hideRestricted).isOn { model.perform(.hideRestricted) }
            model.perform(.refresh)
            await model.finishWork()
            try await body(model, folder)
        }
    }

    private nonisolated func tool(in folder: URL) throws -> Library {
        let own = folder.deletingLastPathComponent().appendingPathComponent("tool")
        return try Library.open(folder, as: Device.ofInstall(keptIn: own, name: "Mac"))
    }

    /// - Parameter pause: Is called before each change that the run makes.
    private func run(_ item: [String: Any], in folder: URL, pause: () async -> Void = {}) async throws {
        let plan = try JSONSerialization.data(withJSONObject: ["items": [item]])
        let (steps, continuation) = AsyncStream.makeStream(of: DispatchSemaphore.self)
        let run = Task.detached(executorPreference: OwnThreads()) {
            defer { continuation.finish() }
            var library = try tool(in: folder)
            return try await library.organize(by: plan, restricted: .everything) { _ in
                let goOn = DispatchSemaphore(value: 0)
                continuation.yield(goOn)
                goOn.wait()
            }
        }
        for await goOn in steps {
            await pause()
            goOn.signal()
        }
        let report = try await run.value
        #expect(report.run != nil && report.left.isEmpty)
    }

    private func photosInTheGrid(_ model: AppModel) -> [PhotoPath] {
        model.grid.sections.flatMap(\.items).map(\.photo)
    }

    /// The app refreshes before each change of the run, and goes on and back between them.
    @Test func leavesAPhotoThatARunMakesPrivate() async throws {
        try await withVideos { model, folder in
            model.view("旅行/c.webm")
            await model.finishWork()
            let player = Player(model)
            #expect(player.read == ["旅行/c.webm"])

            var steps = 0
            try await run(["path": "旅行/c.webm", "folder": "夜", "tags": Self.restricted], in: folder) {
                model.perform(.next)
                model.perform(.previous)
                await model.finishWork()
                model.perform(.refresh)
                await model.finishWork()
                // The first change is the line in the log, which has the new tag.
                if steps == 1 { player.read = [] }
                if steps > 0 {
                    #expect(model.viewedPhotos.allSatisfy { !$0.path.hasSuffix("c.webm") })
                    #expect(photosInTheGrid(model).allSatisfy { !$0.path.hasSuffix("c.webm") })
                }
                steps += 1
            }
            model.perform(.refresh)
            await model.finishWork()

            #expect(steps > 3)
            #expect(model.viewedPhotos.allSatisfy { !$0.path.hasSuffix("c.webm") })
            #expect(!player.read.contains("旅行/c.webm"))
        }
    }

    /// It goes as with every other program that moves it (VIEWER-4.1).
    @Test func goesOnWhereARunHasMovedTheOpenPhoto() async throws {
        try await withVideos { model, folder in
            model.view("旅行/c.webm")
            try await run(["path": "旅行/c.webm", "folder": "整理好"], in: folder)
            model.perform(.refresh)
            await model.finishWork()

            #expect(model.viewer?.photo == "旅行/d.webm")
            #expect(model.notice?.text.contains("已經不在原來的地方") == true)
        }
    }

    enum Way: CaseIterable { case goesOnAndBack, goesBack, comesBackToTheApp }

    /// One run moves the open video away, and another one brings a private video into its place, before a refresh.
    @Test(arguments: Way.allCases)
    func playsNoPrivateVideoInThePlaceOfTheOpenOne(_ way: Way) async throws {
        try await withVideos { model, folder in
            model.view("旅行/c.webm")
            await model.finishWork()
            let player = Player(model)
            #expect(player.read == ["旅行/c.webm"])
            switch way {
            case .goesOnAndBack: break
            case .goesBack: model.perform(.next)
            case .comesBackToTheApp: model.leaveFront()
            }
            await model.finishWork()

            try await run(["path": "旅行/c.webm", "folder": "整理好"], in: folder)
            try await run(["path": "不公開/c.webm", "folder": "旅行"], in: folder)
            #expect(held(by: folder.appendingPathComponent("旅行/c.webm")) == "不公開/c.webm")
            switch way {
            case .goesOnAndBack:
                model.perform(.next)
                model.perform(.previous)
            case .goesBack: model.perform(.previous)
            case .comesBackToTheApp: model.comeToFront()
            }
            await model.finishWork()

            #expect(!player.read.contains("不公開/c.webm"))
            #expect(model.viewer?.photo == "旅行/d.webm")
            #expect(model.notice?.text.contains("隱藏私密照片") == true)
            #expect(!photosInTheGrid(model).contains("旅行/c.webm"))
        }
    }

    /// A run that moves a Live Photo and makes it private was cut off between its two files.
    @Test(arguments: ["e.heic", "e.mov"], [true, false])
    func showsNeitherFileOfAnItemThatARunHasLeftApart(left: String, hiding: Bool) async throws {
        try await withVideos(hiding: hiding) { model, folder in
            model.view("旅行/e.heic")
            await model.finishWork()
            #expect(model.viewer?.photo == "旅行/e.heic" && model.viewer?.next == nil)
            try await run(["path": "旅行/e.heic", "folder": "夜", "tags": Self.restricted], in: folder)
            try FileManager.default.moveItem(
                at: folder.appendingPathComponent("夜/" + left), to: folder.appendingPathComponent("旅行/" + left))

            model.perform(.refresh)
            await model.finishWork()
            if !hiding {
                // Of two files at two places, that in the old one counts as the photo that was open.
                #expect(model.viewer?.photo == (left == "e.heic" ? "旅行/e.heic" : "旅行/d.webm"))
                #expect(photosInTheGrid(model).filter { $0.path.contains("/e.") }.count == 2)
                model.perform(.hideRestricted)
            }

            #expect(model.viewer?.photo == "旅行/d.webm")
            #expect(model.viewedPhotos.allSatisfy { !$0.path.contains("/e.") })
            #expect(photosInTheGrid(model).allSatisfy { !$0.path.contains("/e.") })
            await model.finishWork()
            #expect(model.viewer?.photo == "旅行/d.webm")
        }
    }
}

/// The path that a file of `withLibrary` had at first, or nothing where it is gone.
private func held(by file: URL) -> String {
    ((try? String(contentsOf: file, encoding: .utf8)) ?? "").trimmingCharacters(in: .newlines)
}

/// Reads the open video when the views do: as soon as the model says that it may be drawn, and once more after the app was
/// away. What a video beside the open one holds, nobody reads.
@MainActor private final class Player {
    /// What the files held then.
    var read: [String] = []
    private let model: AppModel
    private var last: PhotoDrawing?

    init(_ model: AppModel) {
        self.model = model
        look()
    }

    private func look() {
        withObservationTracking {
            let drawing = (model.isAway ? nil : model.viewer).flatMap { model.drawing(of: $0.photo) }
            if drawing != last, case .webVideo(let file) = drawing?.kind {
                read.append(held(by: file))
            }
            last = drawing
        } onChange: { [weak self] in
            // It is called before the value changes.
            Task { @MainActor in self?.look() }
        }
    }
}
