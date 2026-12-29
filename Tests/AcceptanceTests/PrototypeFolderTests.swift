import Foundation
import PhotocaseCore
import Testing

/// The folder in which the prototype of the app kept its lists and small copies of all photos, which stays in a library that
/// it was used with.
@Suite struct PrototypeFolderTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// What is in the folder of the prototype, however it is written.
    private var ofThePrototype: Set<String> {
        folder.contents.filter { $0.lowercased().hasPrefix("_photo-agent/") }
    }

    @Test(arguments: ["_photo-agent", "_Photo-Agent"])
    func LIBRARY_43_1_listsReadsAndWritesNothingInIt(name: String) async throws {
        let deeper = "旅行/_photo-agent/海邊.jpg"
        for path in ["封面.jpg", "\(name)/thumbs/1.jpg", deeper] { try folder.fixture("tagged.jpg", to: path) }
        try folder.write("{}", to: "\(name)/index.json")
        try folder.markNotRead("\(name)/thumbs/1.jpg")
        let before = ofThePrototype
        #expect(before.count == 4)

        let list = try await folder.refresh().list

        #expect(list.paths == ["封面.jpg", deeper].sorted())
        for path in ["封面.jpg", deeper] { #expect(list[path]?.record == .values(carriedByTaggedFiles), "\(path)") }
        #expect(ofThePrototype == before)
        if TestFolder.showsReads() { #expect(!folder.wasRead("\(name)/thumbs/1.jpg")) }
    }

    /// Otherwise the photo would get that record: it is the only file like the one that the record is about.
    @Test func LIBRARY_43_1_readsNoTagFileInIt() async throws {
        let size = try folder.image("_photo-agent/thumbs/1.png", modified: at("07:00"))
        try folder.writeTagFile(
            in: "_photo-agent/thumbs", [written("1.png", size: size, changed: at("08:00"), ["rating": 4])])
        try folder.copy("_photo-agent/thumbs/1.png", to: "旅行/1.png")
        let before = ofThePrototype

        for _ in 1...2 {
            let refreshed = try await folder.refresh()
            #expect(refreshed.list.paths == ["旅行/1.png"])
            #expect(refreshed.list["旅行/1.png"]?.record == ItemRecord.none)
            #expect(refreshed.report.upToDate == UpToDateReport())
        }
        #expect(ofThePrototype == before)
    }

    /// The folder of the prototype while a library is made as a version of the app from before left it, which listed the
    /// copies in it.
    private let old = "old-photo-agent"

    /// Gives the folder its name, on the disk and in the photo list.
    private func nameTheFolder() throws {
        try folder.move(old, to: "_photo-agent")
        let file = try folder.photoListFile()
        let text = try #require(folder.text(file))
        try #require(text.contains(old))
        try folder.write(text.replacingOccurrences(of: old, with: "_photo-agent"), to: file)
    }

    /// The photo list has the copies, with their thumbnails, and beside them is a tag file.
    private func listTheCopies(beside photo: String?) async throws {
        if let photo { try folder.image(photo) }
        let size = try folder.image("\(old)/thumbs/1.png", .blue)
        try folder.image("\(old)/thumbs/2.png", .blue, width: 60)
        try folder.writeTagFile(in: "\(old)/thumbs", [written("1.png", size: size, ["rating": 4])])
        let listed = try await folder.refresh().list
        try #require(listed.items.count == (photo == nil ? 2 : 3))
        try #require(listed["\(old)/thumbs/1.png"]?.record == .values(RecordValues(rating: 4)))
        try #require(folder.thumbnailFiles.count == listed.items.count)
        try nameTheFolder()
    }

    @Test(arguments: ["封面.png", nil])
    func LIBRARY_43_1_leavesOutWhatThePhotoListHasOfIt(photo: String?) async throws {
        try await listTheCopies(beside: photo)
        let (before, paths) = (ofThePrototype, photo.map { [$0] } ?? [])

        #expect(try folder.library().photoList()?.paths ?? [] == paths)
        let refreshed = try await folder.refresh()

        #expect(refreshed.list.paths == paths)
        #expect(refreshed.report.upToDate == UpToDateReport())
        #expect(ofThePrototype == before)
        #expect(try folder.library().photoList() == refreshed.list)
        // Without a photo, the cache can stay as it is.
        guard photo != nil else { return }
        #expect(folder.thumbnailFiles.count == 1)
        #expect(folder.text(try folder.photoListFile())?.contains("photo-agent") == false)
    }

    @Test(arguments: ["旅行/小圖.png", "舊的/thumbs/1.png"])
    func LIBRARY_43_1_keepsACopyPrivateThatLeavesIt(copy: String) async throws {
        let small = "_photo-agent/thumbs/1.png"
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.png")
        let size = try folder.image(small, .blue, modified: at("07:00"))
        let entry = logged(
            PhotoPath(small), size: size, modified: at("07:00"), changed: at("09:00"), after: ["tags": ["分級|限制級"]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [entry])])
        #expect(try await folder.refresh().list.paths == ["a.png"])

        if copy.hasPrefix("旅行") {
            try folder.copy(small, to: copy)
        } else {
            try folder.move("_photo-agent", to: "舊的")
        }
        let refreshed = try await folder.refresh()

        #expect(refreshed.list.paths == ["a.png", copy].sorted())
        #expect(refreshed.report.upToDate == UpToDateReport())
        let hiding = PhotoFilter(hiddenTags: refreshed.library.rules.restrictedTags)
        #expect(refreshed.list.items.filter(hiding.matches).map(\.photo.path) == ["a.png"])
    }

    /// The photo list says that the copy looks like a private photo, and that this one is in the folder.
    @Test func LIBRARY_43_1_keepsWhatLooksLikeAPrivateCopyHiddenFromTheOpeningOn() async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.png")
        try folder.image("\(old)/thumbs/1.png", .blue, modified: at("07:00"))
        try folder.copy("\(old)/thumbs/1.png", to: "旅行/小圖.png")
        try folder.library().set(PhotoPath("\(old)/thumbs/1.png"), at: at("09:00")) { $0.tags = ["分級|限制級"] }
        try await folder.refresh()
        try nameTheFolder()

        let library = try folder.library()
        let list = try #require(try library.photoList())

        #expect(list.paths == ["a.png", "旅行/小圖.png"])
        let hiding = PhotoFilter(hiddenTags: library.rules.restrictedTags)
        #expect(list.items.filter(hiding.matches).map(\.photo.path) == ["a.png"])
    }

    @Test(arguments: ["_photo-agent", "_Photo-Agent", "_photo-agent/thumbs"], [true, false])
    func LIBRARY_43_1_refusesAPlanThatNamesIt(name: String, isThere: Bool) async throws {
        try folder.image("a.png")
        if isThere { try folder.image("_photo-agent/thumbs/1.png", .blue) }
        try await folder.refresh()
        let (contents, files) = (folder.contents, folder.allFiles)

        let error = await #expect(throws: PlanError.self) {
            try await folder.organize([["path": "a.png", "folder": name]])
        }

        let mistakes = try #require(error?.mistakes)
        #expect(mistakes.map(\.field) == ["folder"])
        #expect(mistakes.first?.explanation.contains(name) == true)
        #expect(folder.contents == contents && folder.allFiles == files)

        try await folder.organize([["path": "a.png", "folder": "旅行/_photo-agent"]])
        #expect(folder.contents.contains("旅行/_photo-agent/a.png") && !folder.contents.contains("a.png"))
    }

    @Test func LIBRARY_43_1_doesNotRefreshForWhatThePrototypeWrites() async throws {
        let outside = try TestFolder()
        try outside.image("new.png", .blue)
        try folder.image("a.png")
        try folder.image("_photo-agent/thumbs/1.png", .blue, width: 60)
        let log = WatchLog(try folder.library())
        try #require(try await log.wait { !$0.refreshes.isEmpty }, "watching did not refresh the library at the start")

        try otherProgram(
            in: folder.url, #"echo "{}" > _photo-agent/index.json; cp "$1/new.png" _photo-agent/thumbs/2.png"#,
            [outside.url.path])
        // Waits for what must not come: five seconds is the time in which the core has to notice a change.
        let refreshedAgain = try await log.wait(seconds: 7) { $0.results.count > 1 }
        #expect(!refreshedAgain)

        // On a machine that is slow for a moment, such a refresh comes only now. It is not the one that finds this photo.
        try otherProgram(in: folder.url, #"cp "$1/new.png" ."#, [outside.url.path])
        try #require(try await log.wait { $0.refreshes.last?.report.list.paths.contains("new.png") == true })
        #expect(log.refreshes.dropFirst().first?.report.list.paths == ["a.png", "new.png"])
    }
}
