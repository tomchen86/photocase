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
            // ImageIO writes this date only beside something of the camera.
            case .changedAt(let second):
                [
                    kCGImagePropertyTIFFDictionary: [
                        kCGImagePropertyTIFFDateTime: Self.text(second), kCGImagePropertyTIFFMake: "a camera",
                    ]
                ] as CFDictionary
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
        #expect(try mac.open().photoList()?.items.first { $0.photo == Self.photo }?.taken?.source == .photo)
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

    private func move(_ path: String, to newPath: String, in device: DeviceFolder) throws {
        let new = device.folder.appendingPathComponent(newPath)
        try FileManager.default.createDirectory(
            at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: device.folder.appendingPathComponent(path), to: new)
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

    /// The first refresh finds the edited photo beside the private one, which goes later that day.
    @Test func knowsWhatCameSinceAnOlderApp() async throws {
        let mac = try await start()
        try forgetTimes(mac, alsoHere: true)
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        #expect(try await looks(mac, after: 1).isEmpty)
        try remove(Self.photo.path, in: mac)

        for days in [1.5, 9] {
            #expect(try await looks(mac, after: days) == ["旅行/清水寺.jpg": [Self.photo.path]])
        }
    }

    /// The list of an older app on the iPhone comes, which has not heard yet that the photo is gone.
    @Test func keepsWhatItKnowsWhereAnOlderAppHasThePhoto() async throws {
        let mac = try await start()
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        #expect(try await looks(mac, after: 0.2).isEmpty)
        let list = try mac.contents(PhotoListCache.list)
        try remove(Self.photo.path, in: mac)
        #expect(try await looks(mac, after: 0.5) == ["旅行/清水寺.jpg": [Self.photo.path]])

        try mac.replace(PhotoListCache.list, with: list)
        try forgetTimes(mac, alsoHere: false)
        #expect(try await looks(mac, after: 3) == ["旅行/清水寺.jpg": [Self.photo.path]])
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

    // MARK: - What the two lists say together

    /// The iPhone's list says that the photo went two days before the Mac missed it.
    @Test func goesByTheEarlierOfTheTimesOfAPhoto() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        let phone = try mac.copy(to: root.appendingPathComponent("iphone"), as: DeviceFolder.phone)
        for (device, days) in [(phone, 1.0), (mac, 3)] { #expect(try await looks(device, after: days).isEmpty) }

        try mac.replace(PhotoListCache.list, with: phone.contents(PhotoListCache.list))
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        #expect(try await looks(mac, after: 3.5).isEmpty)
    }

    /// Another photo made room for it: the file at that one's old place is not that one.
    @Test func knowsAnEditedPhotoAtTheOldPlaceOfAnotherOne() async throws {
        let mac = try await start()
        try put("旅行/a.jpg", .at(7), width: 60, in: mac)
        #expect(try await looks(mac).isEmpty)
        try FileManager.default.moveItem(
            at: mac.folder.appendingPathComponent("旅行/a.jpg"), to: mac.folder.appendingPathComponent("家/b.jpg"))
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)

        #expect(try await looks(mac, after: 2).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == Self.values)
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

    /// Of two files with the photo's name the drive brings one later, which is another photo. The iPhone can have seen the first
    /// one beside the photo, and the Mac only after it.
    @Test(arguments: [false, true]) func givesTheRecordOnceEachFileIsRead(seenBeside: Bool) async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)
        try put("精選/a.jpg", .at(7), width: 50, in: mac)
        try await mac.without(["精選/a.jpg"]) {
            var library = try mac.open()
            _ = try await library.refresh(at: now + 60)
        }
        #expect(try values(of: Self.photo, in: mac) == Self.values)
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)
        if seenBeside {
            var list = try StoredPhotoList(data: mac.contents(PhotoListCache.list))
            list.gone = try #require(list.gone).map {
                var gone = $0
                (gone.after, gone.beside) = (nil, gone.after)
                return gone
            }
            #expect(list.gone?.first?.beside?.map(\.path) == ["旅行/a.jpg"])
            try mac.replace(PhotoListCache.list, with: list.data())
        }

        #expect(try await looks(mac, after: 1).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == Self.values)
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

    /// A camera counts to the same names again. No refresh reads a raw beside a photo, so nobody waits for that.
    @Test func givesAFirstRecordToAFileThatNobodyReads() async throws {
        let mac = try await start(beside: ["匯入/b.cr2": 60])
        try mac.library.change(["匯入/b.cr2"], at: at(20)) { $1 = Self.values }
        try remove("匯入/b.cr2", in: mac)
        _ = try await looks(mac, after: 1)

        let new = RecordValues(tags: ["海邊"])
        try put("旅行/b.jpg", .at(7), width: 70, in: mac)
        try put("旅行/b.cr2", .at(7), carrying: new, width: 75, in: mac)
        #expect(try await looks(mac, after: 300).isEmpty)
        #expect(try values(of: "旅行/b.cr2", in: mac) == new)
        #expect(try mac.open().photoList()?.items.contains { $0.record == .unreadable } == false)
    }

    /// Here the drive brings the edited photo's contents days after its name. The iPhone can have missed the photo days before.
    @Test(arguments: [false, true]) func hidesAnEditedPhotoOnceItIsRead(missedBefore: Bool) async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        let phone = try mac.copy(to: root.appendingPathComponent("iphone"), as: DeviceFolder.phone)
        if missedBefore { #expect(try await looks(phone).isEmpty) }
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        let list = try await mac.without(["旅行/清水寺.jpg"]) {
            var library = try mac.open()
            return try await library.refresh(at: now + 3 * 86_400).list
        }
        #expect(!list.items.contains { !$0.lookAlikes.isEmpty })
        if missedBefore { try mac.replace(PhotoListCache.list, with: phone.contents(PhotoListCache.list)) }

        #expect(try await looks(mac, after: 7) == ["旅行/清水寺.jpg": [Self.photo.path]])
    }

    /// A date of TIFF can be that of the last change. It is enough to hide a photo, and not to give it a record.
    @Test(arguments: [false, true], [false, true])
    func givesNoRecordByADateOfTIFF(ofThePhoto: Bool, seenToGo: Bool) async throws {
        let mac = try await start(ofThePhoto ? .changedAt(5) : .at(5))
        try remove(Self.photo.path, in: mac)
        if seenToGo { #expect(try await looks(mac).isEmpty) }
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

    /// Another photo with this name and this second went before, of whose file the list has nothing any more.
    @Test func givesNothingWhereAnotherPhotoWentBefore() async throws {
        let mac = try await start(beside: ["備份/a.jpg": 60])
        try mac.library.change(["備份/a.jpg"], at: at(20)) { $1.rating = 1 }
        _ = try await looks(mac, after: 0.01)
        try remove("備份/a.jpg", in: mac)
        #expect(try await looks(mac, after: 0.02) == [:])
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)

        #expect(try await looks(mac, after: 0.03) == ["旅行/a.jpg": [Self.photo.path]])
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }

    /// The photo was moved and then deleted, and another one is where it was first, as its identifier says. That is edited and
    /// moved much later.
    @Test func givesNothingToThePhotoAtItsFirstPlace() async throws {
        let mac = try await start()
        try move(Self.photo.path, to: "京都/a.jpg", in: mac)
        #expect(try await looks(mac, after: 0.1).isEmpty)
        #expect(try values(of: "京都/a.jpg", in: mac) == Self.values)
        try remove("京都/a.jpg", in: mac)
        try put(Self.photo.path, .at(7), width: 60, in: mac)
        #expect(try await looks(mac, after: 1).isEmpty)
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", .at(7), width: 40, in: mac)

        #expect(try await looks(mac, after: 5).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == nil)
    }

    /// Either of two unchanged copies is more likely to be the photo.
    @Test func givesNothingWhereACopyCouldBeThePhoto() async throws {
        let mac = try await start()
        let old = mac.folder.appendingPathComponent(Self.photo.path)
        let copies = ["家/x.jpg", "家/y.jpg"]
        for copy in copies {
            try FileManager.default.copyItem(at: old, to: mac.folder.appendingPathComponent(copy))
        }
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)

        let looks = try await looks(mac)
        #expect(looks == Dictionary(uniqueKeysWithValues: (copies + ["旅行/a.jpg"]).map { ($0, [Self.photo.path]) }))
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }

    // MARK: - What exiftool leaves

    /// Changes a picture as exiftool does, which leaves what it was beside it as `a.jpg_original`.
    private func editWithExiftool(_ path: String, width: Int, in device: DeviceFolder) throws {
        try move(path, to: path + "_original", in: device)
        try put(path, width: width, in: device)
    }

    /// Also where the photo is moved alone.
    @Test(arguments: [false, true]) func knowsAPhotoThatExiftoolEdited(isMovedAlone: Bool) async throws {
        let mac = try await start()
        try editWithExiftool(Self.photo.path, width: 40, in: mac)
        try move(Self.photo.path, to: "旅行/a.jpg", in: mac)
        if !isMovedAlone { try move("匯入/a.jpg_original", to: "旅行/a.jpg_original", in: mac) }

        #expect(try await looks(mac, after: 1).isEmpty)
        #expect(try values(of: "旅行/a.jpg", in: mac) == Self.values && values(of: Self.photo, in: mac) == nil)
    }

    /// It stays private when exiftool changes it once more, days after the photo went.
    @Test func hidesAnEditedPhotoThatExiftoolChangesLater() async throws {
        let mac = try await start()
        try remove(Self.photo.path, in: mac)
        try put("旅行/清水寺.jpg", width: 40, in: mac)
        #expect(try await looks(mac, after: 1) == ["旅行/清水寺.jpg": [Self.photo.path]])
        try editWithExiftool("旅行/清水寺.jpg", width: 45, in: mac)

        for days in [9, 12] {
            #expect(try await looks(mac, after: Double(days)) == ["旅行/清水寺.jpg": [Self.photo.path]])
        }
    }

    /// Two others of the photo's second were there all along, and one of them has its name.
    @Test func givesNothingToOthersThatExiftoolEdited() async throws {
        let mac = try await start(beside: ["修圖/a.jpg": 60, "精選/c.jpg": 50])
        try remove(Self.photo.path, in: mac)
        try editWithExiftool("修圖/a.jpg", width: 65, in: mac)
        try editWithExiftool("精選/c.jpg", width: 55, in: mac)

        #expect(try await looks(mac, after: 2) == ["修圖/a.jpg": [Self.photo.path]])
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }

    /// Another photo with this name and this second was edited and moved too.
    @Test func givesNothingWhereExiftoolEditedAnotherOneThatWent() async throws {
        let mac = try await start(beside: ["備份/a.jpg": 60])
        try editWithExiftool("備份/a.jpg", width: 65, in: mac)
        try remove("備份/a.jpg", in: mac)
        try remove(Self.photo.path, in: mac)
        try put("旅行/a.jpg", width: 40, in: mac)

        #expect(try await looks(mac) == ["旅行/a.jpg": [Self.photo.path]])
        #expect(try values(of: Self.photo, in: mac) == Self.values)
    }

    // MARK: - A folder that lists nothing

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
