import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct TagListRecoveryTests {
    private struct OfflineDrive: CloudDrive {
        func isDownloaded(_ file: URL) -> Bool { false }
        func otherVersions(of file: URL) throws -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    /// Brings a new version of the settings while an update looks at the tag files.
    private struct LateSettings: CloudDrive {
        let file: URL
        let contents: Data
        func isDownloaded(_ file: URL) -> Bool { true }
        func otherVersions(of file: URL) throws -> [FileVersion] {
            if file.lastPathComponent == "_photocase.json" { try contents.write(to: self.file) }
            return []
        }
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

    @Test func settingsThatArriveDuringAnUpdateAreTheLibrarysAfterIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try setup()
        let settings = folder.appendingPathComponent("_photocase/settings.json")
        let late = try String(contentsOf: settings, encoding: .utf8)
            .replacing(#""人物|乙""#, with: #""人物|乙", "人物|甲""#, maxReplacements: 1)
        let drive = LateSettings(file: settings, contents: Data(late.utf8))
        var library = try Library.open(folder, as: nil, cloudDrive: drive)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|乙", "人物|甲"])
        #expect(try String(contentsOf: settings, encoding: .utf8) == late)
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
        let error = try #require(throws: LibraryError.self) {
            try reopened.readMetadata("missing", at: folder.appendingPathComponent("missing"))
        }
        guard case .notDownloaded("missing", let system?) = error else {
            Issue.record("\(error)")
            return
        }
        #expect(system.domain == NSCocoaErrorDomain && system.code == NSFileReadNoSuchFileError)
    }

    @Test(arguments: ["settings.json", "tag-list.json"])
    func aSaveThatWasCutOffAfterItsLineInTheLogIsFinishedOnce(file: String) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        let list = try renamed(library)
        let count = try library.loggedChanges().count
        let path = folder.appendingPathComponent("_photocase/\(file)").path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path) }
        #expect(throws: (any Error).self) { try library.save(list, at: time) }
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path)
        #expect(try library.loggedChanges().count == count + 1)
        #expect(try library.record(of: second)?.values.tags == ["人物|乙"])

        // Another library value finishes it, and nothing is left to do for the first.
        var other = try Library.open(folder, as: library.device)
        try other.save(list, at: time.addingTimeInterval(60))
        try library.save(list, at: time.addingTimeInterval(120))

        #expect(try library.loggedChanges().count == count + 1)
        #expect(library.tagList.tags == ["人物|丙", "人物|甲"])
        // 人物|丙 took the place of 人物|甲, which is restricted now.
        #expect(try Library.open(folder).rules.restrictedTags == ["人物|乙", "人物|甲", "人物|丙"])
        #expect(try library.record(of: first)?.values.tags == ["人物|丙"])
        #expect(try library.record(of: second)?.values.tags == ["人物|甲"])
    }

    /// The library that applies the template does not know that a tag became private meanwhile. It does not know it better
    /// for having written the settings, and nobody decided to show the tag.
    @Test(arguments: [false, true])
    func aTemplateThatIsAppliedOnceMoreTakesOffNoTagThatItsLibraryDidNotKnow(isCutOff: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        var other = try Library.open(folder, as: library.device)
        var rules = other.rules
        rules.restrictedTags = ["人物|乙", "人物|甲"]
        try other.save(rules, at: time)
        var tagList = TagList()
        try tagList.addTag("新", in: nil)
        rules.restrictedTags = ["新"]
        let template = Template(name: "旅行", tagList: tagList, rules: rules)

        if isCutOff {
            let path = folder.appendingPathComponent(Library.tagListFile).path
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: path)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path) }
            #expect(throws: (any Error).self) { try library.apply(template, replacingRules: true) }
            #expect(library.rules.restrictedTags == ["新"])
            #expect(try Library.open(folder).rules.restrictedTags == ["人物|甲", "新"])
        }
        try library.apply(template, replacingRules: true)

        #expect(library.rules.restrictedTags == ["人物|甲", "新"])
        #expect(try Library.open(folder).rules.restrictedTags == ["人物|甲", "新"])
        #expect(library.tagList.tags.contains("新"))
    }

    /// Another device took the new name off after the save was cut off. The tag has a private name here still, and the save is
    /// made only now.
    @Test func aSaveThatIsMadeAgainRestrictsANameThatWasTakenOffMeanwhile() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try setup()
        var list = library.tagList
        try list.rename("人物|乙", to: "丁")
        let path = folder.appendingPathComponent(Library.tagListFile).path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path) }
        #expect(throws: (any Error).self) { try library.save(list, at: time) }
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path)
        let phone = try Device.ofInstall(keptIn: root.appendingPathComponent("phone"), name: "iPhone")
        var other = try Library.open(folder, as: phone)
        #expect(other.rules.restrictedTags == ["人物|乙", "人物|丁"])
        var rules = other.rules
        rules.restrictedTags = ["人物|乙"]
        try other.save(rules, at: time.addingTimeInterval(60))

        try library.save(list, at: time.addingTimeInterval(120))
        try library.bringUpToDate()

        #expect(try library.record(of: second)?.values.tags == ["人物|丁"])
        #expect(library.rules.restrictedTags == ["人物|乙", "人物|丁"])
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
