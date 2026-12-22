import Foundation
import PhotocaseCore
import Testing

/// Which files are one item, and which of them is the main file.
@Suite struct ItemFilesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// The files of each item, by the path of its main file.
    func files(_ list: PhotoList) -> [String: Set<String>] {
        Dictionary(list.items.map { ($0.photo.path, Set($0.files)) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - One item

    @Test func PHOTOLIST_7_1_makesOneItemOfFilesThatBelongTogether() async throws {
        try folder.fixture("tagged.heic", to: "旅行/IMG_0001.HEIC")
        try folder.fixture("phone.mov", to: "旅行/IMG_0001.MOV")
        try folder.write("<plist/>", to: "旅行/IMG_0001.AAE")
        try folder.photo("旅行/IMG_0002.CR2", bytes: 2000)
        try folder.image("旅行/IMG_0002.jpg")
        try folder.write(lightroomXMP(Carried(rating: "3")), to: "旅行/IMG_0002.xmp")
        try folder.fixture("clip.mkv", to: "旅行/影片.mkv")
        try folder.fixture("nodate.mp4", to: "旅行/影片.mp4")
        try folder.write("1", to: "旅行/影片.srt")

        let list = try await folder.refresh().list

        #expect(list.items.count == 3)
        #expect(list.items.allSatisfy { $0.files.count == 3 })
        #expect(
            files(list) == [
                "旅行/IMG_0001.HEIC": ["IMG_0001.HEIC", "IMG_0001.MOV", "IMG_0001.AAE"],
                "旅行/IMG_0002.jpg": ["IMG_0002.CR2", "IMG_0002.jpg", "IMG_0002.xmp"],
                "旅行/影片.mp4": ["影片.mkv", "影片.mp4", "影片.srt"],
            ])
    }

    @Test func PHOTOLIST_7_1_keepsNamesThatDifferInMoreApart() async throws {
        try folder.image("IMG_0001.jpg")
        for path in ["旅行/IMG_0001.mov", "img_0001.mov", "IMG_0001.edit.mov"] {
            try folder.fixture("phone.mov", to: path)
        }

        let list = try await folder.refresh().list

        #expect(
            files(list) == [
                "IMG_0001.jpg": ["IMG_0001.jpg"], "旅行/IMG_0001.mov": ["IMG_0001.mov"],
                "img_0001.mov": ["img_0001.mov"], "IMG_0001.edit.mov": ["IMG_0001.edit.mov"],
            ])
    }

    @Test func PHOTOLIST_7_1_givesAFileWithoutAnExtensionToNoItem() async throws {
        try folder.image("旅行/IMG_0001.jpg")
        try folder.write("1", to: "旅行/IMG_0001")

        let list = try await folder.refresh().list

        #expect(files(list) == ["旅行/IMG_0001.jpg": ["IMG_0001.jpg"]])
    }

    @Test func PHOTOLIST_7_1_doesNotGiveTheTagFileToAPhoto() async throws {
        try folder.image("旅行/_photocase.jpg")
        try folder.library().set("旅行/_photocase.jpg", at: at("09:00")) { $0.rating = 4 }

        let list = try await folder.refresh().list

        #expect(folder.tagFiles == ["旅行/_photocase.json"])
        #expect(files(list) == ["旅行/_photocase.jpg": ["_photocase.jpg"]])
    }

    @Test func PHOTOLIST_7_1_addsAFileThatComesLater() async throws {
        try folder.image("IMG_0001.jpg")
        #expect(files(try await folder.refresh().list) == ["IMG_0001.jpg": ["IMG_0001.jpg"]])
        try folder.fixture("phone.mov", to: "IMG_0001.mov")

        let list = try await folder.refresh().list

        #expect(files(list) == ["IMG_0001.jpg": ["IMG_0001.jpg", "IMG_0001.mov"]])
    }

    // MARK: - The main file

    @Test func PHOTOLIST_8_1_takesAPhotoBeforeARawAndARawBeforeAVideo() async throws {
        try folder.fixture("plain.jpg", to: "IMG_0001.CR2")
        try folder.image("IMG_0001.jpg")
        try folder.fixture("phone.mov", to: "IMG_0001.mov")
        try folder.fixture("plain.jpg", to: "IMG_0002.CR2")
        try folder.fixture("plain.jpg", to: "IMG_0002.DNG")
        try folder.fixture("phone.mov", to: "IMG_0002.MOV")

        let list = try await folder.refresh().list

        #expect(
            files(list) == [
                "IMG_0001.jpg": ["IMG_0001.CR2", "IMG_0001.jpg", "IMG_0001.mov"],
                "IMG_0002.CR2": ["IMG_0002.CR2", "IMG_0002.DNG", "IMG_0002.MOV"],
            ])
        #expect(list["IMG_0001.jpg"]?.kind == .photo)
        #expect(list["IMG_0002.CR2"]?.kind == .raw)
    }

    @Test func PHOTOLIST_8_1_takesAVideoThatPlaysBeforeOneThatDoesNot() async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        try folder.fixture("nodate.mp4", to: "a.mp4")
        try folder.fixture("vp9.mp4", to: "b.m4v")
        try folder.fixture("nodate.mp4", to: "b.mp4")
        try folder.fixture("phone.mov", to: "c.mov")
        try folder.fixture("nodate.mp4", to: "c.mp4")

        let list = try await folder.refresh().list

        #expect(
            files(list) == [
                "a.mp4": ["a.mkv", "a.mp4"], "b.mp4": ["b.m4v", "b.mp4"], "c.mov": ["c.mov", "c.mp4"],
            ])
    }

    @Test(arguments: [("clip.mkv", "a.mkv"), ("vp9.mp4", "a.m4v")])
    func PHOTOLIST_8_1_takesAConvertedCopyThatComesLater(fixture: String, name: String) async throws {
        try folder.fixture(fixture, to: name)
        #expect(files(try await folder.refresh().list) == [name: [name]])
        try folder.fixture("nodate.mp4", to: "a.mp4")

        let after = try await folder.refresh()

        #expect(files(after.list) == ["a.mp4": [name, "a.mp4"]])
        #expect(after.list["a.mp4"]?.playback == .plays)
        #expect(after.thumbnail("a.mp4") != nil)
    }

    @Test func PHOTOLIST_8_1_takesAVideoThatIsNotKnownYetBeforeOneThatDoesNotPlay() async throws {
        try folder.photo("a.3gp", bytes: 1200)
        try folder.fixture("vp9.mp4", to: "a.m4v")
        try folder.fixture("nodate.mp4", to: "a.mp4")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.m4v", "a.mp4"])

        let before = try await folder.refresh(in: drive).list
        #expect(files(before) == ["a.m4v": ["a.3gp", "a.m4v", "a.mp4"]])

        drive.setNotDownloaded([])
        let after = try await folder.refresh(in: drive).list
        #expect(files(after) == ["a.mp4": ["a.3gp", "a.m4v", "a.mp4"]])
        #expect(after["a.mp4"]?.playback == .plays)
    }

    @Test func PHOTOLIST_8_1_takesAGoodVideoBeforeAnEmptyOne() async throws {
        try folder.photo("c.m2ts", bytes: 0)
        try folder.fixture("nodate.mp4", to: "c.mp4")

        let after = try await folder.refresh()

        #expect(files(after.list) == ["c.mp4": ["c.m2ts", "c.mp4"]])
        #expect(after.list["c.mp4"]?.playback == .plays)
        #expect(after.thumbnail("c.mp4") != nil)
    }

    @Test func PHOTOLIST_8_1_takesAFormatWithoutSupportLast() async throws {
        try folder.fixture("clip.mkv", to: "影片.mkv")
        try folder.fixture("nodate.mp4", to: "影片.mp4")
        let library = try folder.library()
        try library.set("影片.mkv", at: at("09:00")) { $0.rating = 2 }
        try library.set("影片.mp4", at: at("09:00")) { $0.rating = 5 }
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["影片.mkv", "影片.mp4"])

        let list = try await folder.refresh(in: drive).list

        #expect(files(list) == ["影片.mp4": ["影片.mkv", "影片.mp4"]])
        #expect(list["影片.mp4"]?.contents == .pending)
        #expect(list["影片.mp4"]?.record == .values(RecordValues(rating: 5)))
    }

    // MARK: - Two photos

    @Test func PHOTOLIST_9_1_makesTwoItemsOfAJPEGAndAnotherPhoto() async throws {
        // By name alone, `a.apng` would come first and take the other files.
        try folder.image("a.png", .blue)
        try folder.move("a.png", to: "a.apng")
        try folder.image("a.jpg")
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.fixture("plain.jpg", to: "a.CR2")

        let list = try await folder.refresh().list

        #expect(files(list) == ["a.jpg": ["a.jpg", "a.mov", "a.CR2"], "a.apng": ["a.apng"]])
    }

    // By name alone, a HEIC in small letters comes after a JPEG in capitals.
    @Test(arguments: ["HEIC", "heic", "hif"])
    func PHOTOLIST_9_1_givesTheVideoToTheHEIC(ending: String) async throws {
        try folder.fixture("tagged.heic", to: "IMG_0001.\(ending)")
        try folder.image("IMG_0001.JPG")
        try folder.fixture("phone.mov", to: "IMG_0001.MOV")

        let list = try await folder.refresh().list

        #expect(
            files(list) == [
                "IMG_0001.\(ending)": ["IMG_0001.\(ending)", "IMG_0001.MOV"], "IMG_0001.JPG": ["IMG_0001.JPG"],
            ])
    }
}
