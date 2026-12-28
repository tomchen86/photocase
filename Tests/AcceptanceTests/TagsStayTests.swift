import Foundation
import PhotocaseCore
import Testing

/// A tag that a photo has stays until a change takes it off, also where another device had not heard of the tag.
@Suite struct TagsStayTests {
    let folder: TestFolder
    let photo: PhotoPath = "匯入/IMG_0001.jpg"
    let restricted: TagPath = "分級|限制級"

    init() throws {
        folder = try TestFolder()
        try folder.setTags(["分級|限制級", "地點|京都", "地點|奈良", "地點|大阪", "場景|夜景"])
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: utc("2026-08-14T15:30:05.000Z"))
    }

    /// Expects this of the one photo once the library is brought up to date, and once more after that.
    func expect(
        _ values: RecordValues, at photo: PhotoPath, _ time: Date? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == [photo.path: values], sourceLocation: sourceLocation)
            if let time {
                #expect(
                    folder.writtenRecord(photo)?["changed"] as? String == stamp(time), sourceLocation: sourceLocation)
            }
        }
    }

    @Test(arguments: [false, true])
    func RECORDS_39_2_keepsATagThatTheOtherDeviceHadNotHeardOf(isRun: Bool) async throws {
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(photo, at: at("09:55")) { $0.tags = [restricted] }
        if isRun {
            try await folder.organize([["path": photo.path, "folder": "旅行", "rating": 5]], at: at("10:00"))
        } else {
            try folder.library().set(photo, at: at("10:00")) { $0.rating = 5 }
        }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(
            RecordValues(tags: [restricted], rating: 5), at: isRun ? "旅行/IMG_0001.jpg" : photo, at("10:00"))
    }

    /// No change gave the photo the tag. The first one about it states it in its `before`.
    @Test func RECORDS_39_2_keepsATagFromBeforeTheFirstChange() throws {
        let phone = try folder.copyOfLibrary()
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["分級|限制級"]])])
        try folder.library().set(photo, at: at("10:00")) { $0.rating = 5 }
        try phone.library(as: iPhone).set(photo, at: at("10:05")) { $0.title = "清水寺" }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: [restricted], title: "清水寺", rating: 5), at: photo, at("10:05"))
    }

    @Test func RECORDS_39_2_keepsATagWhereAChangeCameBeforeTheLog() async throws {
        let phone = try folder.copyOfLibrary()
        try await folder.organize(
            [["path": photo.path, "folder": "旅行", "tags": ["分級|限制級"], "title": "清水寺"]], at: at("10:00"))
        try phone.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        try phone.library(as: iPhone).set("旅行/IMG_0001.jpg", at: at("10:05")) { $0.rating = 4 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入", "旅行"])

        try expect(
            RecordValues(tags: [restricted], title: "清水寺", rating: 4), at: "旅行/IMG_0001.jpg", at("10:05"))
    }

    @Test func RECORDS_39_2_takesATagOffOnceAPersonDoes() throws {
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(photo, at: at("09:55")) { $0.tags = [restricted] }
        try folder.library().set(photo, at: at("10:00")) { $0.rating = 5 }
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])
        try expect(RecordValues(tags: [restricted], rating: 5), at: photo)

        try folder.library().set(photo, at: at("11:00")) { $0.tags = [] }

        try expect(RecordValues(rating: 5), at: photo, at("11:00"))
        try folder.library().set(photo, at: at("12:00")) { $0.title = "夜景" }
        try expect(RecordValues(title: "夜景", rating: 5), at: photo, at("12:00"))
    }

    /// By its own clock the undo is earlier than what it undoes. It still comes after that.
    @Test func RECORDS_39_2_keepsATagThatAnUndoGaveBackByAClockThatIsBehind() throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        let tablet = try folder.copyOfLibrary()
        try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }
        let change = try #require(try folder.library().set(photo, at: at("10:00")) { $0.tags = [] })
        try folder.undo(change.id, at: at("09:58"), as: iPhone)
        try tablet.library(as: iPad).set(photo, at: at("10:05")) { $0.rating = 4 }

        try folder.take(iPad, from: tablet, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: [restricted], rating: 4), at: photo, at("10:05"))
    }

    /// The newest change knew of the tag, so that it is not there means that somebody took it out.
    @Test func RECORDS_39_2_leavesATagOutThatSomebodyTookOutOfTheTagFile() throws {
        try folder.library().set(photo, at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set(photo, at: at("10:00")) { $0.rating = 5 }
        var record = try #require(folder.writtenRecord(photo))
        record["tags"] = [String]()

        try folder.writeTagFile(in: "匯入", [record])

        try expect(RecordValues(rating: 5), at: photo, at("10:00"))
    }

    /// The other device's change has the tag before and after. That does not give it to the photo again.
    @Test func RECORDS_39_2_leavesATagOffThatAnotherDeviceOnlyPassesOn() throws {
        try folder.library().set(photo, at: at("09:00")) { $0.tags = ["地點|京都", "場景|夜景"] }
        let phone = try folder.copyOfLibrary()
        try folder.library().set(photo, at: at("10:00")) { $0.tags = ["場景|夜景"] }
        try phone.library(as: iPhone).set(photo, at: at("10:05")) { $0.rating = 4 }
        try folder.library().set(photo, at: at("10:10")) { $0.title = "清水寺" }

        try folder.take(iPhone, from: phone)

        try expect(RecordValues(tags: ["場景|夜景"], title: "清水寺", rating: 4), at: photo, at("10:10"))
    }

    /// The device had not heard of the private tag, nor of the title, when it gave the rating and a tag. Its undo takes back these
    /// two alone.
    @Test func RECORDS_20_2_keepsWhatAnotherDeviceGaveMeanwhile() throws {
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(photo, at: at("09:55")) {
            ($0.tags, $0.title) = ([restricted], "清水寺")
        }
        let change = try #require(
            try folder.library().set(photo, at: at("10:00")) { ($0.tags, $0.rating) = (["地點|京都"], 5) })
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        let report = try folder.undo(change.id, at: at("11:00"))

        #expect(report.undo?.records.map(\.photo) == [photo])
        #expect(report.left == [])
        let values = RecordValues(tags: [restricted], title: "清水寺")
        #expect(try folder.library().values(of: photo) == values)
        try expect(values, at: photo, at("11:00"))
    }

    @Test func RECORDS_39_2_keepsWhatTwoDevicesPutInThePlaceOfOneTag() throws {
        try folder.library().set(photo, at: at("09:00")) { $0.tags = ["地點|京都"] }
        let phone = try folder.copyOfLibrary()
        try folder.library().set(photo, at: at("10:00")) { $0.tags = ["地點|奈良"] }
        try folder.library().set(photo, at: at("10:01")) { $0.tags.append("場景|夜景") }
        try phone.library(as: iPhone).set(photo, at: at("10:05")) { $0.tags = ["地點|大阪"] }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: ["地點|大阪", "地點|奈良", "場景|夜景"]), at: photo, at("10:05"))
    }

    /// Both clocks are behind that of the device that wrote the record. So each change gives it the time right after its own.
    @Test(arguments: [false, true])
    func RECORDS_39_2_keepsATagOfTwoChangesThatGaveTheRecordOneTime(driveKeepsTheTag: Bool) throws {
        let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
        try folder.library(as: iPad).set(photo, at: at("09:05")) { $0.rating = 1 }
        let phone = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(photo, at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set(photo, at: at("09:01")) { $0.rating = 4 }

        try folder.take(iPhone, from: phone, tagFilesIn: driveKeepsTheTag ? ["匯入"] : [])

        try expect(RecordValues(tags: [restricted], rating: 4), at: photo, at("09:05:00.001"))
    }

    /// The change that gave the tag is about the photo's other name, which nothing connects with it once the photo is another.
    @Test func RECORDS_39_2_keepsATagThatThePhotoGotUnderAnotherName() throws {
        let place: PhotoPath = "旅行/IMG_0001.jpg"
        let phone = try folder.copyOfLibrary()
        try folder.move(photo.path, to: place.path)
        try folder.library().set(place, at: at("09:00")) { $0.rating = 4 }
        try phone.library(as: iPhone).set(photo, at: at("09:05")) { $0.tags = [restricted] }

        try phone.take(macBook, from: folder, tagFilesIn: [])
        try phone.move(photo.path, to: place.path)
        try phone.bringUpToDate(as: iPhone)
        try phone.library(as: iPhone).set(place, at: at("09:10")) { $0.title = "清水寺" }
        #expect(try phone.library().values(of: place)?.tags == [restricted])
        try folder.photo(place.path, bytes: 1300, modified: utc("2026-08-14T16:30:05.000Z"))
        try folder.library().set(place, at: at("09:30")) { $0.tags = ["地點|京都"] }
        try folder.take(iPhone, from: phone, tagFilesIn: [])

        try expect(
            RecordValues(tags: ["地點|京都", restricted], title: "清水寺", rating: 4), at: place, at("09:30"))
    }

    @Test func RECORDS_39_2_takesANewerRecordThatWasWrittenByHandAsItIs() throws {
        try folder.library().set(photo, at: at("09:00")) { $0.tags = ["地點|京都"] }
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 3])])

        try expect(RecordValues(rating: 3), at: photo, at("10:00"))
    }
}
