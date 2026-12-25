import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// Items that a run leaves while the app has the library open. Their records may be in no tag file any more, or in that of
/// another folder.
@Suite struct ItemsLeftTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-left-\(UUID().uuidString)")
    let mac = Device(id: "11111111-1111-4111-8111-111111111111", name: "MacBook")
    let phone = Device(id: "22222222-2222-4222-8222-222222222222", name: "iPhone")

    private func write(_ text: String, to path: String) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func plan(_ items: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["items": items])
    }

    /// The app brings the library up to date once the first file is at its new place, and so takes the record along. The
    /// second file cannot be moved, and the first goes back.
    @Test(arguments: [nil, 5])
    func keepTheRecordThatTheAppHadTakenAlong(rating: Int?) async throws {
        let sidecar = folder.appendingPathComponent("匯入/a.xmp")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar.path)
            try? FileManager.default.removeItem(at: folder)
        }
        try write("a photo", to: "匯入/a.png")
        try write("no XMP", to: "匯入/a.xmp")
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar.path)

        var item: [String: Any] = ["path": "匯入/a.png", "folder": "旅行"]
        item["rating"] = rating
        let updates = Mutex(0)
        let report = try await library.organize(by: plan([item])) { step in
            guard case .move("匯入/a.xmp", _) = step else { return }
            #expect(throws: Never.self) {
                var app = try Library.open(folder, as: phone)
                try app.bringUpToDate()
                #expect(try app.record(of: "旅行/a.png")?.values.title == "清水寺")
            }
            updates.withLock { $0 += 1 }
        }

        #expect(report.left.map(\.photo) == ["匯入/a.png"] && updates.withLock { $0 } == 1)
        for _ in 1...2 {
            let values = try library.record(of: "匯入/a.png")?.values
            #expect(values?.title == "清水寺" && values?.rating == 3)
            try library.bringUpToDate()
        }
    }

    /// Somebody takes a photo elsewhere in Finder before its turn, and the app brings the library up to date, which gives it
    /// there what the run had logged for it. The app can change it there too.
    @Test(arguments: [false, true])
    func keepTheRecordWhereSomebodyTookThePhoto(isChangedThere: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try write("a photo", to: "a.png")
        try write("another photo", to: "b.png")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("存檔"), withIntermediateDirectories: true)
        var library = try Library.open(folder, as: mac)
        try library.change(["b.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }

        let items = ["a.png", "b.png"].map { ["path": $0, "folder": "旅行", "rating": 5] as [String: Any] }
        let report = try await library.organize(by: plan(items)) { step in
            guard case .move("a.png", _) = step else { return }
            #expect(throws: Never.self) {
                try FileManager.default.moveItem(
                    at: folder.appendingPathComponent("b.png"), to: folder.appendingPathComponent("存檔/b.png"))
                var app = try Library.open(folder, as: phone)
                try app.bringUpToDate()
                #expect(try app.record(of: "存檔/b.png")?.values.rating == 5)
                if isChangedThere { try app.change(["存檔/b.png"]) { $1.title = "夜景" } }
            }
        }

        #expect(report.left.map(\.photo) == ["b.png"])
        let taken = try #require(try library.loggedChanges().first { $0.undoes == report.run?.id }?.records.first)
        #expect(taken.after.title == (isChangedThere ? "夜景" : "清水寺"))
        try library.bringUpToDate()
        let values = try library.record(of: "存檔/b.png")?.values
        #expect(values?.title == taken.after.title && values?.rating == (isChangedThere ? 5 : 3))
    }

    /// When another program changes a photo that a run names.
    enum Moment: CaseIterable {
        case beforeItsTurn, beforeItsTurnAndAnUpdate, atTheLastMoment, onceItWasLeft, onceTheRunWasCutOff
    }

    /// What a record states as the identifier of its photo.
    enum Stated: CaseIterable { case identifier, nothing, otherText }

    /// The library holds a file that is like what the photo was, as one of the same burst. The record says that there is such
    /// a file, which therefore does not get it. One that stated no identifier says so once the run is logged.
    @Test(arguments: Moment.allCases, Stated.allCases)
    func keepTheRecordBesideAFileThatIsAlike(isChanged moment: Moment, stated: Stated) async throws {
        let photo = folder.appendingPathComponent("a.png")
        let copy = folder.appendingPathExtension("copy")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: photo.path)
            for url in [folder, copy] { try? FileManager.default.removeItem(at: url) }
        }
        try write("the first photo", to: "c.png")
        for path in ["a.png", "b.png"] {
            try write("a photo", to: path)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_798_000_000)],
                ofItemAtPath: folder.appendingPathComponent(path).path)
        }
        var library = try Library.open(folder, as: mac)
        if stated == .identifier {
            try library.change(["a.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }
        } else {
            let photo = stated == .otherText ? #""photo": "IMG_0001", "# : ""
            let record =
                #"{"filename": "a.png", \#(photo)"size": 7, "title": "清水寺", "changed": "2026-12-01T00:00:00Z"}"#
            try write(#"{"records": [\#(record)]}"#, to: "_photocase.json")
        }
        try FileManager.default.setAttributes([.immutable: moment == .onceItWasLeft], ofItemAtPath: photo.path)

        let items = ["c.png", "a.png"].map { ["path": $0, "folder": "旅行"] }
        let report = try await library.organize(by: plan(items)) { step in
            guard case .move(let file, _) = step else { return }
            #expect(throws: Never.self) {
                switch (moment, file) {
                case (.beforeItsTurn, "c.png"), (.beforeItsTurnAndAnUpdate, "c.png"), (.atTheLastMoment, "a.png"):
                    try write("a photo with a frame", to: "a.png")
                    var app = try Library.open(folder, as: phone)
                    if moment == .beforeItsTurnAndAnUpdate { try app.bringUpToDate() }
                case (.onceTheRunWasCutOff, "c.png"): try FileManager.default.copyItem(at: folder, to: copy)
                default: break
                }
            }
        }

        let isLeft = ![.atTheLastMoment, .onceTheRunWasCutOff].contains(moment)
        #expect(report.left.map(\.photo) == (isLeft ? ["a.png"] : []))
        if moment == .onceTheRunWasCutOff {
            try FileManager.default.removeItem(at: folder)
            try FileManager.default.moveItem(at: copy, to: folder)
        }
        if [.onceItWasLeft, .onceTheRunWasCutOff].contains(moment) {
            try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: photo.path)
            try library.bringUpToDate()
            try write("a photo with a frame", to: "a.png")
            try library.bringUpToDate()
        }
        for _ in 1...2 {
            let place = moment == .atTheLastMoment ? "旅行/a.png" : "a.png"
            #expect(try library.record(of: PhotoPath(place))?.values.title == "清水寺")
            #expect(try library.record(of: "b.png") == nil)
            try library.bringUpToDate()
        }
    }

    /// Somebody removes the folder that a photo has just left, with the tag file in it, and the new folder's tag file cannot be
    /// written. So the photo goes back, and only the log has its record.
    @Test func goBackIntoAFolderThatSomebodyRemoved() async throws {
        let tagFile = folder.appendingPathComponent("旅行/_photocase.json")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: tagFile.path)
            try? FileManager.default.removeItem(at: folder)
        }
        try write("a photo", to: "匯入/a.png")
        try write("another photo", to: "旅行/c.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png", "旅行/c.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }

        let items = try plan([["path": "匯入/a.png", "folder": "旅行", "rating": 5]])
        let report = try await library.organize(by: items) { step in
            guard case .writeTagFile("旅行") = step else { return }
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("匯入"))
            try? FileManager.default.setAttributes([.immutable: true], ofItemAtPath: tagFile.path)
        }

        #expect(report.left.map(\.photo) == ["匯入/a.png"])
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: tagFile.path)
        try library.bringUpToDate()
        let values = try library.record(of: "匯入/a.png")?.values
        #expect(values?.title == "清水寺" && values?.rating == 3)
    }

    /// A drive brings the record of a photo that has not come yet, from a version that stated no identifiers, to where a run
    /// is to put another photo, before the turn of this one or at the last moment. Where the run did put it there, the next
    /// update would give it that record, or drop the record.
    @Test(arguments: [false, true], [false, true])
    func doNotGetTheRecordOfAPhotoThatHasNotCome(hasRecord: Bool, isBeforeItsTurn: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try write("a photo", to: "a.png")
        try write("another photo", to: "旅行/c.png")
        var library = try Library.open(folder, as: mac)
        var item: [String: Any] = ["path": "a.png", "folder": "旅行"]
        if hasRecord {
            try library.change(["a.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }
            item["rating"] = 5
        }

        let missing =
            #"{"records": [{"filename": "a.png", "size": 1200, "title": "金閣寺", "changed": "2040-01-01T00:00:00Z"}]}"#
        let hasMoved = Mutex(false)
        let report = try await library.organize(by: plan([item])) { step in
            switch step {
            case .log where isBeforeItsTurn, .move("a.png", _) where !isBeforeItsTurn:
                #expect(throws: Never.self) { try write(missing, to: "旅行/_photocase.json") }
            case .move: hasMoved.withLock { $0 = true }
            default: break
            }
        }

        #expect(report.left == [LeftItem(photo: "a.png", reason: .nameTaken)])
        #expect(hasMoved.withLock { $0 } != isBeforeItsTurn, "it goes back only where it went")
        try library.bringUpToDate()
        let values = try library.record(of: "a.png")?.values
        #expect(values?.title == (hasRecord ? "清水寺" : nil) && values?.rating == (hasRecord ? 3 : nil))
        let there = try Data(contentsOf: folder.appendingPathComponent("旅行/_photocase.json"))
        #expect(try TagFile(json: JSONObject(data: there))["a.png"]?.record.values.title == "金閣寺")
    }

    enum Old: CaseIterable { case other, alike, alikeAtTheLastMoment, unreadable }

    /// The same, to the place that a photo has just left, and that it would go back to since the file beside it cannot move.
    /// Both photos can have been tagged together, so that their records have the same values and the same time. This record can
    /// also come just before the photo leaves, or nobody can read it when the photo would go back.
    @Test(arguments: [false, true], Old.allCases)
    func leaveItsOldPlaceToAPhotoThatHasNotCome(statesPhoto: Bool, old: Old) async throws {
        let sidecar = folder.appendingPathComponent("匯入/a.xmp")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar.path)
            try? FileManager.default.removeItem(at: folder)
        }
        try write("a photo", to: "匯入/a.png")
        try write("no XMP", to: "匯入/a.xmp")
        let isAlike = old == .alike || old == .alikeAtTheLastMoment
        if old != .alikeAtTheLastMoment {
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar.path)
        }
        var library = try Library.open(folder, as: mac)
        if isAlike { try library.change(["匯入/a.png"]) { $1.title = "金閣寺" } }
        let changed = isAlike ? try library.record(of: "匯入/a.png")?.changed : Date()
        var missing = StoredRecord(
            Record(filename: "a.png", size: 1200, values: RecordValues(title: "金閣寺"), changed: changed))
        if statesPhoto {
            let stamp = FileStamp(size: 1200, modified: Date().wholeSecond)
            missing.modified = stamp.modified
            missing.stated.photo = PhotoIdentifier(place: "匯入/a.png", stamp: stamp).text
        }
        var tags = TagFile()
        tags["a.png"] = missing
        let (brought, tagFile) = (tags, folder.appendingPathComponent("匯入/_photocase.json"))

        let items = try plan([["path": "匯入/a.png", "folder": "旅行"]])
        let moment: OrganizingStep =
            old == .alikeAtTheLastMoment
            ? .move("匯入/a.png", to: "旅行/a.png") : .move("旅行/a.png", to: "匯入/a.png")
        let report = try await library.organize(by: items) { step in
            guard step == moment else { return }
            #expect(throws: Never.self) {
                var tags = brought
                try tags.write(to: tagFile)
                guard old == .unreadable else { return }
                try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: tagFile.path)
            }
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: tagFile.path)
        #expect(report.left.map(\.photo) == ["匯入/a.png"])
        for _ in 1...2 {
            try library.bringUpToDate()
            #expect(try Data(contentsOf: folder.appendingPathComponent("旅行/a.png")) == Data("a photo".utf8))
            let there = try TagFile(json: JSONObject(data: Data(contentsOf: tagFile)))["a.png"]
            #expect(there?.record.values.title == "金閣寺" && there?.record.size == 1200)
            #expect(try library.record(of: "旅行/a.png")?.values.title.isEmpty != isAlike)
        }
    }

    /// The app can list a photo at both places while the run moves it. It takes the one at the old place for a copy then, whose
    /// record gets an identifier of its own (RECORDS-41.1). That is no other photo, so nothing keeps this one from going back.
    @Test func goBackToARecordThatTheAppTookForThatOfACopy() async throws {
        let sidecar = folder.appendingPathComponent("匯入/a.xmp")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar.path)
            try? FileManager.default.removeItem(at: folder)
        }
        try write("a photo", to: "匯入/a.png")
        try write("no XMP", to: "匯入/a.xmp")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar.path)
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png"]) { $1.title = "金閣寺" }
        let tagFile = folder.appendingPathComponent("匯入/_photocase.json")

        let report = try await library.organize(by: plan([["path": "匯入/a.png", "folder": "旅行"]])) { step in
            guard step == .move("旅行/a.png", to: "匯入/a.png") else { return }
            #expect(throws: Never.self) {
                var tags = try TagFile(json: JSONObject(data: Data(contentsOf: tagFile)))
                let own = try #require(tags["a.png"])
                tags["a.png"]?.stated.photo = (own.stated.photo ?? "") + "/2"
                try tags.write(to: tagFile)
            }
        }

        #expect(report.left.map(\.photo) == ["匯入/a.png"])
        #expect(try Data(contentsOf: folder.appendingPathComponent("匯入/a.png")) == Data("a photo".utf8))
        try library.bringUpToDate()
        #expect(try library.record(of: "匯入/a.png")?.values.title == "金閣寺")
    }
}
