import AVFoundation
import Combine
import PhotocaseAppModel
import SwiftUI

/// The video that is open, for its controls, the stage, and the model, which goes back and on in it.
@MainActor @Observable class Playback: VideoPlayer {
    /// In seconds.
    fileprivate(set) var time = 0.0
    fileprivate(set) var length = 0.0

    @ObservationIgnored let view: PlatformView
    /// The size of the picture in pixels, once there is one to see.
    @ObservationIgnored var hasPicture: (CGSize) -> Void = { _ in }
    @ObservationIgnored var hasFailed: () -> Void = {}
    /// The video came to its end, or the system let it play or stopped it (VIEWER-27.1).
    @ObservationIgnored var hasChanged: (_ isPlaying: Bool) -> Void = { _ in }
    @ObservationIgnored fileprivate(set) var isPlaying = false
    @ObservationIgnored fileprivate(set) var isMuted = true
    /// Whether it begins again at its end, without a stop.
    @ObservationIgnored fileprivate(set) var loops = false

    fileprivate init(view: PlatformView) {
        self.view = view
        view.isHidden = true
    }

    func play(_ isPlaying: Bool, isMuted: Bool, loops: Bool) {}
    func seek(to time: Double) {}
    /// Nothing of it is seen or heard any more.
    func stop() { view.removeFromSuperview() }
    /// Returns once it stands still after `play(false, …)`.
    func isStill() async {}
    var isHeard: Bool { isPlaying && !isMuted }

    fileprivate func changed(_ isPlaying: Bool) {
        guard isPlaying != self.isPlaying else { return }
        self.isPlaying = isPlaying
        hasChanged(isPlaying)
    }

    fileprivate var isAtEnd: Bool { length > 0 && time >= length }
}

// MARK: - The system's player

/// A video that the system plays, without the controls of the system, which would grow with it (VIEWER-21.2).
final class SystemPlayback: Playback {
    @ObservationIgnored private let player: AVQueuePlayer
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    @ObservationIgnored private var clock: Any?
    /// Where a finger wants to be while the player is still on its way to another moment.
    @ObservationIgnored private var wanted: Double?
    @ObservationIgnored private var isSeeking = false

    init(_ file: URL) {
        #if os(iOS)
            // The category that an app begins with stops the music of another app also for a video without sound.
            let session = AVAudioSession.sharedInstance()
            if session.category == .soloAmbient { try? session.setCategory(.ambient) }
        #endif
        // A film can name other files, also on the network. Only this one is read.
        let asset = AVURLAsset(
            url: file,
            options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
        let item = AVPlayerItem(asset: asset)
        player = AVQueuePlayer(playerItem: item)
        player.allowsExternalPlayback = false
        player.actionAtItemEnd = .pause
        super.init(view: VideoSurface(player))
        item.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self] status in
            MainActor.assumeIsolated { self?.has(status) }
        }.store(in: &observers)
        // A picture can be ready before the length is known.
        item.publisher(for: \.duration).receive(on: DispatchQueue.main).sink { [weak self] duration in
            MainActor.assumeIsolated { self?.length = duration.isNumeric ? duration.seconds : 0 }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
            .map { ($0.object as? AVPlayerItem).map(ObjectIdentifier.init) }
            .receive(on: DispatchQueue.main).sink { [weak self] item in
                MainActor.assumeIsolated { self?.hasEnded(item) }
            }.store(in: &observers)
        player.publisher(for: \.currentItem).dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.queueNextRound() }
        }.store(in: &observers)
        // Not at once: where the app itself stops it and plays it on, the player can stop once more for a moment.
        player.publisher(for: \.rate).dropFirst().debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.changed(self.player.rate != 0)
                }
            }.store(in: &observers)
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) {
            [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying, !self.isSeeking, time.isNumeric else { return }
                self.time = time.seconds
            }
        }
    }

    private func has(_ status: AVPlayerItem.Status) {
        guard let item = player.currentItem else { return }
        if status == .failed { hasFailed() }
        guard status == .readyToPlay else { return }
        view.isHidden = false
        if item.presentationSize.width > 0 { hasPicture(item.presentationSize) }
    }

    /// Has the next round of a video that loops ready before this one is over: from its end back to its start the player
    /// takes more than a tenth of a second, which a person sees. Not for one that is paused, which would go on to it.
    private func queueNextRound() {
        let (items, hasNext) = (player.items(), loops && isPlaying)
        if hasNext, items.count == 1 {
            player.insert(AVPlayerItem(asset: items[0].asset), after: items[0])
        } else if !hasNext {
            for item in items.dropFirst() { player.remove(item) }
        }
        player.actionAtItemEnd = player.items().count > 1 ? .advance : .pause
    }

    private func hasEnded(_ item: ObjectIdentifier?) {
        // The next round is under way. Otherwise one that is paused stays where a person brought it.
        guard item == player.currentItem.map(ObjectIdentifier.init), player.actionAtItemEnd == .pause, isPlaying,
            !isSeeking || isAtEnd
        else { return }
        if loops { return seek(to: 0) }
        time = length
        changed(false)
    }

    override func play(_ isPlaying: Bool, isMuted: Bool, loops: Bool) {
        (self.isMuted, player.isMuted) = (isMuted, isMuted)
        let changesPlay = isPlaying != self.isPlaying
        (self.isPlaying, self.loops) = (isPlaying, loops)
        queueNextRound()
        guard changesPlay else { return }
        guard isPlaying else { return player.pause() }
        // At its end it would stop again at once. `seek` lets it play as soon as it is at its start.
        if isAtEnd { seek(to: 0) } else { player.play() }
    }

    override func seek(to time: Double) {
        self.time = time
        wanted = time
        guard !isSeeking else { return }
        isSeeking = true
        Task {
            while let next = wanted, let item = player.currentItem {
                wanted = nil
                // Rounding down at the end can leave it a fraction of a frame short.
                let target =
                    next == length && length > 0 ? item.duration : CMTime(seconds: next, preferredTimescale: 600)
                await player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            isSeeking = false
            // It stood at its end, or came to it just before.
            if isPlaying, !isAtEnd, player.rate == 0, player.currentItem != nil { player.play() }
        }
    }

    override func stop() {
        observers = []
        if let clock { player.removeTimeObserver(clock) }
        clock = nil
        player.pause()
        player.removeAllItems()
        super.stop()
    }
}

/// The fingers and the pointer are for the stage.
private final class VideoSurface: PlatformView {
    init(_ player: AVPlayer) {
        super.init(frame: .zero)
        #if os(macOS)
            wantsLayer = true
            layerContentsRedrawPolicy = .never
        #else
            isUserInteractionEnabled = false
        #endif
        (layer as? AVPlayerLayer)?.player = player
        (layer as? AVPlayerLayer)?.videoGravity = .resize
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    #if os(macOS)
        /// The view's own one. A layer that a view is only given moves and grows with an animation of its own.
        override func makeBackingLayer() -> CALayer { AVPlayerLayer() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    #else
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    #endif
}

// MARK: - The system's web engine

/// A WebM, which only the system's web engine plays: in a page with nothing but the video, whose own controls would grow
/// with it.
final class WebPlayback: Playback {
    @ObservationIgnored private let web: WebVideoView
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var hasSize = false
    /// How often it may still be told where to begin. While the engine loads, it lets that pass now and then, and in some
    /// files it cannot go anywhere.
    @ObservationIgnored private var tries = 20
    /// An answer from before a seek or a change of play no longer says where the video is.
    @ObservationIgnored private var revision = 0

    init(_ file: URL, from begin: Double) {
        web = WebVideoView(file, from: begin)
        super.init(view: web)
        time = begin
        web.hasEnded = { [weak self] in self?.fail() }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                await self?.look()
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    /// Asks the page where the video is. The page itself has no script.
    private func look() async {
        let before = revision
        guard
            let answer = await web.ask(
                "[v.currentTime, Number.isFinite(v.duration) ? v.duration : 0, v.videoWidth, v.videoHeight,"
                    + " +!!v.error, +v.paused, +v.seeking, +v.ended]"
            ),
            !Task.isCancelled, before == revision
        else { return }
        length = answer[1]
        if answer[4] == 1 { return fail() }
        if hasSize {
            if answer[6] == 1 { return }
            if tries > 0, answer[0] < time - 0.5 {
                tries -= 1
                return seek(to: time)
            }
            (time, tries) = (answer[0], 0)
            // The engine can stand at the end, and still say that it plays.
            if loops, isPlaying, isAtEnd { return seek(to: 0) }
            // Near the end it still plays, also where it will begin again.
            let ended = !loops && answer[7] == 1
            if ended, length > 0 { time = length }
            changed(answer[5] == 0 && !ended)
        } else if answer[2] > 0 {
            hasSize = true
            view.isHidden = false
            hasPicture(CGSize(width: answer[2], height: answer[3]))
            // The engine can begin at the start, whatever the page says.
            if isPlaying, isAtEnd { time = 0 }
            if answer[0] != time { seek(to: time) } else { tries = 0 }
            apply(changingPlay: true)
        }
    }

    private func fail() {
        watching?.cancel()
        hasFailed()
    }

    override func play(_ isPlaying: Bool, isMuted: Bool, loops: Bool) {
        guard (isPlaying, isMuted, loops) != (self.isPlaying, self.isMuted, self.loops) else { return }
        let changingPlay = self.isPlaying != isPlaying
        (self.isPlaying, self.isMuted, self.loops) = (isPlaying, isMuted, loops)
        if !hasSize { return }
        if changingPlay, isPlaying, isAtEnd { seek(to: 0) }
        apply(changingPlay: changingPlay)
    }

    private func apply(changingPlay: Bool) {
        revision += 1
        // One that is paused would go from its end to its start too.
        var words = "v.muted = \(isMuted); v.loop = \(loops && isPlaying);"
        if changingPlay { words += isPlaying ? "v.play().catch(() => 0)" : "v.pause()" }
        web.tell(words)
    }

    override func seek(to time: Double) {
        self.time = time
        revision += 1
        if hasSize { web.tell("v.currentTime = \(time)") }
    }

    override func stop() {
        watching?.cancel()
        web.close()
        super.stop()
    }

    /// The page does one thing after another.
    override func isStill() async { _ = await web.ask("[0]") }
}

#if os(iOS)
    // MARK: - The sound of the device

    /// The sound of the device, for which the system stops the music of another app (VIEWER-25.1). Each change takes the
    /// system a moment, for which nothing on the screen waits.
    @MainActor final class DeviceSound {
        private(set) var isTaken = false
        /// Then nothing else begins. Whoever asks for it hears of the end, and asks again.
        private var isChanging = false
        /// The app may be on its way out, where the system would stop it before the music goes on.
        private var time = UIBackgroundTaskIdentifier.invalid

        /// - Parameter done: Called once a video with sound may play.
        func take(_ done: @escaping () -> Void) { change(to: true, after: nil, done) }

        /// - Parameters:
        ///   - playback: The open video, which was paused for it.
        ///   - done: Called once a video without sound may play on.
        func giveBack(after playback: Playback?, _ done: @escaping () -> Void) {
            change(to: false, after: playback, done)
        }

        private func change(to isTaken: Bool, after playback: Playback?, _ done: @escaping () -> Void) {
            guard !isChanging else { return }
            isChanging = true
            time = UIApplication.shared.beginBackgroundTask(withName: "sound") { [weak self] in self?.endTime() }
            Task {
                if !isTaken {
                    await WebVideoView.closing?.value
                    await playback?.isStill()
                }
                await Self.set(isTaken)
                // `done` can begin the next change, which asks for a time of its own.
                let time = time
                (self.isTaken, isChanging) = (isTaken, false)
                done()
                UIApplication.shared.endBackgroundTask(time)
            }
        }

        /// The system ends an app that keeps this past its time, as where the page of a WebM does not answer.
        private func endTime() {
            UIApplication.shared.endBackgroundTask(time)
            time = .invalid
        }

        @concurrent private static func set(_ isTaken: Bool) async {
            let session = AVAudioSession.sharedInstance()
            if isTaken {
                // It is heard also where the switch at the side of an iPhone is off.
                try? session.setCategory(.playback)
                try? session.setActive(true)
            } else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                // Also where that failed, or a video without sound would stop the music again.
                try? session.setCategory(.ambient)
            }
        }
    }
#endif
