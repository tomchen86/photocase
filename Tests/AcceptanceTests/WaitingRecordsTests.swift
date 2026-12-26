import Foundation
import PhotocaseCore
import Testing

/// A photo was moved in Finder, and the core cannot say yet which file it is. Its record waits, also where another photo comes
/// to the very place that it left.
@Suite struct WaitingRecordsTests {
    let folder: TestFolder
    let hidden: TagPath = "分級|限制級"
    let place: PhotoPath = "旅行/a.png"
    let kept: PhotoPath = "旅行/a.png (2)"

    init() throws {
        folder = try TestFolder()
    }

    /// Writes a photo. All that are written so have one size and one modification time.
    func photo(_ path: PhotoPath) throws {
        try folder.photo(path.path, bytes: 1200, modified: at("07:00"))
    }

    /// A photo with the tag that is moved to `new`, or deleted, and another one with the rating 3 that is moved to its place.
    func library(movingItTo new: PhotoPath?) throws -> Library {
        try photo(place)
        try folder.photo("京都/a.png", bytes: 1300, modified: at("07:30"))
        let library = try folder.library()
        try library.set(place, at: at("08:30")) { $0.tags = [hidden] }
        try library.set("京都/a.png", at: at("08:40")) { $0.rating = 3 }
        if let new { try folder.move(place.path, to: new.path) } else { try folder.remove(place.path) }
        try folder.move("京都/a.png", to: place.path)
        return library
    }

    /// Without the logs, as where another program gave the tag, the tag file has the only record. A change in the app can come
    /// before the library is brought up to date.
    @Test(arguments: [false, true], [false, true])
    func RECORDS_48_1_keepsTheRecordOfAPhotoInAFolderThatCannotBeRead(hasLogs: Bool, isChanged: Bool) throws {
        var library = try library(movingItTo: "秘密/c.png")
        if !hasLogs { try folder.remove("_photocase/logs") }
        let tagFile = folder.tagFile(in: "秘密")
        try folder.write("not json", to: tagFile)
        if isChanged { try library.set(place, at: at("09:00")) { $0.rating = 4 } }
        let report = try library.bringUpToDate()
        let other = RecordValues(rating: isChanged ? 4 : 3)
        #expect(report == UpToDateReport(unreadable: [tagFile]))
        #expect(try library.values(of: place) == other)
        #expect(try library.values(of: kept) == RecordValues(tags: [hidden]))

        try folder.write(#"{"records": []}"#, to: tagFile)
        try library.bringUpToDate()
        #expect(try folder.allValues() == [place.path: other, "秘密/c.png": RecordValues(tags: [hidden])])
    }

    @Test(arguments: [false, true])
    func RECORDS_48_1_keepsTheRecordOfAPhotoThatCanBeTwoFiles(isNameTaken: Bool) throws {
        var library = try library(movingItTo: "龍/b.png")
        try photo("秘密/c.png")
        if isNameTaken { try folder.photo(kept.path, bytes: 900, modified: at("07:40")) }
        let kept: PhotoPath = isNameTaken ? "旅行/a.png (3)" : kept
        let waiting = RecordWithoutFile(record: kept, couldTake: ["秘密/c.png", "龍/b.png"])
        for _ in 1...2 {
            #expect(try library.bringUpToDate() == UpToDateReport(notMoved: [waiting]))
            #expect(
                try folder.allValues()
                    == [place.path: RecordValues(rating: 3), kept.path: RecordValues(tags: [hidden])])
        }

        try folder.remove("秘密/c.png")
        try library.bringUpToDate()
        #expect(
            try folder.allValues() == [place.path: RecordValues(rating: 3), "龍/b.png": RecordValues(tags: [hidden])])
    }

    /// Another device has not heard of the tag, and gives a rating to the photo and to one that looks like it, after the tag was
    /// given or before.
    @Test(arguments: [false, true])
    func RECORDS_48_1_keepsTheRecordOfAPhotoWhoseFilesHaveRecordsOfTheirOwn(isTagLast: Bool) throws {
        var library = try library(movingItTo: "龍/b.png")
        let (twin, moved): (PhotoPath, PhotoPath) = ("秘密/c.png", "龍/b.png")
        try photo(twin)
        let phone = try TestFolder()
        for photo in [twin, moved] { try phone.photo(photo.path, bytes: 1200, modified: at("07:00")) }
        let other = try phone.library(as: iPhone)
        for photo in [twin, moved] { try other.set(photo, at: at(isTagLast ? "08:20" : "08:50")) { $0.rating = 4 } }
        for file in phone.allFiles.keys where file.hasSuffix("_photocase.json") || file.hasPrefix("_photocase/logs/") {
            try folder.write(phone.text(file)!, to: file)
        }
        for _ in 1...2 {
            #expect(try library.bringUpToDate() == UpToDateReport())
            #expect(try library.values(of: place) == RecordValues(rating: 3))
            #expect(try library.values(of: kept) == RecordValues(tags: [hidden]))
            #expect(try library.values(of: moved) == RecordValues(rating: 4))
        }

        try folder.remove(twin.path)
        try library.bringUpToDate()
        #expect(try library.values(of: kept) == nil)
        #expect(try library.values(of: moved) == RecordValues(tags: [hidden], rating: isTagLast ? 0 : 4))
    }

    @Test func RECORDS_48_1_keepsNoRecordOfAPhotoThatIsGone() throws {
        var library = try library(movingItTo: nil)
        try library.bringUpToDate()
        #expect(try folder.allValues() == [place.path: RecordValues(rating: 3)])
    }
}
