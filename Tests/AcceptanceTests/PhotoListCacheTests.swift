import Foundation
import PhotocaseCore
import Testing

/// The photo list and the thumbnails as files of the library.
@Suite struct PhotoListCacheTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A library with some of everything: photos, videos, records, settings, and a tag list.
    func fillLibrary() throws {
        try folder.image("封面.png", .blue, width: 800, height: 600)
        try folder.image("旅行/a.jpg", .red, stating: Stated(original: "2026:08:14 23:30:05", maker: "Apple"))
        try folder.fixture("phone.mov", to: "旅行/a.mov")
        try folder.fixture("nodate.mp4", to: "旅行/b.mp4")
        try folder.fixture("clip.mkv", to: "旅行/c.mkv")
        try folder.fixture("tagged.jpg", to: "旅行/d.jpg")
        try folder.write(#"{"folderRule": "{yyyy}",   "x-agent": 1}"#, to: settingsFile)
        try folder.write(#"{"tags": ["待整理"],   "x-note": 1}"#, to: tagListFile)
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = ["待整理"] }
    }

    /// What each item's thumbnail shows. An item without one is left out.
    func thumbnails(_ refreshed: Refreshed) -> [String: Thumbnail] {
        var result: [String: Thumbnail] = [:]
        for path in refreshed.list.paths {
            result[path] = refreshed.thumbnail(path)
        }
        return result
    }

    // MARK: - Where the cache is

    @Test(arguments: [iPhone, nil])
    func PHOTOLIST_14_1_givesTheListToWhoeverOpensTheLibrary(device: Device?) async throws {
        try fillLibrary()
        let refreshed = try await folder.refresh()
        try #require(refreshed.list.items.count == 5)
        for path in ["封面.png", "旅行/a.jpg", "旅行/b.mp4", "旅行/d.jpg"] {
            try folder.markNotRead(path)
        }

        let opened = try folder.library(as: device)
        let list = try #require(try opened.photoList())

        #expect(list == refreshed.list)
        for path in ["封面.png", "旅行/a.jpg", "旅行/b.mp4", "旅行/d.jpg"] {
            #expect(Thumbnail(opened.thumbnail(of: try #require(list[path]))) != nil, "\(path)")
            if TestFolder.showsReads() {
                #expect(!folder.wasRead(path), "\(path) was read")
            }
        }
    }

    @Test func PHOTOLIST_14_1_keepsNothingElseInTheCache() async throws {
        try fillLibrary()

        try await folder.refresh()

        let cache = folder.contents.filter { $0.hasPrefix(cacheFolder + "/") && !$0.hasSuffix("/") }
        #expect(cache.subtracting(folder.thumbnailFiles) == [photoListFile])
        #expect(folder.thumbnailFiles.count == 4)
        #expect(folder.json(photoListFile)?["format"] is Int)
    }

    @Test func PHOTOLIST_14_1_hasNoListBeforeTheFirstRefresh() async throws {
        try folder.image("封面.png")
        let library = try folder.library()

        #expect(try library.photoList() == nil)
        #expect(folder.contents == ["封面.png"])

        try await folder.refresh()
        #expect(try library.photoList()?.paths == ["封面.png"])
    }

    // MARK: - Building it again

    @Test func PHOTOLIST_15_1_buildsADeletedCacheAgainWithNothingLost() async throws {
        try fillLibrary()
        let before = try await folder.refresh()
        try #require(before.list.items.count == 5)
        let (shown, others) = (thumbnails(before), folder.filesOutsideCache)
        try #require(shown.count == 4)
        try folder.remove(cacheFolder)

        let after = try await folder.refresh()

        #expect(after.list.paths == before.list.paths)
        for path in before.list.paths {
            #expect(after.list[path] == before.list[path], "\(path)")
        }
        #expect(thumbnails(after) == shown)
        #expect(folder.filesOutsideCache == others)
        #expect(try folder.library().photoList() == after.list)
    }

    @Test func PHOTOLIST_15_1_makesDeletedThumbnailsAgain() async throws {
        try fillLibrary()
        let shown = thumbnails(try await folder.refresh())
        try #require(shown.count == 4)
        try folder.remove(thumbnailsFolder)

        let after = try await folder.refresh()

        #expect(thumbnails(after) == shown)
    }

    @Test(arguments: [#"{"items": ["#, "[]", "another format"])
    func PHOTOLIST_15_1_takesNothingFromAListItCannotUse(text: String) async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.image("a.jpg", .red, width: 80, height: 60, bytes: 20_000, modified: modified)
        let before = try await folder.refresh()
        try #require(before.list["a.jpg"]?.width == 80)
        if text == "another format" {
            var list = try #require(folder.json(photoListFile))
            list["format"] = 9999
            try folder.write(jsonText(list), to: photoListFile)
        } else {
            try folder.write(text, to: photoListFile)
        }
        // Only a list that is built again shows this photo: its size and its time are those of the old one.
        try folder.image("a.jpg", .blue, width: 60, height: 80, bytes: 20_000, modified: modified)

        #expect(try folder.library().photoList() == nil)
        let after = try await folder.refresh()

        let item = try #require(after.list["a.jpg"])
        #expect(item.width == 60 && item.height == 80)
        #expect(after.report.upToDate.unreadable.isEmpty)
        #expect(try folder.library().photoList() == after.list)
    }

    @Test func PHOTOLIST_15_1_doesNotKeepTheThumbnailOfAPhotoReplacedMeanwhile() async throws {
        try folder.image("a.png", .red, modified: utc("2026-03-05T20:15:30.000Z"))
        try #require(try await folder.refresh().thumbnail("a.png")?.color == .red)
        try folder.remove(photoListFile)
        try folder.image("a.png", .blue, modified: utc("2026-03-06T20:15:30.000Z"))

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.png")?.color == .blue)
    }

    // MARK: - Versions that a cloud drive keeps

    @Test func PHOTOLIST_16_1_removesTheOtherVersionsOfAListAndOfAThumbnail() async throws {
        try folder.image("a.png", .red)
        try await folder.refresh()
        let text = try #require(folder.text(photoListFile))
        let thumbnail = try #require(folder.thumbnailFiles.first)
        let drive = TestCloudDrive(folder)
        drive.keep(text.replacingOccurrences(of: "a.png", with: "b.png"), asVersion: "v1", of: photoListFile)
        drive.keep("another thumbnail", asVersion: "v2", of: thumbnail)

        let after = try await folder.refresh(in: drive)

        #expect(after.list.paths == ["a.png"])
        #expect(after.thumbnail("a.png")?.color == .red)
        #expect(drive.versions(of: photoListFile).isEmpty)
        #expect(drive.versions(of: thumbnail).isEmpty)
    }

    @Test func PHOTOLIST_16_1_removesAVersionThatCannotBeRead() async throws {
        try folder.image("a.png", .red)
        try await folder.refresh()
        let drive = TestCloudDrive(folder)
        drive.keep(#"{"items": ["#, asVersion: "v1", of: photoListFile)

        let after = try await folder.refresh(in: drive)

        #expect(after.list.paths == ["a.png"])
        #expect(drive.versions(of: photoListFile).isEmpty)
        #expect(after.report.upToDate.unreadable.isEmpty)
    }

    // MARK: - Nothing changed

    @Test func PHOTOLIST_25_1_doesNotWriteTheCacheWhenNothingChanged() async throws {
        try fillLibrary()
        try folder.photo("壞掉的.jpg", bytes: 1200)
        try folder.image("雲端.jpg")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["雲端.jpg"])
        try await folder.refresh(in: drive)
        let before = folder.cacheState
        try #require(before[photoListFile] != nil && before.count == 5)

        try await folder.refresh(as: iPhone, in: drive)

        #expect(folder.cacheState == before)
    }
}
