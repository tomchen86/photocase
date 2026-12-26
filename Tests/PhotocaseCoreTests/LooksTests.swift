import Foundation
import Testing

@testable import PhotocaseCore

/// What a photo list says of the photos that its items look like, where that is not plain from the files and their records.
@Suite struct LooksTests {
    private let secret: TagPath = "分級|限制級"

    private func file(_ name: String, modified: Int, tags: [String]? = nil) -> StoredPhotoList.File {
        StoredPhotoList.File(name: name, size: 5, modified: modified, tags: tags)
    }

    private func looks(_ list: StoredPhotoList) -> [String: [LookAlike]] {
        let items = PhotoList(list).items.filter { !$0.lookAlikes.isEmpty }
        return Dictionary(uniqueKeysWithValues: items.map { ($0.photo.path, $0.lookAlikes) })
    }

    /// A name can be written in two ways. Two seconds are the same time, and three are not, also with a photo in between.
    @Test func namesEachTagWithTheFirstPhoto() {
        func item(_ main: String, _ tags: [TagPath]) -> StoredPhotoList.Item {
            .init(main: main, record: .init(RecordValues(tags: tags)))
        }
        let folder = StoredPhotoList.Folder(
            path: "",
            files: [
                file("a.jpg", modified: 2), file("b.jpg", modified: 4), file("c.jpg", modified: 6),
                file("d.jpg", modified: 9),
            ],
            items: [
                item("a.jpg", ["人物|Amy", "地點|京都"]), item("b.jpg", ["人物|AMY", "人物|家人"]),
                item("c.jpg", ["人物|家人"]), .init(main: "d.jpg"),
            ])
        let (first, second) = (["人物|Amy", "地點|京都"] as [TagPath], ["人物|AMY", "人物|家人"] as [TagPath])

        #expect(
            looks(StoredPhotoList(folders: [folder])) == [
                "a.jpg": [LookAlike(photo: "b.jpg", tags: second)],
                "b.jpg": [LookAlike(photo: "a.jpg", tags: first), LookAlike(photo: "c.jpg", tags: ["人物|家人"])],
                "c.jpg": [LookAlike(photo: "b.jpg", tags: second)],
            ])
    }

    /// Only a log tells of a private photo any more, and another one like it has come to the path that it had there. The file
    /// at a path whose record is lost is that photo, and only another one looks like it.
    @Test func tellsAPhotoThatIsGoneFromTheOneAtItsPath() {
        let folder = StoredPhotoList.Folder(
            path: "旅行", files: [file("a.jpg", modified: 2), file("b.jpg", modified: 2)],
            items: [.init(main: "a.jpg"), .init(main: "b.jpg")])
        let its = LookAlike(photo: "旅行/a.jpg", tags: [secret])
        let stamp = FileStamp(size: 5, modified: 1)
        var gone = StoredPhotoList(folders: [folder])
        gone.looks = [.init(photo: "旅行/a.jpg", tags: [secret.text], stamps: [stamp])]
        #expect(looks(gone) == ["旅行/a.jpg": [its], "旅行/b.jpg": [its]])

        let photo = PhotoIdentifier(place: its.photo, stamp: stamp).text
        var lost = StoredPhotoList(folders: [folder])
        lost.away = [
            .init(
                records: [.init(place: "旅行/a.jpg", photo: photo, tags: [secret.text])], photos: ["旅行/a.jpg"])
        ]
        #expect(looks(lost) == ["旅行/b.jpg": [its]])

        // Another program had changed the photo before its record was lost.
        lost.away?[0].records[0].photo = PhotoIdentifier(place: its.photo, stamp: FileStamp(size: 5, modified: 50)).text
        #expect(looks(lost).isEmpty)
        lost.away?[0].records[0].stamp = stamp
        #expect(looks(lost) == ["旅行/b.jpg": [its]])
    }

    /// A drive lists nothing of the folder with the private photo for now, and the raw beside a photo has the tag. What
    /// is no photo looks like none.
    @Test func looksLikeAPhotoThatNoItemShows() {
        let here = StoredPhotoList.Folder(
            path: "", files: [file("a.jpg", modified: 2), file("a.xmp", modified: 50)],
            items: [.init(main: "a.jpg", others: ["a.xmp"])])
        let away = StoredPhotoList.Folder(
            path: "旅行",
            files: [
                file("b.cr2", modified: 2, tags: [secret.text]), file("b.jpg", modified: 90),
                file("c.jpg", modified: 50),
            ],
            items: [
                .init(main: "b.jpg", others: ["b.cr2"], otherTags: [secret.text]),
                .init(main: "c.jpg", record: .init(RecordValues(tags: ["地點|京都"]))),
            ])

        let its = [LookAlike(photo: "旅行/b.cr2", tags: [secret])]
        #expect(looks(StoredPhotoList(folders: [here], unlisted: [away])) == ["a.jpg": its])
        // The only file here with this size.
        let alone = StoredPhotoList.Folder(
            path: "", files: [file("a.jpg", modified: 2)], items: [.init(main: "a.jpg")])
        #expect(looks(StoredPhotoList(folders: [alone], unlisted: [away])) == ["a.jpg": its])
        #expect(looks(StoredPhotoList(folders: [here, away])) == ["a.jpg": its])
    }

    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-looks-\(UUID().uuidString)")
    private var photos: URL { root.appendingPathComponent("photos") }

    /// Each file gets one time, 2026-09-21T14:13:20Z.
    private func write(_ text: String, to path: String) throws {
        let file = photos.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        let time = Date(timeIntervalSince1970: 1_790_000_000)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: file.path)
    }

    private func open() throws -> Library {
        try write(#"{"restrictedTags": ["分級|限制級"]}"#, to: "_photocase/settings.json")
        return try Library.open(photos, as: Device.ofInstall(keptIn: root, name: "Mac"))
    }

    /// Another program has changed the private photo. No log tells what it was like before, only its identifier does. The
    /// tool goes by this, too.
    @Test func looksLikeAPhotoAsItWas() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for (path, text) in [("a.png", "an edited photo"), ("b.png", "a photo")] { try write(text, to: path) }
        let photo = PhotoIdentifier(place: "a.png", stamp: FileStamp(size: 7, modified: 1_790_000_000)).text
        try write(
            #"{"records": [{"filename": "a.png", "size": 15, "modified": "2026-09-21T14:13:20.000Z", "#
                + #""photo": "\#(photo)", "copies": 1, "tags": ["分級|限制級"]}]}"#, to: "_photocase.json")
        var library = try open()

        let plan = Data(#"{"items": [{"path": "b.png", "folder": "旅行"}]}"#.utf8)
        #expect(try await library.dryRun(of: plan).items.map(\.isRestricted) == [true])
        let items = try await library.refresh().list.items
        #expect(items.map(\.lookAlikes) == [[], [LookAlike(photo: "a.png", tags: [secret])]])
    }

    /// Another program wrote the only record of the private photo, and the tag file is damaged after a refresh.
    @Test func looksLikeAPhotoWhoseRecordIsLost() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for path in ["旅行/a.png", "b.png"] { try write("a photo", to: path) }
        try write(#"{"records": [{"filename": "a.png", "tags": ["分級|限制級"]}]}"#, to: "旅行/_photocase.json")
        var library = try open()
        let looks = [LookAlike(photo: "旅行/a.png", tags: [secret])]
        #expect(try await library.refresh().list.items.first { $0.photo == "b.png" }?.lookAlikes == looks)

        for damaged in ["{", nil] {
            if let damaged {
                try write(damaged, to: "旅行/_photocase.json")
            } else {
                try FileManager.default.removeItem(at: photos.appendingPathComponent("旅行/_photocase.json"))
            }
            for _ in 1...2 {
                let items = try await library.refresh().list.items
                #expect(items.first { $0.photo == "旅行/a.png" }?.record == .unreadable)
                #expect(items.first { $0.photo == "b.png" }?.lookAlikes == looks)
            }
        }
    }
}
