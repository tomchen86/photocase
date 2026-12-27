import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What the extension of a photo's or a video's name tells, without opening the file.
struct PhotoFormat: Hashable, Sendable {
    enum Family: Sendable {
        case photo, raw, video
    }

    private static let families: [String: Family] = {
        let photos = [
            "jpg", "jpeg", "heic", "heif", "hif", "png", "apng", "tif", "tiff", "gif", "webp", "avif", "jxl", "bmp",
            "psd",
        ]
        let raws = ["dng", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2"]
        let videos = [
            "mov", "mp4", "m4v", "3gp", "3g2", "avi", "mkv", "webm", "mpg", "mpeg", "wmv", "flv", "mts", "m2ts",
        ]
        return Dictionary(
            uniqueKeysWithValues: photos.map { ($0, .photo) } + raws.map { ($0, .raw) } + videos.map { ($0, .video) })
    }()

    /// The extension in lowercase, as the file has it.
    let ending: String
    let family: Family

    /// Nil when a file of this name is no photo or video.
    init?(filename: String) {
        guard let dot = filename.lastIndex(of: ".") else { return nil }
        let ending = filename[filename.index(after: dot)...].lowercased()
        guard let family = Self.families[ending] else { return nil }
        self.ending = ending
        self.family = family
    }

    /// The one name of a format that has several extensions.
    var name: String {
        switch ending {
        case "jpeg": "jpg"
        case "heif", "hif": "heic"
        case "tif": "tiff"
        case "mpeg": "mpg"
        case "m2ts": "mts"
        default: ending
        }
    }

    /// Whether only the file tells that a photo is animated.
    var canBeAnimated: Bool {
        ["png", "apng", "webp"].contains(ending)
    }

    func kind(isAnimated: Bool) -> PhotoKind {
        switch family {
        case .video: .video
        case .raw: .raw
        case .photo: ending == "gif" || isAnimated ? .animated : .photo
        }
    }

    /// Whether the system of this device opens files of this format. Ask each time, and keep the answer in no file:
    /// another device, or this one after an update, can have another answer.
    var isSupported: Bool {
        Self.supported.contains(ending)
    }

    private static let supported: Set<String> = {
        let images = Set(CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])
        // Not `audiovisualContentTypes`, which leaves out the type of `mts` files.
        let videos = Set(AVURLAsset.audiovisualTypes().map(\.rawValue))
        return Set(
            families.filter { ending, family in
                // The system reads an animated PNG and has no type for this extension. An extension can have several
                // types, and the first need not be one that the system opens: so it is with `orf`.
                UTType.types(tag: ending == "apng" ? "png" : ending, tagClass: .filenameExtension, conformingTo: nil)
                    .contains { (family == .video ? videos : images).contains($0.identifier) }
            }.keys)
    }()
}

extension PhotoPath {
    var family: PhotoFormat.Family? { PhotoFormat(filename: filename)?.family }

    /// Whether a file at this path is a photo or a video by its name. A tag file can have a record of any other file too.
    var isNamedAsPhoto: Bool { family != nil }
}
