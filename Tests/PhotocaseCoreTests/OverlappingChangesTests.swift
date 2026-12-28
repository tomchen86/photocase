import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// Another library, or another program, changes the library's files while an operation runs, or between a save that was
/// cut off and the next attempt.
@Suite struct OverlappingChangesTests {
    /// Does something while an update asks for the other versions of a file.
    private struct Meanwhile: CloudDrive {
        let file: String
        var version: String?
        var keepsVersions = false
        let act: @Sendable () throws -> Void
        func isDownloaded(_ file: URL) -> Bool { true }
        func otherVersions(of file: URL) throws -> [FileVersion] {
            guard file.lastPathComponent == self.file else { return [] }
            try act()
            return version.map { [FileVersion(id: "1", contents: Data($0.utf8))] } ?? []
        }
        func remove(_ versions: [FileVersion], of file: URL) throws {
            if keepsVersions { throw CocoaError(.fileWriteUnknown) }
        }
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

    /// Saves a tag list when its file, or another one, cannot be replaced: the save ends after its line in the log and
    /// the settings.
    private func cutOff(_ list: TagList, at file: String = Library.tagListFile, in library: inout Library) throws {
        let file = folder.appendingPathComponent(file).path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }
        #expect(throws: (any Error).self) { try library.save(list, at: after(2)) }
    }

    /// Does `first` in a thread of its own, and each of the others 0.3 s later, while `file` is held. Waits for all.
    private func hold(
        _ file: URL, during first: @escaping @Sendable () throws -> Void, and others: [@Sendable () throws -> Void]
    ) throws {
        let failure = Mutex<(any Error)?>(nil)
        let done = DispatchSemaphore(value: 0)
        func start(_ work: @escaping @Sendable () throws -> Void) {
            Thread.detachNewThread {
                do { try work() } catch { failure.withLock { $0 = error } }
                done.signal()
            }
        }
        try coordinatedWrite(to: file) { _ in
            start(first)
            Thread.sleep(forTimeInterval: 0.3)
            others.forEach(start)
            Thread.sleep(forTimeInterval: 0.3)
        }
        for _ in 0...others.count { #expect(done.wait(timeout: .now() + 20) == .success) }
        if let failure = failure.withLock({ $0 }) { throw failure }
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

    enum Saver: CaseIterable { case rules, renamedTag, undo, template, update, otherSettings, otherTagList }

    /// Each of these reads the settings or the tag list, waits for a log that is held here, and then writes what it
    /// read with its own change. Two other libraries save a rule and a tag meanwhile.
    @Test(arguments: Saver.allCases) func whatIsSavedBetweenTheReadingAndTheWritingStays(_ saver: Saver) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        nonisolated(unsafe) var library = try makeLibrary()
        let device = try #require(library.device)
        let logs = folder.appendingPathComponent("_photocase/logs")
        var log = logs.appendingPathComponent("\(device.id)/2027-01-17.jsonl")
        let later = after(2 * 24 * 60)
        var (list, rules) = (library.tagList, library.rules)
        rules.filenameRule = "{original}"
        try library.save(rules)
        let save: @Sendable () throws -> Void
        switch saver {
        case .rules:
            rules.restrictedTags = ["人物|甲"]
            save = { [rules] in try library.save(rules, at: later) }
        case .renamedTag:
            try restrict(["人物|甲"], in: &library, after: 1)
            try list.rename("人物|甲", to: "乙")
            save = { [list] in try library.save(list, at: later) }
        case .undo:
            try list.rename("人物|甲", to: "乙")
            let id = try #require(try library.save(list, at: after(1)).change).id
            try restrict(["人物|乙"], in: &library, after: 2)
            save = { _ = try library.undo(id, at: later) }
        case .template:
            log = logs.appendingPathComponent("\(device.id)/\(Date().timestamp.prefix(10)).jsonl")
            try list.addTag("丙", in: "人物")
            rules.restrictedTags = ["人物|甲"]
            let template = Template(name: "限", tagList: list, rules: rules)
            save = { try library.apply(template, replacingRules: true) }
        case .update:
            // The line comes after the update read the logs.
            let (before, folders) = (try DeviceLogs(in: library), try PhotoFolders(in: library))
            log = logs.appendingPathComponent("\(Self.phone)/2027-01-15.jsonl")
            try FileManager.default.createDirectory(
                at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
            let line =
                #"{"id": "1", "time": "2027-01-15T08:02:00Z", "records": [], "#
                + #""restrictedTags": {"changed": "2027-01-15T08:02:00Z", "added": ["人物|甲"], "removed": []}}"#
            try Data((line + "\n").utf8).write(to: log)
            nonisolated(unsafe) var files = KnownFiles(folders.files)
            nonisolated(unsafe) let snapshot = folders
            save = { _ = try library.bringUpToDate(logs: before, folders: snapshot, files: &files) }
        case .otherSettings, .otherTagList:
            let isSettings = saver == .otherSettings
            let version =
                isSettings ? #"{"restrictedTags": ["人物|甲"]}"# : #"{"categories": [{"name": "人物", "tags": ["丙"]}]}"#
            let drive = Meanwhile(file: isSettings ? "settings.json" : "tag-list.json", version: version) { [log] in
                try coordinatedWrite(to: log) { _ in }
            }
            library = try Library.open(folder, as: device, cloudDrive: drive)
            save = { try library.bringUpToDate() }
        }
        nonisolated(unsafe) var (second, third) = (try Library.open(folder), try Library.open(folder))
        var (otherRules, otherList) = (second.rules, third.tagList)
        otherRules.folderRule = "{yyyy}"
        try otherList.addTag("丁", in: "人物")

        try hold(
            log, during: save,
            and: [
                { [otherRules] in try second.save(otherRules) },
                { [otherList] in try third.save(otherList) },
            ])

        let result = try Library.open(folder)
        #expect(result.rules.folderRule == "{yyyy}" && result.rules.filenameRule == "{original}")
        #expect(result.rules.restrictedTags.contains("人物|甲") == (saver != .otherTagList))
        let isRenamed = [.renamedTag, .undo].contains(saver)
        let added: [TagPath] = [.template, .otherTagList].contains(saver) ? ["人物|丙"] : []
        #expect(Set(result.tagList.tags) == Set([isRenamed ? "人物|乙" : "人物|甲", "人物|丁"] + added))
    }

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

    /// Whoever reads the second file asked for it after the one who moves the folder, and waits for the move.
    @Test func aSecondFileThatSomebodyWaitsForBehindAMoveIsGivenUp() throws {
        let library = try makeLibrary()
        let (folder, root) = (folder, root)
        let settings = folder.appendingPathComponent(Library.settingsFile)
        let isDone = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var refusal: (any Error)?
        Thread.detachNewThread {
            do {
                try library.holding(Library.tagListFile) {
                    Thread.detachNewThread {
                        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forMoving, error: nil) { _ in }
                        isDone.signal()
                    }
                    Thread.sleep(forTimeInterval: 1)
                    Thread.detachNewThread {
                        NSFileCoordinator().coordinate(readingItemAt: settings, options: [], error: nil) { _ in }
                        isDone.signal()
                    }
                    Thread.sleep(forTimeInterval: 1)
                    try Coordination.$limit.withValue(0.3) { try library.holding(Library.settingsFile) {} }
                }
            } catch {
                refusal = error
            }
            isDone.signal()
        }

        for _ in 0..<3 { #expect(isDone.wait(timeout: .now() + 10) == .success) }
        #expect((refusal as? CocoaError)?.code == .fileLocking)
        try? FileManager.default.removeItem(at: root)
    }

    /// Swift runs its tasks on as many threads as there are cores. While each of them waits for a file, the system gives
    /// its shared queues no thread either, so what ends the waits cannot run there.
    @Test func aSecondFileIsGivenUpAlsoWhileEachThreadWaitsForOne() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try makeLibrary()
        let count = 2 * ProcessInfo.processInfo.activeProcessorCount
        let isRefused = DispatchSemaphore(value: 0)
        let areAllRefused = try library.holding(Library.settingsFile) {
            for number in 0..<count {
                Task.detached(priority: .high) {
                    try? library.holding("\(number).json") {
                        do {
                            try Coordination.$limit.withValue(0.3) { try library.holding(Library.settingsFile) {} }
                        } catch CocoaError.fileLocking {
                            isRefused.signal()
                        }
                    }
                }
            }
            return (0..<count).allSatisfy { _ in isRefused.wait(timeout: .now() + 10) == .success }
        }

        #expect(areAllRefused)
    }

    /// As when a save was given up because somebody moved the folder, and a person tries again. It would make a new
    /// library at the old place, and say that it saved.
    @Test func aSaveAfterTheFolderWasMovedIsRefused() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        let template = Template(name: "一", tagList: library.tagList, rules: library.rules)
        var tags = library.tagList
        try tags.addTag("乙", in: "人物")
        try FileManager.default.moveItem(at: folder, to: root.appendingPathComponent("moved"))

        let refusals = [
            #expect(throws: CocoaError.self) { try library.save(tags) },
            #expect(throws: CocoaError.self) { try restrict(["人物|甲"], in: &library, after: 1) },
            #expect(throws: CocoaError.self) { try library.apply(template, replacingRules: false) },
            #expect(throws: CocoaError.self) { try library.saveAsTemplate(named: "一") },
            #expect(throws: CocoaError.self) { try library.bringUpToDate() },
        ]

        #expect(refusals.map { $0?.code } == Array(repeating: .fileReadNoSuchFile, count: 5))
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// Another program has a file open, and cannot save it when somebody wants to read it.
    private final class Editor: NSObject, NSFilePresenter, Sendable {
        let presentedItemURL: URL?
        let presentedItemOperationQueue = OperationQueue()
        /// The shared queues get no thread while a test waits on each of Swift's.
        private let queue = DispatchQueue(label: "photocase.editor")
        private let canSave: @Sendable () -> Bool
        init(of file: URL, canSave: @escaping @Sendable () -> Bool = { false }) {
            (presentedItemURL, self.canSave) = (file, canSave)
            super.init()
            presentedItemOperationQueue.underlyingQueue = queue
        }
        func savePresentedItemChanges(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
            completionHandler(canSave() ? nil : CocoaError(.fileWriteOutOfSpace))
        }
    }

    /// Taken for a file that cannot be read, a tag file would be left out, and its photos would have no tags in the photo
    /// list. The list would be made anew, without what other devices know. And the settings can restrict a name that is
    /// new to whoever saves a tag list, also where the save is refused because the tag is there already.
    @Test func aFileThatSomebodyElseDoesNotGiveBackIsNoUnreadableFile() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        var (tags, taken) = (library.tagList, library.tagList)
        try tags.addTag("乙", in: "人物")
        try taken.addTag("丙", in: "人物")
        var other = try Library.open(folder)
        var others = other.tagList
        try others.addTag("丙", in: "人物")
        try other.save(others)
        let list = folder.appendingPathComponent(PhotoListCache.list)
        try FileManager.default.createDirectory(at: list.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: list)
        let editors = ["a/_photocase.json", PhotoListCache.list, Library.settingsFile]
            .map { Editor(of: folder.appendingPathComponent($0)) }
        for editor in editors { NSFileCoordinator.addFilePresenter(editor) }
        defer { for editor in editors { NSFileCoordinator.removeFilePresenter(editor) } }

        let refusals = [
            #expect(throws: CocoaError.self) { _ = try library.record(of: photo) },
            #expect(throws: CocoaError.self) { _ = try library.photoList() },
            #expect(throws: CocoaError.self) { try library.save(tags) },
            #expect(throws: CocoaError.self) { try library.save(taken) },
        ]
        #expect(refusals.map { $0?.code } == Array(repeating: .fileWriteOutOfSpace, count: 4))
        #expect(library.tagList.tags == ["人物|甲"])
        #expect(try library.readTagList().tags == ["人物|甲", "人物|丙"])
    }

    /// The log has the change by then, so a save that asked for them once more could only stop halfway.
    @Test func aRenameAsksForTheSettingsOnlyBeforeItWritesToTheLog() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        let settings = folder.appendingPathComponent(Library.settingsFile)
        try Data("{}".utf8).write(to: settings)
        let lines = try library.loggedChanges().count
        nonisolated(unsafe) var isAsked = false
        let editor = Editor(of: settings) { [library] in
            isAsked = true
            return (try? library.loggedChanges().count) == lines
        }
        NSFileCoordinator.addFilePresenter(editor)
        defer { NSFileCoordinator.removeFilePresenter(editor) }
        var list = library.tagList
        try list.rename("人物|甲", to: "乙")

        try library.save(list, at: after(2))

        #expect(isAsked)
        #expect(library.tagList.tags == ["人物|乙"])
        #expect(try library.record(of: photo)?.values.tags == ["人物|乙"])
    }

    /// An update reads the templates before it applies the logs.
    @Test(arguments: [false, true])
    func aTemplateThatSomebodyElseDoesNotGiveBackHoldsNothingUp(isItsOtherVersion: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let template = "_photocase/templates/一.json"
        try makeLibrary().saveAsTemplate(named: "一")
        let drive = Meanwhile(file: "一.json", version: isItsOtherVersion ? "{}" : nil, keepsVersions: true) {}
        var library = try Library.open(folder, as: nil, cloudDrive: drive)
        let editor = Editor(of: folder.appendingPathComponent(template))
        if !isItsOtherVersion { NSFileCoordinator.addFilePresenter(editor) }
        defer { NSFileCoordinator.removeFilePresenter(editor) }

        #expect(try library.bringUpToDate() == UpToDateReport(unreadable: [template]))
    }

    /// A drive makes a link to its folder in the home folder, so one program can have the link and another the folder.
    @Test func aLibraryThatIsOpenedThroughALinkWaitsForTheOther() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try makeLibrary()
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
        let isRead = DispatchSemaphore(value: 0)
        let meanwhile = try library.holding(Library.tagListFile) {
            Thread.detachNewThread {
                _ = try? Library.open(link)
                isRead.signal()
            }
            return isRead.wait(timeout: .now() + 0.5)
        }

        #expect(meanwhile == .timedOut)
        if meanwhile == .timedOut { _ = isRead.wait(timeout: .now() + 10) }
    }

    /// Whoever saves a tag list writes the settings first, and holds the tag list until the end. The other library reads
    /// both when it is opened, and again at the end of an update.
    @Test(arguments: [false, true])
    func aLibraryThatIsReadDuringASaveRestrictsTheNewName(isUpdate: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        var renamed = library.tagList
        try renamed.rename("人物|甲", to: "乙")
        let settings = folder.appendingPathComponent("_photocase/settings.json")
        let isHeld = DispatchSemaphore(value: 0)
        let save: @Sendable () -> Void = { [library, renamed] in
            Thread.detachNewThread {
                try? library.holding(Library.tagListFile) {
                    isHeld.signal()
                    Thread.sleep(forTimeInterval: 0.3)
                    try Data(#"{"restrictedTags": ["人物|甲", "人物|乙"]}"#.utf8).write(to: settings)
                    try library.write(.object(renamed.json), to: Library.tagListFile)
                }
            }
            _ = isHeld.wait(timeout: .now() + 10)
        }

        let drive = Meanwhile(file: "_photocase.json", act: save)
        if !isUpdate { save() }
        // Whoever holds no file yet waits for as long as it takes.
        var other = try Coordination.$limit.withValue(0) { try Library.open(folder, as: nil, cloudDrive: drive) }
        if isUpdate { try other.bringUpToDate() }

        #expect(other.tagList.tags == ["人物|乙"])
        #expect(other.rules.restrictedTags == ["人物|甲", "人物|乙"])
    }

    /// A drive that replaces a file can take it away for a moment. Taken as gone, the settings would stop an update, and
    /// taken as some that never were there, they would restrict nothing.
    @Test(arguments: [true, false]) func settingsThatADriveReplacesAreNotGone(isOpen: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        let settings = folder.appendingPathComponent(Library.settingsFile)
        let isDone = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var restricted: Result<[TagPath], any Error>?

        try coordinatedWrite(to: settings) { _ in
            let held = try Data(contentsOf: settings)
            try FileManager.default.removeItem(at: settings)
            Thread.detachNewThread { [folder, library] in
                restricted = Result {
                    var library = isOpen ? library : try Library.open(folder)
                    try library.bringUpToDate()
                    return library.rules.restrictedTags
                }
                isDone.signal()
            }
            Thread.sleep(forTimeInterval: 0.3)
            try held.write(to: settings)
        }

        #expect(isDone.wait(timeout: .now() + 20) == .success)
        #expect(try restricted?.get() == ["人物|甲"])
    }

    /// The other library also took the old name off. A photo list from before still has it, so here it stays restricted
    /// until an update.
    @Test(arguments: [false, true])
    func theNewNameThatAnotherLibraryGaveARestrictedTagIsRestricted(byATemplate: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        try restrict(["人物|甲"], in: &library, after: 1)
        var other = try Library.open(folder, as: library.device)
        var renamed = other.tagList
        try renamed.rename("人物|甲", to: "乙")
        try other.save(renamed, at: after(2))
        try restrict(["人物|乙"], in: &other, after: 3)

        var list = library.tagList
        try list.addTag("丙", in: "人物")
        if byATemplate {
            try library.apply(Template(name: "丙", tagList: list, rules: .defaults), replacingRules: false)
        } else {
            try library.save(list, at: after(4))
        }

        #expect(library.tagList.tags.contains("人物|乙"))
        #expect(library.rules.restrictedTags == ["人物|甲", "人物|乙"])

        // Beside settings that cannot be read, a new tag is still saved, and a refusal still says why.
        try Data("{".utf8).write(to: folder.appendingPathComponent(Library.settingsFile))
        list = library.tagList
        try list.addTag("丁", in: "人物")
        try library.save(list, at: after(5))
        list = other.tagList
        try list.addTag("丁", in: "人物")

        #expect(library.rules.restrictedTags == ["人物|甲", "人物|乙"])
        #expect(throws: TagListError.self) { try other.save(list, at: after(6)) }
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

        #expect(try restrictedTagsInTheFile == ["人物", "朋友|甲", "朋友"])
        #expect(library.rules.restrictedTags == ["人物", "朋友|甲", "朋友"])
    }

    @Test(arguments: [Library.tagListFile, "a/_photocase.json"])
    func aSaveThatIsFinishedReportsTheChangeInTheLog(cutOffAt file: String) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try makeLibrary()
        var list = library.tagList
        try list.rename("人物|甲", to: "乙")
        try cutOff(list, at: file, in: &library)
        let line = try #require(try library.loggedChanges().last)

        let report = try library.save(list, at: after(3))

        #expect(report.change == line)
        #expect(try library.record(of: photo)?.values.tags == ["人物|乙"])
        #expect(try library.loggedChanges().count == 2)
        #expect(try library.save(list, at: after(4)).change == nil)
    }

    /// Another program saves a template under the new name while the core waits for its turn to write that file.
    @Test func aTemplateThatComesAtTheLastMomentIsNotReplaced() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try makeLibrary()
        try library.saveAsTemplate(named: "旅行")
        let new = folder.appendingPathComponent("_photocase/templates/出遊.json")
        let isRefused = Mutex(false)

        try hold(
            new,
            during: {
                do { try library.renameTemplate("旅行", to: "出遊") } catch { isRefused.withLock { $0 = true } }
            }, and: [{ try Data("{}".utf8).write(to: new) }])

        #expect(isRefused.withLock { $0 })
        #expect(try Data(contentsOf: new) == Data("{}".utf8))
        #expect(try library.template(named: "旅行").tagList.tags == ["人物|甲"])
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
