import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// When the app has the sound of the device, for which the music of another app stops.
@Suite @MainActor struct VideoSoundTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    /// Restricted photos are hidden, so that the app looks at each video once more before it plays it.
    private func open(
        _ device: Surroundings.Device = .iPhone, inTheCloud: Set<String> = [], tags: [TagPath] = [],
        photos: [PhotoPath: [TagPath]] = [:], hides: Bool = true
    ) async throws -> TestApp {
        try folder.makeLibrary(tags: [restricted] + tags, restricted: [restricted], photos: photos)
        let app = try TestApp(device)
        app.drive.setNotDownloaded(inTheCloud)
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.model.finishWork()
        if hides { await app.perform(.hideRestricted) }
        return app
    }

    private func isShown(_ kind: PhotoDrawing.Kind?) -> Bool {
        switch kind {
        case .video, .webVideo, .picture: true
        default: false
        }
    }

    /// Waits until the open photo is there, and gives whether the app has the sound then.
    private func hasSound(
        _ app: TestApp, at photo: String, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> Bool {
        #expect(app.viewed == photo, sourceLocation: sourceLocation)
        let isThere = try await app.wait { isShown(app.model.viewer.flatMap { app.model.drawing(of: $0.photo) }?.kind) }
        #expect(isThere, "\(photo) is not shown", sourceLocation: sourceLocation)
        await app.model.finishWork()
        return app.model.hasSound
    }

    @Test(arguments: [(.iPhone, true), (.iPad, true), (.mac, false)] as [(Surroundings.Device, Bool)])
    func VIEWER_25_1_hasTheSoundFromOneVideoToTheNext(device: Surroundings.Device, takes: Bool) async throws {
        for name in ["a.mov", "b.mov", "d.mov"] { try folder.fixture("phone.mov", to: name) }
        try folder.image("c.png")
        let app = try await open(device)
        try app.view("a.mov")
        // A Mac plays it with sound.
        #expect(try await hasSound(app, at: "a.mov") == false)

        app.model.setMuted(false)
        #expect(app.model.hasSound == takes)
        let log = ScreenLog(app.model)
        // So does the view where the video is at its end.
        app.model.setPlaying(false)
        #expect(app.model.hasSound == takes)
        app.model.setPlaying(true)
        app.model.perform(.next)
        #expect(try await hasSound(app, at: "b.mov") == takes)
        #expect(log.screens.count > 2 && log.screens.allSatisfy { $0.hasSound == takes })

        app.model.perform(.next)
        #expect(try await hasSound(app, at: "c.png") == false)
        app.model.perform(.next)
        // Nobody has looked at its file yet.
        #expect(!app.model.hasSound)
        #expect(try await hasSound(app, at: "d.mov") == takes)
        app.model.perform(.back)
        #expect(app.model.viewer == nil && !app.model.hasSound)
    }

    @Test func VIEWER_25_1_givesTheSoundBackOnceItIsOff() async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        let app = try await open()
        try app.view("a.mov")
        _ = try await hasSound(app, at: "a.mov")
        app.model.setMuted(false)
        #expect(app.model.hasSound)
        app.model.setMuted(true)
        #expect(!app.model.hasSound)

        // Nothing is heard of a video that does not play yet.
        app.model.setPlaying(false)
        app.model.setMuted(false)
        #expect(!app.model.hasSound)
        app.model.setPlaying(true)
        #expect(app.model.hasSound)

        app.model.perform(.back)
        #expect(!app.model.hasSound)
        try app.view("a.mov")
        #expect(try await hasSound(app, at: "a.mov") == false)
        #expect(app.model.viewer?.isPlaying == true)
    }

    @Test(arguments: [("phone.mov", "a.mov"), ("clip.webm", "a.webm")])
    func VIEWER_25_1_givesTheSoundBackWhileAnotherAppIsInFront(fixture: String, name: String) async throws {
        try folder.fixture(fixture, to: name)
        let app = try await open()
        try app.view(PhotoPath(name))
        _ = try await hasSound(app, at: name)
        app.model.setMuted(false)
        #expect(app.model.hasSound)

        app.model.leaveFront()
        #expect(!app.model.hasSound)
        await app.comeToFront()
        #expect(try await hasSound(app, at: name))
        // Only an alert of the system or the Control Center, after which nothing is refreshed.
        app.model.leaveFront()
        #expect(!app.model.hasSound)
        app.model.comeToFront(wasAway: false)
        #expect(try await hasSound(app, at: name))

        app.model.setPlaying(false)
        app.model.leaveFront()
        await app.comeToFront()
        #expect(try await hasSound(app, at: name) == false)
        app.model.setPlaying(true)
        #expect(app.model.hasSound)
    }

    @Test func VIEWER_25_1_givesTheSoundBackWhileAVideoIsOnItsWay() async throws {
        for name in ["a.mov", "b.mov"] { try folder.fixture("phone.mov", to: name) }
        let app = try await open(inTheCloud: ["b.mov"], hides: false)
        try app.view("a.mov")
        _ = try await hasSound(app, at: "a.mov")
        app.model.setMuted(false)
        #expect(app.model.hasSound)

        app.model.perform(.next)
        #expect(try await app.wait { app.downloads.underWay == ["b.mov"] })
        #expect(try await app.wait { !app.model.hasSound })
        app.downloads.arrive()

        #expect(try await hasSound(app, at: "b.mov"))
    }

    @Test func VIEWER_25_1_givesTheSoundBackWhereAVideoCannotBePlayed() async throws {
        for name in ["a.mov", "c.mov"] { try folder.fixture("phone.mov", to: name) }
        try folder.fixture("vp9.mp4", to: "b.mp4")
        let app = try await open()
        try app.view("a.mov")
        _ = try await hasSound(app, at: "a.mov")
        app.model.setMuted(false)
        #expect(app.model.hasSound)

        app.model.perform(.next)
        #expect(try await app.problem().text.contains("VP9"))
        #expect(!app.model.hasSound)
        app.model.perform(.next)
        #expect(try await hasSound(app, at: "c.mov"))
        // The system finds that out only when it plays it.
        app.model.couldNotShow("c.mov")
        #expect(try await app.problem().text.contains("播不了"))
        #expect(!app.model.hasSound)
    }

    /// What a person presses while a video plays with its sound on, and that closes it.
    enum Closing: CaseIterable {
        case tag, folder, otherLibrary
    }

    @Test(arguments: Closing.allCases)
    func VIEWER_25_1_givesTheSoundBackHoweverThePhotoIsClosed(by closing: Closing) async throws {
        let other = try TestFolder(named: "其他")
        try other.makeLibrary()
        try folder.fixture("phone.mov", to: "旅行/a.mov")
        let app = try await open(tags: ["地點|京都"], photos: ["旅行/a.mov": ["地點|京都"]])
        try await app.add(other)
        try await app.open("旅遊")
        try app.view("旅行/a.mov")
        _ = try await hasSound(app, at: "旅行/a.mov")
        app.model.setMuted(false)
        #expect(app.model.hasSound)

        switch closing {
        case .tag: app.model.follow(.tag("地點|京都"))
        case .folder: app.model.follow(.folder("旅行"))
        case .otherLibrary: try await app.open("其他")
        }

        #expect(app.viewed == nil)
        #expect(!app.model.hasSound)
    }

    @Test(arguments: [(true, nil), (false, "b.png"), (true, "b.webm"), (false, "b.webm")] as [(Bool, String?)])
    func VIEWER_25_1_goesOnFromAVideoThatGoes(isHidden: Bool, next: String?) async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        if next == "b.png" { try folder.image("b.png") }
        if next == "b.webm" { try folder.fixture("clip.webm", to: "b.webm") }
        let app = try await open(photos: isHidden ? ["a.mov": [restricted]] : [:], hides: false)
        try app.view("a.mov")
        _ = try await hasSound(app, at: "a.mov")
        app.model.setMuted(false)
        #expect(app.model.hasSound)

        if isHidden {
            await app.perform(.hideRestricted)
        } else {
            try folder.remove("a.mov")
            await app.refresh()
        }

        #expect(app.viewed == next)
        guard let next else {
            #expect(!app.model.hasSound)
            return
        }
        #expect(try await hasSound(app, at: next) == (next == "b.webm"))
    }
}
