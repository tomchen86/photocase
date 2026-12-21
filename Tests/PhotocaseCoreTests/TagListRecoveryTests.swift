import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct TagListRecoveryTests {
    private struct OfflineDrive: CloudDrive {
        func isDownloaded(_ file: URL) -> Bool { false }
        func otherVersions(of file: URL) throws -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var folder: URL { root.appendingPathComponent("library") }
    let first: PhotoPath = "a/IMG_1.jpg"
    let second: PhotoPath = "b/IMG_2.jpg"
    let time = Date(timeIntervalSince1970: 1_800_000_000)

    private func setup() throws -> Library {
        let device = try Device.ofInstall(keptIn: root.appendingPathComponent("install"), name: "Mac")
        for (photo, size) in [(first, 100), (second, 200)] {
            let url = folder.appendingPathComponent(photo.path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: size).write(to: url)
        }
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        try list.addCategory("人物", in: nil)
        try list.addTag("甲", in: "人物")
        try list.addTag("乙", in: "人物")
        try library.save(list)
        var rules = library.rules
        rules.restrictedTags = ["人物|乙"]
        try library.save(rules, at: time)
        try library.change([first, second], at: time) { photo, values in
            values.tags = photo == first ? ["人物|甲"] : ["人物|乙"]
        }
        return library
    }

    private func renamed(_ library: Library) throws -> TagList {
        var list = library.tagList
        try list.rename("人物|甲", to: "丙")
        try list.rename("人物|乙", to: "甲")
        return list
    }

    private func withPermissions(_ permissions: Int, on file: String, _ body: () throws -> Void) throws {
        let path = folder.appendingPathComponent(file).path
        let manager = FileManager.default
        let original = try manager.attributesOfItem(atPath: path)
        try manager.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
        defer { try? manager.setAttributes([.posixPermissions: original[.posixPermissions]!], ofItemAtPath: path) }
        try body()
    }

    @Test(arguments: [true, false])
    func unreadableFolderFollowsAfterReopening(onSave: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        let nested: PhotoPath = "b/nested/IMG_3.jpg"
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("b/nested"), withIntermediateDirectories: true)
        try Data([3]).write(to: folder.appendingPathComponent(nested.path))
        try library.change([nested], at: time) { _, values in values.tags = ["人物|乙"] }
        let list = try renamed(library)
        try withPermissions(0, on: "b") {
            let report = try library.save(list, at: time)
            #expect(report.unreadable == ["b/_photocase.json"])
        }
        var reopened = try Library.open(folder, as: library.device)
        #expect(try reopened.record(of: second)?.values.tags == ["人物|乙"])
        if onSave { try reopened.save(reopened.tagList) } else { try reopened.bringUpToDate() }
        #expect(reopened.rules.restrictedTags == ["人物|甲"])
        #expect(try reopened.record(of: second)?.values.tags == reopened.rules.restrictedTags)
        #expect(try reopened.record(of: nested)?.values.tags == reopened.rules.restrictedTags)
        try reopened.bringUpToDate()
        #expect(try reopened.record(of: second)?.values.tags == ["人物|甲"])
        #expect(try reopened.record(of: first)?.values.tags == ["人物|丙"])
    }

    @Test func aRetriedSaveFollowsTheRenamesOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        let list = try renamed(library)
        let count = try library.loggedChanges().count
        try withPermissions(0o555, on: "b") {
            #expect(throws: (any Error).self) { try library.save(list, at: time) }
        }
        #expect(try library.loggedChanges().count == count + 1)
        #expect(try library.record(of: first)?.values.tags == ["人物|丙"])
        #expect(try library.record(of: second)?.values.tags == ["人物|乙"])
        try library.save(list, at: time.addingTimeInterval(60))
        #expect(try library.record(of: first)?.values.tags == ["人物|丙"])
        #expect(try library.record(of: second)?.values.tags == ["人物|甲"])
        #expect(try library.loggedChanges().count == count + 1)
    }

    @Test func retryRetainsUnreadableFoldersIfTagListWriteFailed() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        let list = try renamed(library)
        let count = try library.loggedChanges().count
        try withPermissions(0, on: "b") {
            try withPermissions(0o555, on: "_photocase") {
                #expect(throws: (any Error).self) { try library.save(list, at: time) }
            }
        }
        #expect(try library.loggedChanges().count == count + 1)
        try library.save(list)
        #expect(try library.record(of: second)?.values.tags == ["人物|甲"])
        #expect(library.rules.restrictedTags == ["人物|甲"])
        #expect(try library.loggedChanges().count == count + 1)
    }

    @Test func metadataIgnoresPhotoDownloadStatus() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try setup()
        try library.saveAsTemplate(named: "Test")
        var reopened = try Library.open(folder, as: library.device, cloudDrive: OfflineDrive())
        #expect(try reopened.template(named: "Test").rules == library.rules)
        try reopened.bringUpToDate()
        try reopened.change([first], at: time) { _, values in values.rating = 4 }
        #expect(try reopened.record(of: first)?.values.rating == 4)
        #expect(try reopened.loggedChanges().count == 3)
        #expect(throws: LibraryError.notDownloaded(file: "missing")) {
            try reopened.readMetadata("missing", at: folder.appendingPathComponent("missing"))
        }
    }

    @Test func unrelatedLogRepairWaitsForSync() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        let path = folder.appendingPathComponent("a/_photocase.json")
        let original = try Data(contentsOf: path)
        try library.change([first]) { _, values in values.rating = 4 }
        try original.write(to: path)
        var list = library.tagList
        try list.rename("人物|乙", to: "新")
        try library.save(list)
        #expect(try Data(contentsOf: path) == original)
        try library.bringUpToDate()
        #expect(try library.record(of: first)?.values.rating == 4)
    }

    @Test func preservesConcurrentMetadata() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try setup()
        let url = folder.appendingPathComponent("a/_photocase.json")
        try library.change([first]) { _, values in
            var object = try JSONObject(data: Data(contentsOf: url))
            object["external"] = .string("keep")
            try Data(JSONValue.object(object).text.utf8).write(to: url, options: .atomic)
            values.rating = 5
        }
        #expect(try JSONObject(data: Data(contentsOf: url))["external"] == .string("keep"))
        #expect(try library.record(of: first)?.values.rating == 5)
    }
}
