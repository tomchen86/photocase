import AVKit
import Combine
import SwiftUI

/// The video that is open, for the app's own controls and for the stage.
@MainActor @Observable class Playback {
    /// In seconds.
    fileprivate(set) var time = 0.0
    fileprivate(set) var length = 0.0

    @ObservationIgnored let view: PlatformView
    /// The size of the picture in pixels, once there is one to see.
    @ObservationIgnored var hasPicture: (CGSize) -> Void = { _ in }
    @ObservationIgnored var hasFailed: () -> Void = {}
    /// The video came to its end, or the system or its controls let it play or stopped it (VIEWER-27.1).
    @ObservationIgnored var hasChanged: (_ isPlaying: Bool) -> Void = { _ in }
    @ObservationIgnored fileprivate(set) var isPlaying = false
    @ObservationIgnored fileprivate(set) var isMuted = true

    fileprivate init(view: PlatformView) {
        self.view = view
        view.isHidden = true
    }

    /// At its end it plays from the start again.
    func play(_ isPlaying: Bool, isMuted: Bool) {}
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

    /// The point of the stage around which the video grows, for a view that zooms by itself.
    @ObservationIgnored var anchor: CGPoint?
    /// Whether the view stays as large as the window and zooms the video in it.
    var zoomsItself: Bool { false }
    /// - Parameters:
    ///   - frame: Where all of the video is, in the page.
    ///   - window: The stage, in the page.
    func place(_ frame: CGRect, window: CGRect) { view.frame = frame }

    fileprivate var isAtEnd: Bool { length > 0 && time >= length - 0.05 }
}

// MARK: - The system's player

/// A video that the system plays. On a Mac with the system's controls: `AVPlayerView` can be zoomed under them. On an
/// iPhone and an iPad those of the system grow with the video, off the screen (VIEWER-21.2).
final class SystemPlayback: Playback {
    @ObservationIgnored private let player: AVPlayer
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
        player = AVPlayer(playerItem: item)
        player.allowsExternalPlayback = false
        player.actionAtItemEnd = .pause
        let view = PlayerView()
        view.player = player
        super.init(view: view)
        item.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self] status in
            MainActor.assumeIsolated { self?.has(status) }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: item)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.changed(false) }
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
                guard let self, !self.isSeeking else { return }
                self.time = time.seconds
            }
        }
    }

    private func has(_ status: AVPlayerItem.Status) {
        guard let item = player.currentItem else { return }
        if status == .failed { hasFailed() }
        guard status == .readyToPlay else { return }
        length = item.duration.isNumeric ? item.duration.seconds : 0
        view.isHidden = false
        if item.presentationSize.width > 0 { hasPicture(item.presentationSize) }
    }

    override func play(_ isPlaying: Bool, isMuted: Bool) {
        (self.isMuted, player.isMuted) = (isMuted, isMuted)
        guard isPlaying != self.isPlaying else { return }
        self.isPlaying = isPlaying
        if isPlaying, isAtEnd { seek(to: 0) }
        if isPlaying { player.play() } else { player.pause() }
    }

    override func seek(to time: Double) {
        self.time = time
        wanted = time
        guard !isSeeking else { return }
        isSeeking = true
        Task {
            while let next = wanted {
                wanted = nil
                await player.seek(
                    to: CMTime(seconds: next, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            isSeeking = false
        }
    }

    #if os(macOS)
        override var zoomsItself: Bool { true }

        override func place(_ frame: CGRect, window: CGRect) {
            let seen = frame.intersection(window)
            guard let view = view as? PlayerView, seen.width > 0, seen.height > 0 else { return }
            if view.frame != seen { view.frame = seen }
            let magnification = max(1, 1 / min(seen.width / frame.width, seen.height / frame.height))
            guard abs(view.magnification - magnification) > 0.001 else { return }
            let middle = CGPoint(x: window.midX, y: window.midY)
            let point = anchor.map { CGPoint(x: $0.x + window.minX, y: $0.y + window.minY) } ?? middle
            // The system's view counts from its lower end.
            view.setMagnification(
                magnification, centeredAt: CGPoint(x: point.x - seen.minX, y: seen.maxY - point.y))
        }
    #endif

    override func stop() {
        observers = []
        if let clock { player.removeTimeObserver(clock) }
        clock = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        super.stop()
    }
}

#if os(macOS)
    /// The system's view of a video, with its controls.
    final class PlayerView: AVPlayerView {
        init() {
            super.init(frame: .zero)
            controlsStyle = .floating
            allowsPictureInPicturePlayback = false
            showsFullScreenToggleButton = false
            showsSharingServiceButton = false
            updatesNowPlayingInfoCenter = false
            allowsVideoFrameAnalysis = false
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        /// Whether one of the system's controls is there, and not only the video.
        func hasControl(at point: NSPoint) -> Bool {
            var view = superview.flatMap { hitTest($0.convert(point, from: nil)) }
            while let one = view, one !== self {
                if one is NSControl { return true }
                view = one.superview
            }
            return false
        }
    }
#else
    private final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var player: AVPlayer? {
            get { (layer as? AVPlayerLayer)?.player }
            set {
                (layer as? AVPlayerLayer)?.player = newValue
                (layer as? AVPlayerLayer)?.videoGravity = .resize
                isUserInteractionEnabled = false
            }
        }
    }
#endif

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
        let wasPlaying = isPlaying
        guard
            let answer = await web.ask(
                "[v.currentTime, v.duration || 0, v.videoWidth, v.videoHeight, +!!v.error, +v.paused, +v.seeking]"),
            !Task.isCancelled
        else { return }
        length = answer[1].isFinite ? answer[1] : 0
        if answer[4] == 1 { return fail() }
        if hasSize {
            if tries > 0, answer[6] == 1 || answer[0] < time - 0.5 {
                tries -= 1
                if answer[6] == 0 { seek(to: time) }
            } else {
                (time, tries) = (answer[0], 0)
            }
            // Unless the page was told something else since it was asked.
            if wasPlaying == isPlaying { changed(answer[5] == 0 && !isAtEnd) }
        } else if answer[2] > 0 {
            hasSize = true
            view.isHidden = false
            hasPicture(CGSize(width: answer[2], height: answer[3]))
            // The engine can begin at the start, whatever the page says.
            if answer[0] < time { seek(to: time) }
            apply()
        }
    }

    private func fail() {
        watching?.cancel()
        hasFailed()
    }

    override func play(_ isPlaying: Bool, isMuted: Bool) {
        guard (isPlaying, isMuted) != (self.isPlaying, self.isMuted) else { return }
        (self.isPlaying, self.isMuted) = (isPlaying, isMuted)
        if hasSize { apply() }
    }

    private func apply() {
        // The engine goes back to the start by itself where the video is at its end.
        if isPlaying, isAtEnd { time = 0 }
        web.tell("v.muted = \(isMuted); \(isPlaying ? "v.play().catch(() => 0)" : "v.pause()")")
    }

    override func seek(to time: Double) {
        self.time = time
        web.tell("v.currentTime = \(time)")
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
