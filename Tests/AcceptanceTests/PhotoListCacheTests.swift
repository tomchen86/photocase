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
    func PHOTOLIST_14_2_givesTheListToWhoeverOpensTheLibrary(device: Device?) async throws {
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

    @Test func PHOTOLIST_14_2_keepsNothingElseInTheCache() async throws {
        try fillLibrary()

        try await folder.refresh()

        let cache = folder.contents.filter { $0.hasPrefix(cacheFolder + "/") && !$0.hasSuffix("/") }
        #expect(cache.subtracting(folder.thumbnailFiles) == [try folder.photoListFile()])
        #expect(folder.thumbnailFiles.count == 4)
        #expect(folder.json(try folder.photoListFile()) != nil)
    }

    @Test func PHOTOLIST_14_2_hasNoListBeforeTheFirstRefresh() async throws {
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

    @Test(arguments: [#"{"items": ["#, "[]", "wrong values"])
    func PHOTOLIST_15_1_takesNothingFromADamagedList(text: String) async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.image("a.jpg", .red, width: 80, height: 60, bytes: 20_000, modified: modified)
        let before = try await folder.refresh()
        try #require(before.list["a.jpg"]?.width == 80)
        let file = try folder.photoListFile()
        if text == "wrong values" {
            let list = try #require(folder.json(file))
            try folder.write(jsonText(list.mapValues { _ in 5 }), to: file)
        } else {
            try folder.write(text, to: file)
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
        try folder.remove(try folder.photoListFile())
        try folder.image("a.png", .blue, modified: utc("2026-03-06T20:15:30.000Z"))

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.png")?.color == .blue)
    }

    // MARK: - Versions that a cloud drive keeps

    @Test func PHOTOLIST_16_2_removesTheOtherVersionsOfAListAndAsksForNoneOfAThumbnail() async throws {
        try folder.image("a.png", .red)
        try await folder.refresh()
        let photoListFile = try folder.photoListFile()
        let text = try #require(folder.text(photoListFile))
        let thumbnail = try #require(folder.thumbnailFiles.first)
        let drive = TestCloudDrive(folder)
        drive.keep(text.replacingOccurrences(of: "a.png", with: "b.png"), asVersion: "v1", of: photoListFile)
        drive.keep("another thumbnail", asVersion: "v2", of: thumbnail)

        let after = try await folder.refresh(in: drive)

        #expect(after.list.paths == ["a.png"])
        #expect(after.thumbnail("a.png")?.color == .red)
        #expect(drive.versions(of: photoListFile).isEmpty)
        #expect(drive.asked.contains(photoListFile))
        #expect(!drive.asked.contains(thumbnail))
    }

    @Test func PHOTOLIST_16_2_removesAVersionThatCannotBeRead() async throws {
        try folder.image("a.png", .red)
        try await folder.refresh()
        let photoListFile = try folder.photoListFile()
        let drive = TestCloudDrive(folder)
        drive.keep(#"{"items": ["#, asVersion: "v1", of: photoListFile)

        let after = try await folder.refresh(in: drive)

        #expect(after.list.paths == ["a.png"])
        #expect(drive.versions(of: photoListFile).isEmpty)
        #expect(after.report.upToDate.unreadable.isEmpty)
    }

    @Test func PHOTOLIST_16_2_leavesTheVersionsOfAListOfAnotherFormat() async throws {
        try folder.image("a.png", .red)
        try folder.write(#"{"items": 5}"#, to: otherFormatList)
        let drive = TestCloudDrive(folder)
        drive.keep(#"{"items": 6}"#, asVersion: "v1", of: otherFormatList)

        let after = try await folder.refresh(in: drive)

        #expect(after.list.paths == ["a.png"])
        #expect(drive.versions(of: otherFormatList) == ["v1"])
        #expect(!drive.asked.contains(try #require(folder.thumbnailFiles.first)))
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
        try #require(before[try folder.photoListFile()] != nil && before.count == 5)

        try await folder.refresh(as: iPhone, in: drive)

        #expect(folder.cacheState == before)
    }

    // MARK: - A cache in the cloud

    @Test func PHOTOLIST_32_1_usesAListAndAThumbnailThatAreNotDownloaded() async throws {
        try folder.image("a.jpg", .red, width: 800, height: 600)
        let first = try await folder.refresh()
        let before = folder.cacheState
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(folder.thumbnailFiles.union(["a.jpg", try folder.photoListFile()]))
        try folder.markNotRead("a.jpg")

        let opened = try folder.library(as: iPhone, in: drive)
        let list = try #require(try opened.photoList())
        #expect(list == first.list)
        #expect(Thumbnail(opened.thumbnail(of: try #require(list["a.jpg"])))?.color == .red)

        let after = try await folder.refresh(as: iPhone, in: drive)
        #expect(after.list == first.list)
        #expect(after.thumbnail("a.jpg")?.color == .red)
        #expect(folder.cacheState == before)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("a.jpg"))
        }
    }

    // The photo is here, so that only the rule on thumbnails keeps the core from making it again.
    @Test func PHOTOLIST_32_1_doesNotMakeAThumbnailAgainThatIsNotDownloaded() async throws {
        try folder.image("a.jpg", .red)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        let before = folder.cacheState
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(folder.thumbnailFiles)
        try folder.markNotRead("a.jpg")

        let after = try await folder.refresh(as: iPhone, in: drive)

        #expect(after.library.thumbnail(of: try #require(after.list["a.jpg"])) != nil)
        #expect(folder.cacheState == before)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("a.jpg"))
        }
    }

    /// Without the right to read it, reading the list fails, as it does without a connection.
    @Test func PHOTOLIST_32_1_writesNothingWhenTheListCannotBeFetched() async throws {
        try folder.image("a.png", .red)
        try await folder.refresh()
        let list = try folder.photoListFile()
        try folder.fixture("tagged.jpg", to: "旅行/b.jpg")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded([list])
        try folder.setReadable(list, false)
        let (files, cache) = (folder.contents, folder.cacheState)

        await #expect(throws: LibraryError.notDownloaded(file: list)) {
            try await folder.refresh(in: drive)
        }
        #expect(folder.contents == files)
        #expect(folder.cacheState == cache)

        try folder.setReadable(list, true)
        let after = try await folder.refresh(in: drive).list
        #expect(after.paths == ["a.png", "旅行/b.jpg"])
        #expect(after["旅行/b.jpg"]?.record == .values(carriedByTaggedFiles))
    }

    @Test func PHOTOLIST_32_1_makesAMissingThumbnailOnceThePhotoIsDownloaded() async throws {
        try folder.image("a.jpg", .red, width: 800, height: 600)
        let before = try await folder.refresh()
        try #require(before.thumbnail("a.jpg")?.color == .red)
        try folder.remove(thumbnailsFolder)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.jpg"])
        try folder.markNotRead("a.jpg")

        let without = try await folder.refresh(in: drive)
        #expect(without.list == before.list)
        #expect(without.library.thumbnail(of: try #require(without.list["a.jpg"])) == nil)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("a.jpg"))
        }

        drive.setNotDownloaded([])
        #expect(try await folder.refresh(in: drive).thumbnail("a.jpg")?.color == .red)
    }

    // MARK: - The list of another version of the app

    @Test func PHOTOLIST_33_1_leavesAListOfAnotherFormatAlone() async throws {
        try folder.image("a.png", .red)
        try folder.write(#"{"items": 5}"#, to: otherFormatList)
        let other = try #require(folder.cacheState[otherFormatList])

        #expect(try folder.library().photoList() == nil)
        let after = try await folder.refresh()

        #expect(after.list.paths == ["a.png"])
        #expect(after.report.upToDate.unreadable.isEmpty)
        #expect(try folder.library().photoList() == after.list)
        #expect(folder.cacheState[otherFormatList] == other)

        let cache = folder.cacheState
        try await folder.refresh()
        #expect(folder.cacheState == cache)
    }

    @Test func PHOTOLIST_33_1_keepsTheThumbnailsThatTheOtherListCanNeed() async throws {
        try folder.image("a.png", .red)
        try folder.fixture("phone.mov", to: "b.mov")
        try folder.image("c.png", .blue)
        try await folder.refresh()
        let first = folder.thumbnailFiles
        try #require(first.count == 3)
        let stranger = thumbnailsFolder + "/另一種.bin"
        try folder.write("1", to: stranger)
        try folder.write(#"{"items": 5}"#, to: otherFormatList)
        try folder.remove("a.png")
        // From now on the video is no main file, and this core's list has no use for its thumbnail.
        try folder.image("b.jpg", .red)

        let both = try await folder.refresh()

        #expect(both.list.paths == ["b.jpg", "c.png"])
        #expect(both.thumbnail("b.jpg")?.width == 80)
        #expect(folder.thumbnailFiles.contains(stranger))
        // Those of `b.mov` and `c.png` stay, and that of `a.png` goes.
        #expect(folder.thumbnailFiles.intersection(first).count == 2)
        #expect(folder.thumbnailFiles.count == 4)

        try folder.remove(otherFormatList)
        let alone = try await folder.refresh()
        #expect(folder.thumbnailFiles.count == 2)
        #expect(alone.thumbnail("b.jpg")?.color == .red)
        #expect(alone.thumbnail("c.png")?.color == .blue)
    }

    // MARK: - Which file a thumbnail was made from

    @Test(arguments: [(20_000, 60.0), (20_001, 0.0)])
    func PHOTOLIST_35_1_doesNotShowTheThumbnailOfAnOlderStateOfTheFile(bytes: Int, later: Double) async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.image("a.jpg", .red, bytes: 20_000, modified: modified)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        let old = folder.files(under: thumbnailsFolder)
        try folder.image("a.jpg", .blue, bytes: bytes, modified: modified.addingTimeInterval(later))
        try #require(try await folder.refresh().thumbnail("a.jpg")?.color == .blue)

        // The drive has brought the second list, and still has the first thumbnail.
        try folder.remove(thumbnailsFolder)
        try FileManager.default.createDirectory(
            at: folder.url.appendingPathComponent(thumbnailsFolder), withIntermediateDirectories: false)
        for (path, data) in old {
            try data.write(to: folder.url.appendingPathComponent(path))
        }

        let opened = try folder.library()
        let item = try #require(try opened.photoList()?["a.jpg"])
        #expect(Thumbnail(opened.thumbnail(of: item))?.color != .red)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .blue)
    }
}
