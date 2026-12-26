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
    /// The video came to its end, or the system's controls let it play or stopped it.
    @ObservationIgnored var hasChanged: (_ isPlaying: Bool) -> Void = { _ in }

    fileprivate init(view: PlatformView) {
        self.view = view
        view.isHidden = true
    }

    /// At its end it plays from the start again.
    func play(_ isPlaying: Bool, isMuted: Bool) {}
    func seek(to time: Double) {}
    /// Nothing of it is seen or heard any more.
    func stop() { view.removeFromSuperview() }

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
/// iPhone and an iPad those of the system grow with the video, off the screen (VIEWER-21.1).
final class SystemPlayback: Playback {
    @ObservationIgnored private let player: AVPlayer
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var isPlaying = false
    /// Where a finger wants to be while the player is still on its way to another moment.
    @ObservationIgnored private var wanted: Double?
    @ObservationIgnored private var isSeeking = false

    init(_ file: URL) {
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
        #if os(macOS)
            player.publisher(for: \.rate).dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.changed(self.player.rate != 0)
                }
            }.store(in: &observers)
        #endif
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

    private func changed(_ isPlaying: Bool) {
        guard isPlaying != self.isPlaying else { return }
        self.isPlaying = isPlaying
        hasChanged(isPlaying)
    }

    override func play(_ isPlaying: Bool, isMuted: Bool) {
        #if os(iOS)
            // Without sound it leaves the music of another app alone. The sound that a person turns on is heard also
            // where the switch at the side of an iPhone is off.
            let kind: AVAudioSession.Category = isMuted ? .ambient : .playback
            let session = AVAudioSession.sharedInstance()
            if session.category != kind { try? session.setCategory(kind) }
        #endif
        player.isMuted = isMuted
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
    @ObservationIgnored private var state: (isPlaying: Bool, isMuted: Bool) = (false, true)
    @ObservationIgnored private var hasSize = false

    init(_ file: URL, from begin: Double) {
        web = WebVideoView(file, from: begin)
        super.init(view: web)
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
        guard
            let answer = await web.ask("[v.currentTime, v.duration || 0, v.videoWidth, v.videoHeight, +!!v.error]"),
            !Task.isCancelled
        else { return }
        (time, length) = (answer[0], answer[1].isFinite ? answer[1] : 0)
        if answer[4] == 1 { return fail() }
        if !hasSize, answer[2] > 0 {
            hasSize = true
            view.isHidden = false
            hasPicture(CGSize(width: answer[2], height: answer[3]))
            apply()
        }
        if state.isPlaying, isAtEnd {
            state.isPlaying = false
            hasChanged(false)
        }
    }

    private func fail() {
        watching?.cancel()
        hasFailed()
    }

    override func play(_ isPlaying: Bool, isMuted: Bool) {
        guard (isPlaying, isMuted) != state else { return }
        state = (isPlaying, isMuted)
        if hasSize { apply() }
    }

    private func apply() {
        // The engine goes back to the start by itself where the video is at its end.
        if state.isPlaying, isAtEnd { time = 0 }
        web.tell("v.muted = \(state.isMuted); \(state.isPlaying ? "v.play().catch(() => 0)" : "v.pause()")")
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
}
