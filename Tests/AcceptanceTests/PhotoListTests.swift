import Foundation
import PhotocaseCore
import Testing

/// What the photo list holds, and what it says about records and folders.
@Suite struct PhotoListTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - Which files are listed

    @Test func PHOTOLIST_1_2_listsPhotosAndVideosAtEveryDepthAndNothingElse() async throws {
        try folder.image("封面.png")
        try folder.image("旅行/IMG_0001.JPG")
        try folder.fixture("nodate.mp4", to: "旅行/京都/影片.mp4")
        try folder.write("筆記", to: "旅行/筆記.txt")
        try folder.write(exiftoolXMP(Carried(rating: "2")), to: "旅行/孤兒.xmp")
        try folder.image("旅行/.隱藏.jpg")
        try folder.image(".快取/a.jpg")
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.JPG", ["rating": 4])])

        let list = try await folder.refresh().list

        #expect(list.paths == ["封面.png", "旅行/IMG_0001.JPG", "旅行/京都/影片.mp4"].sorted())
    }

    @Test func PHOTOLIST_1_2_doesNotListItsOwnThumbnails() async throws {
        try folder.image("封面.png")
        try await folder.refresh()

        let list = try await folder.refresh().list

        #expect(!folder.thumbnailFiles.isEmpty)
        #expect(list.paths == ["封面.png"])
    }

    @Test func PHOTOLIST_1_2_doesNotFollowSymbolicLinks() async throws {
        try folder.image("旅行/IMG_0001.jpg")
        let files = FileManager.default
        try files.createSymbolicLink(
            at: folder.url.appendingPathComponent("捷徑.jpg"),
            withDestinationURL: folder.url.appendingPathComponent("旅行/IMG_0001.jpg"))
        try files.createSymbolicLink(
            at: folder.url.appendingPathComponent("捷徑"), withDestinationURL: folder.url.appendingPathComponent("旅行"))

        let list = try await folder.refresh().list

        #expect(list.paths == ["旅行/IMG_0001.jpg"])
    }

    @Test func PHOTOLIST_1_2_leavesOutTheFilesOfALibraryInsideTheLibrary() async throws {
        try folder.image("封面.png")
        try folder.image("內/b.png")
        try folder.image("內/\(thumbnailsFolder)/b.jpg")
        try folder.image("內/_photocase/旅行/c.jpg")

        let list = try await folder.refresh().list

        #expect(list.paths == ["封面.png", "內/b.png"].sorted())
    }

    /// Where the volume ignores case, `_PHOTOCASE` is the folder that the core keeps its own files in.
    @Test func PHOTOLIST_1_2_leavesOutTheOwnFolderInOtherLetters() async throws {
        try folder.image("封面.png")
        try folder.image("旅行/c.png")
        try folder.image("_PHOTOCASE/a.jpg", .blue)
        try folder.image("旅行/_Photocase/b.jpg", .blue)

        for _ in 1...2 {
            let after = try await folder.refresh()

            #expect(after.list.paths == ["封面.png", "旅行/c.png"].sorted())
            #expect(try after.library.record(of: "_PHOTOCASE/a.jpg") == nil)
            #expect(try after.library.record(of: "旅行/_Photocase/b.jpg") == nil)
        }
    }

    @Test func PHOTOLIST_1_2_doesNotListAPhotoThatIsGone() async throws {
        try folder.image("封面.png")
        try folder.image("旅行/b.png", .blue)
        #expect(try await folder.refresh().list.paths == ["封面.png", "旅行/b.png"].sorted())
        try folder.remove("旅行")

        let after = try await folder.refresh()

        #expect(after.list.paths == ["封面.png"])
        #expect(try after.library.photoList() == after.list)
    }

    // MARK: - What the name and the file tell

    @Test func PHOTOLIST_2_1_recordsFolderFilenameAndSize() async throws {
        try folder.image("旅行/京都/IMG_0001.jpg", bytes: 4200)
        try folder.image("封面.png", bytes: 5100)

        let list = try await folder.refresh().list

        let item = try #require(list["旅行/京都/IMG_0001.jpg"])
        #expect(item.photo.folder == "旅行/京都")
        #expect(item.photo.filename == "IMG_0001.jpg")
        #expect(item.size == 4200)
        let cover = try #require(list["封面.png"])
        #expect(cover.photo.folder.isEmpty)
        #expect(cover.size == 5100)
    }

    @Test func PHOTOLIST_2_1_namesOneFormatOneWay() async throws {
        let formats = [
            "a.JPG": "jpg", "b.jpeg": "jpg", "c.HEIF": "heic", "d.hif": "heic", "e.tif": "tiff", "f.mpeg": "mpg",
            "g.m2ts": "mts", "h.png": "png", "i.CR2": "cr2",
        ]
        for name in formats.keys {
            try folder.photo(name, bytes: 1200)
        }

        let list = try await folder.refresh().list

        #expect(Dictionary(uniqueKeysWithValues: list.items.map { ($0.photo.path, $0.format) }) == formats)
    }

    @Test func PHOTOLIST_2_1_tellsTheFourKindsApart() async throws {
        try folder.image("photo.jpg")
        try folder.image("one.png")
        try folder.image("pages.tiff", frames: 2)
        try folder.image("still.gif")
        try folder.image("two.gif", frames: 2)
        try folder.image("two.png", frames: 2)
        try folder.fixture("animated.webp", to: "two.webp")
        try folder.fixture("tagged.webp", to: "one.webp")
        try folder.fixture("plain.jpg", to: "raw.CR2")
        try folder.fixture("nodate.mp4", to: "影片.mp4")

        let list = try await folder.refresh().list

        #expect(
            Dictionary(uniqueKeysWithValues: list.items.map { ($0.photo.path, $0.kind) }) == [
                "photo.jpg": .photo, "one.png": .photo, "pages.tiff": .photo, "one.webp": .photo,
                "still.gif": .animated, "two.gif": .animated, "two.png": .animated, "two.webp": .animated,
                "raw.CR2": .raw, "影片.mp4": .video,
            ])
    }

    // MARK: - Records

    @Test func PHOTOLIST_6_2_givesAnItemWhatItsRecordHolds() async throws {
        let values = RecordValues(
            tags: ["地點|京都"], title: "清水寺", description: "清晨", rating: 4, source: "https://example.com/1")
        try folder.image("旅行/IMG_0001.jpg")
        try folder.image("旅行/IMG_0002.jpg", .blue)
        try folder.library().set("旅行/IMG_0001.jpg", at: at("09:00")) { $0 = values }

        let list = try await folder.refresh().list

        #expect(list["旅行/IMG_0001.jpg"]?.record == .values(values))
        #expect(list["旅行/IMG_0002.jpg"]?.record == ItemRecord.none)
    }

    @Test func PHOTOLIST_6_2_takesTheRecordOfTheMainFileAlone() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        try folder.library().set("a.CR2", at: at("09:00")) {
            $0 = RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 4)
        }

        let list = try await folder.refresh().list

        #expect(list.paths == ["a.jpg"])
        #expect(list["a.jpg"]?.record == ItemRecord.none)
    }

    @Test func PHOTOLIST_6_2_hasATagThatIsGivenDuringTheRefresh() async throws {
        let photos: [PhotoPath] = ["a.png", "旅行/b.png"]
        try folder.image("a.png")
        try folder.image("旅行/b.png", .blue)
        var library = try folder.library()

        let list = try await library.refresh { [app = library] step in
            guard step.done == 1 else { return }
            for photo in photos {
                _ = try? app.set(photo, at: at("09:00")) { $0.tags = ["地點|京都"] }
            }
        }.list

        for photo in photos {
            try #require(try library.values(of: photo) == RecordValues(tags: ["地點|京都"]))
            #expect(list[photo.path]?.record == .values(RecordValues(tags: ["地點|京都"])))
        }
    }

    @Test func PHOTOLIST_6_2_saysThatTheRecordIsNotKnown() async throws {
        try folder.image("旅行/IMG_0001.jpg")
        try folder.image("封面.jpg")
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")

        let list = try await folder.refresh().list

        #expect(list["旅行/IMG_0001.jpg"]?.record == .unreadable)
        #expect(list["封面.jpg"]?.record == ItemRecord.none)
    }

    // MARK: - The tags of an item's other files

    @Test func PHOTOLIST_34_1_givesTheTagsThatOnlyTheOtherFilesHave() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        try folder.fixture("nodate.mp4", to: "a.mov")
        let library = try folder.library()
        try library.set("a.CR2", at: at("09:00")) { $0.tags = ["分級|限制級", "地點|京都", "类型|ｃｏｓｐｌａｙ"] }
        try library.set("a.mov", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        try library.set("a.jpg", at: at("09:00")) { $0.tags = ["地點|京都", "類型|Cosplay"] }

        let item = try #require(try await folder.refresh().list["a.jpg"])

        #expect(item.record == .values(RecordValues(tags: ["地點|京都", "類型|Cosplay"])))
        #expect(item.otherTags == ["分級|限制級"])
    }

    @Test func PHOTOLIST_34_1_givesThemWhereTheMainFileHasNoRecord() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        try folder.image("b.jpg", .blue)
        try folder.library().set("a.CR2", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        let list = try await folder.refresh().list

        #expect(list["a.jpg"]?.record == ItemRecord.none)
        #expect(list["a.jpg"]?.otherTags == ["分級|限制級"])
        #expect(list["b.jpg"]?.otherTags == [])
    }

    @Test func PHOTOLIST_34_1_givesTheTagOfAFileThatIsNoPhoto() async throws {
        try folder.image("a.jpg")
        try folder.write("<plist/>", to: "a.AAE")
        try folder.library().set("a.AAE", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        #expect(try await folder.refresh().list["a.jpg"]?.otherTags == ["分級|限制級"])
    }

    @Test func PHOTOLIST_34_1_noticesATagThatComesLater() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        #expect(try await folder.refresh().list["a.jpg"]?.otherTags == [])
        try folder.library().set("a.CR2", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        let list = try await folder.refresh().list

        #expect(list["a.jpg"]?.otherTags == ["分級|限制級"])
        #expect(try folder.library().photoList() == list)
    }

    @Test func PHOTOLIST_34_1_keepsTheTagsOfTwoPhotosApart() async throws {
        try folder.image("a.png", .blue)
        try folder.image("a.jpg")
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }

        let list = try await folder.refresh().list

        #expect(list["a.png"]?.record == .values(RecordValues(tags: ["分級|限制級"])))
        #expect(list["a.jpg"]?.otherTags == [])
    }

    // MARK: - Unfiled, untagged, and folders

    @Test func PHOTOLIST_27_1_reportsTheItemsAtTheTopAsUnfiled() async throws {
        try folder.image("a.png")
        try folder.image("旅行/b.png")
        try folder.image("旅行/京都/c.png")

        let list = try await folder.refresh().list

        #expect(sorted(list.unfiled) == ["a.png"])
    }

    @Test func PHOTOLIST_27_1_reportsTheItemsWithoutTagsAsUntagged() async throws {
        for path in ["旅行/a.png", "旅行/b.png", "旅行/c.png", "d.png", "壞/e.png"] {
            try folder.image(path)
        }
        let library = try folder.library()
        try library.set("旅行/a.png", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try library.set("旅行/b.png", at: at("09:00")) { $0.title = "夜景" }
        try library.set("旅行/c.png", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try library.set("旅行/c.png", at: at("10:00")) { $0 = RecordValues() }
        try folder.write(#"{"records": ["#, to: "壞/_photocase.json")

        let list = try await folder.refresh().list

        #expect(sorted(list.untagged) == ["d.png", "旅行/b.png", "旅行/c.png"].sorted())
    }

    @Test func PHOTOLIST_27_1_goesByTheRecordOfTheMainFile() async throws {
        try folder.fixture("plain.jpg", to: "a.CR2")
        try folder.image("a.jpg")
        try folder.library().set("a.CR2", at: at("09:00")) { $0.tags = ["地點|京都"] }

        let list = try await folder.refresh().list

        #expect(sorted(list.untagged) == ["a.jpg"])
    }

    @Test func PHOTOLIST_28_1_countsTheItemsOfEachFolder() async throws {
        for path in ["a.png", "旅行/b.png", "旅行/c.jpg", "旅行/2026/京都/d.png", "旅行記/e.png"] {
            try folder.image(path)
        }
        try folder.fixture("nodate.mp4", to: "旅行/c.mov")
        try folder.write("說明", to: "文件/說明.txt")
        try FileManager.default.createDirectory(
            at: folder.url.appendingPathComponent("空的"), withIntermediateDirectories: false)

        let list = try await folder.refresh().list

        /// Each folder with its counts and the folders right inside it, whatever order they come in.
        var found: [String: [String]] = [:]
        func visit(_ count: FolderCount) {
            found[count.path] = ["\(count.own) of \(count.total)"] + count.folders.map(\.path).sorted()
            count.folders.forEach(visit)
        }
        visit(list.folders)
        #expect(
            found == [
                "": ["1 of 5"] + ["旅行", "旅行記"].sorted(),
                "旅行": ["2 of 3", "旅行/2026"],
                "旅行/2026": ["0 of 1", "旅行/2026/京都"],
                "旅行/2026/京都": ["1 of 1"],
                "旅行記": ["1 of 1"],
            ])
    }
}
