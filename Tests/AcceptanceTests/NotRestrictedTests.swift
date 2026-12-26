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

    /// Only the log of the other device has come, and the photo is elsewhere by now.
    @Test(arguments: [false, true])
    func RECORDS_49_1_hearsItFromAnotherDevice(hasNewerRecord: Bool) throws {
        let phone = try folder.copyOfLibrary()
        try say(in: phone, as: iPhone)
        if hasNewerRecord { try folder.library().set("b.png", at: at("10:00")) { $0.rating = 5 } }
        try folder.move("b.png", to: "旅行/b.png")
        try folder.take(iPhone, from: phone)

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(
                try folder.allValues() == [
                    "旅行/b.png": hasNewerRecord ? RecordValues(rating: 5) : RecordValues(isNotRestricted: true)
                ])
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

    /// The record of the copy waits for as long as the other photo fits it, and its last change is the later one.
    @Test(arguments: ["c.png", "旅行/a.png"], [false, true])
    func RECORDS_49_1_leavesTheFileToTheRestrictedPhoto(place: String, hasTagFile: Bool) throws {
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = [restricted] }
        try say()
        try folder.remove("b.png")
        try folder.move("a.png", to: place)
        if !hasTagFile { try folder.remove("_photocase.json") }

        for _ in 1...2 {
            try folder.bringUpToDate()
            #expect(try folder.library().values(of: PhotoPath(place)) == RecordValues(tags: [restricted]))
        }
    }
}
