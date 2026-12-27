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

    /// On another device, the record of a new copy can be there before the copy. That device knows the answer, and the one
    /// with the copy had taken it from the record, or had not heard of it.
    @Test(arguments: [false, true]) func giveTheirAnswerToNoRecordOfACopy(isHeard: Bool) throws {
        let tagFiles = ["", "旅行/"].map { root.appendingPathComponent($0 + TagFile.name) }
        try makePrivate("a.png")
        try put("b.png")
        try library.change(["b.png"]) { $1.title = "清水寺" }
        if isHeard { try answer("b.png") }
        let old = try Data(contentsOf: tagFiles[0])
        try finder(.delete("b.png"), .copy("a.png", "旅行/c.png"))
        #expect(try shown.isEmpty)
        let copied = try Data(contentsOf: tagFiles[1])

        // The other device.
        try finder(.delete("旅行/c.png"), .delete("旅行/" + TagFile.name))
        try old.write(to: tagFiles[0])
        if !isHeard {
            try answer("b.png")
            try finder(.delete("b.png"))
        }
        try copied.write(to: tagFiles[1])
        try library.bringUpToDate()
        try finder(.copy("a.png", "旅行/c.png"))
        #expect(try shown.isEmpty)
        #expect(try library.record(of: "旅行/c.png")?.values == RecordValues(title: "清水寺"))
    }

    /// The Mac has not heard of the answer, changes the photo later, and undoes that. So the answer counts again (RECORDS-52.1),
    /// but not for a new copy whose record comes before it.
    @Test func giveAnAnswerThatAnUndoBringsBackToNoRecordOfACopy() throws {
        let (restricted, answered, copy): (PhotoPath, PhotoPath, PhotoPath) = ("旅行/a.png", "旅行/b.png", "京都/c.png")
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: [restricted, copy])
        func file(_ photo: PhotoPath, of device: DeviceFolder) -> URL {
            device.folder.appendingPathComponent(photo.path)
        }
        func putCopy(_ photo: PhotoPath, in device: DeviceFolder) throws {
            try FileManager.default.copyItem(at: file(restricted, of: device), to: file(photo, of: device))
        }
        try FileManager.default.removeItem(at: file(copy, of: mac))
        try mac.save(at: 0) { [secret] in try $0.add(secret) }
        try mac.restrict([secret], at: 1)
        try putCopy(answered, in: mac)
        try mac.library.change([restricted], at: at(2)) { [secret] in $1.tags = [secret] }
        try mac.library.change([answered], at: at(3)) { $1.title = "清水寺" }
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change([answered], at: at(5)) { $1.isNotRestricted = true }
        let line = try mac.library.change([answered], at: at(10)) { $1.rating = 4 }
        try mac.library.undo(try #require(line).id, at: at(11))
        for device in [mac, phone] { try FileManager.default.removeItem(at: file(answered, of: device)) }
        try putCopy(copy, in: mac)
        try mac.library.bringUpToDate()

        for file in [DeviceFolder.mac.log, "京都/" + TagFile.name] {
            try phone.replace(file, with: mac.contents(file))
        }
        try phone.library.bringUpToDate()
        let old = try #require(try phone.library.record(of: answered))
        #expect(old.values == RecordValues(title: "清水寺", isNotRestricted: true) && old.changed == at(11))
        #expect(try phone.library.record(of: copy)?.values == RecordValues(title: "清水寺"))

        try putCopy(copy, in: phone)
        let items = try phone.library.bringUpToDateWithList().list.items
        #expect(Set(items.map(\.photo)) == [restricted, copy])
        #expect(items.filter(PhotoFilter(hiddenTags: [secret]).matches).isEmpty)
    }

    /// The Mac, where `a.png` is private and `b.png` is a copy of it, and the iPhone, where a person says at 5 of `b.png` that
    /// it is not. The Mac has not heard of that.
    private func devices(titled title: String? = nil) throws -> (mac: DeviceFolder, phone: DeviceFolder) {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["a.png"])
        try mac.save(at: 0) { [secret] in try $0.add(secret) }
        try mac.restrict([secret], at: 1)
        try mac.library.change(["a.png"], at: at(2)) { [secret] in $1.tags = [secret] }
        try mac.copyFile("a.png", to: "b.png")
        if let title { try mac.library.change(["b.png"], at: at(3)) { $1.title = title } }
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["b.png"], at: at(5)) { $1.isNotRestricted = true }
        return (mac, phone)
    }

    /// The Mac gives the photo its first record and undoes that. So the answer is all that it has, until Finder renames it. Then
    /// its record is empty, also where only the logs are left.
    @Test(arguments: [false, true]) func leaveAnEmptyRecordAfterAnUndo(hasTagFile: Bool) throws {
        let (mac, phone) = try devices()
        var library = try mac.open()
        let line = try library.change(["b.png"], at: at(10)) { $1.rating = 5 }
        try library.undo(try #require(line).id, at: at(11))
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try library.bringUpToDate()
        #expect(try library.record(of: "b.png")?.values == RecordValues(isNotRestricted: true))

        try mac.copyFile("b.png", to: "c.png")
        for file in hasTagFile ? ["b.png"] : ["b.png", TagFile.name] {
            try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(file))
        }
        try library.bringUpToDate()
        #expect(try library.record(of: "c.png")?.values == RecordValues())
        #expect(try !String(decoding: mac.contents(TagFile.name), as: UTF8.self).contains(StoredRecord.noRecord))
    }

    /// The Mac deletes the photo and makes a new copy of the private one, which gets its record. A run is to move that one, and
    /// leaves it, just as the answer comes. The line that takes the run back does not say it of the new copy.
    @Test func areNotGivenByALineThatTakesARunBack() async throws {
        let (mac, phone) = try devices(titled: "清水寺")
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent("b.png"))
        try mac.copyFile("a.png", to: "c.png")
        let copy = mac.folder.appendingPathComponent("c.png").path
        var library = try mac.open()
        try library.bringUpToDate()
        let plan = Data(#"{"items": [{"path": "c.png", "folder": "旅行", "rating": 5}]}"#.utf8)
        let report = try await library.organize(by: plan, at: at(20), restricted: .everything) { step in
            guard case .move("c.png", _) = step else { return }
            #expect(throws: Never.self) {
                try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
                try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: copy)
            }
        }
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: copy)

        #expect(report.left.map(\.photo) == ["c.png"])
        let line = try #require(try library.loggedChanges().first { $0.undoes == report.run?.id })
        #expect(line.records.map(\.after) == [RecordValues(title: "清水寺")])
        let items = try library.bringUpToDateWithList().list.items
        #expect(items.filter(PhotoFilter(hiddenTags: [secret]).matches).isEmpty)
    }

    /// The record that another device made of a photo in another folder is there before the photo. Under the filename of the
    /// answered photo it says so, too, unless a private one had that filename last.
    @Test(arguments: ["旅行/a.png", "旅行/b.png"]) func giveTheirAnswerToARecordUnderTheirFilename(restricted: String)
        throws
    {
        let tagFiles = ["", "京都/"].map { root.appendingPathComponent($0 + TagFile.name) }
        try makePrivate(PhotoPath(restricted))
        try put("b.png")
        try library.change(["b.png"]) { $1.title = "清水寺" }
        let old = try Data(contentsOf: tagFiles[0])
        try finder(.move("b.png", "京都/b.png"))
        try library.bringUpToDate()
        let moved = try Data(contentsOf: tagFiles[1])

        // The device on which the person says it.
        try finder(.delete("京都/b.png"), .delete("京都/" + TagFile.name))
        try old.write(to: tagFiles[0])
        try answer("b.png")
        try finder(.delete("b.png"))
        try moved.write(to: tagFiles[1])
        try library.bringUpToDate()
        try put("京都/b.png")
        #expect(try shown == (restricted == "旅行/a.png" ? ["京都/b.png"] : []))
    }

    /// Only a log has the last changes of a photo, and neither its tag file nor the photo has come yet. Its record gets them
    /// all the same: a tag list that is saved then goes by the record.
    @Test func haveWhatALogSaysWhileTheyAreMissing() throws {
        let tagFile = root.appendingPathComponent(TagFile.name)
        var list = library.tagList
        try list.addCategory("地點", in: nil)
        try list.addTag("京都", in: "地點")
        try library.save(list)
        try makePrivate("旅行/b.png")
        try put("b.png")
        try library.change(["b.png"]) { $1.tags = ["地點|京都"] }
        let old = try Data(contentsOf: tagFile)
        try answer("b.png")
        try library.change(["b.png"]) { $1.title = "清水寺" }
        try finder(.delete("b.png"))
        try old.write(to: tagFile)

        list = library.tagList
        try list.rename("地點|京都", to: "嵐山")
        try library.save(list)
        try put("b.png")
        try library.bringUpToDate()
        #expect(
            try library.record(of: "b.png")?.values
                == RecordValues(tags: ["地點|嵐山"], title: "清水寺", isNotRestricted: true))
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
