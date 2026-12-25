import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The file of an open photo: how it is shown, and when it is away, damaged, or in the cloud.
@Suite @MainActor struct ViewedFilesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    private func open(_ device: Surroundings.Device = .iPad, inTheCloud: Set<String> = []) async throws -> TestApp {
        try folder.makeLibrary()
        let app = try TestApp(device)
        app.drive.setNotDownloaded(inTheCloud)
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        return app
    }

    private func isDownloading(_ app: TestApp) -> Bool {
        guard let photo = app.model.viewer?.photo, case .downloading = app.model.drawing(of: photo)?.kind else {
            return false
        }
        return true
    }

    // MARK: - How each file is shown

    @Test func VIEWER_10_1_showsEachKindOfFile() async throws {
        try folder.image("a.png")
        try folder.image("b.gif", frames: 3)
        try folder.fixture("animated.webp", to: "c.webp")
        try folder.image("d.png", frames: 3)
        try folder.fixture("phone.mov", to: "e.mov")
        try folder.fixture("clip.webm", to: "f.webm")
        let app = try await open()
        try app.view("a.png")

        var kinds: [String] = []
        for name in ["a.png", "b.gif", "c.webp", "d.png", "e.mov", "f.webm"] {
            #expect(app.viewed == name)
            switch try await app.drawing().kind {
            case .picture(let file): kinds.append("picture \(file.lastPathComponent)")
            case .animation(let file): kinds.append("animation \(file.lastPathComponent)")
            case .video(let file): kinds.append("video \(file.lastPathComponent)")
            case .webVideo(let file): kinds.append("web \(file.lastPathComponent)")
            case .waiting, .downloading, .problem: kinds.append("nothing")
            }
            app.model.perform(.next)
        }

        #expect(
            kinds == [
                "picture a.png", "animation b.gif", "animation c.webp", "animation d.png", "video e.mov", "web f.webm",
            ])
    }

    @Test func VIEWER_10_1_drawsAFileAgainThatWasReplaced() async throws {
        try folder.image("a.png", modified: at("07:00"))
        let app = try await open()
        try app.view("a.png")
        let before = try await app.drawing()
        #expect(before.thumbnail != nil)
        await app.refresh()
        #expect(app.model.drawing(of: "a.png") == before)
        try folder.remove("a.png")
        try folder.image("a.png", .blue, width: 120, modified: at("09:00"))

        await app.refresh()

        #expect(app.viewed == "a.png")
        #expect(try await app.wait { app.model.drawing(of: "a.png")?.version != before.version })
        #expect(app.model.drawing(of: "a.png")?.kind == before.kind)
    }

    // MARK: - Videos

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func VIEWER_11_1_playsAtOnceAndWithoutSoundOnAPhone(device: Surroundings.Device) async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.fixture("phone.mov", to: "b.mov")
        let app = try await open(device)
        let isMac = device == .mac
        try app.view("a.mov")
        _ = try await app.drawing()
        #expect(app.model.viewer?.isPlaying == true)
        #expect(app.model.viewer?.isMuted == !isMac)

        app.model.setMuted(false)
        app.model.perform(.next)
        _ = try await app.drawing()
        #expect(app.viewed == "b.mov")
        #expect(app.model.viewer?.isPlaying == true)
        #expect(app.model.viewer?.isMuted == false)

        app.model.perform(.back)
        #expect(try app.view("a.mov").isMuted == !isMac)
    }

    @Test func VIEWER_11_1_pausesWithAKey() async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.image("c.png")
        let app = try await open(.mac)
        try app.view("a.mov")
        _ = try await app.drawing()

        app.model.perform(.playPause)
        #expect(app.model.viewer?.isPlaying == false)
        app.model.perform(.playPause)
        #expect(app.model.viewer?.isPlaying == true)
        app.model.setPlaying(false)
        app.model.perform(.playPause)
        #expect(app.model.viewer?.isPlaying == true)

        app.model.perform(.next)
        app.model.perform(.playPause)
        #expect(app.viewed == "c.png")
        #expect(app.model.viewer?.isPlaying == false)
    }

    // MARK: - Files that cannot be shown

    @Test func VIEWER_12_1_saysWhyAFileCannotBeShown() async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        try folder.fixture("vp9.mp4", to: "b.mp4")
        try folder.fixture("hev1.mp4", to: "c.mp4")
        try folder.write("nothing", to: "d.jpg")
        try folder.write("nothing", to: "e.mp4")
        try folder.fixture("clip.webm", to: "f.webm")
        let app = try await open()
        try app.view("a.mkv")

        let rows: [(name: String, words: [String])] = [
            ("a.mkv", ["不支援", "MKV"]), ("b.mp4", ["不支援", "VP9"]), ("c.mp4", ["不支援", "HEVC"]),
            ("d.jpg", ["檔案壞了"]), ("e.mp4", ["檔案壞了"]), ("f.webm", ["播不了"]),
        ]
        for row in rows {
            #expect(app.viewed == row.name)
            if row.name == "f.webm" {
                _ = try await app.drawing()
                app.model.couldNotShow("f.webm")
            }
            let problem = try await app.problem()
            #expect(row.words.allSatisfy(problem.text.contains), "\(row.name): \(problem.text)")
            guard case .openElsewhere(let file) = problem.help else {
                Issue.record("\(row.name) is not offered to another app")
                continue
            }
            #expect(file.lastPathComponent == row.name)
            app.model.perform(.next)
        }
    }

    // MARK: - Files in the cloud

    @Test func VIEWER_13_1_downloadsTheOpenPhoto() async throws {
        try folder.fixture("phone.mov", to: "b.mov")
        let app = try await open(inTheCloud: ["b.mov"])
        try app.view("b.mov")
        #expect(try app.details()[.duration] == nil)

        guard case .downloading(let text) = try await app.drawing().kind else {
            Issue.record("the app does not say that it downloads")
            return
        }
        #expect(text.contains("正在下載"))
        let size = try #require(app.details()[.size]?.text)
        #expect(text.contains(size))
        #expect(try await app.wait { app.downloads.underWay == ["b.mov"] })

        app.downloads.arrive()

        #expect(try await app.wait { !isDownloading(app) })
        guard case .video = try await app.drawing().kind else {
            Issue.record("the video is not shown")
            return
        }
        #expect(app.model.viewer?.isPlaying == true)
        #expect(try await app.wait { app.model.viewer?.details?.contains { $0.kind == .duration } ?? false })
        #expect(app.downloads.asked == ["b.mov"])
    }

    @Test func VIEWER_13_1_downloadsNoPhotoThatThePersonLeft() async throws {
        for name in ["a.png", "b.png", "c.png", "d.png"] { try folder.image(name) }
        let app = try await open(inTheCloud: ["a.png", "b.png", "c.png", "d.png"])
        try app.view("a.png")
        #expect(try await app.wait { app.downloads.underWay == ["a.png"] })

        app.model.perform(.next)
        app.model.perform(.next)

        #expect(app.viewed == "c.png")
        #expect(try await app.wait { app.downloads.underWay == ["c.png"] })
        #expect(!app.downloads.asked.contains("d.png"))
        app.model.perform(.back)
        #expect(try await app.wait { app.downloads.underWay == [] })
    }

    @Test func VIEWER_13_1_triesAgainOnceTheNetworkIsBack() async throws {
        try folder.image("a.png")
        let app = try await open(inTheCloud: ["a.png"])
        try app.view("a.png")
        #expect(try await app.wait { app.downloads.underWay == ["a.png"] })

        app.downloads.fail()
        #expect(try await app.wait { !isDownloading(app) })
        let problem = try await app.problem()
        #expect(problem.text.contains("連上網路"))
        #expect(problem.help == .tryAgain)

        app.model.downloadAgain()
        #expect(try await app.wait { app.downloads.underWay == ["a.png"] })
        app.downloads.arrive()
        #expect(try await app.wait { !isDownloading(app) })
        guard case .picture = try await app.drawing().kind else {
            Issue.record("the photo is not shown")
            return
        }
    }

    // MARK: - Files that are gone

    @Test func VIEWER_14_1_saysThatAFileIsNotThere() async throws {
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.image("旅行/c.png")
        let app = try await open()
        try folder.remove("旅行/b.png")
        try app.view("旅行/b.png")

        let problem = try await app.problem()

        #expect(problem.text.contains("找不到這個檔案"))
        #expect(problem.text.contains("旅行/b.png"))
        #expect(problem.help == .refresh)
        await app.refresh()
        #expect(app.viewed == "旅行/c.png")
    }

    // MARK: - A drive that does not answer

    @Test func VIEWER_17_1_neverWaitsForAFile() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        let app = try await open()
        try await app.hold(endOfTheRefresh) { app.model.perform(.refresh) }

        try app.view("a.png")
        app.model.perform(.next)
        #expect(app.viewed == "b.png")
        app.model.perform(.back)
        #expect(app.viewed == nil)

        #expect(app.drive.isHolding)
        #expect(!app.drive.wasAskedOnTheMainThread)
        await app.letGo()
    }
}
