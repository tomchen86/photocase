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
        try folder.fixture("phone.mov", to: "b.mov")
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

        app.model.perform(.playPause)
        app.model.perform(.next)
        _ = try await app.drawing()
        #expect(app.viewed == "b.mov")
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

    @Test func VIEWER_12_1_saysThatAFileIsNotThere() async throws {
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

    // MARK: - Files in the cloud

    @Test func VIEWER_13_2_downloadsTheOpenPhoto() async throws {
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

    /// Another program downloaded it, so nothing arrives after which the app would refresh.
    @Test func VIEWER_13_2_readsAPhotoThatIsThere() async throws {
        try folder.fixture("phone.mov", to: "b.mov")
        let app = try await open(inTheCloud: ["b.mov"])
        app.drive.bring("b.mov")

        try app.view("b.mov")
        _ = try app.details()

        #expect(try await app.wait { app.model.viewer?.details?.contains { $0.kind == .duration } ?? false })
        #expect(app.downloads.asked == [])
    }

    /// Each refresh leaves it as it is.
    @Test func VIEWER_13_2_refreshesOnceForAPhotoThatCannotBeRead() async throws {
        try folder.image("a.png")
        let file = folder.url.appendingPathComponent("a.png").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file) }
        let app = try await open()
        func refreshes() -> Int { app.drive.count(of: endOfTheRefresh) }
        let before = refreshes()
        await app.refresh()
        let once = refreshes() - before

        try app.view("a.png")

        #expect(try await app.wait { refreshes() >= before + 2 * once })
        for _ in 0..<25 {
            app.clock.advance(by: .milliseconds(200))
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(refreshes() == before + 2 * once)
    }

    /// The list says of both that the system does not support them, also before anybody has read them.
    @Test func VIEWER_13_2_downloadsAWebMAndNoMKV() async throws {
        try folder.fixture("clip.webm", to: "a.webm")
        try folder.fixture("clip.mkv", to: "b.mkv")
        let app = try await open(inTheCloud: ["a.webm", "b.mkv"])
        try app.view("a.webm")
        #expect(try await app.wait { app.downloads.underWay == ["a.webm"] })
        app.downloads.arrive()
        #expect(try await app.wait { !isDownloading(app) })
        guard case .webVideo = try await app.drawing().kind else {
            Issue.record("the WebM is not shown")
            return
        }

        app.model.perform(.next)

        #expect(try await app.problem().text.contains("不支援 MKV"))
        #expect(app.downloads.asked == ["a.webm"])
    }

    @Test func VIEWER_13_2_downloadsNoPhotoThatThePersonLeft() async throws {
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

    @Test func VIEWER_13_2_triesAgainOnceTheNetworkIsBack() async throws {
        try folder.image("a.png")
        let app = try await open()
        app.drive.setNotDownloaded(["a.png"])
        try app.view("a.png")
        #expect(try await app.wait { app.downloads.underWay == ["a.png"] })

        #expect(app.model.drawing(of: "a.png")?.thumbnail != nil)
        app.downloads.fail()
        #expect(try await app.wait { !isDownloading(app) })
        let problem = try await app.problem()
        #expect(app.model.drawing(of: "a.png")?.thumbnail != nil)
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
}
