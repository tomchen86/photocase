import Foundation
import PhotocaseCore
import Testing

/// A person has said of a photo that looks like a restricted one that it is not restricted.
@Suite struct NotRestrictedTests {
    let folder: TestFolder
    let restricted: TagPath = "分級|限制級"

    /// `b.png` is a copy of `a.png`.
    init() throws {
        folder = try TestFolder()
        try folder.photo("a.png", bytes: 1200, modified: utc("2026-08-14T15:30:05.000Z"))
        try folder.copy("a.png", to: "b.png")
    }

    /// Says of `b.png` that it is not restricted.
    @discardableResult
    private func say(at time: Date = at("09:30"), in other: TestFolder? = nil, as device: Device = macBook) throws
        -> LoggedChange?
    {
        try (other ?? folder).library(as: device).set("b.png", at: time) { $0.isNotRestricted = true }
    }

    @Test func RECORDS_49_1_statesItInTheRecordAndInTheLog() throws {
        try folder.library().change(["a.png", "b.png"], at: at("09:00")) { _, values in values.rating = 4 }
        try say()

        let field = "notRestricted"
        #expect(folder.writtenRecord("b.png")?[field] as? Bool == true)
        #expect(folder.writtenRecord("b.png")?["rating"] as? Int == 4)
        #expect(folder.writtenRecord("a.png")?.keys.contains(field) == false)
        let lines = try folder.logLines(macBook).map { try #require($0["records"] as? [[String: Any]]) }
        try #require(lines.map(\.count) == [2, 1])
        let entries = lines.flatMap(\.self)
        #expect(entries.map { ($0["after"] as? [String: Any])?[field] as? Bool } == [nil, nil, true])
        #expect(entries.allSatisfy { ($0["before"] as? [String: Any])?.keys.contains(field) == false })
        #expect(
            try folder.allValues() == [
                "a.png": RecordValues(rating: 4), "b.png": RecordValues(rating: 4, isNotRestricted: true),
            ])
    }

    @Test(arguments: [false, true])
    func RECORDS_49_1_takesItBack(byAnUndo: Bool) throws {
        try folder.library().set("b.png", at: at("09:00")) { $0.rating = 4 }
        let change = try #require(try say())
        #expect(try folder.library().values(of: "b.png") == RecordValues(rating: 4, isNotRestricted: true))

        if byAnUndo {
            try folder.undo(change.id)
        } else {
            try folder.library().set("b.png", at: at("10:00")) { $0.isNotRestricted = false }
        }

        #expect(try folder.allValues() == ["b.png": RecordValues(rating: 4)])
        #expect(folder.writtenRecord("b.png")?.keys.contains("notRestricted") == false)
    }

    /// Only the log of the other device has come.
    @Test(arguments: [false, true])
    func RECORDS_49_1_hearsItFromAnotherDevice(hasNewerRecord: Bool) throws {
        let phone = try folder.copyOfLibrary()
        try say(in: phone, as: iPhone)
        if hasNewerRecord { try folder.library().set("b.png", at: at("10:00")) { $0.rating = 5 } }
        try folder.take(iPhone, from: phone)
        let expected = hasNewerRecord ? RecordValues(rating: 5) : RecordValues(isNotRestricted: true)

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.allValues() == ["b.png": expected])
        }
    }

    @Test func RECORDS_49_1_readsWhatAnotherProgramWrote() throws {
        try folder.writeTagFile([
            written("a.png", size: 1200, ["notRestricted": false, "rating": 4]),
            written("b.png", size: 1200, ["notRestricted": true, "rating": 4]),
        ])
        #expect(
            try folder.allValues() == [
                "a.png": RecordValues(rating: 4), "b.png": RecordValues(rating: 4, isNotRestricted: true),
            ])

        for wrong in ["yes", 1, NSNull()] as [Any] {
            try folder.writeTagFile(in: "旅行", [written("c.png", size: 1200, ["notRestricted": wrong])])
            let report = try folder.bringUpToDate()
            #expect(report.unreadable == ["旅行/_photocase.json"], "\(wrong)")
        }
    }

    /// The record of the copy waits for as long as the other photo fits it, its last change is the later one, and its
    /// identifier comes first.
    @Test(arguments: ["d.png", "旅行/c.png"], [nil, "_photocase.json", "_photocase/logs"])
    func RECORDS_49_1_leavesTheFileToTheRestrictedPhoto(place: String, missing: String?) throws {
        try folder.move("a.png", to: "c.png")
        try folder.library().set("c.png", at: at("09:00")) { $0.tags = [restricted] }
        try say()
        try folder.remove("b.png")
        try folder.move("c.png", to: place)
        if let missing { try folder.remove(missing) }

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: PhotoPath(place)) == RecordValues(tags: [restricted]))
        }
    }

    /// The record of `b.png` waits. A new copy of the restricted photo gets it, as one that had got another name would, but
    /// nobody has said it of that one.
    @Test(arguments: ["a (1).png", "旅行/a.png", "旅行/夜景.png"])
    func RECORDS_49_1_isNotSaidOfANewCopyOfTheRestrictedPhoto(copy: String) throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("b.png", at: at("09:10")) { $0.title = "清水寺" }
        try say()
        #expect(try folder.library().values(of: "b.png") == RecordValues(title: "清水寺", isNotRestricted: true))
        try folder.remove("b.png")
        try folder.bringUpToDate()
        try folder.copy("a.png", to: copy)

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(
                try folder.allValues() == [
                    "a.png": RecordValues(tags: [restricted]), copy: RecordValues(title: "清水寺"),
                ])
            #expect(folder.writtenRecord(PhotoPath(copy))?.keys.contains("notRestricted") == false)
        }
        #expect(try folder.logLines(macBook).count == 3)
    }

    /// The MacBook gave the record of the first copy to a new one before it heard of the answer.
    @Test(arguments: zip(["b.png", "旅行/a.png"], ["a (1).png", "京都/a.png"]))
    func RECORDS_49_1_isNotSaidOfACopyThatHasTheRecordByThen(said: String, copy: String) throws {
        if said != "b.png" { try folder.move("b.png", to: said) }
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set(PhotoPath(said), at: at("09:10")) { $0.title = "清水寺" }
        let phone = try folder.copyOfLibrary()
        let other = try folder.copyOfLibrary()
        try phone.library(as: iPhone).set(PhotoPath(said), at: at("09:30")) { $0.isNotRestricted = true }
        try folder.remove(said)
        try folder.copy("a.png", to: copy)
        try folder.bringUpToDate()
        #expect(try folder.library().values(of: PhotoPath(copy)) == RecordValues(title: "清水寺"))

        try folder.take(iPhone, from: phone)
        try other.take(iPhone, from: phone)
        let answered = RecordValues(title: "清水寺", isNotRestricted: true)
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: PhotoPath(copy)) == RecordValues(title: "清水寺"))
            try other.bringUpToDate()
            #expect(try other.library().values(of: PhotoPath(said)) == answered)
        }
    }

    /// The MacBook took the answer from the record of the new copy, or had not heard of it. The iPhone still has the record of
    /// the first one.
    @Test(arguments: [false, true])
    func RECORDS_49_1_isNotSaidOfACopyWhoseRecordComesFirst(hasHeard: Bool) throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("b.png", at: at("09:10")) { $0.title = "清水寺" }
        if hasHeard { try say() }
        let phone = try folder.copyOfLibrary()
        if !hasHeard { try say(in: phone, as: iPhone) }
        try folder.remove("b.png")
        try folder.copy("a.png", to: "旅行/c.png")
        try folder.bringUpToDate()

        try phone.remove("b.png")
        let tagFile = folder.tagFile(in: "旅行")
        try phone.write(try #require(folder.text(tagFile)), to: tagFile)
        try phone.bringUpToDate()
        try phone.copy("a.png", to: "旅行/c.png")
        for _ in 1...2 {
            try phone.bringUpToDate()
            #expect(try phone.library().values(of: "旅行/c.png") == RecordValues(title: "清水寺"))
        }
    }

    /// Only its filename says that it is the same photo, and not a new copy of the restricted one.
    @Test(arguments: ["旅行/b.png", "旅行/a.png", "夜景.png"])
    func RECORDS_49_1_staysWithAPhotoThatKeepsItsFilename(place: String) throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.library().set("b.png", at: at("09:10")) { $0.title = "清水寺" }
        try say()
        try folder.bringUpToDate()

        try folder.move("b.png", to: place)
        let isSaid = place == "旅行/b.png"
        for _ in 1...2 {
            try folder.bringUpToDate()
            let values = RecordValues(title: "清水寺", isNotRestricted: isSaid)
            #expect(try folder.allValues() == ["a.png": RecordValues(tags: [restricted]), place: values])
        }
    }

    /// The restricted photo is still at its place, but has the time that the other frame had.
    @Test func RECORDS_49_1_leavesAPhotoWhoseTimeAVolumeCutAlone() throws {
        let cut = utc("2026-08-14T15:30:04.000Z")
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try folder.photo("b.png", bytes: 1200, modified: cut)
        try say()
        try folder.remove("b.png")
        try folder.photo("a.png", bytes: 1200, modified: cut)

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: "a.png") == RecordValues(tags: [restricted]))
        }
    }

    /// Another device moved the frame in Finder, or both. The drive brings the restricted one last.
    @Test(arguments: ["a.png", "旅行/a.png"])
    func RECORDS_49_1_leavesTheOtherPhotoItsOwnFile(comes place: String) throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try say()
        try folder.move("b.png", to: "旅行/b.png")
        try folder.remove("a.png")
        let said = RecordValues(isNotRestricted: true)

        try folder.bringUpToDate()
        #expect(try folder.library().values(of: "旅行/b.png") == said)

        try folder.copy("旅行/b.png", to: place)
        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: PhotoPath(place)) == RecordValues(tags: [restricted]))
            #expect(try folder.library().values(of: "旅行/b.png") == said)
        }
    }

    /// The tag file comes to the iPhone before the log and `a.png`, so that no other file there is like `b.png` for a while.
    @Test func RECORDS_49_1_isNoOtherNameOfTheRestrictedPhoto() throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try say()
        let phone = try folder.copyOfLibrary()
        try phone.remove(phone.logFolder(macBook))
        try phone.remove("a.png")
        try phone.bringUpToDate(as: iPhone)
        try phone.remove("b.png")
        try phone.photo("a.png", bytes: 1200, modified: utc("2026-08-14T15:30:05.000Z"))

        for _ in 1...2 {
            try phone.bringUpToDate(as: iPhone)
            #expect(try phone.library().values(of: "a.png") == RecordValues(tags: [restricted]))
        }
        try phone.take(macBook, from: folder, tagFilesIn: [])
        try phone.bringUpToDate(as: iPhone)
        #expect(try phone.library().values(of: "a.png") == RecordValues(tags: [restricted]))
    }
}
