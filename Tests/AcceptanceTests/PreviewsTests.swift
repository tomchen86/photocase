import Foundation
import PhotocaseCore
import Testing

/// The small pictures that an agent looks at in the place of the photos.
@Suite struct PreviewsTests {
    let folder: TestFolder
    /// Stands in for the tool's folder in this Mac's caches.
    let cache: TestFolder

    init() throws {
        folder = try TestFolder()
        cache = try TestFolder()
    }

    /// The previews of the unfiled items, by the paths of the items.
    func previews(_ areAskedFor: Bool = true) async throws -> [String: Preview] {
        var library = try folder.library()
        let items = try await library.list(.unfiled, previews: areAskedFor, cache: cache.url)
        let previews = items.compactMap { item in item.details.map { (item.photo.path, $0.preview) } }
        return Dictionary(previews, uniquingKeysWith: { first, _ in first })
    }

    @Test func ORGANIZE_17_1_showsPhotosUprightAndWhole() async throws {
        try folder.image("wide.jpg", width: 1600, height: 1200)
        try folder.image("tall.png", width: 900, height: 1800)
        try folder.image("small.jpg", width: 80, height: 60)
        try folder.image(
            "turned.jpg", .blue, width: 1600, height: 1200, redCorner: true, stating: Stated(orientation: 6))
        try folder.fixture("phone.mov", to: "phone.mov")

        let previews = try await previews()

        let sizes = [
            "wide.jpg": (768, 576), "tall.png": (384, 768), "small.jpg": (80, 60), "turned.jpg": (576, 768),
            "phone.mov": (48, 64),
        ]
        #expect(previews.count == sizes.count)
        for (path, size) in sizes {
            let file = try #require(previews[path]?.file, "\(path)")
            let picture = try #require(Thumbnail(file), "\(path)")
            #expect(picture.isJPEG && picture.orientation == 1, "\(path)")
            #expect((picture.width, picture.height) == size, "\(path)")
            let folders = [file, cache.url].map { $0.resolvingSymlinksInPath().path }
            #expect(folders[0].hasPrefix(folders[1] + "/"), "\(path)")
        }
        #expect(Thumbnail(previews["turned.jpg"]?.file)?.quarters == [.blue, .red, .blue, .blue])
        // The library holds what a refresh writes, and nothing else.
        let contents = folder.contents
        try await folder.refresh()
        #expect(folder.contents == contents)
        #expect(!contents.contains { $0.contains("preview") })
    }

    @Test func ORGANIZE_17_1_makesAPreviewOnceAndAnotherOfAnotherPhoto() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.image("a.jpg", .red, modified: modified)

        let first = try #require(try await previews()["a.jpg"]?.file)
        #expect(Thumbnail(first)?.color == .red)
        let numbers = cache.fileNumbers
        let second = try await previews()["a.jpg"]?.file
        #expect(second == first)
        #expect(cache.fileNumbers == numbers)

        try folder.image("a.jpg", .blue, modified: modified.addingTimeInterval(60))
        #expect(Thumbnail(try await previews()["a.jpg"]?.file)?.color == .blue)
    }

    @Test func ORGANIZE_17_1_givesNoPreviewOfAnotherLibrary() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        let other = try TestFolder()
        try folder.image("a.png", .red)
        try other.image("a.png", .blue)
        // Both of one size: what comes after the end of a PNG is not read.
        let pictures = [try #require(folder.data("a.png")), try #require(other.data("a.png"))]
        let size = 1 + max(pictures[0].count, pictures[1].count)
        for (library, picture) in zip([folder, other], pictures) {
            let file = library.url.appendingPathComponent("a.png")
            try (picture + Data(count: size - picture.count)).write(to: file)
            try library.setModified("a.png", modified)
        }

        #expect(Thumbnail(try await previews()["a.png"]?.file)?.color == .red)
        var library = try other.library()
        let items = try await library.list(.unfiled, cache: cache.url)
        #expect(Thumbnail(items.first?.details?.preview.file)?.color == .blue)
    }

    @Test func ORGANIZE_17_1_saysWhyThereIsNoPreview() async throws {
        try folder.fixture("clip.mkv", to: "clip.mkv")
        try folder.photo("damaged.jpg", bytes: 1200)
        try folder.image("a.png")

        let with = try await previews()
        let without = try await previews(false)

        #expect(with.filter { $0.key != "a.png" } == ["clip.mkv": .cannotOpen, "damaged.jpg": .cannotOpen])
        #expect(with["a.png"]?.file != nil)
        #expect(without.count == 3)
        #expect(without["a.png"] == .notAskedFor)
    }
}
