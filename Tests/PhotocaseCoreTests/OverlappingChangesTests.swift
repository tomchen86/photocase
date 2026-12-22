import Foundation
import Testing

@testable import PhotocaseCore

/// Another library, or another program, changes the library's files while an operation runs, or between a save that was
/// cut off and the next attempt.
@Suite struct OverlappingChangesTests {
    /// Does something while an update asks for the other versions of a file.
    private struct Meanwhile: CloudDrive {
        let file: String
        let act: @Sendable () throws -> Void
        func isDownloaded(_ file: URL) -> Bool { true }
        func otherVersions(of file: URL) throws -> [FileVersion] {
            if file.lastPathComponent == self.file { try act() }
            return []
        }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var folder: URL { root.appendingPathComponent("library") }
    let photo: PhotoPath = "a/IMG_1.jpg"
    let time = Date(timeIntervalSince1970: 1_800_000_000)
    private static let phone = "11111111-1111-4111-8111-111111111111"

    private func after(_ minutes: Double) -> Date { time.addingTimeInterval(minutes * 60) }

    /// A library with the tag 人物|甲, which its one photo has.
    private func makeLibrary() throws -> Library {
        let file = folder.appendingPathComponent(photo.path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 100).write(to: file)
        var library = try Library.open(
            folder, as: Device.ofInstall(keptIn: root.appendingPathComponent("install"), name: "Mac"))
        var list = library.tagList
        try list.addCategory("人物", in: nil)
        try list.addTag("甲", in: "人物")
        try library.save(list)
        try library.change([photo], at: time) { _, values in values.tags = ["人物|甲"] }
        return library
    }

    private func restrict(_ tags: [TagPath], in library: inout Library, after minutes: Double) throws {
        var rules = library.rules
        rules.restrictedTags = tags
        try library.save(rules, at: after(minutes))
    }

    private var restrictedTagsInTheFile: [TagPath] { get throws { try Library.open(folder).rules.restrictedTags } }

    /// Saves a tag list when its file cannot be replaced: the save ends after its line in the log and the settings.
    private func cutOff(_ list: TagList, in library: inout Library) throws {
        let file = folder.appendingPathComponent("_photocase/tag-list.json").path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }
        #expect(throws: (any Error).self) { try library.save(list, at: after(2)) }
    }

    // MARK: - During an update

    @Test(arguments: [true, false]) func aChangeOfTheRestrictedTagsDuringAnUpdateStays(isRestrictedAgain: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var first = try makeLibrary()
        try restrict(["人物|甲"], in: &first, after: 1)
        if isRestrictedAgain { try restrict([], in: &first, after: 2) }
        let expected: [TagPath] = isRestrictedAgain ? ["人物|甲"] : []
        let (folder, device, time) = (folder, first.device, after(3))
        let drive = Meanwhile(file: "_photocase.json") {
            var other = try Library.open(folder, as: device)
            var rules = other.rules
            rules.restrictedTags = expected
            try other.save(rules, at: time)
        }
        var library = try Library.open(folder, as: device, cloudDrive: drive)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == expected)
        #expect(try restrictedTagsInTheFile == expected)
    }

    /// The photo still has the old name then: the update has not read the line that gives it the new one.
    @Test func aNameThatALaterLineTakesOffStaysUntilTheRecordsFollowIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var first = try makeLibrary()
        try restrict(["人物|甲"], in: &first, after: 1)
        let log = folder.appendingPathComponent("_photocase/logs/\(Self.phone)/2027-01-15.jsonl")
        let lines = [
            #"{"id": "1", "time": "2027-01-15T08:02:00Z", "tagChanges": [{"from": "人物|甲", "to": "人物|乙"}], "#
                + #""records": [{"folder": "a", "filename": "IMG_1.jpg", "size": 100, "changed": "2027-01-15T08:02:00Z", "#
                + #""before": {"tags": ["人物|甲"]}, "after": {"tags": ["人物|乙"]}}], "#
                + #""restrictedTags": {"changed": "2027-01-15T08:02:00Z", "added": ["人物|乙"], "removed": []}}"#,
            #"{"id": "2", "time": "2027-01-15T08:03:00Z", "records": [], "#
                + #""restrictedTags": {"changed": "2027-01-15T08:03:00Z", "added": ["人物|乙"], "removed": ["人物|甲"]}}"#,
        ]
        let drive = Meanwhile(file: "_photocase.json") {
            try FileManager.default.createDirectory(
                at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: log)
        }
        var library = try Library.open(folder, as: first.device, cloudDrive: drive)

        try library.bringUpToDate()

        #expect(try library.record(of: photo)?.values.tags == ["人物|甲"])
        #expect(library.rules.restrictedTags == ["人物|甲", "人物|乙"])
        try library.bringUpToDate()
        #expect(try library.record(of: photo)?.values.tags == ["人物|乙"])
        #expect(try restrictedTagsInTheFile == ["人物|乙"])
    }

    @Test func aTagListThatAnotherLibrarySavesDuringAnUpdateIsTheLibrarysAfterIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try makeLibrary()
        let folder = folder
        let drive = Meanwhile(file: "_photocase.json") {
            var other = try Library.open(folder)
            var list = other.tagList
            try list.addTag("乙", in: "人物")
            try other.save(list)
        }
        var library = try Library.open(folder, as: nil, cloudDrive: drive)

        try library.bringUpToDate()

        #expect(library.tagList.tags == ["人物|甲", "人物|乙"])
    }

    /// Both have something to write for the same photo: the save the new name of its tag, and the update a rating.
    @Test func anUpdateThatStartsDuringASaveWaitsForItsRecords() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        let log = folder.appendingPathComponent("_photocase/logs/\(Self.phone)/2027-01-15.jsonl")
        try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        let line =
            #"{"id": "1", "time": "2027-01-15T08:02:00Z", "records": [{"folder": "a", "filename": "IMG_1.jpg", "#
            + #""size": 100, "changed": "2027-01-15T08:02:00Z", "before": {"tags": ["人物|甲"]}, "#
            + #""after": {"tags": ["人物|甲"], "rating": 3}}]}"#
        try Data((line + "\n").utf8).write(to: log)
        var list = library.tagList
        try list.rename("人物|甲", to: "乙")
        let isUpdated = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var other = try Library.open(folder)
        nonisolated(unsafe) var refusal: (any Error)?
        try library.holding(Library.tagListFile) {
            Thread.detachNewThread {
                do { try other.bringUpToDate() } catch { refusal = error }
                isUpdated.signal()
            }
            Thread.sleep(forTimeInterval: 0.3)
            try library.save(list, at: after(3))
        }
        isUpdated.wait()

        #expect(refusal == nil)
        #expect(try library.record(of: photo)?.values == RecordValues(tags: ["人物|乙"], rating: 3))
        #expect(other.tagList.tags == ["人物|乙"])
    }

    @Test func aTemplateThatIsDeletedDuringAnUpdateHoldsNothingUp() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try makeLibrary()
        try first.saveAsTemplate(named: "一")
        try first.saveAsTemplate(named: "二")
        let second = folder.appendingPathComponent("_photocase/templates/二.json")
        let drive = Meanwhile(file: "一.json") { try FileManager.default.removeItem(at: second) }
        var library = try Library.open(folder, as: nil, cloudDrive: drive)

        #expect(try library.bringUpToDate() == UpToDateReport())
        #expect(try library.templateNames() == ["一"])
    }

    // MARK: - Two saves

    @Test func savesAtTheSameTimeKeepEachOthersChanges() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let device = try makeLibrary().device
        let folder = folder
        // Something to read between the settings and the tag list, as after some months.
        let line = #"{"id": "x", "device": "Mac", "time": "2026-12-01T08:00:00.000Z", "records": []}"# + "\n"
        try Data(String(repeating: line, count: 200).utf8).write(
            to: folder.appendingPathComponent("_photocase/logs/\(try #require(device).id)/2026-12-01.jsonl"))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for name in ["一", "二"] {
                group.addTask {
                    for index in 0..<8 {
                        var library = try Library.open(folder, as: device)
                        var list = library.tagList
                        try list.addTag("\(name)\(index)", in: "人物")
                        if index > 0 { try list.rename(TagPath("人物|\(name)\(index - 1)"), to: "\(name)\(index - 1)改") }
                        try library.save(list)
                        var rules = library.rules
                        if name == "一" { rules.folderRule = "\(index)" } else { rules.filenameRule = "\(index)" }
                        rules.restrictedTags.append(TagPath("人物|\(name)\(index)"))
                        try library.save(rules)
                    }
                }
            }
            try await group.waitForAll()
        }

        let library = try Library.open(folder)
        let restricted = ["一", "二"].flatMap { name in (0..<8).map { "人物|\(name)\($0)" } }
        #expect(library.tagList.tags.count == 1 + 16)
        #expect(library.rules.folderRule == "7" && library.rules.filenameRule == "7")
        #expect(Set(library.rules.restrictedTags.map(\.text)).isSuperset(of: restricted))
    }

    /// Whoever moves the folder waits for the first file, and must not be waited for with the second.
    @Test func aSecondFileIsReadAndWrittenWhileSomebodyWaitsToMoveTheFolder() throws {
        let library = try makeLibrary()
        let (folder, root) = (folder, root)
        let (isWaiting, isDone) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
        Thread.detachNewThread {
            try? library.holding(Library.tagListFile) {
                Thread.detachNewThread {
                    isWaiting.signal()
                    NSFileCoordinator().coordinate(writingItemAt: folder, options: .forMoving, error: nil) { _ in }
                }
                isWaiting.wait()
                Thread.sleep(forTimeInterval: 0.3)
                try library.holding(Library.settingsFile) {
                    try library.write(.object(Settings(in: library).object), to: Library.settingsFile)
                }
            }
            try? FileManager.default.removeItem(at: root)
            isDone.signal()
        }

        #expect(isDone.wait(timeout: .now() + 10) == .success)
    }

    /// Whoever saves a tag list writes the settings first, and holds the tag list until the end.
    @Test func aLibraryThatIsOpenedDuringASaveRestrictsTheNewName() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        var renamed = library.tagList
        try renamed.rename("人物|甲", to: "乙")
        let (folder, settings) = (folder, folder.appendingPathComponent("_photocase/settings.json"))
        let opened = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var other: Library?
        try library.holding(Library.tagListFile) {
            Thread.detachNewThread {
                other = try? Library.open(folder)
                opened.signal()
            }
            Thread.sleep(forTimeInterval: 0.3)
            try Data(#"{"restrictedTags": ["人物|甲", "人物|乙"]}"#.utf8).write(to: settings)
            try library.write(.object(renamed.json), to: Library.tagListFile)
        }
        opened.wait()

        #expect(other?.tagList.tags == ["人物|乙"])
        #expect(other?.rules.restrictedTags == ["人物|甲", "人物|乙"])
    }

    // MARK: - A template

    /// `isLogged`: another device took the tag off, and the settings do not have that yet.
    @Test(arguments: [false, true])
    func aTemplateRestrictsWhatItSaysAlsoWhereTheTagWasTakenOffSince(isLogged: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        let template = Template(name: "限", tagList: library.tagList, rules: library.rules)
        let settings = folder.appendingPathComponent("_photocase/settings.json")
        let before = try Data(contentsOf: settings)
        var other = try Library.open(folder, as: library.device)
        try restrict([], in: &other, after: 2)
        if isLogged { try before.write(to: settings) }

        try library.apply(template, replacingRules: true)

        #expect(library.rules.restrictedTags == ["人物|甲"])
        #expect(try restrictedTagsInTheFile == ["人物|甲"])
        try library.bringUpToDate()
        #expect(library.rules.restrictedTags == ["人物|甲"])
    }

    // MARK: - A save that was cut off

    @Test func aSaveThatWasCutOffAlsoMovesWhatWasAddedSince() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var list = library.tagList
        try list.rename("人物", to: "朋友")
        try cutOff(list, in: &library)
        var other = try Library.open(folder, as: library.device)
        var added = other.tagList
        try added.addTag("乙", in: "人物")
        try other.save(added, at: after(3))
        try restrict(["人物|乙"], in: &other, after: 4)
        try other.change([photo], at: after(5)) { _, values in values.tags = ["人物|乙"] }

        try library.save(list, at: after(6))

        #expect(library.tagList.tags == ["朋友|甲", "朋友|乙"])
        #expect(try restrictedTagsInTheFile == ["人物|乙", "朋友|乙"])
        #expect(try library.record(of: photo)?.values.tags == ["朋友|乙"])
    }

    /// The first attempt gave the photo the name 人物|甲 in place of 人物|乙. What the other library then gives it is
    /// what is called 人物|甲 until the second attempt.
    @Test func aSaveThatWasCutOffAlsoMovesATagThatAPhotoGotSince() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var tags = library.tagList
        try tags.addTag("乙", in: "人物")
        try library.save(tags)
        let second: PhotoPath = "a/IMG_2.jpg"
        try Data(repeating: 1, count: 200).write(to: folder.appendingPathComponent(second.path))
        try library.change([photo], at: after(1)) { _, values in values.tags = ["人物|乙"] }
        var list = library.tagList
        try list.rename("人物|甲", to: "丙")
        try list.rename("人物|乙", to: "甲")
        try cutOff(list, in: &library)
        let other = try Library.open(folder, as: library.device)
        try other.change([second], at: after(3)) { _, values in values.tags = ["人物|甲"] }
        try other.change([photo], at: after(3)) { _, values in values.rating = 5 }

        let report = try library.save(list, at: after(4))

        #expect(try library.record(of: photo)?.values == RecordValues(tags: ["人物|甲"], rating: 5))
        #expect(try library.record(of: second)?.values.tags == ["人物|丙"])
        #expect(report.change?.records.map(\.photo) == [second])
    }

    /// As when another device's photos arrive before its tag list.
    @Test func aSaveThatWasCutOffAlsoMovesATagThatCameIntoTheTagListSince() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try library.change([photo], at: after(1)) { _, values in values.tags = ["人物|甲", "人物|乙"] }
        var list = library.tagList
        try list.rename("人物", to: "朋友")
        try cutOff(list, in: &library)
        var other = try Library.open(folder, as: library.device)
        var added = other.tagList
        try added.addTag("乙", in: "人物")
        try other.save(added, at: after(3))

        try library.save(list, at: after(4))

        #expect(try library.record(of: photo)?.values.tags == ["朋友|甲", "朋友|乙"])
    }

    @Test func aSaveThatWasCutOffRestrictsTheNewNameOfWhatWasRestrictedSince() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var list = library.tagList
        try list.rename("人物", to: "朋友")
        try cutOff(list, in: &library)
        var other = try Library.open(folder, as: library.device)
        try restrict(["人物"], in: &other, after: 3)

        try library.save(list, at: after(4))

        #expect(try restrictedTagsInTheFile == ["人物", "朋友"])
        #expect(library.rules.restrictedTags == ["人物", "朋友"])
    }

    @Test func aSaveThatIsFinishedReportsTheChangeInTheLog() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var list = library.tagList
        try list.rename("人物|甲", to: "乙")
        try cutOff(list, in: &library)
        let line = try #require(try library.loggedChanges().last)

        let report = try library.save(list, at: after(3))

        #expect(report.change == line)
        #expect(try library.loggedChanges().count == 2)
        #expect(try library.save(list, at: after(4)).change == nil)
    }

    @Test func aSavedTagListBringsTheRestrictedTagsOfTheSettings() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var other = try Library.open(folder, as: library.device)
        try restrict(["人物"], in: &other, after: 1)
        var list = library.tagList
        try list.rename("人物|甲", to: "乙")

        try library.save(list, at: after(2))

        #expect(library.rules.restrictedTags == ["人物"])
    }
}
