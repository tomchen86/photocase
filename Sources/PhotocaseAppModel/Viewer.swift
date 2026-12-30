import Foundation
import PhotocaseCore

// The open photo, as values (`docs/specs/viewer/spec.md`). The views draw these and decide nothing (ADR-0013).

/// The photo that is open, and what is on the screen with it. What it is apart from: `AppModel.viewedPhotos`, which are
/// many, and `AppModel.zoom`, which changes with every movement of the fingers.
public struct Viewer: Equatable, Sendable {
    public var photo: PhotoPath
    /// The one before the open photo, which a swipe shows while the finger moves.
    public var previous: PhotoPath?
    public var next: PhotoPath?
    /// What stands above it on an iPhone and an iPad. Nil on a Mac, which has its name there.
    public var day: PhotoDay?
    /// Nil while they are closed.
    public var details: [DetailRow]?
    /// What the details say of a photo that is restricted only by its look. Nil for every other one, while restricted photos
    /// are hidden, and while the details are closed.
    public var restrictedLook: RestrictedLook?
    /// What the details say of a photo that is restricted only by a file beside it (VIEWER-28.1). Nil where `restrictedLook`
    /// is.
    public var restrictedFile: RestrictedLook?
    /// Whether the buttons and the row are hidden, so that only the photo is on the screen.
    public var isAlone = false
    /// Whether the window is in full screen. The view follows it, and tells when the system changed it.
    public var isFullScreen = false
    /// Whether that was so when the photo was opened, and has been since. Esc then only closes the photo (VIEWER-2.2).
    public var isOpenedInFullScreen = false
    /// Whether the row is there, unless `isAlone`.
    public var showsRow = true
    /// Whether the video plays. The view follows it, and tells when the system changed it.
    public var isPlaying = false
    public var isMuted = false
    /// Whether the video begins again at its end (VIEWER-43.1). The view follows it.
    public var loops = false
    /// Whether the controls of the video are on the screen (VIEWER-41.2).
    public var showsControls = false
    /// The edge of a full screen at which an arrow is, on a Mac (VIEWER-44.1).
    public var arrow: ScreenEdge?
    /// Whether the photo's record can be changed now.
    public var canChange = false
    /// The field in which the person is. The text of its line in the details is what the field holds, so of a source the
    /// whole address. Nil too while a question has to be answered first (EDITING-9.1).
    public var typing: EditedText?
    public var tagEntry = TagEntry()

    public init(photo: PhotoPath, previous: PhotoPath? = nil, next: PhotoPath? = nil) {
        (self.photo, self.previous, self.next) = (photo, previous, next)
    }
}

/// A side of the window of a Mac.
public enum ScreenEdge: Sendable { case left, right }

/// The player of the open video, which the view has.
@MainActor public protocol VideoPlayer: AnyObject {
    /// Where the video is, in seconds: from `seek` on the place that was asked for, also while it is still on its way there.
    var time: Double { get }
    /// In seconds, or 0 while nobody knows it.
    var length: Double { get }
    func seek(to time: Double)
}

/// The two lines above an open photo (VIEWER-35.1).
public struct PhotoDay: Equatable, Sendable {
    /// Such as `8月14日`, or that nobody knows it.
    public var day: String
    /// The time, or that the day is only that of the file. Nil where the day is not known.
    public var time: String?

    public init(day: String, time: String? = nil) {
        (self.day, self.time) = (day, time)
    }
}

/// How large the open photo is, in points for each of its pixels (VIEWER-6.1).
public struct Zoom: Equatable, Sendable {
    public var scale: Double
    /// The scale at which all of the photo fits into the window.
    public var fitting: Double

    public var isZoomed: Bool { scale > fitting }

    public init(scale: Double, fitting: Double) {
        (self.scale, self.fitting) = (scale, fitting)
    }
}

/// A line of the details (VIEWER-8.1).
public struct DetailRow: Equatable, Sendable {
    public enum Kind: Sendable, CaseIterable {
        case title, description, date, rating, tags, source, folder, filename, size, dimensions, duration, camera
    }

    public var kind: Kind
    /// Such as `日期`.
    public var name: String
    /// What it says, or what stands there without it, such as `沒有標題`.
    public var text: String
    /// All that is recorded, where `text` says less: for a source of which it is the host.
    public var whole: String?
    /// Whether `text` only stands there for something that is not recorded, or not known.
    public var isEmpty: Bool
    /// The tags, or the folder, to go to.
    public var places: [PlaceRow]
    /// The web address of the source, where it is one.
    public var address: URL?

    public init(
        kind: Kind, name: String, text: String, isEmpty: Bool = false, places: [PlaceRow] = [], address: URL? = nil
    ) {
        self.kind = kind
        self.name = name
        self.text = text
        self.isEmpty = isEmpty
        self.places = places
        self.address = address
    }
}

/// How the open photo, or one beside it, is drawn (VIEWER-10.1).
public struct PhotoDrawing: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Nobody has looked at the file yet, or it is beside the open one and not downloaded.
        case waiting
        case picture(URL)
        /// Plays without controls.
        case animation(URL)
        /// With the system's player (VIEWER-21.2).
        case video(URL)
        /// With the system's web engine.
        case webVideo(URL)
        /// It is downloaded, or read (VIEWER-5.1), with what the app says meanwhile.
        case downloading(String)
        case problem(Problem)
    }

    /// Why the file cannot be shown, and what helps.
    public struct Problem: Equatable, Sendable {
        public enum Help: Equatable, Sendable {
            case openElsewhere(URL)
            /// `AppModel.downloadAgain`.
            case tryAgain
            case refresh
        }

        public var text: String
        public var help: Help

        public init(text: String, help: Help) {
            (self.text, self.help) = (text, help)
        }
    }

    public var kind: Kind
    /// What is there until the file is drawn, and behind a problem.
    public var thumbnail: URL?
    /// How large it is, as the photo list says, so that the view can call `fit` before it has drawn the file.
    public var pixels: CGSize?
    /// Another one each time the file is another, so that the view draws it again.
    public var version: Int
    /// What assistive technology calls it.
    public var name: String

    public init(kind: Kind, thumbnail: URL? = nil, version: Int = 0, name: String) {
        self.kind = kind
        self.thumbnail = thumbnail
        self.version = version
        self.name = name
    }
}

/// Fetches the files of photos from a cloud drive. The core never does (PHOTOLIST-23.1).
public protocol PhotoDownloads: Sendable {
    /// Returns once the file is on this device. Throws where the drive cannot fetch it, and where the task is cancelled.
    func download(_ photo: URL) async throws
}

/// The downloads of iCloud Drive and of the cloud drives of other apps, as the system makes them.
public struct SystemPhotoDownloads: PhotoDownloads {
    public init() {}

    public func download(_ photo: URL) async throws {
        // Its `cancel` may be called from any thread.
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                // It waits until the drive has fetched the file.
                DispatchQueue.global(qos: .userInitiated).async {
                    var error: NSError?
                    coordinator.coordinate(readingItemAt: photo, error: &error) { _ in }
                    continuation.resume(with: error.map(Result.failure) ?? .success(()))
                }
            }
        } onCancel: {
            coordinator.cancel()
        }
    }
}
