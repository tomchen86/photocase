import AVFoundation
import Foundation
import Synchronization
import VideoToolbox

/// How a video is coded: what the system needs to say whether it has a decoder, without the file.
struct VideoCoding: Codable, Hashable, Sendable {
    /// The four characters that the file names the codec by, such as `avc1`.
    var codec: String
    var width: Int32
    var height: Int32
    /// What the file states for the decoder, by its name in the file, such as `avcC`. Nil when it states nothing.
    var settings: [String: [Data]]?

    init(_ description: CMFormatDescription) {
        let type = description.mediaSubType.rawValue
        // Mac OS Roman has a character for each byte, so the name leads back to the codec.
        codec = String(data: Data([24, 16, 8, 0].map { UInt8(type >> $0 & 0xFF) }), encoding: .macOSRoman) ?? ""
        let size = CMVideoFormatDescriptionGetDimensions(description)
        (width, height) = (size.width, size.height)
        let atoms = CMFormatDescriptionGetExtension(description, extensionKey: Self.atoms) as? [String: Any] ?? [:]
        var settings: [String: [Data]] = [:]
        // The bit rate says nothing about the decoder, and is another in each video of a camera.
        for (name, value) in atoms where name != "btrt" {
            settings[name] = value as? [Data] ?? (value as? Data).map { [$0] }
        }
        self.settings = settings.isEmpty ? nil : settings
    }

    private static var atoms: CFString { kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms }

    private var description: CMFormatDescription? {
        guard let name = codec.data(using: .macOSRoman), name.count == 4 else { return nil }
        let extensions = settings.map { [Self.atoms: $0.mapValues { $0.count == 1 ? $0[0] : $0 as Any }] }
        var result: CMFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: name.reduce(0) { $0 << 8 | FourCharCode($1) }, width: width, height: height,
            extensions: extensions as CFDictionary?, formatDescriptionOut: &result)
        return result
    }

    /// The answers by `kind`, kept while the program runs: to ask takes up to some hundredths of a second.
    private static let answers = Mutex<[VideoCoding: Bool]>([:])

    /// What decides whether there is a decoder. H.264, HEVC, and AV1 state the profile, the colours, and the bits of a
    /// pixel first, and then what is another in almost every video: a decoder takes any of that, and any size, but for
    /// an AV1 video with a side under 64 pixels, which the hardware refuses.
    var kind: VideoCoding {
        guard !isBeyondHigh, settings?["av1C"] == nil || min(width, height) >= 64 else { return self }
        var kind = self
        for (name, length) in [("avcC", 4), ("hvcC", 19), ("av1C", 3)] {
            guard let data = settings?[name] else { continue }
            kind.settings?[name] = data.map { Data($0.prefix(length)) }
            (kind.width, kind.height) = (0, 0)
        }
        return kind
    }

    /// Whether the system of this device has a decoder for the video. Keep the answer in no file: another device can have
    /// another one.
    var hasDecoder: Bool {
        let kind = kind
        if let answer = Self.answers.withLock({ $0[kind] }) { return answer }
        guard let description else { return false }
        // The decoder that needs no hardware accepts every H.264 video, and gives no picture of one beyond High.
        let specification =
            isBeyondHigh ? [kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder: true] : nil
        var session: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: description, decoderSpecification: specification as CFDictionary?,
            imageBufferAttributes: nil, outputCallback: nil, decompressionSessionOut: &session)
        if let session { VTDecompressionSessionInvalidate(session) }
        let noes = [
            kVTCouldNotFindVideoDecoderErr, kVTVideoDecoderUnsupportedDataFormatErr, kVTVideoDecoderBadDataErr,
            // Hardware says this of a video that is too small for it.
            kVTVideoDecoderMalfunctionErr,
        ]
        let answer = !noes.contains(status)
        // Bad data is that of this video alone. Any other error is one of the moment, such as too many videos at once.
        if status == noErr || !answer && status != kVTVideoDecoderBadDataErr {
            Self.answers.withLock { $0[kind] = answer }
        }
        return answer
    }

    /// Whether this is H.264 with more than 8 bits, or with finer colours than 4:2:0.
    var isBeyondHigh: Bool {
        // The second byte is the profile: 100 is High, and 44 is another one of 4:4:4.
        guard let profile = settings?["avcC"]?.first?.dropFirst().first else { return false }
        return profile > 100 || profile == 44
    }
}

enum VideoFile {
    /// Throws `CannotReadNow` where the file is not downloaded or cannot be read at the moment.
    static func read(_ file: OpenableFile, withThumbnail: Bool) async throws -> FileReading {
        try file.checkIsDownloaded()
        var reading: FileReading
        do {
            reading = try await facts(of: asset(file.url))
        } catch {
            try Task.checkCancellation()
            guard isAboutTheFile(error) else { throw CannotReadNow() }
            reading = .damaged
        }
        guard reading.facts != nil else {
            try file.checkCanBeRead()
            return .damaged
        }
        if withThumbnail, reading.facts?.coding?.hasDecoder != false {
            reading.thumbnail = try await picture(of: file, length: thumbnailLength)
        }
        return reading
    }

    /// Whether the system plays a video, by all that it says and gives of it. Throws `CannotReadNow` as `read` does.
    static func playback(of file: OpenableFile, as format: PhotoFormat) async throws -> Playback? {
        guard format.isSupported else { return .unsupportedFormat }
        let reading = try await read(file, withThumbnail: true)
        var known = FileKnowledge(isDamaged: reading.facts == nil ? true : nil, facts: reading.facts)
        if case .impossible = reading.thumbnail { known.hasNoThumbnail = true }
        return Playback(known, format: format)
    }

    /// How a video that the system opens is coded, by the names that ffmpeg gives codecs.
    static func codecs(of file: OpenableFile) async throws -> VideoCodecs {
        try file.checkIsDownloaded()
        var codecs = VideoCodecs(picture: "", pixelFormat: "", sound: nil)
        do {
            let asset = asset(file.url)
            if let coding = try await facts(of: asset).facts?.coding {
                switch coding.codec {
                case "avc1", "avc3": codecs.picture = "h264"
                case "hvc1", "hev1", "dvh1", "dvhe": codecs.picture = "hevc"
                default: codecs.picture = coding.codec
                }
                codecs.pixelFormat = coding.isBeyondHigh ? "" : "yuv420p"
            }
            if let sound = try await asset.loadTracks(withMediaType: .audio).first {
                let format = try await sound.load(.formatDescriptions).first?.mediaSubType.rawValue
                codecs.sound = format.map(name(ofSound:)) ?? ""
            }
        } catch {
            try Task.checkCancellation()
            throw CannotReadNow()
        }
        return codecs
    }

    private static func name(ofSound format: AudioFormatID) -> String {
        switch format {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2, kAudioFormatMPEG4AAC_LD,
            kAudioFormatMPEG4AAC_ELD, kAudioFormatMPEG4AAC_ELD_SBR, kAudioFormatMPEG4AAC_ELD_V2:
            "aac"
        case kAudioFormatAC3: "ac3"
        case kAudioFormatEnhancedAC3: "eac3"
        case kAudioFormatAppleLossless: "alac"
        case kAudioFormatMPEGLayer3: "mp3"
        default: "another"
        }
    }

    /// A movie file can name other files that hold its pictures. None of those is opened: it can be in the cloud.
    private static func asset(_ file: URL) -> AVURLAsset {
        AVURLAsset(
            url: file,
            options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
    }

    private static func facts(of asset: AVURLAsset) async throws -> FileReading {
        let (tracks, duration, created, metadata) = try await asset.load(
            .tracks, .duration, .creationDate, .commonMetadata)
        // The system opens an empty MPG or MTS without an error, and finds neither pictures nor sound in it.
        guard tracks.contains(where: { [.video, .audio, .muxed].contains($0.mediaType) }) else { return .damaged }
        var facts = FileFacts()
        if duration.seconds.isFinite { facts.duration = duration.seconds }
        var videos: [AVAssetTrack] = []
        for track in tracks where track.mediaType == .video {
            // The first one that is switched on is shown.
            if try await track.load(.isEnabled) {
                videos.insert(track, at: 0)
                break
            }
            videos.append(track)
        }
        if let video = videos.first {
            let (size, transform, descriptions) = try await video.load(
                .naturalSize, .preferredTransform, .formatDescriptions)
            let shown = CGRect(origin: .zero, size: size).applying(transform)
            facts.width = Int(shown.width.rounded())
            facts.height = Int(shown.height.rounded())
            facts.coding = descriptions.first.map(VideoCoding.init)
        }

        func texts(_ key: AVMetadataKey) async throws -> [String] {
            var result: [String] = []
            for item in metadata where item.commonKey == key {
                if let text = try await item.load(.stringValue) { result.append(text) }
            }
            return result
        }
        facts.camera = cameraName(
            maker: try await texts(.commonKeyMake).first, model: try await texts(.commonKeyModel).first)
        for text in try await texts(.commonKeyLocation) {
            // `+35.6586+139.7454+012.000/`, in degrees (ISO 6709).
            guard let place = text.prefixMatch(of: /([+-][0-9]+(?:\.[0-9]+)?)([+-][0-9]+(?:\.[0-9]+)?)/)?.output,
                let latitude = Double(place.1), let longitude = Double(place.2)
            else { continue }
            facts.setPlace(latitude: latitude, longitude: longitude)
            break
        }

        let stated = try await texts(.commonKeyCreationDate).lazy.compactMap { LocalTime(ofVideo: $0) }.first
        let moment = try await created?.load(.dateValue)
        return FileReading(facts: facts, taken: stated ?? moment.flatMap { LocalTime($0) })
    }

    /// A JPEG of a video's first frame, as `PhotoFile.picture(of:length:)` makes one of a photo.
    static func picture(of file: OpenableFile, length: Int) async throws -> ThumbnailReading {
        try await file.thumbnail {
            await decoders.take()
            let result: Result<CGImage, any Error>
            do {
                // To wait for a decoder can take long.
                try file.checkIsDownloaded()
                let generator = AVAssetImageGenerator(asset: asset(file.url))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: length, height: length)
                result = .success(try await generator.image(at: .zero).image)
            } catch {
                result = .failure(error)
            }
            await decoders.giveBack()
            switch result {
            case .success(let picture): return jpeg(picture)
            case .failure(let error):
                try Task.checkCancellation()
                guard isAboutTheFile(error) else { throw CannotReadNow() }
                return nil
            }
        }
    }

    /// Whether an error is about the file, and not one of the moment or of this device.
    private static func isAboutTheFile(_ error: any Error) -> Bool {
        guard let error = error as? AVError else { return false }
        var others: [AVError.Code] = [
            .operationCancelled, .decoderTemporarilyUnavailable, .decoderNotFound, .outOfMemory, .diskFull,
        ]
        #if os(iOS)
            others += [.operationInterrupted, .mediaServicesWereReset]
        #endif
        return !others.contains(error.code)
    }

    /// The system refuses decoders when too many are asked for, so this program uses few at a time.
    private static let decoders = Places(3)
}

/// A number of places, for work of which only so much may run at a time in this program.
private actor Places {
    private var free: Int
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ count: Int) {
        free = count
    }

    func take() async {
        if free > 0 {
            free -= 1
        } else {
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    func giveBack() {
        if waiting.isEmpty {
            free += 1
        } else {
            waiting.removeFirst().resume()
        }
    }
}

extension LocalTime {
    /// Reads a video's date with its time zone: `2026-08-14T23:30:00+0900` is what a clock at that place showed. One in
    /// UTC becomes the time of this device.
    init?(ofVideo text: String, in zone: TimeZone = .current) {
        guard let time = LocalTime(text: text) else { return nil }
        self = time
        guard text.hasSuffix("Z") else { return }
        guard let moment = momentInUTC, let here = LocalTime(moment, in: zone) else { return nil }
        self = here
    }
}
