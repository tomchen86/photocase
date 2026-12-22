import Foundation
import PhotocaseCore
import Testing

/// Photos and videos that are in a cloud drive and not downloaded.
@Suite struct PendingPhotosTests {
    let folder: TestFolder
    let drive: TestCloudDrive

    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
    }

    @Test func PHOTOLIST_22_1_listsWhatNeedsNoReadingAndMarksTheRest() async throws {
        var sizes: [String: Int] = [:]
        sizes["旅行/a.jpg"] = try folder.image("旅行/a.jpg", stating: Stated(original: "2026:08:14 23:30:05"))
        sizes["旅行/b.mov"] = try folder.fixture("phone.mov", to: "旅行/b.mov")
        sizes["旅行/c.CR2"] = try folder.fixture("plain.jpg", to: "旅行/c.CR2")
        sizes["旅行/d.gif"] = try folder.image("旅行/d.gif", frames: 2)
        sizes["旅行/e.png"] = try folder.image("旅行/e.png", frames: 2)
        try folder.image("旅行/對照.jpg")
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.rating = 4 }
        drive.setNotDownloaded(Set(sizes.keys))
        for path in sizes.keys {
            try folder.markNotRead(path)
        }
        try folder.markNotRead("旅行/對照.jpg")

        let after = try await folder.refresh(in: drive)

        let kinds: [String: (PhotoKind, String)] = [
            "旅行/a.jpg": (.photo, "jpg"), "旅行/b.mov": (.video, "mov"), "旅行/c.CR2": (.raw, "cr2"),
            "旅行/d.gif": (.animated, "gif"), "旅行/e.png": (.photo, "png"),
        ]
        for (path, (kind, format)) in kinds {
            let photo = PhotoPath(path)
            // Everything that is not named here is absent.
            let expected = PhotoItem(
                photo: photo, files: [photo.filename], kind: kind, format: format, size: try #require(sizes[path]),
                contents: .pending, record: path == "旅行/a.jpg" ? .values(RecordValues(rating: 4)) : .none)
            #expect(after.list[path] == expected)
            #expect(after.library.thumbnail(of: expected) == nil)
        }
        #expect(after.list["旅行/對照.jpg"]?.contents == .read)
        if TestFolder.showsReads() {
            #expect(folder.wasRead("旅行/對照.jpg"))
            #expect(sizes.keys.filter { folder.wasRead($0) } == [])
        }
    }

    @Test func PHOTOLIST_22_1_usesWhatAnotherDeviceRead() async throws {
        try folder.image("a.jpg", .red, width: 800, height: 600)
        let first = try await folder.refresh(as: macBook)
        try #require(first.list["a.jpg"]?.contents == .read)
        drive.setNotDownloaded(["a.jpg"])
        try folder.markNotRead("a.jpg")

        let second = try await folder.refresh(as: iPhone, in: drive)

        #expect(second.list == first.list)
        #expect(second.thumbnail("a.jpg")?.color == .red)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("a.jpg"))
        }
    }

    @Test func PHOTOLIST_22_1_doesNotShowTheOldPhotoInPlaceOfAnotherThatIsNotDownloaded() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.image("a.jpg", .red, modified: modified)
        #expect(try await folder.refresh(in: drive).thumbnail("a.jpg")?.color == .red)
        try folder.image("a.jpg", .blue, modified: modified.addingTimeInterval(60))
        drive.setNotDownloaded(["a.jpg"])

        let after = try await folder.refresh(in: drive)

        let item = try #require(after.list["a.jpg"])
        #expect(item.contents == .pending)
        #expect(item.width == nil && item.height == nil && item.taken == nil)
        #expect(after.library.thumbnail(of: item) == nil)
    }

    @Test func PHOTOLIST_22_1_stillSaysThatAPhotoIsDamaged() async throws {
        try folder.photo("a.jpg", bytes: 1200)
        let first = try await folder.refresh(as: macBook)
        #expect(first.list["a.jpg"]?.contents == .damaged)
        let cache = folder.cacheState
        drive.setNotDownloaded(["a.jpg"])

        let second = try await folder.refresh(as: iPhone, in: drive)

        #expect(second.list == first.list)
        #expect(folder.cacheState == cache)
    }

    @Test(arguments: ["removed", "damaged", "of another format"])
    func PHOTOLIST_22_1_showsAThumbnailThatIsThereWithoutAList(list: String) async throws {
        try folder.image("a.jpg", .red)
        try #require(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        let file = try folder.photoListFile()
        if list == "damaged" {
            try folder.write("[]", to: file)
        } else {
            try folder.remove(file)
        }
        if list == "of another format" {
            try folder.write(#"{"items": 5}"#, to: otherFormatList)
        }
        drive.setNotDownloaded(["a.jpg"])

        let after = try await folder.refresh(as: iPhone, in: drive)
        let item = try #require(after.list["a.jpg"])
        #expect(item.contents == .pending)
        #expect(item.width == nil && item.height == nil && item.taken == nil)
        #expect(after.thumbnail("a.jpg")?.color == .red)

        try folder.move("a.jpg", to: "旅行/a.jpg")
        drive.setNotDownloaded(["旅行/a.jpg"])
        let moved = try await folder.refresh(as: iPhone, in: drive)
        #expect(moved.list["旅行/a.jpg"]?.contents == .pending)
        #expect(moved.thumbnail("旅行/a.jpg")?.color == .red)
        #expect(folder.thumbnailFiles.count == 1)
    }

    @Test func PHOTOLIST_22_1_waitsForAPhotoThatCannotBeRead() async throws {
        try folder.image("a.jpg", .red, width: 80, height: 60)
        try folder.setReadable("a.jpg", false)

        let before = try await folder.refresh()

        let item = try #require(before.list["a.jpg"])
        #expect(item.contents == .pending)
        #expect(item.width == nil && item.height == nil && item.taken == nil)
        #expect(before.library.thumbnail(of: item) == nil)

        try folder.setReadable("a.jpg", true)
        let after = try await folder.refresh()
        let read = try #require(after.list["a.jpg"])
        #expect(read.contents == .read)
        #expect(read.width == 80 && read.height == 60)
        #expect(after.thumbnail("a.jpg")?.color == .red)
    }

    @Test func PHOTOLIST_22_1_doesNotReadTheOtherFilesOfAnItem() async throws {
        try folder.fixture("tagged.heic", to: "IMG_0001.HEIC")
        try folder.fixture("phone.mov", to: "IMG_0001.MOV")
        drive.setNotDownloaded(["IMG_0001.MOV"])
        try folder.markNotRead("IMG_0001.MOV")

        let item = try #require(try await folder.refresh(in: drive).list["IMG_0001.HEIC"])

        #expect(item.contents == .read)
        #expect(Set(item.files) == ["IMG_0001.HEIC", "IMG_0001.MOV"])
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("IMG_0001.MOV"))
        }
    }

    @Test func PHOTOLIST_24_1_readsAPendingFileOnceItIsDownloaded() async throws {
        try folder.image(
            "a.jpg", .red, width: 800, height: 600, stating: Stated(original: "2026:08:14 23:30:05"))
        try folder.fixture("phone.mov", to: "b.mov")
        drive.setNotDownloaded(["a.jpg", "b.mov"])
        let before = try await folder.refresh(in: drive).list
        #expect(before["a.jpg"]?.contents == .pending)
        #expect(before["b.mov"]?.contents == .pending)
        drive.setNotDownloaded([])

        let after = try await folder.refresh(in: drive)

        let photo = try #require(after.list["a.jpg"])
        #expect(photo.contents == .read)
        #expect(photo.taken == DateTaken(time: local(23, 30, 5), source: .photo))
        #expect(photo.width == 800 && photo.height == 600)
        #expect(after.thumbnail("a.jpg")?.color == .red)
        let video = try #require(after.list["b.mov"])
        #expect(video.contents == .read)
        #expect(video.playback == .plays)
        #expect(abs(try #require(video.duration) - 1.5) < 0.05)
        #expect(after.thumbnail("b.mov")?.width == 48)
    }

    @Test func PHOTOLIST_24_1_readsTheFirstRecordOnceThePhotoIsDownloaded() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        drive.setNotDownloaded(["a.jpg"])
        #expect(try await folder.refresh(in: drive).list["a.jpg"]?.record == ItemRecord.none)
        drive.setNotDownloaded([])

        let after = try await folder.refresh(in: drive).list

        #expect(after["a.jpg"]?.record == .values(carriedByTaggedFiles))
    }
}
