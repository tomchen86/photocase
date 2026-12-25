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

        var records = UpToDateRecords(try PhotoFolders(in: library), try DeviceLogs(in: library).lines)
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
}
