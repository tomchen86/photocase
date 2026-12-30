import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// When the controls of a video are there, and what skipping and the loop do.
@Suite @MainActor struct VideoControlsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// The player of the open video, as the view has it.
    final class TestPlayer: VideoPlayer {
        private(set) var time: Double
        let length: Double

        init(at time: Double, of length: Double = 60) { (self.time, self.length) = (time, length) }

        func seek(to time: Double) { self.time = time }
    }

    /// Opens the first of these videos, once each is one that can be played.
    private func open(
        _ names: String..., on device: Surroundings.Device = .mac, inFullScreen: Bool = false
    ) async throws -> TestApp {
        for name in names { try folder.fixture(name.hasSuffix(".webm") ? "clip.webm" : "phone.mov", to: name) }
        try folder.makeLibrary()
        let app = try TestApp(device)
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        app.model.setFullScreen(inFullScreen)
        try app.view(PhotoPath(names[0]))
        _ = try await app.drawing()
        return app
    }

    private func areThere(_ app: TestApp) -> Bool? { app.model.viewer?.showsControls }

    /// Lets the time of the app pass until the controls are gone.
    /// - Returns: How many seconds that took, or nil where they stay.
    private func secondsUntilGone(_ app: TestApp) async throws -> Double? {
        // What waits has to have begun.
        try await Task.sleep(for: .milliseconds(100))
        let begin = app.clock.now
        let areGone = try await app.wait(seconds: 1, passing: .milliseconds(100)) { areThere(app) == false }
        return areGone ? begin.duration(to: app.clock.now) / .seconds(1) : nil
    }

    /// Whether they went 3 seconds after what was last. A busy Mac needs some of the app's time more.
    private func goInTime(_ app: TestApp) async throws -> Bool {
        let seconds = try await secondsUntilGone(app)
        return seconds.map { (2.9...4).contains($0) } ?? false
    }

    // MARK: - When they are there

    @Test(arguments: ["a.mov", "a.webm"], [false, true])
    func VIEWER_41_1_comesAndGoesWithThePointer(name: String, inFullScreen: Bool) async throws {
        let app = try await open(name, inFullScreen: inFullScreen)
        #expect(areThere(app) == false)

        for isPlaying in [true, false] {
            if !isPlaying {
                app.model.perform(.playPause)
                #expect(try await goInTime(app))
            }
            app.model.movePointer()
            #expect(areThere(app) == true)
            try await Task.sleep(for: .milliseconds(100))
            app.clock.advance(by: .seconds(2))
            app.model.movePointer()
            #expect(try await goInTime(app))
            #expect(app.model.viewer?.isPlaying == isPlaying)
        }
        #expect(app.model.viewer?.isAlone == inFullScreen)
    }

    @Test func VIEWER_41_1_staysWhileAPersonIsThere() async throws {
        let app = try await open("a.mov")
        // The view tells it at first, too.
        app.model.holdControls(false)
        #expect(areThere(app) == false)
        app.model.movePointer()

        app.model.holdControls(true)
        #expect(try await secondsUntilGone(app) == nil)

        app.model.holdControls(false)
        #expect(areThere(app) == true)
        #expect(try await goInTime(app))
    }

    /// The pointer can rest where they are while a key goes on to the next video.
    @Test func VIEWER_41_1_holdsThemForOneVideoOnly() async throws {
        let app = try await open("a.mov", "b.mov")
        app.model.holdControls(true)
        #expect(areThere(app) == true)

        app.model.perform(.next)
        _ = try await app.drawing()

        #expect(app.viewed == "b.mov" && areThere(app) == false)
        app.model.movePointer()
        #expect(try await goInTime(app))
        app.model.holdControls(true)
        #expect(areThere(app) == true)
    }

    /// At its end, or with the loop on, where the system stops it.
    @Test(arguments: ["a.mov", "a.webm"], [false, true])
    func VIEWER_41_1_saysThatAVideoHasStopped(name: String, loops: Bool) async throws {
        let app = try await open(name, "b.mov", inFullScreen: true)
        if !loops {
            app.model.perform(.loop)
            #expect(try await goInTime(app))
        }

        app.model.videoStopped()

        #expect(app.model.viewer?.isPlaying == false)
        #expect(areThere(app) == true)
        app.clock.advance(by: .seconds(60))
        #expect(try await secondsUntilGone(app) == nil)
        app.model.perform(.playPause)
        #expect(app.model.viewer?.isPlaying == true)
        #expect(try await goInTime(app))

        app.model.videoStopped()
        #expect(areThere(app) == true)
        app.model.perform(.next)
        _ = try await app.drawing()
        #expect(app.viewed == "b.mov" && app.model.viewer?.isPlaying == true)
        #expect(areThere(app) == false)
    }

    @Test(arguments: [Command.playPause, .skipBack, .skipForward, .loop])
    func VIEWER_41_1_comesWithAKey(command: Command) async throws {
        let app = try await open("a.mov")
        let player = TestPlayer(at: 20)
        app.model.player = player

        app.model.perform(command)

        #expect(areThere(app) == true)
        #expect(try await goInTime(app))
    }

    @Test func VIEWER_41_1_isNotThereForAPhoto() async throws {
        try folder.image("b.png")
        let app = try await open("a.mov")
        app.model.perform(.next)
        _ = try await app.drawing()
        app.model.movePointer()
        #expect(app.viewed == "b.png" && areThere(app) == false)

        // Another one begins without them.
        app.model.perform(.previous)
        _ = try await app.drawing()
        app.model.movePointer()
        #expect(areThere(app) == true)
        app.model.perform(.back)
        try app.view("a.mov")
        _ = try await app.drawing()
        #expect(areThere(app) == false)
    }

    @Test(arguments: [Surroundings.Device.iPad, .iPhone])
    func VIEWER_41_1_goesWithTheOtherButtonsOnAPhone(device: Surroundings.Device) async throws {
        let app = try await open("a.mov", on: device)
        #expect(areThere(app) == true)
        #expect(try await secondsUntilGone(app) == nil)

        app.model.tap()
        #expect(app.model.viewer?.isAlone == true && areThere(app) == false)
        app.model.perform(.skipForward)
        #expect(areThere(app) == false)
        app.model.tap()
        #expect(areThere(app) == true)
    }

    // MARK: - Some seconds back and on

    struct Skip: Sendable {
        var time: Double
        var plays = true
        var loops = true
        var commands: [Command]
        var then: Double
        var playsThen = true
    }

    @Test(arguments: [
        Skip(time: 20, commands: [.skipForward], then: 25),
        Skip(time: 20, plays: false, commands: [.skipBack], then: 15, playsThen: false),
        Skip(time: 20, commands: Array(repeating: .skipForward, count: 4), then: 40),
        Skip(time: 20, commands: [.skipForward, .skipForward, .skipBack], then: 25),
        Skip(time: 3, commands: [.skipBack], then: 0),
        Skip(time: 3, plays: false, commands: [.skipBack, .skipBack, .skipForward], then: 5, playsThen: false),
        Skip(time: 57, commands: [.skipForward], then: 0),
        Skip(time: 57, loops: false, commands: [.skipForward], then: 60, playsThen: false),
        Skip(time: 57, plays: false, commands: [.skipForward, .skipForward], then: 60, playsThen: false),
        Skip(time: 60, plays: false, loops: false, commands: [.skipBack], then: 55, playsThen: false),
    ])
    func VIEWER_42_1_goesBackAndOn(skip: Skip) async throws {
        let app = try await open("a.mov")
        let player = TestPlayer(at: skip.time)
        app.model.player = player
        if !skip.loops { app.model.perform(.loop) }
        if !skip.plays { app.model.perform(.playPause) }

        for command in skip.commands { app.model.perform(command) }

        #expect(player.time == skip.then)
        #expect(app.model.viewer?.isPlaying == skip.playsThen)
        // At its end it says so for as long as it stands there.
        let hasStopped = skip.plays && !skip.playsThen
        #expect(try await secondsUntilGone(app).map { _ in false } ?? true == hasStopped)
    }

    @Test func VIEWER_42_1_goesOnWhereTheLengthIsNotKnownAndNowhereWithoutAPlayer() async throws {
        let app = try await open("a.mov")
        app.model.perform(.skipForward)
        #expect(app.model.viewer?.isPlaying == true)

        let player = TestPlayer(at: 20, of: 0)
        app.model.player = player
        app.model.perform(.skipForward)
        #expect(player.time == 25 && app.model.viewer?.isPlaying == true)
        app.model.perform(.skipBack)
        #expect(player.time == 20)
    }

    @Test func VIEWER_42_1_goesAsManySecondsAsAPersonChose() async throws {
        let app = try await open("a.mov", "b.webm")
        #expect(AppModel.skipChoices == [5, 10, 15, 30])
        #expect(app.model.skipSeconds == 5)
        #expect(app.model.state(of: .skipBack).title == "倒轉 5 秒")

        app.model.setSkipSeconds(15)
        app.model.perform(.next)
        _ = try await app.drawing()
        #expect(app.viewed == "b.webm")
        await app.restart()
        try app.view("a.mov")
        _ = try await app.drawing()

        #expect(app.model.skipSeconds == 15)
        #expect(app.model.state(of: .skipBack).title == "倒轉 15 秒")
        #expect(app.model.state(of: .skipForward).title == "快轉 15 秒")
        let player = TestPlayer(at: 20)
        app.model.player = player
        app.model.perform(.skipForward)
        #expect(player.time == 35)
        app.model.perform(.skipBack)
        #expect(player.time == 20)
    }

    // MARK: - The loop

    @Test func VIEWER_43_1_loopsUntilItIsTurnedOff() async throws {
        let app = try await open("a.mov", "b.webm")
        let player = TestPlayer(at: 20)
        app.model.player = player
        #expect(app.model.viewer?.loops == true)
        #expect(app.model.state(of: .loop).isOn == true)

        app.model.perform(.loop)

        #expect(app.model.viewer?.loops == false)
        #expect(app.model.state(of: .loop).isOn == false)
        #expect(app.model.viewer?.isPlaying == true && player.time == 20)
        app.model.perform(.next)
        _ = try await app.drawing()
        #expect(app.viewed == "b.webm" && app.model.viewer?.loops == false)

        await app.restart()
        #expect(try app.view("a.mov").loops == false)
        _ = try await app.drawing()
        app.model.perform(.loop)
        #expect(app.model.viewer?.loops == true)
        await app.restart()
        #expect(try app.view("a.mov").loops == true)
    }

    // MARK: - The keys

    /// There ⌥← goes a word back, and ⌥L writes a sign.
    @Test func EDITING_8_1_leavesTheKeysOfAVideoToTheText() async throws {
        let app = try await open("a.mov")
        let player = TestPlayer(at: 20)
        app.model.player = player
        let commands = [Command.skipBack, .skipForward, .loop]
        #expect(commands.allSatisfy { app.model.state(of: $0).isEnabled })
        _ = try app.details()

        app.model.beginTyping(.title)
        #expect(app.model.viewer?.typing == .title)

        for command in commands {
            #expect(!app.model.state(of: command).isEnabled)
            app.model.perform(command)
        }
        #expect(player.time == 20 && app.model.viewer?.loops == true)

        // The buttons are of use there, too.
        app.model.skip(by: 5)
        app.model.setLoops(false)
        #expect(player.time == 25 && app.model.viewer?.loops == false)
        #expect(app.model.viewer?.typing == .title)
    }
}
