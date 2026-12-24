import Foundation

// Videos that the app does not play, and their conversion (`docs/specs/organize/spec.md`).

extension Library {
    /// Refreshes the library and says of each video in a folder, at any depth, whether the app plays it. `folder` is a
    /// path from the library's folder, empty for the whole library. Without a converter, the core cannot look into
    /// files of a format that the system does not open.
    public mutating func checkVideos(in folder: String = "", with converter: (any VideoConverter)?) async throws
        -> [CheckedVideo]
    {
        []
    }

    /// Makes a copy of a video that the app plays, beside the original and with the values of its record, and returns
    /// where it is. Throws `ConversionError`, and leaves the library as it was, where that cannot be done.
    /// - Parameter newPicture: Whether the picture may be made new where that is needed, which loses quality.
    @discardableResult
    public mutating func convert(
        _ video: PhotoPath, newPicture: Bool = false, with converter: (any VideoConverter)?, at time: Date = Date()
    ) async throws -> PhotoPath {
        video
    }
}

/// A video of a library, and what the app does with it.
public struct CheckedVideo: Equatable, Sendable {
    public enum Finding: Equatable, Sendable {
        case plays
        case needs(VideoConversion)
        /// The app does not play it, and there is no converter that could say how to change that.
        case needsConverter
        case damaged
        case notDownloaded
    }

    /// The item's main file.
    public var video: PhotoPath
    public var finding: Finding

    public init(video: PhotoPath, finding: Finding) {
        self.video = video
        self.finding = finding
    }
}

/// How much of a video a conversion makes new.
public enum VideoConversion: Equatable, Sendable, CaseIterable {
    /// The container alone: picture and sound are copied as they are.
    case container
    /// The container and the sound.
    case sound
    /// The picture too, which loses quality.
    case picture
}

/// Reads and converts videos that the system cannot. The tool runs ffmpeg, and the tests stand in for it.
public protocol VideoConverter: Sendable {
    /// How a video is coded.
    func codecs(of video: URL) async throws -> VideoCodecs
    /// Writes a converted copy of a video to a file that is not there yet. Its extension, `mp4` or `mov`, says which
    /// container it gets.
    func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) async throws
}

/// How a video is coded, by the names that ffmpeg gives codecs and pixel formats.
public struct VideoCodecs: Equatable, Sendable {
    /// Such as `h264`.
    public var picture: String
    /// Such as `yuv420p`, which is 8 bits in 4:2:0.
    public var pixelFormat: String
    /// Such as `aac`, or nil where the video has no sound.
    public var sound: String?

    public init(picture: String, pixelFormat: String, sound: String?) {
        self.picture = picture
        self.pixelFormat = pixelFormat
        self.sound = sound
    }
}

/// Why the core did not convert a video.
public enum ConversionError: Error, Equatable, Sendable {
    /// The library has no video at this path.
    case notAVideo(PhotoPath)
    /// The app plays the video as it is.
    case plays(PhotoPath)
    case damaged(PhotoPath)
    case notDownloaded(PhotoPath)
    /// The picture would be made new, which loses quality, and nobody asked for that.
    case needsNewPicture(PhotoPath)
    /// This device has no converter.
    case noConverter
    /// This file, which is there already, has the name that the new one would get.
    case nameTaken(PhotoPath)
    /// The converter failed.
    case failed(PhotoPath)
    /// The converter gave a file that the system does not play.
    case stillDoesNotPlay(PhotoPath)
}
