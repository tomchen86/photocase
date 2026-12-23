import Foundation
import ImageIO
import PhotocaseCore
import Testing

/// One thumbnail for each item.
@Suite struct ThumbnailsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    @Test(arguments: [(800, 600, 400, 300), (600, 1200, 200, 400), (80, 60, 80, 60)])
    func PHOTOLIST_13_2_has400PixelsOrThePhotosOwnSize(
        width: Int, height: Int, thumbnailWidth: Int, thumbnailHeight: Int
    ) async throws {
        try folder.image("a.png", .blue, width: width, height: height)

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.png"))

        #expect(thumbnail.isJPEG)
        #expect(thumbnail.width == thumbnailWidth && thumbnail.height == thumbnailHeight)
        #expect(thumbnail.color == .blue)
    }

    @Test func PHOTOLIST_13_2_isNotTheSmallOneThatThePhotoCarries() async throws {
        try folder.image("a.jpg", .blue, width: 1600, height: 1200, ownThumbnail: true)
        let file = folder.url.appendingPathComponent("a.jpg") as CFURL
        let source = try #require(CGImageSourceCreateWithURL(file, nil))
        // What a core gets that takes the small one where there is one.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true, kCGImageSourceThumbnailMaxPixelSize: 400,
        ]
        let carried = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
        try #require(carried.width == 160 && carried.height == 120)

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.jpg"))

        #expect(thumbnail.width == 400 && thumbnail.height == 300)
    }

    @Test func PHOTOLIST_13_2_isStoredUpright() async throws {
        try folder.image("a.jpg", .blue, width: 800, height: 600, redCorner: true, stating: Stated(orientation: 6))

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.jpg"))

        #expect(thumbnail.width == 300 && thumbnail.height == 400)
        #expect(thumbnail.orientation == 1)
        #expect(thumbnail.quarters == [.blue, .red, .blue, .blue])
    }

    @Test func PHOTOLIST_13_2_showsAFrameOfAVideoUpright() async throws {
        try folder.fixture("phone.mov", to: "a.mov")

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.mov"))

        #expect(thumbnail.isJPEG)
        #expect(thumbnail.width == 48 && thumbnail.height == 64)
        #expect(thumbnail.orientation == 1)
        // The middle of each quarter hardly changes in this video, so any frame will do.
        let frame = try await folder.firstFrame("a.mov")
        #expect(thumbnail.shows(frame), "the thumbnail has \(thumbnail.samples), the video \(frame)")
    }

    @Test func PHOTOLIST_13_2_isOneForAnItemOfSeveralFiles() async throws {
        try folder.image("a.jpg", .red)
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.image("b.png", .blue)

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.jpg")?.color == .red)
        #expect(after.thumbnail("b.png")?.color == .blue)
        #expect(folder.thumbnailFiles.count == 2)
    }

    /// Another device's thumbnail of a video that this one cannot decode. That of a video that it can decode stands
    /// for it: the other video then takes the first one's place, with the same size and modification time.
    @Test func PHOTOLIST_13_2_staysWhereThisDeviceCannotDecodeTheVideo() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.fixture("nodate.mp4", to: "a.mp4")
        try folder.fillUpVideo("a.mp4", to: 60_000, modified: modified)
        let before = try await folder.refresh()
        let shown = try #require(before.thumbnail("a.mp4"))
        try folder.remove(try folder.photoListFile())
        try folder.remove("a.mp4")
        try folder.fixture("vp9.mp4", to: "a.mp4")
        try folder.fillUpVideo("a.mp4", to: 60_000, modified: modified)

        let after = try await folder.refresh()

        #expect(after.list["a.mp4"]?.playback == .unsupportedCodec("vp09"))
        #expect(after.thumbnail("a.mp4") == shown)
        #expect(folder.thumbnailFiles.count == 1)
    }

    /// Another device's thumbnail of a video that this one cannot decode comes after the list. That of a video that it can
    /// decode stands for it, made of a file with the same size and modification time.
    @Test func PHOTOLIST_13_2_comesFromAnotherDeviceAfterTheList() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.fixture("nodate.mp4", to: "a.mp4")
        try folder.fillUpVideo("a.mp4", to: 60_000, modified: modified)
        let shown = try #require(try await folder.refresh().thumbnail("a.mp4"))
        let file = try #require(folder.thumbnailFiles.first)
        let theirs = try Data(contentsOf: folder.url.appendingPathComponent(file))
        try folder.remove(cacheFolder)
        try folder.remove("a.mp4")
        try folder.fixture("vp9.mp4", to: "a.mp4")
        try folder.fillUpVideo("a.mp4", to: 60_000, modified: modified)
        try #require(try await folder.refresh().thumbnail("a.mp4") == nil)

        try FileManager.default.createDirectory(
            at: folder.url.appendingPathComponent(thumbnailsFolder), withIntermediateDirectories: true)
        try theirs.write(to: folder.url.appendingPathComponent(file))
        let cache = folder.cacheState
        let after = try await folder.refresh()

        #expect(after.list["a.mp4"]?.playback == .unsupportedCodec("vp09"))
        #expect(after.thumbnail("a.mp4") == shown)
        #expect(folder.cacheState == cache)

        try folder.move("a.mp4", to: "旅行/a.mp4")
        #expect(try await folder.refresh().thumbnail("旅行/a.mp4") == shown)
        #expect(folder.thumbnailFiles.count == 1)
    }

    @Test func PHOTOLIST_13_2_goesWithItsPhoto() async throws {
        try folder.image("a.png", .red)
        try folder.image("b.png", .blue)
        try await folder.refresh()
        #expect(folder.thumbnailFiles.count == 2)
        try folder.remove("a.png")

        let after = try await folder.refresh()

        #expect(folder.thumbnailFiles.count == 1)
        #expect(after.thumbnail("b.png")?.color == .blue)
    }

    @Test func PHOTOLIST_13_2_goesWithAPhotoThatWentTogetherWithTheList() async throws {
        try folder.image("a.png", .red)
        try folder.image("b.png", .blue)
        try await folder.refresh()
        #expect(folder.thumbnailFiles.count == 2)
        try folder.remove(try folder.photoListFile())
        try folder.remove("a.png")

        let after = try await folder.refresh()

        #expect(folder.thumbnailFiles.count == 1)
        #expect(after.thumbnail("b.png")?.color == .blue)
    }
}
