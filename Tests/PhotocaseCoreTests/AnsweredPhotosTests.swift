import Foundation
import Testing

@testable import PhotocaseCore

/// Private photos, and copies of them of which a person has said that they are not restricted (RECORDS-49.1).
@Suite final class AnsweredPhotosTests {
    private enum Step {
        case move(String, String)
        case copy(String, String)
        case delete(String)
    }

    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("answered-\(UUID().uuidString)")
    private let secret: TagPath = "分級|限制級"
    private var library: Library

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "Mac"))
        var rules = library.rules
        (rules.restrictedTags, rules.renaming, rules.filenameRule) = ([secret], true, "{keywords}")
        try library.save(rules)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func put(_ photo: PhotoPath) throws { try KeptRecordsTests.put(photo, size: 1200, in: root) }

    /// A photo with the restricted tag.
    private func makePrivate(_ photo: PhotoPath) throws {
        try put(photo)
        try library.change([photo]) { [secret] in $1.tags = [secret] }
    }

    /// Another one like it, of which a person says that it is not restricted.
    private func answer(_ photo: PhotoPath) throws {
        try put(photo)
        try library.change([photo]) { $1.isNotRestricted = true }
    }

    /// Without a log of it.
    private func finder(_ steps: Step...) throws {
        let files = FileManager.default
        func url(_ path: String) throws -> URL {
            let url = root.appendingPathComponent(path)
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            return url
        }
        for step in steps {
            switch step {
            case .move(let old, let new): try files.moveItem(at: url(old), to: url(new))
            case .copy(let old, let new): try files.copyItem(at: url(old), to: url(new))
            case .delete(let path): try files.removeItem(at: url(path))
            }
        }
    }

    /// Gives a photo another name with a run, and with `folder` another place.
    @discardableResult private func run(_ photo: String, _ name: String, in folder: String? = nil) async throws
        -> String
    {
        let plan = try JSONSerialization.data(
            withJSONObject: ["items": [["path": photo, "keywords": name, "folder": folder].compactMapValues(\.self)]])
        return try #require(try await library.organize(by: plan, restricted: .everything).run).id
    }

    /// The photos that show while private ones are hidden.
    private var shown: [PhotoPath] {
        get throws {
            let filter = PhotoFilter(hiddenTags: [secret])
            return try library.bringUpToDateWithList().list.items.filter(filter.matches).map(\.photo)
        }
    }

    private func isAnswered(_ photo: PhotoPath) throws -> Bool? {
        try library.record(of: photo)?.values.isNotRestricted
    }

    // MARK: - What a run does

    /// The log of a run says where the photo is, and that the person said so of it.
    @Test(arguments: [nil, "京都"] as [String?]) func goAlongWithARunAndItsUndo(folder: String?) async throws {
        try makePrivate("a.png")
        try answer("b.png")
        #expect(try shown == ["b.png"])
        let run = try await run("b.png", "c", in: folder)
        #expect(try shown == [PhotoPath(folder: folder ?? "", filename: "c.png")])
        try library.undo(run)
        #expect(try shown == ["b.png"])
    }

    /// Only the filename that they had last says that a file is theirs.
    @Test func areHiddenWhereANewCopyGetsTheNameThatTheyHadBeforeARun() async throws {
        try makePrivate("a.png")
        try answer("b.png")
        try await run("b.png", "c")
        try finder(.delete("c.png"), .copy("a.png", "旅行/b.png"))
        #expect(try shown.isEmpty)
        #expect(try isAnswered("旅行/b.png") == false)
    }

    // MARK: - What Finder does

    /// Finder leaves no log of it, so this could be a new copy of the private photo.
    @Test func areHiddenOnceFinderRenamesThem() throws {
        try makePrivate("a.png")
        try answer("b.png")
        try finder(.move("b.png", "c.png"))
        #expect(try shown.isEmpty)
        try library.change(["c.png"]) { $1.isNotRestricted = true }
        #expect(try shown == ["c.png"])
    }

    /// Where a person has said it of all that it could be, it is so of any of them.
    @Test func stayAnsweredAmongOthersOfWhichItWasSaid() throws {
        for photo in ["a.png", "b.png"] as [PhotoPath] { try answer(photo) }
        try finder(.move("b.png", "c.png"))
        try library.bringUpToDate()
        #expect(try isAnswered("c.png") == true)
    }

    /// The private photo had this filename too, as its record or a log says.
    @Test(arguments: [nil, "旅行/_photocase.json", "_photocase/logs"] as [String?])
    func leaveAFileToThePrivatePhotoOfTheSameFilename(gone: String?) throws {
        try makePrivate("旅行/b.png")
        try answer("b.png")
        try finder(.move("旅行/b.png", "京都/b.png"), .delete("b.png"))
        if let gone { try finder(.delete(gone)) }
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "京都/b.png")?.values == RecordValues(tags: [secret]))
    }

    /// The private photo is back where a run took it from, and another program has changed it since. So the file is not like
    /// what it is now, but like what it was.
    @Test func areHiddenWhereThePrivatePhotoHasTheirFilenameAgain() async throws {
        try makePrivate("甲/b.png")
        try answer("b.png")
        try KeptRecordsTests.put("甲/b.png", size: 1300, in: root)
        try library.bringUpToDate()
        try await run("甲/b.png", "a", in: "乙")
        try finder(.move("乙/a.png", "甲/b.png"), .move("b.png", "丙/b.png"))
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "甲/b.png")?.values == RecordValues(tags: [secret]))
    }

    /// The logs name one place for both, and only they tell of them.
    @Test func giveWayToThePrivatePhotoWhereTheLogsNameAPlaceForBoth() async throws {
        try makePrivate("b.png")
        try await run("b.png", "a", in: "旅行")
        try answer("b.png")
        try finder(
            .delete("b.png"), .move("旅行/a.png", "b.png"), .delete("旅行/_photocase.json"), .delete("_photocase.json"))
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "b.png")?.values == RecordValues(tags: [secret]))
    }

    /// What a person said of a photo once, and no longer, does not count.
    @Test func leaveAFileToAPhotoOfWhichAPersonTookItBack() throws {
        for photo in ["b.png", "c.png"] as [PhotoPath] { try answer(photo) }
        try library.change(["b.png"]) { [secret] in $1 = RecordValues(tags: [secret]) }
        try library.change(["c.png"]) { $1.rating = 3 }
        try finder(.delete("c.png"), .move("b.png", "d.png"))
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "d.png")?.values == RecordValues(tags: [secret]))
    }

    // MARK: - What another program wrote

    /// Its record states neither a size nor a time, so only the file says that the two photos look like each other.
    @Test func areHiddenWhereTheyCouldBeACopyOfAPhotoOfAnotherProgram() async throws {
        try put("旅行/c.png")
        try library.change(["旅行/c.png"]) { $1.rating = 3 }
        try await run("旅行/c.png", "b", in: "")
        try library.change(["b.png"]) { $1.isNotRestricted = true }
        try put("秘密/a.png")
        try write(#"{"filename": "a.png", "tags": ["分級|限制級"]}"#, to: "秘密/_photocase.json")
        #expect(try shown == ["b.png"])
        try finder(.delete("b.png"), .copy("秘密/a.png", "旅行/c.png"))
        #expect(try shown.isEmpty)
        #expect(try isAnswered("旅行/c.png") == false)
    }

    /// The record states no identifier. So the one of the answered photo, which is gone, could be another name of the photo.
    @Test func areNoOtherNameOfAPhotoOfAnotherProgram() throws {
        try answer("b.png")
        try finder(.move("b.png", "a.png"))
        let time = Date(timeIntervalSince1970: 1_770_001_200).timestamp
        try write(
            #"{"filename": "a.png", "size": 1200, "modified": "\#(time)", "tags": ["分級|限制級"]}"#, to: "_photocase.json")
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "a.png")?.values == RecordValues(tags: [secret]))
    }

    private func write(_ record: String, to tagFile: String) throws {
        try Data(#"{"records": [\#(record)]}"#.utf8).write(to: root.appendingPathComponent(tagFile))
    }
}
