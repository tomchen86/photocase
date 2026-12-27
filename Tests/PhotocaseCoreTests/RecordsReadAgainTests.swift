import Foundation
import Testing

@testable import PhotocaseCore

/// The items of a list with what the tag files hold by now, for an app that changed one of them.
@Suite final class RecordsReadAgainTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-again-\(UUID().uuidString)", isDirectory: true)
    private let photos = ["a.jpg", "a.cr2", "旅行/b.png"]

    init() throws {
        for photo in photos {
            let file = folder.appendingPathComponent(photo)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(photo.utf8).write(to: file)
        }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func open() throws -> Library {
        try Library.open(folder, as: Device(id: "11111111-1111-4111-8111-111111111111", name: "Mac"))
    }

    @Test func givesEachItemTheRecordsOfItsFiles() async throws {
        var library = try open()
        try library.change(["a.jpg"]) { $1.tags = ["海邊"] }
        let items = try await library.refresh().list.items
        try #require(items.map(\.photo.path).sorted() == ["a.jpg", "旅行/b.png"])
        #expect(library.withRecordsNow(items) == items)

        try library.change(["a.jpg", "旅行/b.png"]) { $1.rating = 4 }
        try library.change(["a.cr2"]) { $1.tags = ["海邊", "日落"] }

        let now = Dictionary(uniqueKeysWithValues: library.withRecordsNow(items).map { ($0.photo.path, $0) })
        #expect(now["a.jpg"]?.record == .values(RecordValues(tags: ["海邊"], rating: 4)))
        #expect(now["a.jpg"]?.otherTags == ["日落"])
        #expect(now["旅行/b.png"]?.record == .values(RecordValues(rating: 4)))
    }

    /// Nobody may take a photo for one without a record where its record is only not there now.
    @Test func knowsNoRecordThatCannotBeRead() async throws {
        var library = try open()
        try library.change(["a.jpg"]) { $1.tags = ["海邊"] }
        let items = try await library.refresh().list.items
        for (path, text) in [("_photocase.json", #"{"records": []}"#), ("旅行/_photocase.json", "{")] {
            try Data(text.utf8).write(to: folder.appendingPathComponent(path))
        }
        let now = Dictionary(uniqueKeysWithValues: library.withRecordsNow(items).map { ($0.photo.path, $0.record) })
        #expect(now == ["a.jpg": .unreadable, "旅行/b.png": .unreadable])
    }

    /// A private record can be lost where one says that there is none, and where one states no time and the list did not know
    /// it: that one can have been read from the photo since.
    @Test func knowsNoRecordThatCanStandInForALostOne() async throws {
        var library = try open()
        let line = try #require(try library.change(["a.jpg"]) { $1.tags = ["海邊"] })
        let items = try await library.refresh().list.items
        try library.undo(line.id)
        let undated = #"{"records": [{"filename": "b.png", "tags": ["海邊"]}]}"#
        try Data(undated.utf8).write(to: folder.appendingPathComponent("旅行/_photocase.json"))

        func records(where all: ItemRecord) -> [String: ItemRecord] {
            let items = items.map { item in
                var item = item
                item.record = all
                return item
            }
            return Dictionary(uniqueKeysWithValues: library.withRecordsNow(items).map { ($0.photo.path, $0.record) })
        }
        let read = ItemRecord.values(RecordValues(tags: ["海邊"]))
        #expect(records(where: .none) == ["a.jpg": ItemRecord.none, "旅行/b.png": read])
        #expect(records(where: read) == ["a.jpg": .unreadable, "旅行/b.png": read])
        #expect(records(where: .unreadable) == ["a.jpg": .unreadable, "旅行/b.png": .unreadable])
    }
}
