import Foundation
import Testing

@testable import PhotocaseCore

/// Refreshes of a library that somebody changes at the same time, or that another device refreshed.
@Suite final class RefreshTogetherTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let time = Date(timeIntervalSince1970: 1_770_000_000)

    init() throws { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }

    func file(_ path: String) -> URL { root.appendingPathComponent(path) }

    func put(_ fixture: String, at path: String, later seconds: Double = 0) throws {
        try FileManager.default.createDirectory(
            at: file(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: PhotocaseCoreTests.fixture(fixture)).write(to: file(path))
        try FileManager.default.setAttributes(
            [.modificationDate: time.addingTimeInterval(seconds)], ofItemAtPath: file(path).path)
    }

    /// Refreshes the library and gives its items by their paths. `meanwhile` runs once the folders are listed.
    @discardableResult
    func refresh(after done: Int = 0, _ meanwhile: @escaping @Sendable () -> Void = {}) async throws -> [String:
        PhotoItem]
    {
        var library = try Library.open(root)
        let report = try await library.refresh { if $0.done == done { meanwhile() } }
        return Dictionary(uniqueKeysWithValues: report.list.items.map { ($0.photo.path, $0) })
    }

    /// A photo with tags moves away, and one that carries nothing takes its place before it is read.
    @Test func doesNotTakeTheTagsOfOnePhotoForThoseOfAnother() async throws {
        try put("tagged.jpg", at: "a.jpg")
        try put("plain.jpg", at: "新/a.jpg", later: 60)
        try FileManager.default.createDirectory(at: file("舊"), withIntermediateDirectories: true)
        let moves = [(file("a.jpg"), file("舊/a.jpg")), (file("新/a.jpg"), file("a.jpg"))]
        try await refresh {
            for (from, to) in moves { try? FileManager.default.moveItem(at: from, to: to) }
        }
        #expect(try Library.open(root).record(of: "a.jpg") == nil)
        let items = try await refresh()
        #expect(items["a.jpg"]?.record == ItemRecord.none)
        let record = try #require(try Library.open(root).record(of: "舊/a.jpg"))
        #expect(!record.values.tags.isEmpty)
        #expect(record.size == items["舊/a.jpg"]?.size)
    }

    /// The app gives a tag once the refresh has listed the folders, and before it takes the photo's first record from the
    /// file. `other` has a record already in the second case, so that there is a tag file from the start.
    @Test(arguments: [false, true])
    func doesNotFailWhereAPhotoGetsATagBeforeItsFirstRecord(withATagFile: Bool) async throws {
        try put("tagged.jpg", at: "a.jpg")
        let app = try Library.open(root, as: Device(id: "app", name: "app"))
        if withATagFile {
            try put("plain.jpg", at: "other.jpg")
            try app.change(["other.jpg"]) { $1.rating = 3 }
        }
        let items = try await refresh {
            _ = try? app.change(["a.jpg"]) { $1.tags = ["地點|京都"] }
        }
        #expect(items["a.jpg"]?.record == .values(RecordValues(tags: ["地點|京都"])))
        #expect(try app.record(of: "a.jpg")?.values == RecordValues(tags: ["地點|京都"]))
        if withATagFile { #expect(items["other.jpg"]?.record == .values(RecordValues(rating: 3))) }
    }

    /// A photo without its records could show what its restricted tags hide.
    @Test func keepsTheRecordsOfAFolderThatIsMovedAwayMeanwhile() async throws {
        try put("tagged.jpg", at: "舊/a.jpg")
        let (from, to) = (file("舊"), file("新"))
        let items = try await refresh(after: 1) { try? FileManager.default.moveItem(at: from, to: to) }
        guard case .values(let values)? = items["舊/a.jpg"]?.record else {
            Issue.record("\(String(describing: items["舊/a.jpg"]?.record))")
            return
        }
        #expect(!values.tags.isEmpty)
    }

    @Test func givesTheThumbnailToBothPlacesThatAPhotoWasMovedTo() async throws {
        try put("plain.jpg", at: "a.jpg")
        try await refresh()
        try put("plain.jpg", at: "甲/a.jpg")
        try put("plain.jpg", at: "乙/a.jpg")
        try FileManager.default.removeItem(at: file("a.jpg"))
        let library = try Library.open(root)
        let last = try #require(try library.storedPhotoList())
        let files = KnownFiles(
            try PhotoFolders(in: library).files, last: last, thumbnails: try Thumbnails(in: library))
        #expect(files["甲/a.jpg"]?.origin?.isShared == true)
        let items = try await refresh()
        #expect(items.count == 2)
        for item in items.values { #expect(library.thumbnail(of: item) != nil) }
    }

    /// The drive brings the list before the photo, whose size is the same.
    @Test func givesNoThumbnailOfAnOlderStateOfThePhoto() async throws {
        try put("plain.jpg", at: "a.jpg")
        let item = try #require(try await refresh()["a.jpg"])
        let library = try Library.open(root)
        #expect(library.thumbnail(of: item) != nil)
        var newer = item
        newer.state.stamp?.modified += 60
        #expect(library.thumbnail(of: newer) == nil)
        #expect(newer == item)
    }

    /// Another device does not play `a.m4v`, and took `a.mp4` without having it. Here it is, and it is damaged.
    @Test func looksFirstIntoTheVideoThatAnotherDeviceChose() async throws {
        try put("utc.mp4", at: "a.m4v")
        try Data("no video".utf8).write(to: file("a.mp4"))
        try await refresh()
        let library = try Library.open(root)
        var list = try #require(try library.storedPhotoList())
        list.folders[0].items = [.init(main: "a.mp4", others: ["a.m4v"])]
        let index = try #require(list.folders[0].files.firstIndex { $0.name == "a.mp4" })
        list.folders[0].files[index].known = nil
        try library.write(list)
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
        #expect(try await refresh().keys.sorted() == ["a.m4v"])
    }
}
