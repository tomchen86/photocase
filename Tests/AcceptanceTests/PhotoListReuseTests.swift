import Foundation
import PhotocaseCore
import Testing

/// Which files a refresh reads again, and which it does not.
@Suite struct PhotoListReuseTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    let modified = utc("2026-03-05T20:15:30.000Z")

    // MARK: - Files that did not change

    @Test func PHOTOLIST_17_1_readsNoFileAgainWhenNothingChanged() async throws {
        try folder.fixture("tagged.jpg", to: "旅行/標籤.jpg")
        try folder.fixture("plain.jpg", to: "旅行/沒有.jpg")
        try folder.image("a.png")
        try folder.image("b.gif", frames: 2)
        try folder.fixture("phone.mov", to: "c.mov")
        try folder.fixture("clip.mkv", to: "d.mkv")
        try folder.photo("壞掉的.jpg", bytes: 1200)
        try folder.image("e.jpg")
        try folder.fixture("plain.jpg", to: "e.CR2")
        try folder.fixture("vp9.mp4", to: "f.m4v")
        try folder.fixture("nodate.mp4", to: "f.mp4")
        // A main file without a thumbnail, and files that are only looked into for a first record.
        try folder.fixture("vp9.mp4", to: "g.mp4")
        try folder.write("not xmp", to: "旅行/沒有.xmp")
        try folder.write("筆記", to: "筆記.txt")
        let files = folder.contents.filter { !$0.hasSuffix("/") }
        #expect(files.count == 14)
        for file in files {
            try folder.markNotRead(file)
        }
        let before = try await folder.refresh().list
        #expect(before.items.count == 10)
        if TestFolder.showsReads() {
            for file in [
                "旅行/標籤.jpg", "旅行/沒有.jpg", "旅行/沒有.xmp", "a.png", "c.mov", "f.m4v", "f.mp4", "g.mp4",
            ] {
                #expect(folder.wasRead(file), "the first refresh did not read \(file)")
            }
        }
        for file in files {
            try folder.markNotRead(file)
        }

        let after = try await folder.refresh(as: iPhone).list

        #expect(after == before)
        if TestFolder.showsReads() {
            #expect(files.filter { folder.wasRead($0) } == [])
        }
    }

    @Test func PHOTOLIST_17_1_goesBySizeAndTheSecondOfTheModificationTime() async throws {
        try folder.image("a.jpg", .red, bytes: 20_000, modified: modified.addingTimeInterval(0.25))
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        try folder.image("a.jpg", .blue, bytes: 20_000, modified: modified.addingTimeInterval(0.75))

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.jpg")?.color == .red)
    }

    @Test func PHOTOLIST_17_1_readsAFirstRecordAgainWhenTheTagFileIsGone() async throws {
        try folder.fixture("tagged.jpg", to: "旅行/IMG_0001.jpg")
        try #require(try await folder.refresh().list["旅行/IMG_0001.jpg"]?.record == .values(carriedByTaggedFiles))
        try folder.remove("旅行/_photocase.json")

        let after = try await folder.refresh().list

        #expect(after["旅行/IMG_0001.jpg"]?.record == .values(carriedByTaggedFiles))
    }

    @Test func PHOTOLIST_17_1_readsAFirstRecordOnceTheTagFileCanBeRead() async throws {
        try folder.fixture("tagged.jpg", to: "旅行/IMG_0001.jpg")
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
        #expect(try await folder.refresh().list["旅行/IMG_0001.jpg"]?.record == .unreadable)
        try folder.write(#"{"records": []}"#, to: "旅行/_photocase.json")

        let after = try await folder.refresh().list

        #expect(after["旅行/IMG_0001.jpg"]?.record == .values(carriedByTaggedFiles))
    }

    // MARK: - Files that are not known in full

    @Test func PHOTOLIST_17_1_readsARawOnceItsJPEGIsGone() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        #expect(try await folder.refresh().list.paths == ["a.jpg"])
        try folder.remove("a.jpg")

        let after = try await folder.refresh()

        let raw = try #require(after.list["a.CR2"])
        #expect(raw.contents == .read)
        #expect(raw.width == 16 && raw.height == 16)
        #expect(after.thumbnail("a.CR2")?.width == 16)
    }

    @Test func PHOTOLIST_17_1_readsAnXMPFileThatComesLater() async throws {
        try folder.fixture("plain.jpg", to: "a.jpg")
        #expect(try await folder.refresh().list["a.jpg"]?.record == ItemRecord.none)
        try folder.write(lightroomXMP(Carried(rating: "3")), to: "a.xmp")

        let after = try await folder.refresh().list

        #expect(after["a.jpg"]?.record == .values(RecordValues(rating: 3)))
    }

    @Test func PHOTOLIST_17_1_readsTagsThatAnotherProgramWritesLater() async throws {
        try folder.fixture("plain.jpg", to: "a.jpg")
        try folder.fixture("plain.jpg", to: "b.jpg")
        try folder.write("not xmp", to: "b.xmp")
        let before = try await folder.refresh().list
        #expect(before["a.jpg"]?.record == ItemRecord.none)
        #expect(before["b.jpg"]?.record == ItemRecord.none)
        try folder.remove("a.jpg")
        try folder.fixture("tagged.jpg", to: "a.jpg")
        try folder.setModified("a.jpg", Date().addingTimeInterval(60))
        try folder.write(lightroomXMP(Carried(rating: "3")), to: "b.xmp")
        try folder.setModified("b.xmp", Date().addingTimeInterval(60))

        let after = try await folder.refresh().list

        #expect(after["a.jpg"]?.record == .values(carriedByTaggedFiles))
        #expect(after["b.jpg"]?.record == .values(RecordValues(rating: 3)))
    }

    @Test func PHOTOLIST_17_1_stillKnowsARawThatWasReadBeforeItsJPEGCame() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        #expect(try await folder.refresh().list["a.CR2"]?.width == 16)
        try folder.image("a.jpg")
        #expect(try await folder.refresh().list.paths == ["a.jpg"])
        try folder.remove("a.jpg")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.CR2"])

        let raw = try #require(try await folder.refresh(in: drive).list["a.CR2"])

        #expect(raw.contents == .read)
        #expect(raw.width == 16 && raw.height == 16)
    }

    // MARK: - Files that changed

    @Test(arguments: [1.0, -1.0])
    func PHOTOLIST_18_1_readsAFileWithAnotherModificationTime(seconds: Double) async throws {
        try folder.image("a.jpg", .red, width: 80, height: 60, bytes: 20_000, modified: modified)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        try folder.image(
            "a.jpg", .blue, width: 60, height: 80, bytes: 20_000, modified: modified.addingTimeInterval(seconds))

        let after = try await folder.refresh()

        let item = try #require(after.list["a.jpg"])
        #expect(item.width == 60 && item.height == 80)
        #expect(after.thumbnail("a.jpg")?.color == .blue)
    }

    @Test func PHOTOLIST_18_1_readsAFileWithAnotherSize() async throws {
        try folder.image("a.jpg", .red, bytes: 20_000, modified: modified)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        try folder.image("a.jpg", .blue, width: 60, height: 80, bytes: 20_001, modified: modified)

        let after = try await folder.refresh()

        let item = try #require(after.list["a.jpg"])
        #expect(item.size == 20_001)
        #expect(item.width == 60 && item.height == 80)
        #expect(after.thumbnail("a.jpg")?.color == .blue)
    }

    /// The files change places once the refresh has found them, and before it reads them.
    @Test func PHOTOLIST_18_1_keepsNothingOfAFileThatChangedWhileItWasRead() async throws {
        try folder.image("甲/001.jpg", .red, width: 80, height: 60, modified: modified)
        try folder.image("乙/001.jpg", .blue, width: 60, height: 80, modified: modified.addingTimeInterval(60))
        var library = try folder.library()

        try await library.refresh { [url = folder.url] step in
            guard step.done == 0 else { return }
            let files = FileManager.default
            try? files.moveItem(at: url.appendingPathComponent("甲"), to: url.appendingPathComponent("丙"))
            try? files.moveItem(at: url.appendingPathComponent("乙"), to: url.appendingPathComponent("甲"))
        }
        let after = try await folder.refresh()

        #expect(after.list.paths == ["丙/001.jpg", "甲/001.jpg"].sorted())
        let first = try #require(after.list["丙/001.jpg"])
        #expect(first.width == 80 && first.height == 60)
        #expect(after.thumbnail("丙/001.jpg")?.color == .red)
        let second = try #require(after.list["甲/001.jpg"])
        #expect(second.width == 60 && second.height == 80)
        #expect(after.thumbnail("甲/001.jpg")?.color == .blue)
    }

    // MARK: - Files at another path

    @Test func PHOTOLIST_19_1_doesNotReadAFileThatWasMoved() async throws {
        try folder.image("a.png", .red, width: 800, height: 600)
        try folder.fixture("phone.mov", to: "b.mov")
        let before = try await folder.refresh()
        var photo = try #require(before.list["a.png"])
        var video = try #require(before.list["b.mov"])
        try folder.markNotRead("a.png")
        try folder.markNotRead("b.mov")
        try folder.move("a.png", to: "旅行/a.png")
        try folder.move("b.mov", to: "旅行/b.mov")

        let after = try await folder.refresh()

        photo.photo = "旅行/a.png"
        video.photo = "旅行/b.mov"
        #expect(after.list.paths == ["旅行/a.png", "旅行/b.mov"])
        #expect(after.list["旅行/a.png"] == photo)
        #expect(after.list["旅行/b.mov"] == video)
        let thumbnail = try #require(after.thumbnail("旅行/a.png"))
        #expect(thumbnail.color == .red && thumbnail.width == 400)
        #expect(after.thumbnail("旅行/b.mov")?.width == 48)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/a.png"))
            #expect(!folder.wasRead("旅行/b.mov"))
        }
    }

    @Test func PHOTOLIST_19_1_keepsTheThumbnailOfACopyWhenTheFirstFileGoes() async throws {
        try folder.image("a.png", .red, modified: modified)
        try await folder.refresh()
        try folder.image("旅行/a.png", .red, modified: modified)
        try folder.markNotRead("旅行/a.png")

        let copied = try await folder.refresh()
        #expect(copied.thumbnail("a.png")?.color == .red)
        #expect(copied.thumbnail("旅行/a.png")?.color == .red)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/a.png"))
        }

        try folder.remove("a.png")
        let after = try await folder.refresh()
        #expect(after.list.paths == ["旅行/a.png"])
        #expect(after.thumbnail("旅行/a.png")?.color == .red)
    }

    @Test func PHOTOLIST_19_1_keepsTheDataOfAMovedFileThatIsNotDownloaded() async throws {
        try folder.image("a.png", .red, width: 800, height: 600)
        var expected = try #require(try await folder.refresh().list["a.png"])
        try folder.move("a.png", to: "旅行/a.png")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["旅行/a.png"])

        let after = try await folder.refresh(in: drive)

        expected.photo = "旅行/a.png"
        #expect(after.list["旅行/a.png"] == expected)
        #expect(after.list["旅行/a.png"]?.contents == .read)
        #expect(after.thumbnail("旅行/a.png")?.color == .red)
    }

    /// Without the right to read it, reading the thumbnail fails, as it does without a connection.
    @Test(arguments: [true, false])
    func PHOTOLIST_19_1_keepsAThumbnailThatIsNotDownloadedEither(canBeFetched: Bool) async throws {
        try folder.image("a.png", .red)
        try #require(try await folder.refresh().thumbnail("a.png")?.color == .red)
        try folder.move("a.png", to: "旅行/a.png")
        let old = try #require(folder.thumbnailFiles.first)
        try folder.setReadable(old, canBeFetched)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded([old, "旅行/a.png"])

        let after = try await folder.refresh(in: drive)

        #expect(after.list["旅行/a.png"]?.contents == .read)
        #expect(folder.thumbnailFiles.count == 1)
        for file in folder.thumbnailFiles {
            try folder.setReadable(file, true)
        }
        #expect(after.thumbnail("旅行/a.png")?.color == .red)
    }

    @Test func PHOTOLIST_19_1_letsTwoPhotosChangePlaces() async throws {
        try folder.image("甲/001.jpg", .red, modified: modified)
        try folder.image("乙/001.jpg", .blue, modified: modified.addingTimeInterval(60))
        let before = try await folder.refresh()
        #expect(before.thumbnail("甲/001.jpg")?.color == .red)
        try folder.move("甲/001.jpg", to: "丙/001.jpg")
        try folder.move("乙/001.jpg", to: "甲/001.jpg")
        try folder.move("丙/001.jpg", to: "乙/001.jpg")

        let after = try await folder.refresh()

        #expect(after.thumbnail("甲/001.jpg")?.color == .blue)
        #expect(after.thumbnail("乙/001.jpg")?.color == .red)
    }

    @Test func PHOTOLIST_19_1_doesNotTakeAPhotoOfAnotherNameForTheSame() async throws {
        try folder.image("a.jpg", .red, bytes: 20_000, modified: modified)
        #expect(try await folder.refresh().thumbnail("a.jpg")?.color == .red)
        try folder.image("b.jpg", .blue, bytes: 20_000, modified: modified)

        let after = try await folder.refresh()

        #expect(after.thumbnail("a.jpg")?.color == .red)
        #expect(after.thumbnail("b.jpg")?.color == .blue)
    }

    @Test func PHOTOLIST_19_1_readsTheFirstRecordOfACopy() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        #expect(try await folder.refresh().list["a.jpg"]?.record == .values(carriedByTaggedFiles))
        try folder.copy("a.jpg", to: "旅行/a.jpg")

        let after = try await folder.refresh().list

        #expect(after["旅行/a.jpg"]?.record == .values(carriedByTaggedFiles))
    }

    @Test func PHOTOLIST_19_1_readsTheVideoOfALivePhotoThatIsMovedAwayAlone() async throws {
        try folder.fixture("tagged.heic", to: "IMG_0001.HEIC")
        try folder.fixture("phone.mov", to: "IMG_0001.MOV")
        #expect(try await folder.refresh().list.paths == ["IMG_0001.HEIC"])
        try folder.move("IMG_0001.MOV", to: "旅行/IMG_0001.MOV")

        let after = try await folder.refresh()

        let video = try #require(after.list["旅行/IMG_0001.MOV"])
        #expect(video.contents == .read)
        #expect(video.width == 48 && video.height == 64)
        #expect(abs(try #require(video.duration) - 1.5) < 0.05)
        #expect(after.thumbnail("旅行/IMG_0001.MOV")?.width == 48)
    }

    @Test func PHOTOLIST_19_1_readsAPendingPhotoThatWasMovedAndDownloaded() async throws {
        try folder.image("a.jpg", .red)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.jpg"])
        #expect(try await folder.refresh(in: drive).list["a.jpg"]?.contents == .pending)
        try folder.move("a.jpg", to: "旅行/a.jpg")
        drive.setNotDownloaded([])

        let after = try await folder.refresh(in: drive)

        let item = try #require(after.list["旅行/a.jpg"])
        #expect(item.contents == .read)
        #expect(item.width == 80 && item.height == 60)
        #expect(after.thumbnail("旅行/a.jpg")?.color == .red)
    }

    @Test func PHOTOLIST_19_1_showsAFileThatWasMovedIntoThePlaceOfAnother() async throws {
        try folder.image("a.png", .red, modified: modified)
        try folder.image("旅行/a.png", .blue, modified: modified.addingTimeInterval(60))
        let before = try await folder.refresh()
        #expect(before.thumbnail("旅行/a.png")?.color == .blue)
        try folder.remove("旅行/a.png")
        try folder.markNotRead("a.png")
        try folder.move("a.png", to: "旅行/a.png")

        let after = try await folder.refresh()

        #expect(after.list.paths == ["旅行/a.png"])
        #expect(after.thumbnail("旅行/a.png")?.color == .red)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/a.png"))
        }
    }

    // Whichever of the two a wrong implementation always takes, it fails for the other.
    @Test(arguments: [("甲", TestColor.red, "乙", TestColor.blue), ("乙", .blue, "甲", .red)])
    func PHOTOLIST_20_1_doesNotGuessBetweenTwoPhotosThatLookTheSame(
        moved: String, movedColor: TestColor, other: String, otherColor: TestColor
    ) async throws {
        try folder.image("甲/001.jpg", .red, bytes: 20_000, modified: modified)
        try folder.image("乙/001.jpg", .blue, bytes: 20_000, modified: modified)
        let before = try await folder.refresh()
        #expect(before.thumbnail("甲/001.jpg")?.color == .red)
        #expect(before.thumbnail("乙/001.jpg")?.color == .blue)
        try folder.move("\(moved)/001.jpg", to: "丙/001.jpg")

        let after = try await folder.refresh()

        #expect(after.thumbnail("丙/001.jpg")?.color == movedColor)
        #expect(after.thumbnail("\(other)/001.jpg")?.color == otherColor)
    }

    // The photo that is gone is not the one that was copied, though all three look the same.
    @Test func PHOTOLIST_20_1_doesNotTakeACopyForThePhotoThatWent() async throws {
        try folder.image("甲/001.jpg", .red, bytes: 20_000, modified: modified)
        try folder.image("乙/001.jpg", .blue, bytes: 20_000, modified: modified)
        #expect(try await folder.refresh().thumbnail("乙/001.jpg")?.color == .blue)
        try folder.copy("乙/001.jpg", to: "丙/001.jpg")
        try folder.remove("甲/001.jpg")

        let after = try await folder.refresh()

        #expect(after.thumbnail("乙/001.jpg")?.color == .blue)
        #expect(after.thumbnail("丙/001.jpg")?.color == .blue)
    }

    @Test func PHOTOLIST_20_1_reusesWhatTwoCopiesHaveInCommon() async throws {
        try folder.image("甲/a.png", .red, modified: modified)
        try folder.copy("甲/a.png", to: "乙/a.png")
        #expect(try await folder.refresh().thumbnail("甲/a.png")?.color == .red)
        try folder.markNotRead("甲/a.png")
        try folder.move("甲/a.png", to: "丙/a.png")

        let after = try await folder.refresh()

        #expect(after.list["丙/a.png"]?.width == 80)
        #expect(after.thumbnail("丙/a.png")?.color == .red)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("丙/a.png"))
        }
    }

    // MARK: - Records

    @Test func PHOTOLIST_21_1_keepsTheThumbnailWhenOnlyTheRecordChanged() async throws {
        try folder.image("旅行/IMG_0001.jpg", .red)
        #expect(try await folder.refresh().thumbnail("旅行/IMG_0001.jpg")?.color == .red)
        var before = folder.cacheState
        try folder.markNotRead("旅行/IMG_0001.jpg")
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) {
            $0.tags = ["地點|京都"]
            $0.rating = 5
        }

        let after = try await folder.refresh()

        #expect(after.list["旅行/IMG_0001.jpg"]?.record == .values(RecordValues(tags: ["地點|京都"], rating: 5)))
        #expect(try folder.library().photoList() == after.list)
        var state = folder.cacheState
        let list = try folder.photoListFile()
        state[list] = nil
        before[list] = nil
        #expect(state == before && !state.isEmpty)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/IMG_0001.jpg"))
        }
    }
}
