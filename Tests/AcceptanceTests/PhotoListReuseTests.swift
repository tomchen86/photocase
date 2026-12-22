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
        let files = folder.contents.filter { !$0.hasSuffix("/") }
        #expect(files.count == 11)
        for file in files {
            try folder.markNotRead(file)
        }
        let before = try await folder.refresh().list
        #expect(before.items.count == 9)
        if TestFolder.showsReads() {
            for file in ["旅行/標籤.jpg", "旅行/沒有.jpg", "a.png", "c.mov", "f.m4v", "f.mp4"] {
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
        try folder.image("a.jpg", .blue, bytes: 20_001, modified: modified)

        let after = try await folder.refresh()

        #expect(after.list["a.jpg"]?.size == 20_001)
        #expect(after.thumbnail("a.jpg")?.color == .blue)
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
        state[photoListFile] = nil
        before[photoListFile] = nil
        #expect(state == before && !state.isEmpty)
        if TestFolder.showsReads() {
            #expect(!folder.wasRead("旅行/IMG_0001.jpg"))
        }
    }
}
