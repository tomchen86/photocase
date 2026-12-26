import Foundation

// Videos that the app does not play, and their conversion (`docs/specs/organize/spec.md`).

extension Library {
    /// Refreshes the library and says of each video in a folder, at any depth, whether the app plays it. `folder` is a
    /// path from the library's folder, empty for the whole library, or that of one video. Without a converter, the core
    /// cannot look into files of a format that the system does not open.
    public mutating func checkVideos(in folder: String = "", with converter: (any VideoConverter)?) async throws
        -> [CheckedVideo]
    {
        let list = try await refresh().list
        var videos: [CheckedVideo] = []
        for item in try items(of: list, in: .path(folder)) where item.kind == .video {
            let finding: CheckedVideo.Finding
            do {
                finding = try await self.finding(item.playback, of: item.photo, with: converter)
            } catch is CannotReadNow {
                finding = .notDownloaded
            }
            videos.append(CheckedVideo(video: item.photo, finding: finding))
        }
        return videos
    }

    private func file(of video: PhotoPath) -> OpenableFile { OpenableFile(url: url(of: video), cloudDrive: cloudDrive) }

    /// What the app does with a video, once it is known whether the system plays it.
    private func finding(_ playback: Playback?, of video: PhotoPath, with converter: (any VideoConverter)?)
        async throws
        -> CheckedVideo.Finding
    {
        // The app has a player of its own for this format (Purpose of `docs/specs/organize/spec.md`).
        if PhotoFormat(filename: video.filename)?.name == "webm" { return .plays }
        let file = file(of: video)
        switch playback {
        case .plays: return .plays
        case .damaged: return .damaged
        case nil: return .notDownloaded
        case .unsupportedCodec: return .needs(VideoConversion(try await VideoFile.codecs(of: file)))
        case .unsupportedFormat:
            try file.checkIsDownloaded()
            guard let converter else { return .needsConverter }
            guard let codecs = try? await converter.codecs(of: file.url) else { return .damaged }
            return .needs(VideoConversion(codecs))
        }
    }

    /// Makes a copy of a video that the app plays, beside the original and with the values of its record, and returns
    /// where it is. Throws `ConversionError`, and changes nothing but what bringing the library up to date does, where that
    /// cannot be done.
    /// - Parameter newPicture: Whether the picture may be made new where that is needed, which loses quality.
    @discardableResult
    public mutating func convert(
        _ video: PhotoPath, newPicture: Bool = false, with converter: (any VideoConverter)?, at time: Date = Date()
    ) async throws -> PhotoPath {
        guard let device else { throw RecordsError.noDevice }
        var values = try valuesToCopy(of: video, as: device, at: time)
        guard let format = PhotoFormat(filename: video.filename), format.family == .video,
            let stamp = try PhotoFolders(in: self).files[video.folder]?[video.filename]
        else { throw ConversionError.notAVideo(video) }
        let original = file(of: video)

        let conversion: VideoConversion
        do {
            let playback = try await VideoFile.playback(of: original, as: format)
            switch try await finding(playback, of: video, with: converter) {
            case .plays: throw ConversionError.plays(video)
            case .damaged: throw ConversionError.damaged(video)
            case .notDownloaded: throw ConversionError.notDownloaded(video)
            case .needsConverter: throw ConversionError.noConverter
            case .needs(.picture) where !newPicture: throw ConversionError.needsNewPicture(video)
            case .needs(let needed): conversion = needed
            }
        } catch is CannotReadNow {
            throw ConversionError.notDownloaded(video)
        }
        guard let converter else { throw ConversionError.noConverter }

        let ending = format.ending == "mp4" ? "mov" : "mp4"
        let new = PhotoPath(folder: video.folder, filename: "\(video.stem).\(ending)")
        try checkIsFree(new)
        // A drive would send a file that is not whole yet to every device.
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appendingPathComponent(new.filename, isDirectory: false)
        do {
            try await converter.convert(original.url, to: copy, making: conversion)
        } catch {
            try Task.checkCancellation()
            throw ConversionError.failed(video)
        }
        guard let format = PhotoFormat(filename: new.filename),
            case .plays? = try? await VideoFile.playback(
                of: OpenableFile(url: copy, cloudDrive: SystemCloudDrive()), as: format)
        else { throw ConversionError.stillDoesNotPlay(video) }

        // Somebody can have said more about the original while the converter worked, such as that it is private, or have
        // hidden it in another folder. Its tag file can be gone for the moment.
        let latest = try valuesToCopy(of: video, as: device, at: time)
        guard FileStamp(of: original.url)?.isSame(as: stamp) == true else { throw ConversionError.changed(video) }
        values = latest ?? values
        try add(copy, as: new, modifiedAsAt: original.url, of: video)
        do {
            if let values { try change([new], at: time) { $1 = values } }
        } catch {
            try? FileManager.default.removeItem(at: url(of: new))
            throw error
        }
        return new
    }

    /// Brings the library up to date, and gives what the record of a video holds, for that of its copy: as the tag file has it,
    /// and not only as this device remembers it, also where it remembers none. Throws where the drive cannot bring the tag
    /// file, or where the record could not be written (LIBRARY-31.2).
    private mutating func valuesToCopy(of video: PhotoPath, as device: Device, at time: Date) throws -> RecordValues? {
        while true {
            try bringUpToDate()
            let values = try record(of: video)?.values
            let log = values == nil ? [] : [DeviceLogs.file(of: device, at: time)]
            let isOther = try fetch([TagFile.path(in: video.folder)] + log)
            // The drive can have brought the tag file by itself meanwhile.
            if try !isOther && record(of: video)?.values == values { return values }
        }
    }

    /// Throws where something has a name already, also in other letters (Purpose of `docs/specs/organize/spec.md`): a file, or a
    /// record whose file is missing, and which the new file would take the place of.
    private func checkIsFree(_ place: PhotoPath) throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: url(ofFolder: place.folder).path)
        let key = FileName.key(place.filename)
        let records = try readTagFile(in: place.folder, listing: files).names
        if let taken = (files + records).first(where: { FileName.key($0) == key }) {
            throw ConversionError.nameTaken(PhotoPath(folder: place.folder, filename: taken))
        }
    }

    /// Puts a file into the library, whole from the first moment, and replaces none.
    private func add(_ file: URL, as place: PhotoPath, modifiedAsAt original: URL, of video: PhotoPath) throws {
        let manager = FileManager.default
        // Somebody can have put a link in the place of the folder meanwhile, which leads out of the library.
        let folder = try url(ofFolder: place.folder)
        let hidden = folder.appendingPathComponent(".photocase-\(UUID().uuidString)", isDirectory: false)
        defer { try? manager.removeItem(at: hidden) }
        do {
            try manager.copyItem(at: file, to: hidden)
            let modified = try manager.attributesOfItem(atPath: original.path)[.modificationDate]
            try manager.setAttributes([.modificationDate: modified ?? Date()], ofItemAtPath: hidden.path)
        } catch {
            throw ConversionError.failed(video)
        }
        try checkIsFree(place)
        // A volume that cannot rename a file without replacing another one has only the look just before.
        let new = folder.appendingPathComponent(place.filename, isDirectory: false).path
        guard renamex_np(hidden.path, new, UInt32(RENAME_EXCL)) != 0 else { return }
        switch errno {
        case EEXIST:
            try checkIsFree(place)
            throw ConversionError.nameTaken(place)
        case ENOTSUP where rename(hidden.path, new) == 0: return
        default: throw ConversionError.failed(video)
        }
    }
}

extension VideoConversion {
    /// The table of ORGANIZE-23.1.
    fileprivate init(_ codecs: VideoCodecs) {
        let keepsPicture =
            codecs.picture == "hevc"
            || codecs.picture == "h264" && ["yuv420p", "yuvj420p"].contains(codecs.pixelFormat)
        let keepsSound = codecs.sound.map(["aac", "ac3", "eac3", "alac", "mp3"].contains) ?? true
        self = keepsPicture ? keepsSound ? .container : .sound : .picture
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
    /// This file, or a record whose file is missing, has the name that the new one would get.
    case nameTaken(PhotoPath)
    /// Somebody moved or changed the original while the converter worked.
    case changed(PhotoPath)
    /// The converter failed.
    case failed(PhotoPath)
    /// The converter gave a file that the system does not play.
    case stillDoesNotPlay(PhotoPath)
}
