import Foundation
import PhotocaseCore
import Testing

/// A folder whose tag file cannot be read for a while. Its files are still there, and each can be the photo that it fits, so
/// no file elsewhere that only looks like the photo gets what the library knows of it.
@Suite struct UnreadableTagFileTests {
    let folder: TestFolder
    let hidden: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder()
    }

    /// Writes a photo. All that are written so have one size and one modification time.
    func photo(_ path: PhotoPath) throws {
        try folder.photo(path.path, bytes: 1200, modified: at("07:00"))
    }

    /// Puts something in the place of the tag file of `秘密` that cannot be read. Returns what the file held.
    func breakTheTagFile() throws -> String {
        let records = folder.text(tagFile) ?? #"{"records": []}"#
        try folder.write("not json", to: tagFile)
        return records
    }

    var tagFile: String { folder.tagFile(in: "秘密") }

    /// What there is of `龍/a.png` when the tag file goes: no record, or one of its own. The library can have been copied to a
    /// volume that cuts times, so that those of the photos are two seconds from what the records state.
    @Test(arguments: [false, true], [0, 2])
    func RECORDS_46_1_givesNothingToAPhotoThatIsLikeOneThere(hasARecord: Bool, secondsLater: Double) throws {
        let (there, other): (PhotoPath, PhotoPath) = ("秘密/b.png", "龍/a.png")
        try photo(there)
        var library = try folder.library()
        try library.set(there, at: at("08:30")) { $0.tags = [hidden] }
        try photo(other)
        if hasARecord { try library.set(other, at: at("08:40")) { $0.rating = 3 } }
        for place in [there, other] {
            try folder.photo(place.path, bytes: 1200, modified: at("07:00").addingTimeInterval(secondsLater))
        }
        let expected = hasARecord ? RecordValues(rating: 3) : nil

        let records = try breakTheTagFile()
        let report = try library.bringUpToDate()
        #expect(report == UpToDateReport(unreadable: [tagFile]))
        #expect(try library.values(of: other) == expected)

        try folder.write(records, to: tagFile)
        try library.bringUpToDate()
        #expect(try library.values(of: there) == RecordValues(tags: [hidden]))
        #expect(try library.values(of: other) == expected)
    }

    @Test func RECORDS_46_1_givesNothingToAPhotoAtThePathThatARunMovedTheOtherFrom() throws {
        let (there, other): (PhotoPath, PhotoPath) = ("秘密/b.png", "匯入/b.png")
        for place in [there, other] { try photo(place) }
        let identifier = "匯入/b.png/1200/\(stamp(at("07:00")))"
        var record = written("b.png", size: 1200, changed: at("08:30"), ["tags": [hidden.text], "photo": identifier])
        record["modified"] = stamp(at("07:00"))
        try folder.writeTagFile(in: "秘密", [record])
        let move = loggedMove(other, to: there, size: 1200, modified: at("07:00"), record: record, photo: identifier)
        try folder.writeLog(iPhone, [runLine(id: "p1", time: at("09:00"), moves: [move])])
        var library = try folder.library()

        let records = try breakTheTagFile()
        try library.bringUpToDate()
        #expect(try library.values(of: other) == nil)

        try folder.write(records, to: tagFile)
        try library.bringUpToDate()
        #expect(try library.values(of: there) == RecordValues(tags: [hidden]))
        #expect(try library.values(of: other) == nil)
    }

    @Test func RECORDS_46_1_leavesTheRecordOfAPhotoThatWasMovedThere() throws {
        let (before, there, other): (PhotoPath, PhotoPath, PhotoPath) = ("旅行/c.png", "秘密/c.png", "龍/a.png")
        try photo(before)
        // A photo with the same size that fits no file in `秘密` follows its file as ever.
        try folder.photo("旅行/d.png", bytes: 1200, modified: at("07:30"))
        var library = try folder.library()
        try library.set(before, at: at("08:30")) { $0.tags = [hidden] }
        try library.set("旅行/d.png", at: at("08:40")) { $0.rating = 3 }
        try folder.move(before.path, to: there.path)
        try folder.move("旅行/d.png", to: "京都/d.png")
        try photo(other)

        let records = try breakTheTagFile()
        let report = try library.bringUpToDate()
        let waiting = RecordWithoutFile(record: before, couldTake: [other])
        #expect(report == UpToDateReport(unreadable: [tagFile], notMoved: [waiting]))
        #expect(tagTexts(folder.writtenRecord(before)) == [hidden.text])
        #expect(try library.values(of: other) == nil)
        #expect(try library.values(of: "京都/d.png") == RecordValues(rating: 3))

        try folder.write(records, to: tagFile)
        try library.bringUpToDate()
        let expected = [there.path: RecordValues(tags: [hidden]), "京都/d.png": RecordValues(rating: 3)]
        #expect(try folder.allValues() == expected)
    }

    /// The iPhone's log has come, and its tag file has not. The photo is where the log says, and not only like the one there.
    @Test func RECORDS_46_1_givesAPhotoWhatOnlyALogHasOfIt() throws {
        let (photo, other): (PhotoPath, PhotoPath) = ("旅行/a.png", "秘密/b.png")
        for place in [photo, other] { try self.photo(place) }
        var library = try folder.library()
        let given = logged(
            photo, size: 1200, modified: at("07:00"), changed: at("08:30"), after: ["tags": [hidden.text]])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("08:30"), [given])])

        let records = try breakTheTagFile()
        try library.bringUpToDate()
        #expect(try library.values(of: photo) == RecordValues(tags: [hidden]))

        try folder.write(records, to: tagFile)
        try library.bringUpToDate()
        #expect(try folder.allValues() == [photo.path: RecordValues(tags: [hidden])])
    }

    /// Another program changed the photo, so its copies look more like it than its own file does. That file is at the place
    /// of its record all the same, also where one of them is at the only place that the log names for the photo.
    @Test(arguments: [false, true])
    func RECORDS_46_1_leavesAPhotoItsRecordWhereItIs(cameFromThere: Bool) throws {
        let (photo, other): (PhotoPath, PhotoPath) = ("旅行/a.png", "龍/a.png")
        let first = cameFromThere ? other : photo
        try self.photo(first)
        var library = try folder.library()
        try library.set(first, at: at("08:30")) { $0.tags = [hidden] }
        if cameFromThere {
            try folder.move(other.path, to: photo.path)
            try library.bringUpToDate()
        }
        for copy in ["秘密/b.png", other] { try self.photo(copy) }
        if cameFromThere { try library.bringUpToDate() }
        try folder.photo(photo.path, bytes: 1300, modified: at("09:00"))

        let records = try breakTheTagFile()
        try library.bringUpToDate()
        #expect(try library.values(of: other) == nil)
        try library.set(photo, at: at("10:00")) { $0.rating = 4 }
        #expect(try library.values(of: photo) == RecordValues(tags: [hidden], rating: 4))

        try folder.write(records, to: tagFile)
        try library.bringUpToDate()
        #expect(try folder.allValues() == [photo.path: RecordValues(tags: [hidden], rating: 4)])
    }
}
