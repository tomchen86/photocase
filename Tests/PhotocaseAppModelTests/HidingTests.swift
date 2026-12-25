import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What the app finds in a library's files about a record that waits for its photo, once a refresh has ended.
@Suite final class HidingTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-hiding-\(UUID().uuidString)", isDirectory: true)
    private var photos: URL { folder.appendingPathComponent("photos", isDirectory: true) }
    private var settings: URL { photos.appendingPathComponent("_photocase/settings.json") }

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
        try library.change(["b.png"]) { $1.tags = [tag] }
        let time = try #require(FileManager.default.attributesOfItem(atPath: file("b.png").path)[.modificationDate])
        try FileManager.default.copyItem(at: file("b.png"), to: file("d.png"))
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: file("d.png").path)
        try FileManager.default.moveItem(at: file("b.png"), to: file("c.png"))
        let notMoved = try await library.refresh().upToDate.notMoved
        #expect(notMoved == [RecordWithoutFile(record: "b.png", couldTake: ["c.png", "d.png"])])
        return (library, notMoved)
    }

    @Test func hidesWhatARestrictedRecordCouldBelongTo() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        #expect(Restrictions(in: library, notMoved: notMoved).files == ["c.png", "d.png"])
    }

    @Test func showsWhatAnotherRecordCouldBelongTo() async throws {
        let (library, notMoved) = try await refreshed(with: "地點|京都")
        #expect(Restrictions(in: library, notMoved: notMoved).files.isEmpty)
    }

    /// The app reads the record again after the refresh, which read the rules.
    @Test func hidesItWhereAnotherDeviceRenamesTheTagRightAfterTheRefresh() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        var phone = try open(on: "iPhone")
        var tagList = phone.tagList
        try tagList.rename("分級|限制級", to: "R18")
        try phone.save(tagList)
        #expect(try library.record(of: "b.png")?.values.tags == ["分級|R18"])

        #expect(Restrictions(in: library, notMoved: notMoved).files == ["c.png", "d.png"])
    }

    /// The other device renamed the tag and brought its own files up to date, so its settings have the new name alone. The
    /// drive brings them before the tag file.
    @Test func hidesItWhereTheSettingsOfAnotherDeviceComeFirst() async throws {
        let (library, notMoved) = try await refreshed(with: "分級|限制級")
        let text = try String(contentsOf: settings, encoding: .utf8)
        try Data(text.replacingOccurrences(of: "限制級", with: "R18").utf8).write(to: settings)
        #expect(try open(on: "iPhone").rules.restrictedTags == ["分級|R18"])
        #expect(try library.record(of: "b.png")?.values.tags == ["分級|限制級"])

        #expect(Restrictions(in: library, notMoved: notMoved).files == ["c.png", "d.png"])
    }

    @Test func hidesItWhereTheSettingsCannotBeReadByThen() async throws {
        let (library, notMoved) = try await refreshed(with: "地點|京都")
        try Data("{".utf8).write(to: settings)

        #expect(Restrictions(in: library, notMoved: notMoved).files == ["c.png", "d.png"])
    }
}
