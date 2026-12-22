import Foundation
import PhotocaseCore
import Testing

/// What is read from a photo or a video, and what the list says where that cannot be done.
@Suite struct PhotoFactsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// When the files that state no date were last modified. In the time zones of the tests, the day is another one
    /// than in UTC (`scripts/check.sh`).
    let modified = utc("2026-03-05T20:15:30.000Z")

    // MARK: - Size in pixels, duration, and camera

    @Test func PHOTOLIST_3_1_turnsThePixelsOfAPhotoAsItIsShown() async throws {
        try folder.image("turned.jpg", width: 800, height: 600, stating: Stated(orientation: 6))
        try folder.image("plain.jpg", width: 800, height: 600)

        let list = try await folder.refresh().list

        let turned = try #require(list["turned.jpg"])
        #expect(turned.width == 600 && turned.height == 800)
        #expect(turned.duration == nil)
        #expect(turned.contents == .read)
        let plain = try #require(list["plain.jpg"])
        #expect(plain.width == 800 && plain.height == 600)
    }

    @Test func PHOTOLIST_3_1_turnsThePixelsOfAVideoAndReadsItsDuration() async throws {
        try folder.fixture("phone.mov", to: "IMG_0001.MOV")

        let item = try #require(try await folder.refresh().list["IMG_0001.MOV"])

        #expect(item.width == 48 && item.height == 64)
        #expect(abs(try #require(item.duration) - 1.5) < 0.05)
        #expect(item.contents == .read)
    }

    @Test func PHOTOLIST_3_1_namesTheCameraOnce() async throws {
        try folder.image("a.jpg", stating: Stated(maker: "Apple", model: "iPhone 15 Pro"))
        try folder.image("b.jpg", stating: Stated(maker: "Canon", model: "Canon EOS R5"))
        try folder.fixture("phone.mov", to: "c.mov")
        try folder.image("d.jpg")
        try folder.image("e.jpg", stating: Stated(maker: "samsung", model: "SAMSUNG SM-G991B"))

        let list = try await folder.refresh().list

        #expect(list["a.jpg"]?.camera == "Apple iPhone 15 Pro")
        #expect(list["b.jpg"]?.camera == "Canon EOS R5")
        #expect(list["c.mov"]?.camera == "Apple iPhone 15 Pro")
        #expect(try #require(list["d.jpg"]).camera == nil)
        #expect(list["e.jpg"]?.camera == "SAMSUNG SM-G991B")
    }

    // MARK: - Dates

    @Test(arguments: ["+09:00", nil])
    func PHOTOLIST_4_1_keepsThePhotosOwnClock(zone: String?) async throws {
        try folder.image(
            "a.jpg",
            stating: Stated(original: "2026:08:14 23:30:05", originalZone: zone, tiffDate: "2026:09:01 08:00:00"),
            modified: modified)

        let item = try #require(try await folder.refresh().list["a.jpg"])

        #expect(item.taken == DateTaken(time: local(23, 30, 5), source: .photo))
    }

    @Test func PHOTOLIST_4_1_takesTheTIFFDateWhereThereIsNoOriginalOne() async throws {
        try folder.image("a.jpg", stating: Stated(tiffDate: "2026:09:01 08:00:00"), modified: modified)

        let item = try #require(try await folder.refresh().list["a.jpg"])

        let time = LocalTime(year: 2026, month: 9, day: 1, hour: 8, minute: 0, second: 0)
        #expect(item.taken == DateTaken(time: time, source: .photo))
    }

    @Test func PHOTOLIST_4_1_takesTheClockOfThePlaceFromAVideo() async throws {
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.setModified("a.mov", modified)

        let item = try #require(try await folder.refresh().list["a.mov"])

        #expect(item.taken == DateTaken(time: local(23, 30, 0), source: .photo))
    }

    @Test func PHOTOLIST_4_1_turnsAVideosUTCIntoTheTimeOfTheDevice() async throws {
        try folder.fixture("utc.mp4", to: "a.mp4")
        try folder.setModified("a.mp4", modified)

        let item = try #require(try await folder.refresh().list["a.mp4"])

        let time = onThisDevice(utc("2026-08-14T17:05:00.000Z"))
        #expect(item.taken == DateTaken(time: time, source: .photo))
    }

    /// The second refresh is in a process of its own, so that no other test sees another time zone.
    @Test func PHOTOLIST_4_1_keepsTheDatesThatADeviceInAnotherTimeZoneRecorded() async throws {
        try folder.image("a.png", modified: modified)
        try folder.fixture("clip.mkv", to: "b.mkv")
        try folder.setModified("b.mkv", modified)
        try folder.fixture("utc.mp4", to: "c.mp4")
        try folder.photo("d.jpg", bytes: 1200)
        try folder.setModified("d.jpg", modified)
        let before = try await folder.refresh().list
        #expect(before.items.count == 4)
        #expect(before["a.png"]?.taken == DateTaken(time: onThisDevice(modified), source: .file))
        let cache = folder.cacheState

        let here = TimeZone.current.secondsFromGMT()
        // In TZ, "UTC+4" is four hours behind UTC: some hours away from here, wherever that is.
        let elsewhere = here > 0 ? "UTC+4" : "UTC-9"
        await #expect(processExitsWith: .success) {
            [path = folder.url.path as String, here = here as Int, elsewhere = elsewhere as String] in
            setenv("TZ", elsewhere, 1)
            tzset()
            #expect(TimeZone.current.secondsFromGMT() != here)
            var library = try Library.open(URL(fileURLWithPath: path), as: iPhone)
            try await library.refresh()
        }

        #expect(try folder.library().photoList() == before)
        #expect(folder.cacheState == cache)
    }

    @Test func PHOTOLIST_4_1_takesTheFilesTimeWhereNoDateIsStated() async throws {
        try folder.image("a.png", modified: modified)
        try folder.fixture("nodate.mp4", to: "b.mp4")
        try folder.setModified("b.mp4", modified)
        try folder.fixture("clip.mkv", to: "c.mkv")
        try folder.setModified("c.mkv", modified)
        try folder.image("d.jpg", stating: Stated(original: "0000:00:00 00:00:00"), modified: modified)

        let list = try await folder.refresh().list

        let expected = DateTaken(time: onThisDevice(modified), source: .file)
        #expect(
            Dictionary(uniqueKeysWithValues: list.items.map { ($0.photo.path, $0.taken) }) == [
                "a.png": expected, "b.mp4": expected, "c.mkv": expected, "d.jpg": expected,
            ])
    }

    @Test func PHOTOLIST_4_1_takesTheFilesTimeWhereAVideoStatesAYearPast9999() async throws {
        try folder.fixture("utc.mp4", to: "a.mp4")
        // In the year 36746.
        try folder.stateVideoCreated("a.mp4", secondsSince1904: 1 << 40)
        try folder.setModified("a.mp4", modified)

        let list = try await folder.refresh().list

        let item = try #require(list["a.mp4"])
        #expect(item.contents == .read)
        #expect(item.taken == DateTaken(time: onThisDevice(modified), source: .file))
        #expect(try folder.library().photoList() == list)
    }

    // MARK: - Places

    @Test func PHOTOLIST_5_1_recordsWhereAPhotoWasTaken() async throws {
        try folder.image("south.jpg", stating: Stated(place: (33.9, "S", 151.2, "E")))
        try folder.image("west.jpg", stating: Stated(place: (40.7, "N", 74.0, "W")))
        try folder.fixture("phone.mov", to: "video.mov")
        try folder.image("none.jpg")

        let list = try await folder.refresh().list

        func isAt(_ path: String, _ latitude: Double, _ longitude: Double) throws -> Bool {
            let place = try #require(list[path]?.place, "\(path) has no coordinates")
            return abs(place.latitude - latitude) < 0.0001 && abs(place.longitude - longitude) < 0.0001
        }
        #expect(try isAt("south.jpg", -33.9, 151.2))
        #expect(try isAt("west.jpg", 40.7, -74.0))
        #expect(try isAt("video.mov", 35.6586, 139.7454))
        #expect(try #require(list["none.jpg"]).place == nil)
    }

    // MARK: - Files that cannot be opened
    //
    // Which formats and codecs are supported is the system's answer. These hold on macOS 27; a runner with another
    // system can change them.

    @Test func PHOTOLIST_10_1_listsVideosOfAFormatTheSystemDoesNotSupport() async throws {
        let size = try folder.fixture("clip.mkv", to: "旅行/a.mkv")
        try folder.setModified("旅行/a.mkv", modified)
        try folder.fixture("clip.webm", to: "旅行/b.webm")
        try folder.library().set("旅行/a.mkv", at: at("09:00")) { $0.rating = 4 }

        let after = try await folder.refresh()

        let expected = PhotoItem(
            photo: "旅行/a.mkv", files: ["a.mkv"], kind: .video, format: "mkv", size: size,
            contents: .unsupportedFormat, taken: DateTaken(time: onThisDevice(modified), source: .file),
            playback: .unsupportedFormat, record: .values(RecordValues(rating: 4)))
        #expect(after.list["旅行/a.mkv"] == expected)
        let webm = try #require(after.list["旅行/b.webm"])
        #expect(webm.contents == .unsupportedFormat)
        #expect(webm.width == nil && webm.height == nil && webm.duration == nil)
        #expect(webm.taken?.source == .file)
        #expect(after.library.thumbnail(of: webm) == nil)
        #expect(after.library.thumbnail(of: expected) == nil)
    }

    @Test func PHOTOLIST_10_1_knowsAFormatWithoutSupportByItsNameAlone() async throws {
        let supported = [
            "jpg", "jpeg", "heic", "heif", "hif", "png", "apng", "tif", "tiff", "gif", "webp", "avif", "jxl", "bmp",
            "psd", "dng", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "mov", "mp4", "m4v", "3gp", "3g2", "avi",
            "mpg", "mpeg", "mts", "m2ts",
        ]
        let others = ["mkv", "webm", "wmv", "flv"]
        for name in supported + others {
            try folder.photo("\(name).\(name)", bytes: 1200)
            try folder.setModified("\(name).\(name)", modified)
        }
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(folder.contents)

        let list = try await folder.refresh(in: drive).list

        #expect(list.items.count == 37)
        #expect(supported.filter { list["\($0).\($0)"]?.contents != .pending } == [])
        for name in others {
            let item = try #require(list["\(name).\(name)"])
            #expect(item.contents == .unsupportedFormat, "\(name)")
            #expect(item.playback == .unsupportedFormat, "\(name)")
            #expect(item.taken == DateTaken(time: onThisDevice(modified), source: .file), "\(name)")
        }
    }

    // The system has no type for this extension, and reads the file.
    @Test func PHOTOLIST_10_1_readsAnAPNG() async throws {
        try folder.image("a.png")
        try folder.move("a.png", to: "a.apng")

        let after = try await folder.refresh()

        let item = try #require(after.list["a.apng"])
        #expect(item.contents == .read)
        #expect(item.width == 80 && item.height == 60)
        #expect(after.thumbnail("a.apng")?.color == .red)
    }

    @Test func PHOTOLIST_10_1_listsDamagedFiles() async throws {
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.mp4", bytes: 1200)

        let after = try await folder.refresh()

        #expect(after.list.paths == ["a.jpg", "b.mp4"])
        for item in after.list.items {
            #expect(item.contents == .damaged)
            #expect(item.size == 1200)
            #expect(item.width == nil && item.height == nil && item.duration == nil)
            #expect(item.taken?.source == .file)
            #expect(after.library.thumbnail(of: item) == nil)
        }
    }

    // The system opens these, and finds nothing in them.
    @Test(arguments: ["a.mpg", "b.mts"])
    func PHOTOLIST_10_1_listsAnEmptyVideoAsDamaged(name: String) async throws {
        try folder.photo(name, bytes: 0)

        let after = try await folder.refresh()

        let item = try #require(after.list[name])
        #expect(item.contents == .damaged)
        #expect(item.playback == .damaged)
        #expect(item.size == 0)
        #expect(item.width == nil && item.height == nil && item.duration == nil)
        #expect(after.library.thumbnail(of: item) == nil)
    }

    // MARK: - Whether a video plays

    @Test(arguments: ["phone.mov", "nodate.mp4"])
    func PHOTOLIST_11_1_reportsAVideoThatPlays(fixture: String) async throws {
        try folder.fixture(fixture, to: fixture)

        let item = try #require(try await folder.refresh().list[fixture])

        #expect(item.playback == .plays)
    }

    // The system calls the last of these playable, and cannot decode a frame of it.
    @Test(arguments: [("vp9.mp4", "vp09"), ("hev1.mp4", "hev1"), ("h264-10bit.mp4", "avc1")])
    func PHOTOLIST_11_1_namesTheCodecThatTheSystemCannotDecode(fixture: String, codec: String) async throws {
        try folder.fixture(fixture, to: fixture)

        let item = try #require(try await folder.refresh().list[fixture])

        #expect(item.playback == .unsupportedCodec(codec))
        #expect(item.contents == .read)
        #expect(item.width == 64 && item.height == 48)
        #expect(abs(try #require(item.duration) - 1.5) < 0.05)

        // The cache has to hold enough for the same answer, without the file.
        #expect(try folder.library().photoList()?[fixture] == item)
        #expect(try await folder.refresh().list[fixture] == item)
    }

    @Test func PHOTOLIST_11_1_saysThatAVideoThatWasBrokenOffIsDamaged() async throws {
        try folder.fixture("utc.mp4", to: "a.mp4")
        let whole = try #require(folder.data("a.mp4"))
        // The header comes first in this file, and is whole. The first picture is not.
        try whole.prefix(whole.count * 60 / 100).write(to: folder.url.appendingPathComponent("a.mp4"))

        let after = try await folder.refresh()

        let item = try #require(after.list["a.mp4"])
        #expect(item.width == 64 && item.height == 48)
        #expect(abs(try #require(item.duration) - 1.5) < 0.05)
        #expect(after.library.thumbnail(of: item) == nil)
        #expect(item.playback == .damaged)
    }

    @Test func PHOTOLIST_11_1_tellsAFormatWithoutSupportFromADamagedFile() async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        try folder.fixture("clip.webm", to: "b.webm")
        try folder.photo("c.mp4", bytes: 1200)
        try folder.image("d.jpg")

        let list = try await folder.refresh().list

        #expect(list["a.mkv"]?.playback == .unsupportedFormat)
        #expect(list["b.webm"]?.playback == .unsupportedFormat)
        #expect(list["c.mp4"]?.playback == .damaged)
        #expect(try #require(list["d.jpg"]).playback == nil)
    }
}
