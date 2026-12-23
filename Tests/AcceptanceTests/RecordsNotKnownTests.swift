import Foundation
import PhotocaseCore
import Testing

/// What a refresh says of a photo whose record goes away while it runs, or is in a file that cannot be read now.
@Suite struct RecordsNotKnownTests {
    static let restricted: TagPath = "分級|限制級"

    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// The paths of the items that stay while restricted items are hidden.
    func shown(_ list: PhotoList) -> [String] {
        sorted(list.items.filter(PhotoFilter(hiddenTags: [Self.restricted]).matches))
    }

    // MARK: - Records that go away during a refresh

    /// `change` runs in the library's folder once all items are done, and before the list is made. The record of `a.png`
    /// is new to the tag file: this refresh takes it from another device's log.
    @Test(arguments: [
        "rm 旅行/_photocase.json",
        #"printf '{"records": [{"filename": "c.png", "rating": 2}]}' > 旅行/_photocase.json"#,
        "mv 旅行 京都",
    ])
    func PHOTOLIST_6_2_keepsTheRecordsThatGoAwayDuringTheRefresh(change: String) async throws {
        try folder.image("封面.png")
        let size = try folder.image("旅行/a.png", .blue)
        try folder.image("旅行/b.jpg")
        try folder.fixture("plain.jpg", to: "旅行/b.CR2")
        var library = try folder.library()
        try library.restrict([Self.restricted], at: at("08:00"))
        try library.set("旅行/b.CR2", at: at("09:00")) { $0.tags = [Self.restricted] }
        let given = logged("旅行/a.png", size: size, changed: at("09:00"), after: ["tags": [Self.restricted.text]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [given])])

        let list = try await library.refresh { [url = folder.url] step in
            guard step.done == step.total else { return }
            do { try otherProgram(in: url, change) } catch { Issue.record(error) }
        }.list

        #expect(folder.writtenRecord("旅行/a.png") == nil)
        #expect(list.paths == ["封面.png", "旅行/a.png", "旅行/b.jpg"].sorted())
        #expect(list["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list["旅行/b.jpg"]?.otherTags == [Self.restricted])
        #expect(shown(list) == ["封面.png"])
    }

    /// The record of `b.png` is cleared at the same moment: that is a record, not one that has gone.
    @Test func PHOTOLIST_6_2_keepsARecordThatMovesAndNotOneThatIsCleared() async throws {
        try folder.image("a.png")
        try folder.image("b.png", .blue)
        var library = try folder.library()
        try library.set("a.png", at: at("09:00")) { $0.tags = [Self.restricted] }
        try library.set("b.png", at: at("09:00")) { $0.tags = ["地點|京都"] }

        nonisolated(unsafe) let folder = folder
        let list = try await library.refresh { [app = library] step in
            guard step.done == step.total else { return }
            do {
                try app.set("b.png", at: at("10:00")) { $0 = RecordValues() }
                let records = folder.writtenRecords()
                try folder.writeTagFile(records.filter { $0["filename"] as? String != "a.png" })
                try folder.move("a.png", to: "旅行/a.png")
                try folder.writeTagFile(in: "旅行", records.filter { $0["filename"] as? String == "a.png" })
            } catch { Issue.record(error) }
        }.list

        #expect(list["a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(list["b.png"]?.record == .values(RecordValues()))

        let next = try await folder.refresh().list
        #expect(next.paths == ["b.png", "旅行/a.png"])
        #expect(next["旅行/a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
        #expect(next["b.png"]?.record == .values(RecordValues()))
    }

    // MARK: - `.xmp` files

    @Test func PHOTOLIST_6_2_doesNotKnowTheRecordOfAPhotoWhoseXMPFileIsNotDownloaded() async throws {
        let xmp = lightroomXMP(Carried(hierarchical: ["分級|限制級"]))
        for path in ["a.png", "b.png", "c.png", "d.jpg"] { try folder.image(path) }
        try folder.library().set("b.png", at: at("09:00")) { $0.rating = 4 }
        try folder.write(xmp, to: "a.xmp")
        try folder.write(xmp, to: "b.xmp")
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["a.xmp", "b.xmp", "d.jpg"])

        let list = try await folder.refresh(in: drive).list

        #expect(list["a.png"]?.record == .unreadable)
        #expect(list["b.png"]?.record == .values(RecordValues(rating: 4)))
        #expect(list["c.png"]?.record == ItemRecord.none)
        #expect(list["d.jpg"]?.record == ItemRecord.none)
        #expect(shown(list) == ["b.png", "c.png", "d.jpg"])
        #expect(sorted(list.untagged) == ["b.png", "c.png", "d.jpg"])
        #expect(try folder.library(in: drive).photoList() == list)

        drive.setNotDownloaded(["d.jpg"])
        let after = try await folder.refresh(in: drive).list
        #expect(after["a.png"]?.record == .values(RecordValues(tags: [Self.restricted])))
    }

    @Test func PHOTOLIST_6_2_doesNotKnowTheRecordOfAPhotoWhoseXMPFileCannotBeRead() async throws {
        try folder.image("a.png")
        try folder.write(exiftoolXMP(Carried(rating: "3")), to: "a.xmp")
        try folder.image("c.png", .blue)
        try folder.write(exiftoolXMP(Carried()), to: "c.xmp")
        try folder.setReadable("a.xmp", false)
        let drive = TestCloudDrive(folder)
        try await folder.refresh(in: drive)
        drive.setNotDownloaded(["c.xmp"])

        let list = try await folder.refresh(in: drive).list

        #expect(list["a.png"]?.record == .unreadable)
        #expect(list["c.png"]?.record == ItemRecord.none)

        try folder.setReadable("a.xmp", true)
        #expect(try await folder.refresh(in: drive).list["a.png"]?.record == .values(RecordValues(rating: 3)))
    }

    @Test(arguments: ["a.xmp", "a.png"])
    func PHOTOLIST_6_2_doesNotKnowTheRecordWhereAFileIsSavedDuringTheRefresh(file: String) async throws {
        let outside = try TestFolder()
        try outside.image("a.png", .blue, width: 60, height: 80)
        try outside.write(lightroomXMP(Carried(hierarchical: ["分級|限制級"], rating: "3")), to: "a.xmp")
        try folder.image("a.png")
        try folder.write(lightroomXMP(Carried(hierarchical: ["分級|限制級"])), to: "a.xmp")
        var library = try folder.library()

        let list = try await library.refresh { [url = folder.url, other = outside.url] step in
            guard step.done == 0 else { return }
            do { try otherProgram(in: url, #"cp "$1/$2" "$2""#, [other.path, file]) } catch { Issue.record(error) }
        }.list

        #expect(list["a.png"]?.record == .unreadable)
        let next = try await folder.refresh().list["a.png"]
        #expect(next?.record == .values(RecordValues(tags: [Self.restricted], rating: file == "a.xmp" ? 3 : 0)))
    }
}
