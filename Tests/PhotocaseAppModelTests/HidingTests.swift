import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

extension Restrictions {
    /// All that it hides.
    fileprivate var hidden: Set<PhotoPath> { files.union(candidates.filter(\.value).keys) }
}

/// What the app finds in a library's files about a record that waits for its photo, once a refresh has ended.
@Suite final class HidingTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-hiding-\(UUID().uuidString)", isDirectory: true)
    private var photos: URL { folder.appendingPathComponent("photos", isDirectory: true) }
    private var settings: URL { photos.appendingPathComponent("_photocase/settings.json") }
    /// The tag file from before the photo of `refreshed` got its tag.
    private var before = Data()

    init() throws { try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func open(on device: String) throws -> Library {
        try Library.open(photos, as: Device.ofInstall(keptIn: folder.appendingPathComponent(device), name: device))
    }

    /// A library that the Mac has just refreshed. Another program renamed its photo, which has `tag`, to `c.png`, and put
    /// `d.png` beside it, which looks the same. So nobody knows which of the two the record belongs to.
    private func refreshed(with tag: TagPath) async throws -> (library: Library, notMoved: [RecordWithoutFile]) {
        func file(_ name: String) -> URL { photos.appendingPathComponent(name) }
        try Data("a photo".utf8).write(to: file("b.png"))
        var library = try open(on: "Mac")
        var tagList = library.tagList
        for (category, name) in [("分級", "限制級"), ("地點", "京都")] {
            try tagList.addCategory(category, in: nil)
            try tagList.addTag(name, in: TagPath(names: [category]))
        }
        try library.save(tagList)
        var rules = library.rules
        rules.restrictedTags = ["分級|限制級"]
        try library.save(rules)
        try library.change(["b.png"], at: Date(timeIntervalSinceNow: -60)) { $1.rating = 3 }
        before = try Data(contentsOf: file("_photocase.json"))
        try library.change(["b.png"]) { $1.tags = [tag] }
        let time = try #require(FileManager.default.attributesOfItem(atPath: file("b.png").path)[.modificationDate])
        try FileManager.default.copyItem(at: file("b.png"), to: file("d.png"))
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: file("d.png").path)
        try FileManager.default.moveItem(at: file("b.png"), to: file("c.png"))
        let notMoved = try await library.refresh().upToDate.notMoved
        #expect(notMoved.map(\.record) == ["b.png"] && notMoved.first?.couldTake == ["c.png", "d.png"])
        return (library, notMoved)
    }

    /// What the app knows of a library that it has just opened.
    private func known(in library: Library) throws -> KnownPhotos {
        let list = SortedPhotos(try #require(try library.photoList()), locale: Locale(identifier: "zh_Hant_TW"))
        return KnownPhotos(last: list, restrictedTags: library.rules.restrictedTags)
    }

    @Test func hidesWhatARestrictedRecordCouldBelongTo() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        #expect(Restrictions(in: library, notMoved: notMoved).hidden == ["c.png", "d.png"])
    }

    @Test func hidesWhatARecordCouldBelongToThatIsNotKnown() async throws {
        let (library, _) = try await refreshed(with: "地點|京都")
        let notKnown = RecordWithoutFile(record: "b.png", couldTake: ["c.png", "d.png"])
        #expect(Restrictions(in: library, notMoved: [notKnown]).hidden == ["c.png", "d.png"])
    }

    @Test func showsWhatAnotherRecordCouldBelongTo() async throws {
        var (library, notMoved) = try await refreshed(with: "地點|京都")
        #expect(Restrictions(in: library, notMoved: notMoved).hidden.isEmpty)
        let known = try known(in: library)
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden.isEmpty)
    }

    /// What the app hides already stays so until a refresh has succeeded. Nothing in the library says that this tag is
    /// restricted: a save was to do that, and failed.
    @Test func hidesWhatCouldHaveATagThatIsRestrictedAlready() async throws {
        var (library, _) = try await refreshed(with: "地點|京都")
        var known = try known(in: library)
        known.saved(restricting: ["地點|京都"])
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden == ["c.png", "d.png"])

        // One of the two gets a record of its own, so the other one takes that which waited.
        try library.change(["d.png"]) { $1.tags = ["地點|京都"] }
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden == ["c.png", "d.png"])
        #expect(try library.record(of: "c.png")?.values.tags == ["地點|京都"])
    }

    /// Each time, a drive brings the tag file from before the photo got its tag. The core writes the record twice, and then
    /// leaves the file as it is (RECORDS-43.2). The log still tells what the record has.
    @Test func hidesItWhereTheRefreshLeavesAnOlderTagFile() async throws {
        var (library, _) = try await refreshed(with: "分級|限制級")
        let known = try known(in: library)
        for _ in 1...3 {
            try before.write(to: photos.appendingPathComponent("_photocase.json"))
            let notMoved = try await library.refresh().upToDate.notMoved
            #expect(Restrictions(in: library, notMoved: notMoved).hidden == ["c.png", "d.png"])
        }
        #expect(try library.record(of: "b.png")?.values.tags == [])
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden == ["c.png", "d.png"])
    }

    /// A run moves a photo away and makes it private, and another one gives its name to a public photo. The last list still
    /// has the private photo there, with its thumbnail. An undo does the same the other way round.
    @Test func hidesAPhotoWhoseNameARunGaveToAnother() async throws {
        // Two of one size would look like each other (PHOTOLIST-39.2).
        for (size, name) in [(10, "a.png"), (11, "b.png"), (12, "新/b.png")] {
            let file = photos.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 0, count: size).write(to: file)
        }
        var library = try open(on: "Mac")
        var tagList = library.tagList
        try tagList.addCategory("分級", in: nil)
        try tagList.addTag("限制級", in: "分級")
        try library.save(tagList)
        var rules = library.rules
        rules.restrictedTags = ["分級|限制級"]
        try library.save(rules)
        try await library.refresh()
        var known = try known(in: library)
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden.isEmpty)

        func run(_ item: [String: Any]) async throws -> String {
            let plan = try JSONSerialization.data(withJSONObject: ["items": [item]])
            return try #require(try await library.organize(by: plan, restricted: .everything).run).id
        }
        let hiding = try await run(["path": "b.png", "folder": "夜", "tags": ["分級|限制級"]])
        let naming = try await run(["path": "新/b.png", "folder": ""])
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden == ["b.png", "新/b.png"])

        try await library.refresh()
        known = try self.known(in: library)
        _ = try library.undo(naming)
        _ = try library.undo(hiding)
        #expect(try Restrictions(bringingUpToDate: &library, comparedWith: known).hidden == ["b.png", "夜/b.png"])
    }

    /// What shows is as the refresh left it, whatever the drive brings by then.
    @Test func hidesItWhereAnotherDeviceRenamesTheTagRightAfterTheRefresh() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        var phone = try open(on: "iPhone")
        var tagList = phone.tagList
        try tagList.rename("分級|限制級", to: "R18")
        try phone.save(tagList)
        #expect(try library.record(of: "b.png")?.values.tags == ["分級|R18"])

        #expect(Restrictions(in: library, notMoved: notMoved).hidden == ["c.png", "d.png"])
    }

    /// The other device renamed the tag and brought its own files up to date, so its settings have the new name alone. The
    /// drive brings them before the tag file.
    @Test func hidesItWhereTheSettingsOfAnotherDeviceComeFirst() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        let text = try String(contentsOf: settings, encoding: .utf8)
        try Data(text.replacingOccurrences(of: "限制級", with: "R18").utf8).write(to: settings)
        #expect(try open(on: "iPhone").rules.restrictedTags == ["分級|R18"])
        #expect(try library.record(of: "b.png")?.values.tags == ["分級|限制級"])

        #expect(Restrictions(in: library, notMoved: notMoved).hidden == ["c.png", "d.png"])
    }
}
