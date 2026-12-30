import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// One photo on the stage: the open one, or one beside it. It cuts its picture off where it grows out of a square cell.
@MainActor final class Page {
    let photo: PhotoPath
    let view = PageView()
    private(set) var playback: Playback?
    /// In pixels, as the file or the photo list says.
    private(set) var size: CGSize?
    /// Where it was drawn from the middle of its place when the next photo was gone to: it may have been zoomed.
    var left: CGRect?
    /// It knows more than before, so that its place is another one, or its picture.
    var hasChanged: () -> Void = {}

    private let model: AppModel
    private let picture = PictureView()
    private var drawing: PhotoDrawing?
    private var isOpen = false
    private var thumbnail: CGImage?
    private var hasPicture = false
    private var fetching: Task<Void, Never>?
    private var playing: Task<Void, Never>?
    /// Where the open video goes on after the app was away.
    private var begin = 0.0

    init(_ photo: PhotoPath, _ model: AppModel) {
        (self.photo, self.model) = (photo, model)
        view.addSubview(picture)
    }

    /// The shape in which it is drawn, also before anybody knows its size.
    var shape: CGSize? { size ?? thumbnail.map { CGSize(width: $0.width, height: $0.height) } }

    // MARK: What is drawn

    /// - Parameter longerSide: Of the window, in pixels.
    func show(_ new: PhotoDrawing, isOpen: Bool, longerSide: CGFloat) {
        let old = drawing
        let wasOpen = self.isOpen
        (drawing, self.isOpen) = (new, isOpen)
        view.show(name: isOpen ? new.name : nil)
        size = size ?? new.pixels
        if old == nil || new.thumbnail != old?.thumbnail { fetch(new.thumbnail) }
        // The one beside the open video is its thumbnail.
        guard new.kind != old?.kind || new.version != old?.version || isOpen != wasOpen && new.isVideo else {
            if isOpen != wasOpen, case .animation(let file) = new.kind { play(file, longerSide) }
            return
        }
        // The app can be in front again before anything was drawn without it.
        if isOpen, wasOpen { keepPlace() }
        clear()
        switch new.kind {
        case .picture(let file):
            picture.open(file, longerSide: longerSide) { [weak self] in self?.has($0) }
        case .animation(let file): play(file, longerSide)
        case .video, .webVideo, .waiting, .downloading, .problem: break
        }
    }

    /// Makes the player of the open video a moment after the last movement: the system's first one holds everything up for
    /// a fifth of a second, and a finger on the row goes over many videos.
    /// - Parameter hasStarted: Called once it is there.
    func startPlayback(_ hasStarted: @escaping () -> Void) {
        guard isOpen, playback == nil, playing == nil, let make = player else { return }
        playing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            start(make())
            begin = 0
            hasStarted()
        }
    }

    /// The app is not in front. The web engine would leave its controls on the lock screen.
    func leaveScreen() {
        guard case .webVideo = drawing?.kind, playback != nil || playing != nil else { return }
        keepPlace()
        clear()
    }

    private func keepPlace() {
        if let playback = playback as? WebPlayback { begin = playback.time }
    }

    /// Makes the player for the video, if it is one that can be played.
    private var player: (() -> Playback)? {
        switch drawing?.kind {
        case .video(let file): { SystemPlayback(file) }
        case .webVideo(let file): { [begin] in WebPlayback(file, from: begin) }
        default: nil
        }
    }

    /// Plays an animated image. Beside the open photo it stands still: at its first frame, or where it was gone from.
    private func play(_ file: URL, _ longerSide: CGFloat) {
        playing?.cancel()
        guard isOpen || !hasPicture else { return }
        playing = Task { [weak self, isOpen] in
            let hasShown = await MovingImage.play(file, longerSide: Int(longerSide), isStill: !isOpen) { image in
                if !Task.isCancelled { self?.show(image) }
            }
            if !Task.isCancelled, !hasShown { self?.has(nil) }
        }
    }

    /// The next frame of an animated image.
    private func show(_ frame: CGImage) {
        picture.show(frame)
        if !hasPicture { has(size ?? CGSize(width: frame.width, height: frame.height)) }
    }

    private func start(_ playback: Playback) {
        self.playback = playback
        playback.hasPicture = { [weak self] in self?.has($0) }
        playback.hasFailed = { [weak self] in self?.has(nil) }
        playback.hasChanged = { [weak self] isPlaying in
            guard let self, model.viewer?.photo == photo, isOpen else { return }
            if isPlaying { model.setPlaying(true) } else { model.videoStopped() }
        }
        view.addSubview(playback.view)
    }

    /// The file is drawn, in this size, or the system cannot show it.
    private func has(_ size: CGSize?) {
        guard let size else { return model.couldNotShow(photo) }
        (self.size, hasPicture) = (size, true)
        hasChanged()
    }

    private func fetch(_ file: URL?) {
        fetching?.cancel()
        thumbnail = file.flatMap(Thumbnails.shared.known)
        if !hasPicture { picture.show(thumbnail) }
        guard let file, thumbnail == nil else { return }
        fetching = Task { [weak self] in
            let image = await Thumbnails.shared.image(file)
            guard !Task.isCancelled, let self else { return }
            thumbnail = image
            if !hasPicture { picture.show(image) }
            hasChanged()
        }
    }

    /// Goes back to the thumbnail.
    private func clear() {
        playing?.cancel()
        if model.player === playback { model.player = nil }
        playback?.stop()
        (playing, playback) = (nil, nil)
        picture.clear()
        picture.show(thumbnail)
        hasPicture = false
    }

    /// Nothing of it stays.
    func close() {
        clear()
        fetching?.cancel()
        view.removeFromSuperview()
    }

    // MARK: Where it is

    /// - Parameters:
    ///   - frame: On the stage. Where it has another shape than the picture, that is cut off.
    ///   - window: All of the stage.
    func place(_ frame: CGRect, radius: CGFloat, window: CGRect) {
        guard let shape else { return }
        view.isHidden = !frame.intersects(window)
        view.frame = frame
        view.round(radius)
        let whole = CGRect(origin: .zero, size: frame.size).filled(by: shape)
        picture.frame = whole
        playback?.view.frame = whole
        picture.showTiles(seen(in: window))
    }

    /// It rests, and can be drawn in all of its detail.
    func sharpen(pixels: CGFloat, window: CGRect) {
        if hasPicture { picture.sharpen(seen(in: window), pixels: pixels) }
    }

    private func seen(in window: CGRect) -> CGRect {
        window.offsetBy(dx: -view.frame.minX - picture.frame.minX, dy: -view.frame.minY - picture.frame.minY)
            .intersection(CGRect(origin: .zero, size: picture.frame.size))
    }
}

extension PhotoDrawing {
    fileprivate var isVideo: Bool {
        switch kind {
        case .video, .webVideo: true
        default: false
        }
    }
}

/// What a page draws in. For assistive technology it is the photo.
final class PageView: PlatformView {
    init() {
        super.init(frame: .zero)
        #if os(macOS)
            wantsLayer = true
            layer?.masksToBounds = true
            setAccessibilityRole(.image)
        #else
            clipsToBounds = true
            accessibilityTraits = .image
        #endif
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    #if os(macOS)
        override var isFlipped: Bool { true }
        func round(_ radius: CGFloat) { layer?.cornerRadius = radius }
        /// - Parameter name: Nil for a photo beside the open one.
        func show(name: String?) {
            setAccessibilityElement(name != nil)
            setAccessibilityLabel(name)
        }
    #else
        func round(_ radius: CGFloat) { layer.cornerRadius = radius }
        /// - Parameter name: Nil for a photo beside the open one.
        func show(name: String?) { (isAccessibilityElement, accessibilityLabel) = (name != nil, name) }
    #endif
}
