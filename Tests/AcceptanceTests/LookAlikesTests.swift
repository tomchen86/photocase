import Foundation
import PhotocaseCore
import Testing

/// A file with the size and the time of a photo that it is not: a copy, or another frame of a burst.
@Suite struct LookAlikesTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"
    let shot = utc("2026-08-14T15:30:05.000Z")

    init() throws {
        folder = try TestFolder()
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
    }

    /// Writes a photo. All that are written so have one size, and one modification time but for the seconds.
    private func photo(_ path: String, seconds: Double = 0, bytes: Int = 1200) throws {
        try folder.photo(path, bytes: bytes, modified: shot.addingTimeInterval(seconds))
    }

    /// What each item of the library looks like, once it is refreshed. The next one who opens it is given the same.
    private func looks(
        as device: Device = macBook, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> [String: [LookAlike]] {
        let refreshed = try await folder.refresh(as: device)
        let given = try refreshed.library.photoList()
        #expect(given == refreshed.list, sourceLocation: sourceLocation)
        let looks = refreshed.list.items.filter { !$0.lookAlikes.isEmpty }.map { ($0.photo.path, $0.lookAlikes) }
        return Dictionary(uniqueKeysWithValues: looks)
    }

    // MARK: - What an item looks like

    @Test func PHOTOLIST_39_2_givesTheTagsOfThePhotosThatAnItemLooksLike() async throws {
        try photo("a.png")
        try folder.copy("a.png", to: "旅行/b.png")
        try photo("旅行/c.png", seconds: -2)
        try photo("旅行/d.png", seconds: 3)
        try photo("旅行/e.png", bytes: 1201)
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted, "地點|京都"] }
        try folder.library().set("旅行/c.png", at: at("09:01")) { $0.tags = ["地點|京都"] }

        let both = [LookAlike(photo: "a.png", tags: [restricted, "地點|京都"])]
        let one = [LookAlike(photo: "旅行/c.png", tags: ["地點|京都"])]
        #expect(try await looks() == ["a.png": one, "旅行/b.png": both, "旅行/c.png": both])
        #expect(try folder.allValues().keys.sorted() == ["a.png", "旅行/c.png"])

        try folder.library().set("a.png", at: at("09:10")) { $0.tags = ["地點|京都"] }
        let left = [LookAlike(photo: "a.png", tags: ["地點|京都"])]
        #expect(try await looks() == ["a.png": one, "旅行/b.png": left, "旅行/c.png": left])
    }

    /// Its record waits where it was, or beside it where another photo has come there.
    @Test(arguments: [false, true])
    func PHOTOLIST_39_2_looksLikeAPhotoThatCouldBeEitherOfTwoFiles(isPlaceTaken: Bool) async throws {
        try photo("旅行/a.png")
        try folder.library().set("旅行/a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.copy("旅行/a.png", to: "秘密/c.png")
        try folder.move("旅行/a.png", to: "龍/b.png")
        if isPlaceTaken {
            try photo("京都/a.png", bytes: 1500)
            try folder.library().set("京都/a.png", at: at("09:01")) { $0.rating = 3 }
            try folder.move("京都/a.png", to: "旅行/a.png")
        }
        let waiting = LookAlike(photo: isPlaceTaken ? "旅行/a.png (2)" : "旅行/a.png", tags: [restricted])

        for _ in 1...2 { #expect(try await looks() == ["秘密/c.png": [waiting], "龍/b.png": [waiting]]) }
        #expect(try folder.library().values(of: waiting.photo) == RecordValues(tags: [restricted]))
    }

    @Test func PHOTOLIST_39_2_looksLikeAPhotoOfWhichOnlyALogTells() async throws {
        try photo("旅行/a.png")
        try folder.library().set("旅行/a.png", at: at("09:00")) { $0.tags = [restricted] }
        for copy in ["b.png", "c.png"] { try folder.copy("旅行/a.png", to: copy) }
        try folder.remove("旅行")

        let gone = LookAlike(photo: "旅行/a.png", tags: [restricted])
        #expect(try await looks() == ["b.png": [gone], "c.png": [gone]])
    }

    /// Its record states no time, so only its file tells what it looks like.
    @Test(arguments: [nil, 1200])
    func PHOTOLIST_39_2_looksLikeAPhotoOfWhichAnotherProgramWrote(size: Int?) async throws {
        try photo("a.png")
        try folder.copy("a.png", to: "b.png")
        try folder.writeTagFile([written("a.png", size: size, ["tags": [restricted.text]])])

        #expect(try await looks() == ["b.png": [LookAlike(photo: "a.png", tags: [restricted])]])
        #expect(try folder.allValues() == ["a.png": RecordValues(tags: [restricted])])
    }

    /// The photo has another size since, but it is still the one that the copy was made of.
    @Test func PHOTOLIST_39_2_looksLikeAPhotoThatWasEditedSince() async throws {
        try photo("a.png")
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.copy("a.png", to: "b.png")
        try await folder.refresh()
        try photo("a.png", seconds: 3600, bytes: 1300)

        for _ in 1...2 {
            #expect(try await looks() == ["b.png": [LookAlike(photo: "a.png", tags: [restricted])]])
            #expect(try folder.allValues() == ["a.png": RecordValues(tags: [restricted])])
        }
    }

    @Test func PHOTOLIST_39_2_looksLikeAPhotoByAnyOfItsFiles() async throws {
        try photo("a.CR2")
        try photo("b.CR2")
        try photo("b.jpg", bytes: 700)
        try folder.library().set("a.CR2", at: at("09:00")) { $0.tags = [restricted] }

        let first = [LookAlike(photo: "a.CR2", tags: [restricted])]
        #expect(try await looks() == ["b.jpg": first])
        #expect(try folder.library().photoList()?["b.jpg"]?.otherTags == [])

        try folder.library().set("b.CR2", at: at("09:10")) { $0.tags = [restricted] }
        #expect(try await looks() == ["a.CR2": [LookAlike(photo: "b.CR2", tags: [restricted])], "b.jpg": first])
        #expect(try folder.library().photoList()?["b.jpg"]?.otherTags == [restricted])
    }

    // MARK: - The raw of a private photo

    /// A camera that writes every raw with one size took two photos in one second. One is private, and its raw was copied.
    /// The other one shows, as it did before.
    @Test func PHOTOLIST_39_2_looksLikeTheRawOfAPhotoOnlyByItsMainFile() async throws {
        for (name, bytes) in [("旅行/a", 700), ("b", 701)] {
            try photo("\(name).jpg", bytes: bytes)
            try photo("\(name).CR2")
        }
        try folder.library().set("旅行/a.jpg", at: at("09:00")) { $0.tags = [restricted] }
        try folder.copy("旅行/a.CR2", to: "匯出/a.CR2")

        for _ in 1...2 {
            #expect(try await looks() == ["匯出/a.CR2": [LookAlike(photo: "旅行/a.CR2", tags: [restricted])]])
            let items = try #require(try folder.library().photoList()).items
            #expect(items.filter(PhotoFilter(hiddenTags: [restricted]).matches).map(\.photo) == ["b.jpg"])
        }

        for file in ["旅行/a.jpg", "旅行/a.CR2"] { try folder.remove(file) }
        let list = try await folder.refresh().list
        #expect(list["匯出/a.CR2"]?.record == .values(RecordValues(tags: [restricted])))
    }

    /// The tag file of the private photo is gone, and no log tells of it.
    @Test func PHOTOLIST_39_2_looksLikeALostRawOnlyByItsMainFile() async throws {
        for (name, bytes) in [("旅行/a", 700), ("b", 701)] {
            try photo("\(name).jpg", bytes: bytes)
            try photo("\(name).CR2")
        }
        try folder.writeTagFile(
            in: "旅行", [written("a.jpg", size: 700, changed: at("08:00"), ["tags": [restricted.text]])])
        try folder.copy("旅行/a.CR2", to: "匯出/a.CR2")
        try await folder.refresh()
        #expect(try folder.library().values(of: "旅行/a.CR2")?.tags == [restricted])

        try folder.remove("旅行/_photocase.json")
        for _ in 1...2 {
            #expect(try await looks() == ["匯出/a.CR2": [LookAlike(photo: "旅行/a.CR2", tags: [restricted])]])
            let items = try #require(try folder.library().photoList()).items
            #expect(items.filter(PhotoFilter(hiddenTags: [restricted]).matches).map(\.photo) == ["b.jpg"])
        }
    }

    // MARK: - During a refresh

    /// The log of the iPhone comes once the refresh has brought the library up to date.
    @Test func PHOTOLIST_39_2_looksLikeAPhotoThatGetsItsTagDuringTheRefresh() async throws {
        try photo("a.png")
        try folder.copy("a.png", to: "旅行/b.png")
        let line = logLine(
            id: "p1", time: at("10:00"),
            [logged("a.png", size: 1200, changed: at("10:00"), after: ["tags": [restricted.text]])])
        var library = try folder.library()

        let list = try await library.refresh { [folder] step in
            guard step.done == 1 else { return }
            try? folder.writeLog(iPhone, [line])
        }.list

        #expect(list["a.png"]?.record == .values(RecordValues(tags: [restricted])))
        #expect(list["旅行/b.png"]?.lookAlikes == [LookAlike(photo: "a.png", tags: [restricted])])
    }

    // MARK: - Two devices

    /// What the drive keeps of the two tag files that both devices wrote.
    enum Kept: Sendable, CaseIterable { case ofTheMacBook, ofTheIPhone }

    @Test(arguments: Kept.allCases)
    func PHOTOLIST_39_2_hidesAPhotoThatTwoDevicesMovedAtOnce(kept: Kept) async throws {
        try photo("匯入/a.png")
        try folder.library().set("匯入/a.png", at: at("09:00")) { $0.tags = [restricted] }
        try await folder.refresh()
        let phone = try folder.copyOfLibrary()
        try folder.move("匯入/a.png", to: "旅行/a.png")
        try await folder.refresh()
        try phone.move("匯入/a.png", to: "匯入/b.png")
        try await phone.refresh(as: iPhone)

        // The drive brings each device what the other one did.
        try FileManager.default.copyItem(
            at: phone.url.appendingPathComponent("匯入/b.png"), to: folder.url.appendingPathComponent("匯入/b.png"))
        if kept == .ofTheIPhone {
            for tagFile in ["匯入/_photocase.json", "旅行/_photocase.json"] {
                let path = folder.url.appendingPathComponent(tagFile).path
                try? FileManager.default.removeItem(atPath: path)
                if let text = phone.text(tagFile) { try folder.write(text, to: tagFile) }
            }
        }

        for device in [macBook, iPhone, macBook] {
            let refreshed = try await folder.refresh(as: device)
            let shown = refreshed.list.items.filter(PhotoFilter(hiddenTags: [restricted]).matches)
            #expect(refreshed.list.paths == ["匯入/b.png", "旅行/a.png"].sorted())
            #expect(shown.map(\.photo.path) == [], "on \(device.name)")
        }
    }
}
