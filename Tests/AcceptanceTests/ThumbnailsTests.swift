import Foundation
import PhotocaseCore
import Testing

/// One thumbnail for each item.
@Suite struct ThumbnailsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    @Test(arguments: [(800, 600, 400, 300), (600, 1200, 200, 400), (80, 60, 80, 60)])
    func PHOTOLIST_13_1_isAtMost400PixelsAndNeverLarger(
        width: Int, height: Int, thumbnailWidth: Int, thumbnailHeight: Int
    ) async throws {
        try folder.image("a.png", .blue, width: width, height: height)

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.png"))

        #expect(thumbnail.isJPEG)
        #expect(thumbnail.width == thumbnailWidth && thumbnail.height == thumbnailHeight)
        #expect(thumbnail.color == .blue)
    }

    @Test func PHOTOLIST_13_1_isStoredUpright() async throws {
        try folder.image("a.jpg", .blue, width: 800, height: 600, redCorner: true, stating: Stated(orientation: 6))

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.jpg"))

        #expect(thumbnail.width == 300 && thumbnail.height == 400)
        #expect(thumbnail.orientation == 1)
        #expect(thumbnail.quarters == [.blue, .red, .blue, .blue])
    }

    @Test func PHOTOLIST_13_1_showsAFrameOfAVideoUpright() async throws {
        try folder.fixture("phone.mov", to: "a.mov")

        let thumbnail = try #require(try await folder.refresh().thumbnail("a.mov"))

        #expect(thumbnail.isJPEG)
        #expect(thumbnail.width == 48 && thumbnail.height == 64)
        #expect(thumbnail.orientation == 1)
    }

    @Test func PHOTOLIST_13_1_isOneForAnItemOfSeveralFiles() async throws {
        try folder.image("a.jpg", .red)
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.image("b.png", .blue)

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.jpg")?.color == .red)
        #expect(after.thumbnail("b.png")?.color == .blue)
        #expect(folder.thumbnailFiles.count == 2)
    }

    @Test func PHOTOLIST_13_1_goesWithItsPhoto() async throws {
        try folder.image("a.png", .red)
        try folder.image("b.png", .blue)
        try await folder.refresh()
        #expect(folder.thumbnailFiles.count == 2)
        try folder.remove("a.png")

        let after = try await folder.refresh()

        #expect(folder.thumbnailFiles.count == 1)
        #expect(after.thumbnail("b.png")?.color == .blue)
    }
}
