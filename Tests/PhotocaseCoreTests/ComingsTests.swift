import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import PhotocaseCore

/// What came after a photo that is missing, where a photo list comes from an app that does not say it, or where a file cannot be
/// read or written for a while. A private photo is at `匯入/a.jpg`, and another program makes it narrower.
@Suite final class ComingsTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("comings-\(UUID().uuidString)")
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private static let photo: PhotoPath = "匯入/a.jpg"
    private static let values = RecordValues(tags: ["分級|限制級", "地點|京都"], rating: 4)

    deinit { try? FileManager.default.removeItem(at: root) }

    /// The second that a picture states in EXIF, or as the date of TIFF.
    private enum Taken {
        case at(Int)
        case changedAt(Int)

        var properties: CFDictionary {
            switch self {
            case .at(let second):
                [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: Self.text(second)]]
                    as CFDictionary
            case .changedAt(let second):
                [kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: Self.text(second)]] as CFDictionary
            }
        }

        private static func text(_ second: Int) -> String { "2026:08:14 15:30:0\(second)" }
    }

    /// The Mac, once it has refreshed the library with the photo and these other ones, by their widths.
    private func start(_ taken: Taken = .at(5), beside others: [String: Int] = [:]) async throws -> DeviceFolder {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["家/c.jpg"])
        mac.install = root.appendingPathComponent("install")
        try mac.restrict(["分級|限制級"], at: 0)
        try put(Self.photo.path, taken, width: 80, in: mac)
        for (path, width) in others { try put(path, width: width, in: mac) }
        mac.library = try mac.open()
        try mac.library.change([Self.photo], at: at(10)) { $1 = Self.values }
        _ = try await looks(mac)
        return mac
    }

    private func put(
        _ path: String, _ taken: Taken = .at(5), carrying values: RecordValues? = nil, width: Int,
        in device: DeviceFolder
    ) throws {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), taken.properties)
        #expect(CGImageDestinationFinalize(destination))
        var picture = data as Data
        if let values { picture.insert(contentsOf: Story.photo(carrying: values).dropFirst(2).dropLast(2), at: 2) }
        try device.replace(path, with: picture, at: now + Double(width))
    }

    private func remove(_ path: String, in device: DeviceFolder) throws {
        try FileManager.default.removeItem(at: device.folder.appendingPathComponent(path))
    }

    /// What each item looks like, once the library is refreshed twice. The second one writes nothing.
    private func looks(_ device: DeviceFolder, after days: Double = 0) async throws -> [String: [String]] {
        var results: [[String: [String]]] = []
        var files: [[String: Data]] = []
        for later in [0, 0.001] {
            var library = try device.open()
            let items = try await library.refresh(at: now + (days + later) * 86_400).list.items
            results.append(
                Dictionary(uniqueKeysWithValues: items.map { ($0.photo.path, $0.lookAlikes.map(\.photo.path)) })
                    .filter { !$0.value.isEmpty })
            files.append(try device.files.merging([PhotoListCache.list: device.contents(PhotoListCache.list)]) { $1 })
        }
        #expect(results[0] == results[1] && files[0] == files[1])
        return results[0]
    }

    private func values(of path: PhotoPath, in device: DeviceFolder) throws -> RecordValues? {
        try device.open().record(of: path)?.values
    }

    /// The list as an app writes it that knows nothing of what came after what, on this device or on another one.
    private func forgetTimes(_ device: DeviceFolder, alsoHere: Bool) throws {
        let new = ["came", "gone", "edited", "takenIsOfTIFF"]
        func old(_ value: Any) -> Any {
            if let values = value as? [Any] { return values.map(old) }
            return (value as? [String: Any])?.filter { !new.contains($0.key) }.mapValues(old) ?? value
        }
        let list = try JSONSerialization.jsonObject(with: device.contents(PhotoListCache.list))
        #expect((list as? [String: Any])?["came"] != nil)
        try device.replace(PhotoListCache.list, with: JSONSerialization.data(withJSONObject: old(list)))
        if alsoHere { try FileManager.default.removeItem(at: try #require(device.install)) }
    }

    // MARK: - An app without the rule

    /// As with each library when an app with the rule opens it for the first time.
    @Test(arguments: [false, true])
    func hidesNothingThatWasThereWithAnOlderApp(alsoHere: Bool) async throws {
        let mac = try await start(beside: ["匯入/b.jpg": 60, "精選/c.jpg": 50])
        try forgetTimes(mac, alsoHere: alsoHere)
        try remove(Self.photo.path, in: mac)
        try put("精選/c.jpg", width: 45, in: mac)

        #expect(try await looks(mac, after: 1).isEmpty)
        #expect(try await looks(mac, after: 1.5).isEmpty)
        #expect(try values(of: Self.photo, in: mac) == Self.values)
        #expect(try values(of: "精選/c.jpg", in: mac) == nil)
    }

    @Test(arguments: [false, true], ["旅行/a.jpg", "旅行/清水寺.jpg"])
    func knowsAnEditedPhotoAfterAnOlderApp(alsoHere: Bool, _ new: String) async throws {
        let mac = try await start(beside: ["匯入/b.jpg": 60])
        try forgetTimes(mac, alsoHere: alsoHere)
        try remove(Self.photo.path, in: mac)
        try put(new, width: 40, in: mac)

        let isGiven = PhotoPath(new).filename == Self.photo.filename
        let expected = isGiven ? [:] : [new: [Self.photo.path]]
        for days in [1.0, 9] { #expect(try await looks(mac, after: days) == expected) }
        #expect(try values(of: isGiven ? PhotoPath(new) : Self.photo, in: mac) == Self.values)
    }

    /// A photo that went while an older app was in use is one of which nobody knows when it was taken.
    @Test func givesTheRecordOfAPhotoThatAnOlderAppMissedToNobody() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        #expect(try await looks(mac).isEmpty)
        try forgetTimes(mac, alsoHere: true)
        try put("旅行/a.jpg", width: 40, in: mac)
        try put("旅行/清水寺.jpg", width: 50, in: mac)

        #expect(try await looks(mac, after: 1).isEmpty)
        #expect(try values(of: Self.photo, in: mac) == Self.values)
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)
    }

    /// An older app on the iPhone refreshes the library after each refresh here.
    @Test func keepsWhatItKnowsBesideAnOlderApp() async throws {
        let mac = try await start(beside: ["匯入/b.jpg": 60])
        try remove(Self.photo.path, in: mac)
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        for (days, width) in [(0.0, 40), (3, 40), (6, 30), (9, 20)] {
            try put("旅行/清水寺.jpg", width: width, in: mac)
            #expect(try await looks(mac, after: days) == ["旅行/清水寺.jpg": [Self.photo.path]])
            try forgetTimes(mac, alsoHere: false)
        }
    }

    // MARK: - What a refresh cannot read or write

    /// The drive cannot bring the tag file of the old folder: the refresh knows the record from the log, and leaves it there.
    @Test func givesTheRecordOnceItsTagFileCanBeRead() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)
        let list = try await mac.without(["匯入/_photocase.json"]) {
            var library = try mac.open()
            return try await library.refresh(at: now + 60).list
        }
        #expect(list.items.first { $0.photo == "旅行/a.jpg" }?.record == .values(Self.values))

        #expect(try await looks(mac, after: 5).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == Self.values)
        #expect(try values(of: Self.photo, in: mac) == nil)
    }

    /// The app brings the library up to date when it starts, and refreshes it later. The edited photo carries a tag of its own.
    @Test func takesNoFirstRecordFromAFileThatCouldBeThePhoto() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", carrying: RecordValues(tags: ["海邊"]), width: 40, in: mac)
        var library = try mac.open()

        let list = try library.bringUpToDateWithList().list
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)
        #expect(list.items.first { $0.photo == "旅行/a.jpg" }?.record == .unreadable)

        #expect(try await looks(mac).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == Self.values)
    }

    /// Here the drive brings the edited photo's contents days after its name.
    @Test func hidesAnEditedPhotoOnceItIsRead() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        let list = try await mac.without(["旅行/清水寺.jpg"]) {
            var library = try mac.open()
            return try await library.refresh(at: now + 60).list
        }
        #expect(!list.items.contains { !$0.lookAlikes.isEmpty })

        #expect(try await looks(mac, after: 4) == ["旅行/清水寺.jpg": [Self.photo.path]])
    }

    /// A date of TIFF can be that of the last change. It is enough to hide a photo, and not to give it a record.
    @Test(arguments: [false, true])
    func givesNoRecordByADateOfTIFF(ofThePhoto: Bool) async throws {
        let mac = try await start(ofThePhoto ? .changedAt(5) : .at(5))
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", ofThePhoto ? .at(5) : .changedAt(5), width: 40, in: mac)

        for days in [0.0, 5] { #expect(try await looks(mac, after: days) == ["旅行/a.jpg": [Self.photo.path]]) }
        #expect(try values(of: Self.photo, in: mac) == Self.values)
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)
    }

    // MARK: - Another one that is gone

    /// Another photo with this name and this second was edited, moved, and its folder removed, once the first one was missing. The
    /// list has nothing of its file after that.
    @Test func remembersThatAnotherPhotoWentToo() async throws {
        let mac = try await start(beside: ["備份/a.jpg": 60])
        try remove(Self.photo.path, in: mac)
        #expect(try await looks(mac, after: 0.05) == ["備份/a.jpg": [Self.photo.path]])
        try remove("備份", in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)

        for days in [0.1, 0.2, 7] { #expect(try await looks(mac, after: days) == ["旅行/a.jpg": [Self.photo.path]]) }
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }

    /// A drive lists nothing in the photo's folder for a while, as with one that it has not opened yet.
    @Test func givesNothingWhileTheFolderListsNothing() async throws {
        let mac = try await start()
        let old = mac.folder.appendingPathComponent("匯入")
        let aside = root.appendingPathComponent("aside")
        try FileManager.default.moveItem(at: old, to: aside)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try put("旅行/a.jpg", width: 40, in: mac)
        try put("旅行/清水寺.jpg", width: 50, in: mac)
        #expect(try await looks(mac) == ["旅行/a.jpg": [Self.photo.path]])
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)

        try FileManager.default.removeItem(at: old)
        try FileManager.default.moveItem(at: aside, to: old)
        #expect(try await looks(mac, after: 3) == ["旅行/a.jpg": [Self.photo.path]])
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }
}
