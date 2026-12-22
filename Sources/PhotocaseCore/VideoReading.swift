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

    /// Kept while the program runs: to ask takes some hundredths of a second, and the videos of one camera are alike.
    private static let answers = Mutex<[VideoCoding: Bool]>([:])

    /// Whether the system of this device has a decoder for the video. Keep the answer in no file: another device can have
    /// another one.
    var hasDecoder: Bool {
        if let answer = Self.answers.withLock({ $0[self] }) { return answer }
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
        // Any other error is one of the moment, such as too many videos at once.
        if status == noErr || !answer { Self.answers.withLock { $0[self] = answer } }
        return answer
    }

    /// Whether this is H.264 with more than 8 bits, or with finer colours than 4:2:0.
    private var isBeyondHigh: Bool {
        // The second byte is the profile: 100 is High, and 44 is another one of 4:4:4.
        guard let profile = settings?["avcC"]?.first?.dropFirst().first else { return false }
        return profile > 100 || profile == 44
    }
}

enum VideoFile {
    static func read(_ file: URL, withThumbnail: Bool) async throws -> FileReading {
        var reading: FileReading
        do {
            reading = try await facts(of: asset(file))
        } catch {
            try Task.checkCancellation()
            guard isAboutTheFile(error) else { throw CannotReadNow() }
            try checkCanBeRead(file)
            return .damaged
        }
        if withThumbnail, reading.facts?.coding?.hasDecoder != false {
            reading.thumbnail = try await thumbnail(of: file)
        }
        return reading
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

        let stated = try await texts(.commonKeyCreationDate).lazy.compactMap(LocalTime.init(ofVideo:)).first
        let moment = try await created?.load(.dateValue)
        return FileReading(facts: facts, taken: stated ?? moment.map { LocalTime($0) })
    }

    private static func thumbnail(of file: URL) async throws -> ThumbnailReading {
        let picture = try await patiently { () -> Data? in
            await decoders.take()
            let result: Result<CGImage, any Error>
            do {
                let generator = AVAssetImageGenerator(asset: asset(file))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: thumbnailLength, height: thumbnailLength)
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
        if let picture { return .jpeg(picture) }
        try checkCanBeRead(file)
        return .impossible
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
    fileprivate init?(ofVideo text: String) {
        guard let time = LocalTime(text: text) else { return nil }
        self = time
        guard text.hasSuffix("Z") else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let moment = calendar.date(from: parts) else { return nil }
        self = LocalTime(moment)
    }
}
