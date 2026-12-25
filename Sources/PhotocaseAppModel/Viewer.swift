import Foundation
import PhotocaseCore

// The open photo, as values (`docs/specs/viewer/spec.md`). The views draw these and decide nothing (ADR-0013).

/// The photo that is open, and what is on the screen with it.
public struct Viewer: Equatable, Sendable {
    public var photo: PhotoPath
    /// Those that a person can go to, `photo` among them, in order. The row of small pictures shows them.
    public var photos: [PhotoPath]
    /// Nil while they are closed.
    public var details: [DetailRow]?
    /// Nil until the view has told how large the picture and the window are.
    public var zoom: Zoom?
    /// Whether the buttons and the row are hidden, so that only the photo is on the screen.
    public var isAlone = false
    /// Whether the window is in full screen. The view follows it, and tells when the system changed it.
    public var isFullScreen = false
    /// Whether the row is there, unless `isAlone`.
    public var showsRow = true
    /// Whether the video plays. The view follows it, and tells when the system's controls changed it.
    public var isPlaying = false
    public var isMuted = false
    /// Whether the photo's record can be changed now.
    public var canChange = false
    /// The field in which the person is. The details have what they typed there.
    public var typing: EditedText?
    public var tagEntry = TagEntry()

    public init(photo: PhotoPath, photos: [PhotoPath]) {
        (self.photo, self.photos) = (photo, photos)
    }

    /// The one before the open photo, which a swipe shows while the finger moves.
    public var previous: PhotoPath? { neighbour(-1) }
    public var next: PhotoPath? { neighbour(1) }

    private func neighbour(_ step: Int) -> PhotoPath? {
        guard let place = photos.firstIndex(of: photo), photos.indices.contains(place + step) else { return nil }
        return photos[place + step]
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
        /// With the system's player.
        case video(URL)
        /// With the system's web engine.
        case webVideo(URL)
        /// With what the app says meanwhile.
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

public struct SystemPhotoDownloads: PhotoDownloads {
    public init() {}

    public func download(_ photo: URL) async throws {
        throw CocoaError(.featureUnsupported)
    }
}

extension AppModel {
    /// A key that does what a command does too.
    public enum Key: Sendable, CaseIterable {
        case space, escape
        /// ⌘↑
        case up
    }

    /// Opens a photo of the grid.
    public func view(_ photo: PhotoPath) {}

    /// - Returns: Whether the app did something with it.
    @discardableResult public func press(_ key: Key) -> Bool { false }

    /// Shows a photo that was pressed in the row of small pictures.
    public func jump(to photo: PhotoPath) {}

    /// The view asks for the open photo and for those beside it. Nil for a photo that is not shown.
    public func drawing(of photo: PhotoPath) -> PhotoDrawing? { nil }

    /// The view has drawn a photo or a video, or its window has another size.
    /// - Parameters:
    ///   - picture: In pixels, as the photo is shown.
    ///   - window: In points.
    ///   - screenScale: How many pixels the screen has for a point.
    public func fit(_ photo: PhotoPath, picture: CGSize, window: CGSize, screenScale: Double) {}

    /// Two fingers have given the open photo this scale.
    public func zoom(to scale: Double) {}

    /// The fingers were lifted.
    public func endZoom() {}

    /// A double tap on an iPhone or an iPad.
    public func doubleTap() {}

    /// A tap on the open photo on an iPhone or an iPad.
    public func tap() {}

    public func setFullScreen(_ isFullScreen: Bool) {}

    public func setPlaying(_ isPlaying: Bool) {}

    public func setMuted(_ isMuted: Bool) {}

    /// The system failed at a photo or a video that the model thought it can show.
    public func couldNotShow(_ photo: PhotoPath) {}

    /// Downloads the open photo once more.
    public func downloadAgain() {}

    /// Closes the photo and shows a tag or the folder that was pressed in its details.
    public func follow(_ place: Place) {}

    /// These photos are on the screen in the grid, the one nearest the middle first.
    public func see(_ photos: [PhotoPath]) {}

    /// The app is not in front any more.
    public func leaveFront() {}
}
