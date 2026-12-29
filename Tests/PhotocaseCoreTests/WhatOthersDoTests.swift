import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// What other devices and programs do to a library while a run, an undo, or a conversion goes on, or had done before it.
/// None of it is lost, and nothing of a private photo is opened by it.
@Suite final class WhatOthersDoTests: Sendable {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-others-\(UUID().uuidString)")
    var folder: URL { base.appendingPathComponent("library") }
    let mac = Device(id: "11111111-1111-4111-8111-111111111111", name: "MacBook")
    let phone = Device(id: "22222222-2222-4222-8222-222222222222", name: "iPhone")

    deinit {
        for path in (try? FileManager.default.subpathsOfDirectory(atPath: base.path)) ?? [] {
            try? setLocked(path, false, in: base)
        }
        try? FileManager.default.removeItem(at: base)
    }

    private func write(_ text: String, to path: String, in library: URL? = nil) throws {
        let file = (library ?? folder).appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func text(_ path: String, in library: URL) throws -> String {
        try String(contentsOf: library.appendingPathComponent(path), encoding: .utf8)
    }

    /// Writes a photo, which was last modified so many seconds after a certain time.
    private func photo(_ path: String, _ text: String = "a photo", seconds: Double = 0, in library: URL? = nil) throws {
        try write(text, to: path, in: library)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_798_000_000 + seconds)],
            ofItemAtPath: (library ?? folder).appendingPathComponent(path).path)
    }

    private func setLocked(_ path: String, _ isLocked: Bool, in library: URL? = nil) throws {
        try FileManager.default.setAttributes(
            [.immutable: isLocked], ofItemAtPath: (library ?? folder).appendingPathComponent(path).path)
    }

    private func isThere(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
    }

    private func plan(_ items: [String: Any]...) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["items": items])
    }

    private func time(_ minutes: Double) -> Date { Date(timeIntervalSince1970: 1_798_100_000 + 60 * minutes) }

    // MARK: - What a run leaves

    /// How it comes that the phone names the photo in another way than the run does, or that only its log says something.
    enum Difference: CaseIterable {
        case oldPlace, oldPlaceAndLog, otherSeconds, noIdentifier, onlyLog, onlyLogOnceTheAppWasThere
    }

    /// The phone gave the photo a title and a rating before a run. This comes once the run is logged, which therefore leaves
    /// the photo.
    @Test(arguments: Difference.allCases) func keepsWhatAnotherDeviceSaid(_ difference: Difference) async throws {
        let other = base.appendingPathComponent("phone")
        let isOld = [.oldPlace, .oldPlaceAndLog].contains(difference)
        try photo(isOld ? "匯入/a.png" : "旅行/a.png")
        var library = try Library.open(folder, as: mac)
        if isOld {
            // The phone has not heard of this run.
            try await library.organize(by: plan(["path": "匯入/a.png", "folder": "旅行", "rating": 3]), at: time(0))
        }
        try photo("旅行/a.png", seconds: difference == .otherSeconds ? 1 : 0, in: other)
        try Library.open(other, as: phone).change(["旅行/a.png"], at: time(10)) { ($1.title, $1.rating) = ("夜景", 4) }
        let log =
            try "_photocase/logs/\(phone.id)/"
            + #require(
                FileManager.default.contentsOfDirectory(
                    atPath: other.appendingPathComponent("_photocase/logs/\(phone.id)").path
                ).first)
        let logText = try text(log, in: other)
        var tags = try text("旅行/_photocase.json", in: other)
        if difference == .noIdentifier {
            tags =
                #"{"records": [{"filename": "a.png", "size": 7, "photo": "IMG_0001", "title": "夜景", "rating": 4, "#
                + #""changed": "\#(time(10).timestamp)"}]}"#
        }

        let isOnlyLog = [.onlyLog, .onlyLogOnceTheAppWasThere].contains(difference)
        let report = try await library.organize(
            by: plan(["path": "旅行/a.png", "folder": "京都", "rating": 5]), at: time(20)
        ) { [tags] step in
            #expect(throws: Never.self) {
                switch step {
                case .log where !self.isThere("_photocase/logs/\(self.phone.id)"):
                    if !isOnlyLog { try self.write(tags, to: "旅行/_photocase.json") }
                    if [.oldPlaceAndLog, .onlyLog].contains(difference) { try self.write(logText, to: log) }
                    if isOnlyLog { try self.setLocked("旅行/a.png", true) }
                case .move where difference == .onlyLogOnceTheAppWasThere:
                    // The app gives the record what the run had logged for it.
                    var app = try Library.open(self.folder, as: self.mac)
                    try app.bringUpToDate()
                    try self.write(logText, to: log)
                default: break
                }
            }
        }

        #expect(report.left.map(\.photo) == ["旅行/a.png"])
        if isOnlyLog { try setLocked("旅行/a.png", false) }
        for _ in 1...2 {
            try library.bringUpToDate()
            let values = try library.record(of: "旅行/a.png")?.values
            #expect(values?.title == "夜景" && values?.rating == 4)
        }
    }

    /// Somebody says once more what a photo has, so that its record gets another time alone. The run leaves it (ORGANIZE-9.1).
    @Test func leavesAPhotoWhoseRecordGetsAnotherTime() async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png"], at: time(0)) { $1.rating = 3 }
        let again = try text("_photocase.json", in: folder).replacing(time(0).timestamp, with: time(10).timestamp)

        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(20)
        ) { step in
            guard case .move = step else { return }
            #expect(throws: Never.self) { try self.write(again, to: "_photocase.json") }
        }

        #expect(report.left == [LeftItem(photo: "a.png", reason: .changed)] && isThere("a.png"))
        try library.bringUpToDate()
        #expect(try library.record(of: "a.png")?.values.rating == 3)
    }

    /// Another program wrote the record, so no log holds it. The app gives the photo what the run has logged, and then the run
    /// leaves it.
    @Test func givesBackARecordThatNoLogHolds() async throws {
        try photo("a.png")
        try write(
            #"{"records": [{"filename": "a.png", "size": 7, "title": "夜景", "changed": "\#(time(0).timestamp)"}]}"#,
            to: "_photocase.json")
        var library = try Library.open(folder, as: mac)

        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "title": "海邊", "rating": 5]), at: time(20)
        ) { step in
            guard case .makeFolder = step else { return }
            #expect(throws: Never.self) {
                var app = try Library.open(self.folder, as: self.mac)
                try app.bringUpToDate()
                #expect(try app.record(of: "a.png")?.values.title == "海邊")
                try self.setLocked("a.png", true)
            }
        }

        #expect(report.left.map(\.photo) == ["a.png"])
        try setLocked("a.png", false)
        for _ in 1...2 {
            try library.bringUpToDate()
            let values = try library.record(of: "a.png")?.values
            #expect(values?.title == "夜景" && values?.rating == 0)
        }
    }

    /// Another program changes the record of a photo in its old folder once the run has put it into the new one.
    @Test func keepsARecordThatChangesAtTheLastMoment() async throws {
        try photo("匯入/a.png")
        try write("", to: "匯入/z.txt")
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png"], at: time(0)) { $1.title = "海邊" }
        let changed = try text("匯入/_photocase.json", in: folder).replacing("海邊", with: "夜景")
            .replacing(time(0).timestamp, with: time(30).timestamp)

        let report = try await library.organize(
            by: plan(["path": "匯入/a.png", "folder": "旅行", "rating": 5]), at: time(20)
        ) { step in
            guard step == .writeTagFile(in: "匯入") else { return }
            #expect(throws: Never.self) { try self.write(changed, to: "匯入/_photocase.json") }
        }

        #expect(report.left.isEmpty)
        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/a.png")?.values.title == "夜景")
    }

    /// Two photos of one folder are left, and another program changes the record of the second one while the log gets the line that
    /// takes back what was to happen to them.
    @Test(arguments: [false, true]) func keepsWhatChangesWhileItTakesBack(isUndo: Bool) async throws {
        let names: [PhotoPath] = isUndo ? ["旅行/a.png", "旅行/b.png"] : ["a.png", "b.png"]
        for name in ["a.png", "b.png"] { try photo(name, "the photo \(name)") }
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png", "b.png"], at: time(0)) { $1.title = "海邊" }
        let plan = try plan(
            ["path": "a.png", "folder": "旅行", "rating": 5], ["path": "b.png", "folder": "旅行", "rating": 5])
        let id = isUndo ? try await library.organize(by: plan, at: time(5)).run?.id : nil
        for name in names { try setLocked(name.path, true) }

        let lines = Mutex(0)
        let onStep: @Sendable (OrganizingStep) -> Void = { step in
            guard step == .log,
                lines.withLock({
                    $0 += 1
                    return $0
                }) == 2
            else { return }
            #expect(throws: Never.self) {
                let path = TagFile.path(in: names[1].folder)
                var tags = try TagFile(json: JSONObject(data: Data(self.text(path, in: self.folder).utf8)))
                tags["b.png"]?.record.values.title = "夜景"
                tags["b.png"]?.record.changed = self.time(20)
                try tags.write(to: self.folder.appendingPathComponent(path))
            }
        }
        let left =
            if let id { try library.undo(id, at: time(10), onStep: onStep).left } else {
                try await library.organize(by: plan, at: time(10), onStep: onStep).left.map(\.photo)
            }

        #expect(left == names)
        for name in names { try setLocked(name.path, false) }
        try library.bringUpToDate()
        #expect(try library.record(of: names[1])?.values.title == "夜景")
    }

    /// The record cannot be written at the new place, and somebody takes the photo elsewhere before the run puts it back. The
    /// record of a photo that has not come yet can wait at the old place by then.
    @Test(arguments: [false, true])
    func takesBackTheMoveOfAPhotoThatIsTakenFromItsNewPlace(isAwaited: Bool) async throws {
        try photo("a.png")
        try write(#"{"records": []}"#, to: "旅行/_photocase.json")
        try setLocked("旅行/_photocase.json", true)
        var library = try Library.open(folder, as: mac)

        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(20)
        ) { step in
            guard step == .move("旅行/a.png", to: "a.png") else { return }
            #expect(throws: Never.self) {
                let photo = self.folder.appendingPathComponent("旅行/a.png")
                try FileManager.default.moveItem(at: photo, to: self.folder.appendingPathComponent("b.png"))
                guard isAwaited else { return }
                try self.write(
                    #"{"records": [{"filename": "a.png", "size": 1200, "title": "金閣寺"}]}"#, to: "_photocase.json")
            }
        }

        #expect(report.left.map(\.photo) == ["a.png"])
        let back = try #require(library.loggedChanges().first { $0.undoes != nil })
        #expect(back.moves.map(\.from) == ["旅行/a.png"] && back.moves.map(\.to) == ["a.png"])
        try setLocked("旅行/_photocase.json", false)
        try library.bringUpToDate()
        #expect(try library.record(of: "b.png")?.values == RecordValues())
        #expect(try library.record(of: "a.png")?.values.title == (isAwaited ? "金閣寺" : nil))
    }

    /// On the phone, the second photo has got the name of the first one. Its tag file comes before the photos do, and no log has
    /// either record. The run leaves the first photo, which gets its record back, and the second one keeps its own too.
    @Test func keepsTheRecordOfAnotherPhotoAtThePlaceOfOneThatItLeaves() async throws {
        try photo("a.png", "the first photo")
        try photo("b.png", "the second one", seconds: 100)
        func record(_ name: String, of photo: String, _ title: String) throws -> String {
            let stamp = try #require(FileStamp(of: folder.appendingPathComponent(photo)))
            return #"{"filename": "\#(name)", "size": \#(stamp.size), "modified": "\#(stamp.modified.timestamp)", "#
                + #""photo": "\#(PhotoIdentifier(place: PhotoPath(photo), stamp: stamp).text)", "title": "\#(title)"}"#
        }
        func tagFile(_ records: String...) -> String { #"{"records": [\#(records.joined(separator: ", "))]}"# }
        try write(
            tagFile(record("a.png", of: "a.png", "海邊"), record("b.png", of: "b.png", "夜景")), to: "_photocase.json")
        let fromPhone = try tagFile(record("a.png", of: "b.png", "夜景"), record("c.png", of: "a.png", "海邊"))
        var library = try Library.open(folder, as: mac)

        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(20)
        ) { step in
            guard step == .log, !self.isThere("_photocase/logs") else { return }
            #expect(throws: Never.self) { try self.write(fromPhone, to: "_photocase.json") }
        }

        #expect(report.left == [LeftItem(photo: "a.png", reason: .changed)])
        try library.bringUpToDate()
        #expect(try library.record(of: "a.png")?.values == RecordValues(title: "海邊"))
        #expect(try library.record(of: "b.png")?.values == RecordValues(title: "夜景"))
    }

    /// The log of the phone comes while the run is logged. A move in it alone states a record: with the title that another program
    /// gave the photo there, or as this run gives it, where the phone has had the line of this run already.
    @Test(arguments: [(5, false), (nil, false), (5, true)])
    func keepsARecordThatOnlyAMoveOfAnotherDeviceStates(rating: Int?, isOfThisRun: Bool) async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        let stamp = try #require(FileStamp(of: folder.appendingPathComponent("a.png")))
        let file =
            #""filename": "a.png", "size": \#(stamp.size), "modified": "\#(stamp.modified.timestamp)", "#
            + #""photo": "\#(PhotoIdentifier(place: "a.png", stamp: stamp).text)""#
        let values = isOfThisRun ? #""rating": 5"# : #""title": "夜景""#
        let movedAt = time(isOfThisRun ? 21 : 10).timestamp
        let line =
            #"{"id": "33333333-3333-4333-8333-333333333333", "device": "iPhone", "time": "\#(movedAt)", "#
            + #""records": [], "moves": [{"folder": "", \#(file), "toFolder": "京都", "toFilename": "a.png", "#
            + #""record": {\#(file), \#(values), "changed": "\#(time(isOfThisRun ? 20 : 0).timestamp)"}}]}"#
        try setLocked("a.png", true)
        var item: [String: Any] = ["path": "a.png", "folder": "旅行"]
        item["rating"] = rating

        let report = try await library.organize(by: plan(item), at: time(20)) { step in
            guard step == .log, !self.isThere("_photocase/logs") else { return }
            #expect(throws: Never.self) {
                try self.write(line + "\n", to: "_photocase/logs/\(self.phone.id)/2026-12-24.jsonl")
            }
        }

        #expect(report.left.map(\.photo) == ["a.png"])
        #expect(try library.loggedChanges().contains { $0.device == phone && $0.moves.count == 1 })
        try setLocked("a.png", false)
        try library.bringUpToDate()
        #expect(try library.record(of: "a.png")?.values == RecordValues(title: isOfThisRun ? "" : "夜景"))
    }

    /// An earlier run states the record that the photo had then. Another program has changed it since and left its time as it
    /// was. The app applies the next run to it, which then leaves the photo.
    @Test func keepsWhatIsNewerThanAnEarlierRunUnderTheSameTime() async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png"], at: time(0)) { $1.title = "海邊" }
        try await library.organize(by: plan(["path": "a.png", "folder": "旅行"]), at: time(10))
        try write(text("旅行/_photocase.json", in: folder).replacing("海邊", with: "夜景"), to: "旅行/_photocase.json")
        try setLocked("旅行/a.png", true)

        let report = try await library.organize(
            by: plan(["path": "旅行/a.png", "folder": "京都", "rating": 5]), at: time(20)
        ) { step in
            guard step == .makeFolder("京都") else { return }
            #expect(throws: Never.self) {
                var app = try Library.open(self.folder, as: self.mac)
                try app.bringUpToDate()
                #expect(try app.record(of: "旅行/a.png")?.values.rating == 5)
            }
        }

        #expect(report.left.map(\.photo) == ["旅行/a.png"])
        try setLocked("旅行/a.png", false)
        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/a.png")?.values == RecordValues(title: "夜景"))
    }

    /// Another program changes a record that the app has written, and leaves its time as it was.
    @Test func keepsARecordThatChangesUnderItsOldTime() async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png"], at: time(0)) { $1.title = "海邊" }
        let changed = try text("_photocase.json", in: folder).replacing("海邊", with: "夜景")

        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(20)
        ) { step in
            guard step == .makeFolder("旅行") else { return }
            #expect(throws: Never.self) { try self.write(changed, to: "_photocase.json") }
        }

        #expect(report.left == [LeftItem(photo: "a.png", reason: .changed)])
        try library.bringUpToDate()
        #expect(try library.record(of: "a.png")?.values == RecordValues(title: "夜景"))
    }

    /// Two photos were moved in Finder, one of them to another folder. The update writes the old folder first for the other
    /// one, and only later takes out the record that has gone. Another program changes this one just before.
    @Test func takesOutNoRecordThatChangesDuringAnUpdate() throws {
        for path in ["匯入/a.png", "匯入/b.png"] { try photo(path, "the photo \(path)") }
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png", "匯入/b.png"], at: time(0)) { $1.title = $0.filename == "a.png" ? "海邊" : "山上" }
        try photo("旅行/a.png", "the photo 匯入/a.png")
        try photo("匯入/c.png", "the photo 匯入/b.png")
        for path in ["匯入/a.png", "匯入/b.png"] {
            try FileManager.default.removeItem(at: folder.appendingPathComponent(path))
        }
        let changed = try text("匯入/_photocase.json", in: folder).replacing("海邊", with: "夜景")

        var records = UpToDateRecords(
            try PhotoFolders(in: library), try DeviceLogs(in: library).lines, restricted: [])
        let changes = records.changesOfAll()
        let isChanged = Mutex(false)
        #expect(throws: LibraryError.concurrentChange(file: "匯入/_photocase.json")) {
            try records.write(changes, in: library) { _ in
                guard !isChanged.withLock({ exchange(&$0, with: true) }) else { return }
                #expect(throws: Never.self) { try self.write(changed, to: "匯入/_photocase.json") }
            }
        }

        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/a.png")?.values.title == "夜景")
        #expect(try library.record(of: "匯入/c.png")?.values.title == "山上")
    }

    /// A drive puts an older log, in which the run is not, in the place of the one that this device has just written.
    @Test func keepsTheRecordWhereTheLineOfTheRunIsGone() async throws {
        for path in ["a.png", "b.png"] { try photo(path, "the photo \(path)") }
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png", "b.png"], at: time(0)) { ($1.title, $1.rating) = ($0.path, 3) }
        let days = try FileManager.default.contentsOfDirectory(
            atPath: folder.appendingPathComponent("_photocase/logs/\(mac.id)").path)
        let log = try "_photocase/logs/\(mac.id)/" + #require(days.first)
        let old = try text(log, in: folder)
        try setLocked("b.png", true)

        let items = ["a.png", "b.png"].map { ["path": $0, "folder": "旅行", "rating": 5] }
        let report = try await library.organize(by: plan(items[0], items[1]), at: time(20)) { step in
            guard case .move("a.png", _) = step else { return }
            #expect(throws: Never.self) { try self.write(old, to: log) }
        }

        #expect(report.left.map(\.photo) == ["b.png"])
        try setLocked("b.png", false)
        for _ in 1...2 {
            try library.bringUpToDate()
            let (left, moved) = try (library.record(of: "b.png")?.values, library.record(of: "旅行/a.png")?.values)
            #expect(left?.title == "b.png" && left?.rating == 3)
            #expect(moved?.title == "a.png")
        }
    }

    /// The second file of a Live Photo is locked. The photo has no record, so nobody needs a tag file for it.
    @Test func makesNoTagFileForAPhotoWithoutARecord() async throws {
        try photo("匯入/a.heic")
        try photo("匯入/a.mov", "a clip")
        try photo("旅行/c.png")
        try setLocked("匯入/a.mov", true)
        var library = try Library.open(folder, as: mac)

        let report = try await library.organize(by: plan(["path": "匯入/a.heic", "folder": "旅行"]))

        #expect(report.left.map(\.photo) == ["匯入/a.heic"] && isThere("匯入/a.heic"))
        #expect(!isThere("旅行/_photocase.json") && !isThere("匯入/_photocase.json"))
    }

    /// Another program adds a field of its own to a record, or makes one that holds nothing else, and leaves its time.
    @Test(arguments: [false, true], [false, true])
    func takesAFieldAlong(hasRecord: Bool, isAtTheLastMoment: Bool) async throws {
        try photo("匯入/a.png")
        var library = try Library.open(folder, as: mac)
        if hasRecord { try library.change(["匯入/a.png"]) { $1.title = "清水寺" } }
        var record = TagFile()
        if hasRecord { record = try TagFile(json: JSONObject(data: Data(text("匯入/_photocase.json", in: folder).utf8))) }
        var json = try record["a.png"]?.json.objectValue() ?? JSONObject([("filename", .string("a.png"))])
        json["x-faces"] = .string("Aki")
        let tags = JSONValue.object(JSONObject([("records", .array([.object(json)]))])).text

        let report = try await library.organize(by: plan(["path": "匯入/a.png", "folder": "旅行"])) { step in
            switch step {
            case .log where !isAtTheLastMoment, .writeTagFile("旅行") where isAtTheLastMoment:
                #expect(throws: Never.self) { try self.write(tags, to: "匯入/_photocase.json") }
            default: break
            }
        }

        // Without a record nothing would be written but this.
        if !hasRecord, isAtTheLastMoment { return }
        #expect(report.left.isEmpty)
        try library.bringUpToDate()
        #expect(try text("旅行/_photocase.json", in: folder).contains("x-faces"))
        #expect(try library.record(of: "旅行/a.png")?.values.title == (hasRecord ? "清水寺" : ""))
    }

    // MARK: - An undo

    /// A file is locked when a run is undone, so its photo stays. Once it is not, the run is undone again.
    @Test(arguments: [false, true]) func undoesTheRestLater(isMoved: Bool) async throws {
        try photo("匯入/a.png")
        try photo("匯入/b.png", "another photo")
        var library = try Library.open(folder, as: mac)
        let folderOfA = isMoved ? "旅行" : "匯入"
        let run = try await library.organize(
            by: plan(["path": "匯入/a.png", "folder": folderOfA, "rating": 5], ["path": "匯入/b.png", "folder": "旅行"]),
            at: time(0)
        ).run
        let id = try #require(run?.id)
        let tagFile = "\(folderOfA)/_photocase.json"
        try setLocked(isMoved ? "旅行/a.png" : tagFile, true)
        let first = try library.undo(id, at: time(1))
        try setLocked(isMoved ? "旅行/a.png" : tagFile, false)
        #expect(first.left.contains(PhotoPath("\(folderOfA)/a.png")))

        let second = try library.undo(id, at: time(2))

        #expect(second.left.isEmpty)
        for _ in 1...2 {
            #expect(isThere("匯入/a.png") && isThere("匯入/b.png") && !isThere("旅行"))
            #expect(try library.record(of: "匯入/a.png")?.values.rating == 0)
            try library.bringUpToDate()
        }
        #expect(try library.undo(id, at: time(3)) == UndoReport(undo: nil, left: []))
    }

    /// The phone was cut off when it had logged the undo of a run and moved nothing. The record has its old rating again by that,
    /// and an undo here still puts the photo back.
    @Test func goesOnWithTheUndoOfAnotherDevice() async throws {
        try photo("a.png")
        let copy = base.appendingPathComponent("copy")
        var library = try Library.open(folder, as: mac)
        let run = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(0)
        ).run
        let id = try #require(run?.id)
        var there = try Library.open(folder, as: phone)
        _ = try there.undo(id, at: time(10)) { step in
            guard case .move = step else { return }
            #expect(throws: Never.self) { try FileManager.default.copyItem(at: self.folder, to: copy) }
        }
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.moveItem(at: copy, to: folder)
        library = try Library.open(folder, as: mac)
        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/a.png")?.values.rating == 0)

        #expect(try library.undo(id, at: time(20)).left == [])

        #expect(isThere("a.png") && !isThere("旅行"))
    }

    /// The phone changes a photo just when a run is undone, and the undo leaves it, since it is locked. The line that takes this
    /// back gives the photo what the phone said. A second undo puts the photo back, and takes only the rating of the run.
    @Test func undoesNoChangeOfAnotherDevice() async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["a.png"], at: time(0)) { $1.title = "清水寺" }
        let run = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(10)
        ).run
        let id = try #require(run?.id)
        try setLocked("旅行/a.png", true)
        let phoneChanges: @Sendable (OrganizingStep) -> Void = { step in
            guard case .log = step, !self.isThere("_photocase/logs/\(self.phone.id)") else { return }
            #expect(throws: Never.self) {
                let there = try Library.open(self.folder, as: self.phone)
                try there.change(["旅行/a.png"], at: self.time(15)) { $1.title = "夜景" }
            }
        }
        #expect(try library.undo(id, at: time(20), onStep: phoneChanges).left == ["旅行/a.png"])
        try setLocked("旅行/a.png", false)

        #expect(try library.undo(id, at: time(30)).left == [])

        for _ in 1...2 {
            let values = try library.record(of: "a.png")?.values
            #expect(isThere("a.png") && values?.title == "夜景" && values?.rating == 0)
            try library.bringUpToDate()
        }
    }

    /// A second undo reports a photo that is no longer where the run put it, unless the first one has put it back.
    @Test(arguments: [false, true]) func reportsAPhotoThatNoUndoHasPutBack(isLocked: Bool) async throws {
        try photo("a.png")
        try write("", to: "京都/z.txt")
        var library = try Library.open(folder, as: mac)
        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(0))
        let id = try #require(report.run?.id)
        let place = isLocked ? "旅行/a.png" : "a.png"
        if isLocked { try setLocked(place, true) }
        let first = try library.undo(id, at: time(10)).left
        if isLocked { try setLocked(place, false) }
        #expect(first == (isLocked ? ["旅行/a.png"] : []))
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent(place), to: folder.appendingPathComponent("京都/a.png"))

        #expect(try library.undo(id, at: time(20)).left == first && isThere("京都/a.png"))
    }

    /// Where a run broke off before it came to the photo, the undo has no move to state, only the values that it gives back.
    @Test func reportsNoPhotoThatARunNeverCameTo() async throws {
        try photo("a.png")
        try write("", to: "京都/z.txt")
        let copy = base.appendingPathComponent("copy")
        var library = try Library.open(folder, as: mac)
        let report = try await library.organize(
            by: plan(["path": "a.png", "folder": "旅行", "rating": 5]), at: time(0)
        ) { step in
            guard case .move = step else { return }
            #expect(throws: Never.self) { try FileManager.default.copyItem(at: self.folder, to: copy) }
        }
        let id = try #require(report.run?.id)
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.moveItem(at: copy, to: folder)
        library = try Library.open(folder, as: mac)
        try library.bringUpToDate()
        #expect(try library.record(of: "a.png")?.values.rating == 5)
        #expect(try library.undo(id, at: time(10)).left == [])
        #expect(try library.record(of: "a.png")?.values.rating != 5)
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent("a.png"), to: folder.appendingPathComponent("京都/a.png"))

        #expect(try library.undo(id, at: time(20)) == UndoReport(undo: nil, left: []))
    }

    /// What an undo finds in a tag file beside the photo, or where it would go back.
    enum TagFileFound: CaseIterable { case unreadableAtOldPlace, unreadableAtNewPlace, recordThatWaits }

    /// The records in a file that cannot be read can be about any photo of the folder.
    @Test(arguments: TagFileFound.allCases) func undoesNothingThatATagFileKeepsFromIt(found: TagFileFound) async throws
    {
        for photo in ["匯入/a.png", "匯入/z.png", "旅行/y.png"] { try self.photo(photo, photo) }
        var library = try Library.open(folder, as: mac)
        let run = try await library.organize(by: plan(["path": "匯入/a.png", "folder": "旅行"]), at: time(0)).run
        let id = try #require(run?.id)
        let tagFile = (found == .unreadableAtNewPlace ? "旅行" : "匯入") + "/_photocase.json"
        let record = #"{"records": [{"filename": "a.png", "size": 4711, "title": "別的照片"}]}"#
        let text = found == .recordThatWaits ? record : "{"
        try write(text, to: tagFile)

        #expect(try library.undo(id, at: time(1)) == UndoReport(undo: nil, left: ["旅行/a.png"]))

        #expect(isThere("旅行/a.png") && !isThere("匯入/a.png"))
        #expect(try self.text(tagFile, in: folder) == text)
    }

    /// Somebody gave the new folder a name in other letters, and a drive has not listed one of its files yet.
    @Test func keepsAFolderInOtherLettersThatMissesAFile() async throws {
        try photo("匯入/a.png")
        try photo("匯入/b.png", "another photo")
        var library = try Library.open(folder, as: mac)
        let run = try await library.organize(
            by: plan(["path": "匯入/a.png", "folder": "Kyoto"], ["path": "匯入/b.png", "folder": "Kyoto"])
        ).run
        for (old, new) in [("Kyoto", "x"), ("x", "kyoto")] {
            try FileManager.default.moveItem(
                at: folder.appendingPathComponent(old), to: folder.appendingPathComponent(new))
        }
        try FileManager.default.removeItem(at: folder.appendingPathComponent("kyoto/b.png"))

        try library.undo(try #require(run?.id))

        #expect(isThere("匯入/a.png") && isThere("kyoto"))
    }

    /// The library restricts a tag that the phone had renamed before, as its log says. No update has restricted the new name
    /// yet. An undo that would take this off is refused, and changes nothing, not even what an update would.
    @Test(arguments: [false, true]) func doesNotOpenAPhotoByAnotherNameOfATag(isRun: Bool) async throws {
        try photo("a.png")
        var library = try Library.open(folder, as: mac)
        var tags = library.tagList
        try tags.addTags([TagPath("分級|R18")])
        try library.save(tags)
        var rules = library.rules
        rules.restrictedTags = [TagPath("分級|限制級")]
        try library.save(rules)
        let plan = try plan(["path": "a.png", "folder": "旅行", "tags": ["分級|R18"]])
        let change =
            isRun
            ? try await library.organize(by: plan, at: time(10), restricted: .everything).run
            : try library.change(["a.png"], at: time(10)) { $1.tags = [TagPath("分級|R18")] }
        let id = try #require(change?.id)
        let line =
            #"{"id": "33333333-3333-4333-8333-333333333333", "device": "iPhone", "time": "\#(time(0).timestamp)", "#
            + #""records": [], "tagChanges": [{"from": "分級|限制級", "to": "分級|R18"}]}"#
        try write(line + "\n", to: "_photocase/logs/\(phone.id)/2026-12-01.jsonl")
        let files = ["_photocase/settings.json", isRun ? "旅行/_photocase.json" : "_photocase.json"]
        let before = try files.map { try text($0, in: folder) }

        let place: PhotoPath = isRun ? "旅行/a.png" : "a.png"
        #expect(throws: OpeningUndoError(photos: [place])) {
            try library.undo(id, at: time(20), restricted: .placesOnly, onStep: nil)
        }
        #expect(try files.map { try text($0, in: folder) } == before)
        #expect(throws: Never.self) { try library.undo(id, at: time(20), restricted: .everything, onStep: nil) }
    }

    /// The phone's clock is behind. It undoes a run, and then this undo, before the time of the run.
    @Test func takesTheUndoOfAnUndoForTheLastChange() async throws {
        try photo("匯入/a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png"], at: time(0)) { $1.title = "清水寺" }
        let run = try await library.organize(by: plan(["path": "匯入/a.png", "folder": "旅行"]), at: time(20)).run
        var there = try Library.open(folder, as: phone)
        let undo = try there.undo(try #require(run?.id), at: time(18)).undo
        try there.undo(try #require(undo?.id), at: time(19))
        // The card is imported again.
        try photo("匯入/a.png")

        for _ in 1...2 {
            try library.bringUpToDate()
            #expect(try library.record(of: "旅行/a.png")?.values.title == "清水寺")
            #expect(try library.record(of: "匯入/a.png") == nil)
        }
    }

    // MARK: - A photo whose record is lost

    /// Another program wrote the record, so no log holds it, and a drive then loses the tag file. Two runs move the photo
    /// without a refresh between them, and a program changes it where it is now. The photo list has it at its first place.
    @Test func hidesAPhotoThatTwoRunsHaveMoved() async throws {
        try photo("匯入/a.png")
        try write(
            #"{"records": [{"filename": "a.png", "size": 7, "tags": ["分級|限制級"]}]}"#, to: "匯入/_photocase.json")
        var library = try Library.open(folder, as: mac)
        var rules = library.rules
        rules.restrictedTags = [TagPath("分級|限制級")]
        try library.save(rules)
        try await library.refresh()
        try FileManager.default.removeItem(at: folder.appendingPathComponent("匯入/_photocase.json"))

        for (minutes, places) in [("匯入", "旅行"), ("旅行", "京都")].enumerated() {
            let plan = try plan(["path": places.0 + "/a.png", "folder": places.1])
            let report = try await library.organize(by: plan, at: time(Double(minutes)), restricted: .everything)
            #expect(report.left.isEmpty)
        }
        try photo("京都/a.png", "a photo that was edited", seconds: 3600)

        let items = try await library.list(.path(""), previews: false, cache: base.appendingPathComponent("cache"))
        #expect(items.map(\.photo) == ["京都/a.png"] && items.allSatisfy(\.isRestricted))
    }

    // MARK: - This device's log

    private func log(_ minutes: Double) -> String {
        "_photocase/logs/\(mac.id)/\(time(minutes).timestamp.prefix(10)).jsonl"
    }

    /// The battery was empty while the last line was written. A run that is added to this line could not be undone.
    @Test func beginsItsLineAfterOneThatWasCutOff() async throws {
        try photo("匯入/a.png")
        var library = try Library.open(folder, as: mac)
        try library.change(["匯入/a.png"], at: time(0)) { $1.title = "海邊" }
        let old = try text(log(0), in: folder) + #"{"id": "b2", "time": "2026-12-"#
        try write(old, to: log(0))

        let report = try await library.organize(by: plan(["path": "匯入/a.png", "folder": "旅行"]), at: time(1))

        #expect(try text(log(0), in: folder).hasPrefix(old + "\n"))
        #expect(try library.undo(#require(report.run).id, at: time(2)).left.isEmpty)
        #expect(isThere("匯入/a.png") && !isThere("旅行/a.png"))
        #expect(try library.record(of: "匯入/a.png")?.values.title == "海邊")
    }

    /// A program that finds files with the same bytes and makes one of them has left a log that is also a photo.
    @Test func writesNoLogThatIsAlsoAPhoto() async throws {
        for path in ["a.png", log(0)] { try photo(path) }
        try FileManager.default.removeItem(at: folder.appendingPathComponent(log(0)))
        try FileManager.default.linkItem(
            at: folder.appendingPathComponent("a.png"), to: folder.appendingPathComponent(log(0)))
        var library = try Library.open(folder, as: mac)

        await #expect(throws: LibraryError.unreadable(file: log(0))) {
            try await library.organize(by: plan(["path": "a.png", "folder": "旅行"]), at: time(0))
        }

        #expect(try text("a.png", in: folder) == "a photo")
    }

    // MARK: - A conversion

    /// Stands in for ffmpeg, and gives a video that the system plays.
    private struct Converter: VideoConverter {
        let meanwhile: @Sendable () throws -> Void

        func codecs(of video: URL) async throws -> VideoCodecs {
            VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: "aac")
        }

        func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) async throws {
            try FileManager.default.copyItem(at: fixture("utc.mp4"), to: copy)
            try meanwhile()
        }
    }

    /// Somebody moves the folder to another disk while the converter works, and leaves a link in its place.
    @Test func writesNoConvertedVideoThroughALink() async throws {
        try write("", to: "旅行/z.txt")
        try FileManager.default.copyItem(at: fixture("clip.mkv"), to: folder.appendingPathComponent("旅行/a.mkv"))
        var library = try Library.open(folder, as: mac)
        let (inside, outside) = (folder.appendingPathComponent("旅行"), base.appendingPathComponent("disk"))

        await #expect(throws: LibraryError.unreadable(file: "旅行")) {
            try await library.convert(
                "旅行/a.mkv",
                with: Converter {
                    try FileManager.default.moveItem(at: inside, to: outside)
                    try FileManager.default.createSymbolicLink(at: inside, withDestinationURL: outside)
                })
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: outside.path).sorted() == ["a.mkv", "z.txt"])
    }

    /// Of what the phone changes while the converter works, only the log has come: the video is private, and so is the copy.
    @Test func hidesAConvertedVideoThatOnlyALogHides() async throws {
        try write("", to: "旅行/z.txt")
        try FileManager.default.copyItem(at: fixture("clip.mkv"), to: folder.appendingPathComponent("旅行/a.mkv"))
        var library = try Library.open(folder, as: mac)

        try await library.convert(
            "旅行/a.mkv",
            with: Converter {
                let there = try Library.open(self.folder, as: self.phone)
                try there.change(["旅行/a.mkv"], at: self.time(0)) { $1.tags = ["分級|限制級"] }
                try FileManager.default.removeItem(at: self.folder.appendingPathComponent("旅行/_photocase.json"))
            })

        #expect(try library.record(of: "旅行/a.mp4")?.values.tags == ["分級|限制級"])
    }

    /// Without its values, the copy of a private video would show once the original is gone.
    @Test func leavesNoConvertedVideoWhoseRecordCannotBeWritten() async throws {
        let tagFile = "旅行/_photocase.json"
        try write(#"{"records": [{"filename": "a.mkv", "tags": ["分級|限制級"]}]}"#, to: tagFile)
        try FileManager.default.copyItem(at: fixture("clip.mkv"), to: folder.appendingPathComponent("旅行/a.mkv"))
        var library = try Library.open(folder, as: mac)
        defer { try? setLocked(tagFile, false) }

        await #expect(throws: (any Error).self) {
            try await library.convert("旅行/a.mkv", with: Converter { try self.setLocked(tagFile, true) })
        }

        #expect(!isThere("旅行/a.mp4"))
        // The log has said by then what the copy has. That keeps the name from no other copy, which has it from the next update.
        try setLocked(tagFile, false)
        try await library.convert("旅行/a.mkv", with: Converter {})
        try library.bringUpToDate()
        #expect(try library.record(of: "旅行/a.mp4")?.values.tags == ["分級|限制級"])
    }

    // MARK: - A volume that tells capital from small letters

    /// On a busy Mac it sometimes finds its own device in use. Then it is asked again.
    private func hdiutil(_ arguments: String...) throws {
        for attempt in 1...3 {
            if attempt > 1 { Thread.sleep(forTimeInterval: 2) }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            process.arguments = arguments + ["-quiet"]
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 { return }
        }
        throw CocoaError(.fileWriteUnknown)
    }

    /// An iPhone has such a volume, and can undo a run. A photo that changes only the letters of its name can meet another file
    /// there that has just come.
    @Test(arguments: [false, true]) func replacesNoFileWhoseNameHasOtherLetters(isUndo: Bool) async throws {
        let (volume, image) = (base.appendingPathComponent("volume"), base.appendingPathComponent("image.dmg").path)
        try FileManager.default.createDirectory(at: volume, withIntermediateDirectories: true)
        try hdiutil("create", "-ov", "-size", "8m", "-fs", "Case-sensitive APFS", "-volname", "photocase", image)
        try hdiutil("attach", "-nobrowse", "-mountpoint", volume.path, image)
        defer { try? hdiutil("detach", "-force", volume.path) }
        let folder = volume.appendingPathComponent("library")
        try photo("旅行/img.png", in: folder)
        var library = try Library.open(folder, as: mac)
        var rules = library.rules
        (rules.renaming, rules.filenameRule) = (true, "{keywords}")
        try library.save(rules)
        let plan = try plan(["path": "旅行/img.png", "keywords": "IMG", "rating": 5])
        let comes: @Sendable (OrganizingStep) -> Void = { step in
            guard case .move(_, let place) = step else { return }
            #expect(throws: Never.self) { try self.write("another photo", to: place.path, in: folder) }
        }

        let report = try await library.organize(by: plan, at: time(0), onStep: isUndo ? nil : comes)
        #expect(report.left == (isUndo ? [] : [LeftItem(photo: "旅行/img.png", reason: .nameTaken)]))
        if isUndo {
            let undo = try library.undo(#require(report.run?.id), at: time(10), onStep: comes)
            #expect(undo.left == ["旅行/IMG.png"])
        }

        let (own, other) = isUndo ? ("旅行/IMG.png", "旅行/img.png") : ("旅行/img.png", "旅行/IMG.png")
        #expect(try text(own, in: folder) == "a photo" && text(other, in: folder) == "another photo")
    }
}
