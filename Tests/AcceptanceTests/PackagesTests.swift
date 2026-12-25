import Foundation
import PhotocaseCore
import Testing

/// Folders that the system shows as one file, such as a library of Photos, inside a library. The tests make their own.
@Suite struct PackagesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// The system calls `.photoslibrary` and `.rtfd` packages, and says nothing of `.lrdata`.
    @Test func RECORDS_44_1_readsAndWritesNothingInAPackage() async throws {
        let inside = [
            "相片圖庫.photoslibrary/originals/A/1.jpg", "旅行/手稿.rtfd/圖.jpg", "目錄 Previews.LRDATA/1/預覽.jpg",
        ]
        for path in ["封面.jpg", "2026.08 旅行/海邊.jpg"] + inside {
            try folder.fixture("tagged.jpg", to: path)
        }
        for path in inside { try folder.markNotRead(path) }
        let contents = folder.contents

        let list = try await folder.refresh().list

        #expect(list.paths == ["2026.08 旅行/海邊.jpg", "封面.jpg"])
        #expect(list["封面.jpg"]?.record == .values(carriedByTaggedFiles))
        #expect(list["2026.08 旅行/海邊.jpg"]?.record == .values(carriedByTaggedFiles))
        let new = folder.contents.subtracting(contents).filter { !$0.hasPrefix("_photocase/") }
        #expect(new == ["_photocase.json", "2026.08 旅行/_photocase.json"])
        if TestFolder.showsReads() {
            for path in inside {
                #expect(!folder.wasRead(path), "\(path) was read")
            }
        }
    }

    @Test(arguments: [
        "photoslibrary", "photolibrary", "migratedphotolibrary", "aplibrary", "migratedaplibrary", "lrlibrary",
        "lrdata", "cocatalog", "imovielibrary", "fcpbundle",
    ])
    func RECORDS_44_1_knowsEachOfTheEndings(ending: String) async throws {
        try folder.image("a.png")
        try folder.image("一.\(ending)/b.png", .blue)
        try folder.image("旅行/二.\(ending.uppercased())/c.png", .blue)
        try folder.image("\(ending)/d.png", .blue)

        let list = try await folder.refresh().list

        #expect(list.paths == ["a.png", "\(ending)/d.png"].sorted())
    }

    @Test func RECORDS_44_1_hasNoRecordForAPhotoInAPackage() throws {
        let photo: PhotoPath = "相片圖庫.photoslibrary/originals/1.jpg"
        try folder.photo(photo.path, bytes: 1200)
        try folder.writeTagFile(in: photo.folder, [written("1.jpg", size: 1200, ["rating": 4])])
        let library = try folder.library()
        let files = folder.allFiles

        #expect(try library.record(of: photo) == nil)
        #expect(try library.records(in: photo.folder).isEmpty)
        #expect(throws: RecordsError.notAPhoto(photo)) {
            try library.set(photo, at: at("09:00")) { $0.rating = 5 }
        }
        #expect(folder.allFiles == files)
    }

    @Test func RECORDS_44_1_leavesOutWhatALogSaysOfAPhotoInAPackage() throws {
        let photo: PhotoPath = "相片圖庫.photoslibrary/originals/1.png"
        let size = try folder.image("a.png")
        let other = try folder.image(photo.path, .blue, modified: at("07:00"))
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [
                        logged("a.png", size: size, changed: at("09:00"), after: ["rating": 5]),
                        logged(photo, size: other, modified: at("07:00"), changed: at("09:00"), after: ["rating": 5]),
                    ])
            ])
        let contents = folder.contents
        var library = try folder.library()

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "a.png") == RecordValues(rating: 5))
        #expect(folder.contents.subtracting(contents) == ["_photocase.json"])
        #expect(report.unreadable.isEmpty)

        try folder.move(photo.path, to: "旅行/1.png")
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/1.png") == RecordValues(rating: 5))
    }
}
