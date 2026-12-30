import Foundation
import PhotocaseCore

// How the open photo changes (`docs/specs/viewer/spec.md`). `AppModel.viewer` is made from a `Viewing`, and what may be
// drawn of a file is decided in `kind(of:_:)` and `mayDraw` alone.

/// The photo that is open, with what a person did there and what was found of its file.
struct Viewing {
    private(set) var photo: PhotoPath
    var hasDetails = false
    var hidesButtons = false
    var isMuted: Bool
    /// Esc then closes the photo, and full screen stays (VIEWER-2.2).
    var isOpenedInFullScreen: Bool

    // These begin anew with each photo.
    var isPaused = false
    /// Whether the video stands still without a person's having paused it.
    var hasStopped = false
    var download = Download.notBegun
    var refresh = RefreshForIt.notBegun
    /// What is in the field for a tag.
    var tagText = ""

    /// What was found in the places of the open photo and of those beside it.
    var places: [PhotoPath: FileInPlace] = [:]
    /// The files that the system could not show, as they were then.
    var failures: [PhotoPath: FileInPlace] = [:]

    enum Download { case notBegun, underWay, arrived, failed }

    /// The one refresh that the app begins by itself for each open photo (VIEWER-5.1, VIEWER-13.2).
    enum RefreshForIt {
        case notBegun, underWay
        /// Nobody has looked at the file since.
        case ended
        case done
    }

    init(_ photo: PhotoPath, isMuted: Bool, isInFullScreen: Bool) {
        (self.photo, self.isMuted, isOpenedInFullScreen) = (photo, isMuted, isInFullScreen)
    }

    mutating func go(to photo: PhotoPath) {
        self.photo = photo
        (isPaused, hasStopped, download, refresh, tagText) = (false, false, .notBegun, .notBegun, "")
    }

    /// What was found of a photo that is not beside the open one any more is not kept.
    mutating func keepPlaces(of photos: [PhotoPath?]) {
        places = places.filter { photos.contains($0.key) }
    }

    mutating func noteFailure(at photo: PhotoPath) {
        failures[photo] = places[photo]
    }

    func hasFailed(at photo: PhotoPath) -> Bool {
        failures[photo] != nil && failures[photo] == places[photo]
    }
}

/// The scales of VIEWER-6.1 for a photo in a window.
struct Scales {
    var fitting: Double
    /// That of a double tap.
    var filling: Double
    /// One pixel of the photo on one of the screen.
    var actual: Double

    init(picture: CGSize, window: CGSize, screenScale: Double) {
        let (across, down) = (window.width / picture.width, window.height / picture.height)
        fitting = min(across, down, 1)
        filling = min(max(across, down, 2 * fitting), AppModel.largestScale)
        actual = 1 / screenScale
    }

    /// The nearest one that a photo can keep.
    func limited(_ scale: Double) -> Double {
        // So that ⌘− after ⌘+ ends at the one that fits, and not a rounding above it.
        scale < fitting * 1.001 ? fitting : min(scale, AppModel.largestScale)
    }
}

/// Why the open photo is another one than a person opened (VIEWER-4.1), or what a person made private just now
/// (EDITING-17.1).
enum GonePhoto {
    case hidden, away
    /// By a tag that the person gave it (EDITING-7.3).
    case madePrivate
    /// How many photos `設為私密` made private, whether they are gone from the screen, and whether the library had no private
    /// photo before.
    case setPrivate(Int, isHidden: Bool, isFirstTime: Bool)

    /// Whether something is wrong, and not only as the person wants it.
    var isOfProblem: Bool { if case .away = self { true } else { false } }

    var text: String {
        switch self {
        case .setPrivate(1, _, _): PhotocaseAppModel.text("這張照片已設為私密，所以不再顯示。關掉「隱藏私密照片」就看得到。")
        case .setPrivate(let count, _, _):
            PhotocaseAppModel.text("這 \(count) 張照片已設為私密，所以不再顯示。關掉「隱藏私密照片」就看得到。")
        case .madePrivate: PhotocaseAppModel.text("這張照片現在有私密標籤，所以不再顯示。關掉「隱藏私密照片」就看得到。")
        case .hidden: PhotocaseAppModel.text("「隱藏私密照片」是打開的，所以不再顯示剛才那張照片。")
        case .away: PhotocaseAppModel.text("剛才那張照片已經不在原來的地方，可能是搬走、改了名，或是刪除了。")
        }
    }
}

// MARK: - Opening and closing

extension AppModel {
    /// A key that does what a command does too.
    public enum Key: Sendable, CaseIterable {
        case space, escape
        /// ⌘↑
        case up
        /// ⇥, which goes from the photo into the details, to the first text that can be changed.
        case tab
    }

    /// Opens a photo of the grid, or goes to the set of a stack (BROWSE-69.1).
    public func view(_ photo: PhotoPath) {
        guard viewer == nil, place(of: photo) != nil else { return }
        if let stack = gridOrder.stack(with: photo) { return enter(stack.place) }
        viewedPhotos = photos.last?.items.map(\.photo) ?? []
        begin(Viewing(photo, isMuted: surroundings.device != .mac, isInFullScreen: isFullScreen))
    }

    /// - Returns: Whether the app did something with it.
    @discardableResult public func press(_ key: Key) -> Bool {
        guard surroundings.device != .iPhone else { return false }
        if typing != nil {
            guard key == .escape else { return false }
            endTyping()
            return true
        }
        if let viewer {
            if key == .tab {
                guard viewer.details != nil, viewer.canChange else { return false }
                beginTyping(.title)
                return true
            }
            if key == .escape, viewer.isFullScreen, !viewer.isOpenedInFullScreen {
                setFullScreen(false)
            } else {
                closePhoto()
            }
            return true
        }
        guard key == .space, !areSeveralSelected, let selected else { return false }
        view(selected)
        return true
    }

    /// Shows a photo that was pressed in the row of small pictures, or the one at which a swipe ended: a refresh can have
    /// ended during it, so that `next` is another one by then.
    public func jump(to photo: PhotoPath) {
        guard var viewing, photo != viewing.photo, viewedPhotos.contains(photo) else { return }
        viewing.go(to: photo)
        begin(viewing)
    }

    /// Closes the photo and shows a tag or the folder that was pressed in its details.
    public func follow(_ place: Place) {
        if viewer != nil { enter(place) }
    }

    /// Shows the photo of `viewing` from its beginning.
    private func begin(_ viewing: Viewing) {
        leaveOpenPhoto()
        (self.viewing, zoom, gone, showsAddedItem) = (viewing, nil, nil, false)
        if shown?.item(viewing.photo)?.kind == .video { doubtOpenFile() }
        keepInGrid(viewing.photo)
        showViewer()
        closePanel()
        playInGrid()
        look()
        showTexts()
    }

    /// Saves what was typed for the photo that was open until now, and ends what only that one needs.
    private func leaveOpenPhoto() {
        hidingControls?.cancel()
        (hasPointer, areControlsHeld, player) = (false, false, nil)
        leaveField()
        if case .beginRecord = wish?.kind { begin(nil as Wish?) }
        looking?.cancel()
        downloading?.cancel()
        guard let viewing else { return }
        if viewing.photo == taking?.openPhoto { giveUpTaking() }
        if viewing.download == .underWay { file(of: viewing.photo).map(downloads.stop) }
    }

    func file(of photo: PhotoPath) -> URL? {
        open?.folder?.appendingPathComponent(photo.path, isDirectory: false)
    }

    /// The person goes back to the grid, with the photo on the screen.
    func closePhoto() {
        lost = []
        showGrid()
    }

    private func showGrid() {
        if let photo = viewing?.photo {
            inView = nil
            keepInGrid(photo)
        }
        forgetPhoto()
        playInGrid()
        showTexts()
    }

    func forgetPhoto() {
        leaveOpenPhoto()
        pointerEdge = nil
        (viewing, viewer, viewedPhotos, zoom, gone) = (nil, nil, [], nil, nil)
        showArePrivate()
        showSound()
    }

    /// Has a photo on the screen of the grid, or the nearest one that the place has (VIEWER-2.2). A selection of several,
    /// or that of the selecting, stays as it is (SELECTION-5.1).
    func keepInGrid(_ photo: PhotoPath) {
        // A stack that has just come is selected as a whole.
        chosen.follow(gridOrder)
        let nearest =
            gridOrder.places[photo] != nil
            ? photo : viewedPhotos.nearest(to: photo) { gridOrder.places[$0] != nil }
        if surroundings.device == .mac || selected != nil, !isSelecting, !areSeveralSelected {
            chosen.select(only: nearest)
            showSelection()
        }
        if inView?.photo != nearest.flatMap(gridOrder.cell) { inView = nil }
        if inView == nil, let nearest { bringInView(nearest) }
    }

    /// Brings the open photo up to date with the photos that are shown now.
    func showOpenPhoto() {
        guard let photo = viewing?.photo else { return }
        guard let shown else { return forgetPhoto() }
        let next = viewedPhotos.nearest(to: photo) { shown.item($0) != nil }
        let left = viewedPhotos.filter { shown.item($0) != nil }
        if left != viewedPhotos { viewedPhotos = left }
        if next == photo {
            keepInGrid(photo)
            showViewer()
            return look()
        }
        let photos = open?.photos
        if let next { jump(to: next) } else { showGrid() }
        gone =
            if photos?.whileShowing.item(photo) == nil { .away } else {
                photos?.madePrivate.contains(photo) == true ? .madePrivate : .hidden
            }
    }

    func showViewer() {
        guard let viewing, let place = viewedPhotos.firstIndex(of: viewing.photo) else { return }
        var new = Viewer(photo: viewing.photo)
        new.canChange = shown?.item(viewing.photo) != nil && open?.canChange(viewing.photo) == true
        new.typing = typing?.field
        new.tagEntry = tagEntry(for: viewing.tagText)
        if place > 0 { new.previous = viewedPhotos[place - 1] }
        if place + 1 < viewedPhotos.count { new.next = viewedPhotos[place + 1] }
        if surroundings.device != .mac { new.day = shown?.item(viewing.photo).map(day) }
        if viewing.hasDetails, !isFullScreen, let item = shown?.item(viewing.photo) {
            new.details = details(of: item)
            (new.restrictedLook, new.restrictedFile) = (restrictedLook(of: item), restrictedFile(of: item))
        }
        new.isAlone = isFullScreen || viewing.hidesButtons
        (new.isFullScreen, new.isOpenedInFullScreen) = (isFullScreen, viewing.isOpenedInFullScreen)
        if isFullScreen, let pointerEdge {
            let beside = pointerEdge == .left ? new.previous : new.next
            if beside != nil { new.arrow = pointerEdge }
        }
        new.showsRow = showsRow
        let canPlay = isVideoOpen
        new.isPlaying = !viewing.isPaused && canPlay
        new.isMuted = viewing.isMuted
        new.loops = loops
        let isAsked = surroundings.device == .mac ? hasPointer || areControlsHeld || viewing.hasStopped : !new.isAlone
        new.showsControls = canPlay && isAsked
        if new != viewer { viewer = new }
        showArePrivate()
        showSound()
    }

    /// Takes the sound of the device for a video that is heard, or gives it back (VIEWER-25.1).
    func showSound() {
        var has = false
        if let viewing, !viewing.isMuted, !isAway, surroundings.device != .mac {
            switch drawing(of: viewing.photo)?.kind {
            // The app keeps it in a pause.
            case .video, .webVideo: has = hasSound || !viewing.isPaused
            // Nobody has looked at the file of the next video yet.
            case .waiting: has = hasSound && shown?.item(viewing.photo)?.kind == .video
            default: break
            }
        }
        if has != hasSound { hasSound = has }
    }

    // MARK: What a person does there

    func toggleDetails() {
        leaveField()
        viewing?.hasDetails.toggle()
        showViewer()
    }

    /// The person goes to the field for a tag (VIEWER-36.1).
    func goToTags() {
        if viewer?.details == nil { toggleDetails() }
        beginTyping(.tag)
    }

    func toggleRow() {
        showsRow.toggle()
        showViewer()
    }

    /// A tap on the open photo on an iPhone or an iPad. It only leaves a field in which the person is.
    public func tap() {
        if typing != nil { return endTyping() }
        guard let viewing, viewing.hidesButtons || zoom?.isZoomed != true else { return }
        self.viewing?.hidesButtons.toggle()
        showViewer()
    }

    public func setFullScreen(_ isFullScreen: Bool) {
        self.isFullScreen = isFullScreen
        if !isFullScreen {
            pointerEdge = nil
            viewing?.isOpenedInFullScreen = false
        }
        if isFullScreen { leaveField() }
        showViewer()
    }

    /// Whether a video is open that can be played.
    var isVideoOpen: Bool {
        switch viewing.flatMap({ drawing(of: $0.photo) })?.kind {
        case .video, .webVideo: true
        default: false
        }
    }

    public func setPlaying(_ isPlaying: Bool) {
        guard isVideoOpen else { return }
        viewing?.isPaused = !isPlaying
        if isPlaying { viewing?.hasStopped = false }
        showViewer()
    }

    public func togglePlayback() {
        setPlaying(viewer?.isPlaying == false)
        showControls()
    }

    public func setMuted(_ isMuted: Bool) {
        viewing?.isMuted = isMuted
        showViewer()
    }

    // MARK: The controls of a video

    /// The seconds from which a person chooses (VIEWER-42.1).
    nonisolated public static let skipChoices = [5, 10, 15, 30]

    public func skip(by seconds: Int) {
        guard let player, isVideoOpen else { return }
        showControls()
        let end = player.length > 0 ? player.length : .infinity
        let time = min(max(player.time + Double(seconds), 0), end)
        let hasEnded = time == end && viewer?.isPlaying == true
        player.seek(to: hasEnded && loops ? 0 : time)
        if hasEnded, !loops { videoStopped() }
    }

    /// The video came to its end, where it does not begin again, or the system stopped it.
    public func videoStopped() {
        guard isVideoOpen else { return }
        viewing?.hasStopped = true
        setPlaying(false)
    }

    /// The pointer moved over the open photo, on a Mac.
    public func movePointer() {
        if pointerEdge == nil { showControls() }
    }

    /// The pointer is within 100 points of this edge of the open photo, or of neither, on a Mac.
    public func pointer(at edge: ScreenEdge?) {
        guard isFullScreen, viewing != nil, edge != pointerEdge else { return }
        pointerEdge = edge
        showViewer()
    }

    func showControls() {
        guard surroundings.device == .mac, !areControlsHeld, let viewing,
            shown?.item(viewing.photo)?.kind == .video
        else { return }
        hidingControls?.cancel()
        hidingControls = Task { [weak self, clock = surroundings.clock] in
            try? await clock.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            hasPointer = false
            showViewer()
        }
        if !hasPointer {
            hasPointer = true
            showViewer()
        }
    }

    /// Whether the controls have to stay: the pointer is on them, a menu of theirs is open, a button of theirs has the
    /// keys, or VoiceOver is on.
    public func holdControls(_ areHeld: Bool) {
        guard surroundings.device == .mac, viewing != nil, areHeld != areControlsHeld else { return }
        areControlsHeld = areHeld
        if !areHeld { return showControls() }
        hidingControls?.cancel()
        hasPointer = false
        showViewer()
    }

    // MARK: Zooming

    /// The largest scale of a photo. The fingers can draw it larger until they are lifted.
    nonisolated public static let largestScale = 2.0

    /// The view has drawn a photo or a video, or its window has another size.
    /// - Parameters:
    ///   - picture: In pixels, as the photo is shown.
    ///   - window: In points.
    ///   - screenScale: How many pixels the screen has for a point.
    public func fit(_ photo: PhotoPath, picture: CGSize, window: CGSize, screenScale: Double) {
        let shortest = min(picture.width, picture.height, window.width, window.height)
        guard photo == viewer?.photo, shortest > 0 else { return }
        let new = Scales(picture: picture, window: window, screenScale: screenScale)
        let scale = zoom.map { $0.isZoomed ? max($0.scale, new.fitting) : new.fitting } ?? new.fitting
        scales = new
        setZoom(scale)
    }

    /// Two fingers have given the open photo this scale.
    public func zoom(to scale: Double) {
        if zoom != nil { setZoom(scale) }
    }

    /// The fingers were lifted.
    public func endZoom() {
        if let zoom, let scales { setZoom(scales.limited(zoom.scale)) }
    }

    /// A double tap on an iPhone or an iPad.
    public func doubleTap() {
        if let scales { toggleZoom(scales.filling) }
    }

    func showActualSize() {
        if let scales { toggleZoom(scales.actual) }
    }

    func zoom(by factor: Double) {
        zoom(to: (zoom?.scale ?? 1) * factor)
        endZoom()
    }

    private func toggleZoom(_ scale: Double) {
        guard let zoom else { return }
        self.zoom(to: zoom.isZoomed ? zoom.fitting : scale)
        endZoom()
    }

    private func setZoom(_ scale: Double) {
        guard let scales else { return }
        let new = Zoom(scale: scale, fitting: scales.fitting)
        if new != zoom { zoom = new }
    }
}

// MARK: - The files

extension AppModel {
    /// The view asks for the open photo and for those beside it. Nil for a photo that is not shown.
    public func drawing(of photo: PhotoPath) -> PhotoDrawing? {
        guard let item = shown?.item(photo), let folder = open?.folder else { return nil }
        let place = viewing?.places[photo]
        var drawing = PhotoDrawing(
            kind: kind(of: item, place, folder.appendingPathComponent(photo.path, isDirectory: false)),
            thumbnail: cellFiles.thumbnails[photo], version: place.hashValue, name: item.name)
        if let width = item.width, let height = item.height { drawing.pixels = CGSize(width: width, height: height) }
        return drawing
    }

    private func kind(of item: PhotoItem, _ place: FileInPlace?, _ file: URL) -> PhotoDrawing.Kind {
        guard let viewing, let place else { return .waiting }
        func problem(_ text: String, _ help: PhotoDrawing.Problem.Help) -> PhotoDrawing.Kind {
            .problem(PhotoDrawing.Problem(text: text, help: help))
        }
        let isOpen = item.photo == viewing.photo
        if place == .nothing { return problem(text("找不到這個檔案：\(item.photo.path)"), .refresh) }
        if item.hasUnsupportedFormat {
            return problem(text("這個裝置不支援 \(item.format.uppercased()) 這種格式。"), .openElsewhere(file))
        }
        if place == .notDownloaded {
            guard isOpen else { return .waiting }
            if viewing.download == .failed { return problem(text("沒能下載這個檔案。請連上網路後再試一次。"), .tryAgain) }
            return .downloading(text("正在下載…（\(sizeText(of: item))）"))
        }
        guard mayDraw(item, place) else {
            guard isOpen else { return .waiting }
            return viewing.refresh == .done
                ? problem(text("現在讀不到這個檔案，不知道它有沒有私密標籤，所以先不顯示。"), .refresh)
                : .downloading(text("正在讀取…"))
        }
        if case .unsupportedCodec(let codec) = item.playback {
            return problem(text("這個裝置不支援影片的編碼 \(Self.name(ofCodec: codec))。"), .openElsewhere(file))
        }
        let damaged = problem(text("檔案壞了，打不開。"), .openElsewhere(file))
        if item.contents == .damaged || item.playback == .damaged { return damaged }
        if viewing.hasFailed(at: item.photo) {
            if item.kind == .video { return problem(text("這部影片播不了。"), .openElsewhere(file)) }
            // Nobody could read it so far, as for want of the right to.
            if item.contents == .pending { return problem(text("現在讀不到這個檔案。"), .refresh) }
            return damaged
        }
        return switch item.kind {
        case .photo, .raw: .picture(file)
        case .animated: .animation(file)
        case .video: item.isWebM ? .webVideo(file) : .video(file)
        }
    }

    /// The name of a codec that a file calls by these four characters.
    private static func name(ofCodec code: String) -> String {
        ["vp09": "VP9", "vp08": "VP8", "av01": "AV1", "hvc1": "HEVC", "hev1": "HEVC"][code] ?? code
    }

    /// Whether the app draws the file of a shown photo (VIEWER-5.1): while restricted photos are hidden,
    /// only the one of which the last list tells, and none that could carry a tag of which no list tells.
    func mayDraw(_ item: PhotoItem, _ place: FileInPlace?) -> Bool {
        !checksFiles || place.map(item.isStill) == true && !item.isUnread
    }

    /// Whether a file that is not the one of the list, or that nobody has read, could be restricted.
    var checksFiles: Bool { kept.hidesRestricted && open?.restrictedTags.isEmpty == false }

    @concurrent static func look(at items: [PhotoItem], in library: Library) async -> [PhotoPath: FileInPlace] {
        Dictionary(items.map { ($0.photo, library.look(at: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    /// Looks at the file of the open photo, and then at those beside it. One look at a time, since a drive that does not
    /// answer keeps a thread waiting.
    private func look() {
        guard let viewer, let library = open?.library else { return }
        // Before the look, since the next one can cancel it: a photo that was left can be another file once a person is back.
        viewing?.keepPlaces(of: [viewer.photo, viewer.previous, viewer.next])
        looking?.cancel()
        work.begin()
        looking = Task { [last = looking] in
            defer { work.end() }
            await last?.value
            for photos in [[viewer.photo], [viewer.previous, viewer.next].compactMap(\.self)] {
                if Task.isCancelled { return }
                let found = await Self.look(at: photos.compactMap { shown?.item($0) }, in: library)
                if Task.isCancelled { return }
                take(found)
            }
        }
    }

    /// Has nothing drawn of the open file until somebody has looked at it once more. A picture is read as soon as the app
    /// knows that it may be, also beside the open one, but a video only once it is open, which can be much later.
    private func doubtOpenFile() {
        if checksFiles, let photo = viewing?.photo { viewing?.places[photo] = nil }
    }

    /// The app comes back to the front. The view has let go of a WebM, and reads it anew.
    func lookAgainAtWebVideo() {
        guard case .webVideo = viewing.flatMap({ drawing(of: $0.photo) })?.kind else { return }
        doubtOpenFile()
        look()
    }

    private func take(_ found: [PhotoPath: FileInPlace]) {
        viewing?.places.merge(found) { $1 }
        if let viewing, let place = found[viewing.photo], let item = shown?.item(viewing.photo) {
            takeOpenPhoto(item, place)
        }
        showViewer()
    }

    /// Does what the open photo needs before it can be shown, or before all is known of it.
    private func takeOpenPhoto(_ item: PhotoItem, _ place: FileInPlace) {
        switch (place, viewing?.refresh) {
        case (.notDownloaded, _):
            // One that arrived and is not there again.
            if viewing?.download == .arrived { viewing?.download = .failed }
            if viewing?.download == .notBegun, !item.hasUnsupportedFormat { download(item) }
        case (.file, .notBegun) where item.contents == .pending || !mayDraw(item, place):
            viewing?.refresh = .underWay
            open?.refresh()
        case (_, .ended): viewing?.refresh = .done
        default: break
        }
    }

    /// A refresh has ended, and `showOpenPhoto` was called since.
    func noteRefreshEnded() {
        if viewing?.refresh == .underWay, open?.isRefreshing == false { viewing?.refresh = .ended }
    }

    /// A person asked for a refresh, which can find out more than the one before.
    func noteRefreshAsked() {
        if viewing?.refresh == .done { viewing?.refresh = .underWay }
    }

    private func download(_ item: PhotoItem) {
        guard let file = file(of: item.photo) else { return }
        viewing?.download = .underWay
        let download = downloads.fetch(file)
        // `finishWork` does not wait for the network.
        downloading = Task {
            let hasArrived = await download.value
            if Task.isCancelled { return }
            viewing?.download = hasArrived ? .arrived : .failed
            if hasArrived { look() }
        }
    }

    /// Downloads the open photo once more.
    public func downloadAgain() {
        guard viewing?.download == .failed else { return }
        viewing?.download = .notBegun
        look()
    }

    /// The system failed at a photo or a video that the model thought it can show.
    public func couldNotShow(_ photo: PhotoPath) {
        viewing?.noteFailure(at: photo)
        showViewer()
    }
}

extension PhotoItem {
    /// The system does not know this one, but its web engine does.
    fileprivate var isWebM: Bool { format == "webm" }

    /// Whether neither the system nor its web engine shows files of this format.
    fileprivate var hasUnsupportedFormat: Bool {
        (contents == .unsupportedFormat || playback == .unsupportedFormat) && !isWebM
    }
}

extension [PhotoPath] {
    /// A photo that is among them, where it is `included`, or else the next one after it that is, or the last one before.
    fileprivate func nearest(to photo: PhotoPath, where isIncluded: (PhotoPath) -> Bool) -> PhotoPath? {
        guard let place = firstIndex(of: photo) else { return nil }
        return self[place...].first(where: isIncluded) ?? self[..<place].last(where: isIncluded)
    }
}
