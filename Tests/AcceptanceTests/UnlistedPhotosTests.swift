import Foundation
import PhotocaseCore
import Testing

/// Refreshes that find no photo, or a folder that lists nothing.
@Suite struct UnlistedPhotosTests {
    let folder: TestFolder
    /// Where the photos go that the library does not list any more.
    let elsewhere: TestFolder

    init() throws {
        folder = try TestFolder()
        elsewhere = try TestFolder()
    }

    /// The name of the file with an item's thumbnail.
    func thumbnailFile(_ path: String, _ refreshed: Refreshed) throws -> String {
        let item = try #require(refreshed.list[path])
        return thumbnailsFolder + "/" + (try #require(refreshed.library.thumbnail(of: item))).lastPathComponent
    }

    /// Expects that none of these photos was read since `markNotRead`.
    func expectNotRead(_ paths: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        guard TestFolder.showsReads() else { return }
        for path in paths {
            #expect(!folder.wasRead(path), "\(path) was read", sourceLocation: sourceLocation)
        }
    }

    // MARK: - No photo in the library

    @Test func PHOTOLIST_36_1_failsWhereNoPhotoIsListedAnyMore() async throws {
        try folder.image("a.png", .red)
        try folder.image("旅行/b.png", .blue)
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        let first = try await folder.refresh()
        try folder.move("a.png", away: elsewhere)
        try folder.move("旅行", away: elsewhere)
        try folder.writeLog(iPhone, [HeldLibrary.iPhoneLog])
        let (files, cache) = (folder.allFiles, folder.cacheState)

        await #expect(throws: LibraryError.foundNoPhotos) { try await folder.refresh() }

        #expect(folder.allFiles == files)
        #expect(folder.cacheState == cache)
        #expect(try folder.library().photoList() == first.list)

        try elsewhere.move("a.png", away: folder)
        try elsewhere.move("旅行", away: folder)
        try folder.markNotRead("a.png")
        try folder.markNotRead("旅行/b.png")
        let after = try await folder.refresh()
        #expect(after.list == first.list)
        #expect(after.thumbnail("a.png")?.color == .red)
        #expect(after.thumbnail("旅行/b.png")?.color == .blue)
        #expect(after.library.rules.restrictedTags == ["私人"])
        expectNotRead(["a.png", "旅行/b.png"])
    }

    @Test(arguments: [true, false])
    func PHOTOLIST_36_1_goesOnOnceTheListIsDeletedOrAPhotoIsThere(isDeleted: Bool) async throws {
        try folder.image("a.png", .red)
        try folder.image("b.png", .blue)
        try await folder.refresh()
        try folder.remove("a.png")
        try folder.remove("b.png")
        try folder.write("筆記", to: "筆記.txt")
        await #expect(throws: LibraryError.foundNoPhotos) { try await folder.refresh() }

        if isDeleted {
            try folder.remove(try folder.photoListFile())
            #expect(try await folder.refresh().list.items.isEmpty)
        } else {
            try folder.image("c.png", .blue, width: 60, height: 80)
            #expect(try await folder.refresh().list.paths == ["c.png"])
            #expect(folder.thumbnailFiles.count == 1)
        }
    }

    @Test(arguments: [[], ["筆記.txt"]], [true, false])
    func PHOTOLIST_36_1_leavesAFolderWithoutPhotosAsItIs(files: [String], isWritable: Bool) async throws {
        for file in files { try folder.write("筆記", to: file) }
        let contents = folder.contents
        try folder.setWritable(isWritable)
        defer { try? folder.setWritable(true) }

        let empty = try? await folder.refresh()

        #expect(empty?.list.items.isEmpty == true)
        #expect(folder.contents == contents)

        try folder.setWritable(true)
        try folder.image("a.png")
        let first = try await folder.refresh()
        #expect(first.list.paths == ["a.png"])
        try folder.setWritable(isWritable)
        #expect(try await folder.refresh().list == first.list)
    }

    @Test func PHOTOLIST_36_1_keepsTheThumbnailsThatComeBeforeThePhotos() async throws {
        try folder.image("a.png", .red)
        try folder.image("旅行/b.png", .blue)
        try await folder.refresh()
        try folder.remove(try folder.photoListFile())
        try folder.move("a.png", away: elsewhere)
        try folder.move("旅行", away: elsewhere)
        let thumbnails = folder.thumbnailFiles
        try #require(thumbnails.count == 2)

        #expect(try await folder.refresh().list.items.isEmpty)
        #expect(folder.thumbnailFiles == thumbnails)

        try elsewhere.move("a.png", away: folder)
        try elsewhere.move("旅行", away: folder)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.png", "旅行/b.png"])
        let after = try await folder.refresh(in: drive)
        #expect(after.list.paths == ["a.png", "旅行/b.png"])
        #expect(after.list.items.allSatisfy { $0.contents == .pending })
        #expect(after.thumbnail("a.png")?.color == .red)
        #expect(after.thumbnail("旅行/b.png")?.color == .blue)
    }

    // MARK: - No file in a folder

    /// A library with a photo of its own, one in `旅行`, which has a record, and one in a folder inside that. None of them
    /// has the size of another: the core would take it for a copy.
    func makeLibrary() async throws -> Refreshed {
        try folder.image("a.png", .red)
        try folder.image("旅行/b.png", .blue, bytes: 5_000)
        try folder.image("旅行/京都/c.png", .blue, width: 60, height: 80)
        try folder.library().set("旅行/b.png", at: at("09:00")) { $0.rating = 4 }
        let refreshed = try await folder.refresh()
        try #require(folder.thumbnailFiles.count == 3)
        return refreshed
    }

    /// `旅行` is there afterwards, and holds nothing.
    func emptyTheFolder() throws {
        for path in ["旅行/b.png", "旅行/_photocase.json", "旅行/京都"] { try folder.move(path, away: elsewhere) }
        try #require(folder.contents.filter { $0.hasPrefix("旅行") } == ["旅行/"])
    }

    @Test func PHOTOLIST_36_1_keepsWhatItKnowsOfAFolderThatListsNothing() async throws {
        let first = try await makeLibrary()
        let thumbnails = folder.thumbnailFiles
        try emptyTheFolder()

        for _ in 1...2 {
            #expect(try await folder.refresh().list.paths == ["a.png"])
            #expect(folder.thumbnailFiles == thumbnails)
            #expect(folder.contents.filter { $0.hasPrefix("旅行") } == ["旅行/"])
        }

        try folder.remove("旅行")
        try elsewhere.move("旅行", away: folder)
        try folder.markNotRead("旅行/b.png")
        try folder.markNotRead("旅行/京都/c.png")
        let after = try await folder.refresh()
        #expect(after.list == first.list)
        #expect(after.thumbnail("旅行/b.png")?.color == .blue)
        #expect(after.thumbnail("旅行/京都/c.png")?.height == 80)
        expectNotRead(["旅行/b.png", "旅行/京都/c.png"])
    }

    /// `left` is what the folder still holds, or nil where the folder itself is gone.
    @Test(arguments: [".DS_Store", "_photocase.json", "筆記.txt", nil])
    func PHOTOLIST_36_1_forgetsAFolderThatAPersonEmptied(left: String?) async throws {
        let first = try await makeLibrary()
        let kept = try thumbnailFile("a.png", first)
        func leave() throws {
            switch left {
            case nil: try folder.remove("旅行")
            case "_photocase.json"?: try folder.writeTagFile(in: "旅行", [written("b.png", ["rating": 4])])
            case let name?: try folder.write("x", to: "旅行/\(name)")
            }
        }

        try emptyTheFolder()
        try leave()
        #expect(try await folder.refresh().list.paths == ["a.png"])
        #expect(folder.thumbnailFiles == [kept])

        // The same, once the folder listed nothing for a while.
        if left != nil { try folder.remove("旅行") }
        try elsewhere.move("旅行", away: folder)
        try await folder.refresh()
        try emptyTheFolder()
        #expect(try await folder.refresh().list.paths == ["a.png"])
        #expect(folder.thumbnailFiles.count == 3)
        try leave()
        #expect(try await folder.refresh().list.paths == ["a.png"])
        #expect(folder.thumbnailFiles == [kept])
    }

    @Test(arguments: [true, false])
    func PHOTOLIST_36_1_keepsNothingOfAPhotoThatIsAtAnotherPath(isMovedBack: Bool) async throws {
        try folder.image("a.png", .red)
        try folder.image("旅行/b.png", .blue)
        try folder.image("旅行/c.png", .red, width: 60, height: 80)
        let first = try await folder.refresh()
        let (own, unlisted) = (try thumbnailFile("a.png", first), try thumbnailFile("旅行/c.png", first))
        try folder.move("旅行/b.png", to: "京都/b.png")
        try folder.move("旅行/c.png", away: elsewhere)
        try folder.markNotRead("a.png")
        try folder.markNotRead("京都/b.png")

        let after = try await folder.refresh()

        #expect(after.list.paths == ["a.png", "京都/b.png"])
        #expect(after.thumbnail("京都/b.png")?.color == .blue)
        expectNotRead(["a.png", "京都/b.png"])
        let moved = try thumbnailFile("京都/b.png", after)
        #expect(folder.thumbnailFiles == [own, moved, unlisted])

        if isMovedBack {
            try folder.move("京都/b.png", to: "旅行/b.png")
            try folder.markNotRead("旅行/b.png")
            let back = try await folder.refresh()
            #expect(back.list.paths == ["a.png", "旅行/b.png"])
            #expect(back.thumbnail("旅行/b.png")?.color == .blue)
            #expect(folder.thumbnailFiles == [own, try thumbnailFile("旅行/b.png", back)])
            expectNotRead(["旅行/b.png"])
        } else {
            try folder.remove("旅行")
            #expect(try await folder.refresh().list == after.list)
            #expect(folder.thumbnailFiles == [own, moved])
        }
    }
}
