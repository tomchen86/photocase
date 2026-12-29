import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// What other devices write comes while a run, or its undo, goes on. What hides a photo is written first then too
/// (ADR-0016), and what changes meanwhile is not lost (RECORDS-45.1).
@Suite final class RunsAmongDevicesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("runs-\(UUID().uuidString)")
    private static let tagFile = "旅行/_photocase.json"

    deinit { try? FileManager.default.removeItem(at: root) }

    /// A library in which each photo has these tags, and these are restricted.
    private func library(_ tags: [PhotoPath: [TagPath]], restricting restricted: [TagPath]) throws -> DeviceFolder {
        let photos = tags.keys.sorted { $0.path < $1.path }
        var mac = try DeviceFolder(root.appendingPathComponent("start"), DeviceFolder.mac, photos: photos)
        try mac.save(at: 0) { for tag in Set(tags.values.joined()) { try $0.add(tag) } }
        try mac.library.change(photos, at: at(10)) { $1.tags = tags[$0] ?? [] }
        try mac.restrict(restricted, at: 20)
        return mac
    }

    private static func plan(_ folders: KeyValuePairs<String, String>) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["items": folders.map { ["path": $0.key, "folder": $0.value] }])
    }

    /// Looks at a library just before each step of a run or an undo. The log of the iPhone comes before one of them, and
    /// another program takes the names that some of the photos would get.
    private final class Onlooker: Sendable {
        private let mac: DeviceFolder
        private let log: Data
        private let number: Int
        private let taken: Set<PhotoPath>
        private let seen = Mutex<[(step: OrganizingStep, look: Look)]>([])

        init(_ mac: DeviceFolder, _ log: Data, before number: Int, taking taken: Set<PhotoPath>) {
            (self.mac, self.log, self.number, self.taken) = (mac, log, number, taken)
        }

        var looks: [(step: OrganizingStep, look: Look)] { seen.withLock { $0 } }

        func look(before step: OrganizingStep) {
            seen.withLock { seen in
                do {
                    if seen.count == number { try mac.replace(DeviceFolder.phone.log, with: log) }
                    if case .move(_, let to) = step, taken.contains(to) {
                        try mac.replace(to.path, with: Data("another photo".utf8))
                    }
                    seen.append((step, try Look(mac.files)))
                } catch { Issue.record(error) }
            }
        }
    }

    /// The iPhone, which knew of no restricted tag, gave the private tags other names. What the run leaves gets these names
    /// at the end of it, and nothing but the log says that they are private.
    @Test(arguments: [false, true]) func showsNothingWhereALogComesMeanwhile(isUndo: Bool) async throws {
        var start = try library(
            ["旅行/1.jpg": ["分級|限制級"], "旅行/2.jpg": ["朋友|阿明", "地點|京都"], "京都/3.jpg": ["私人|日記"]],
            restricting: ["分級|限制級", "朋友|阿明", "私人"])
        let plan = try Self.plan(["旅行/1.jpg": "新", "旅行/2.jpg": "京都", "京都/3.jpg": "旅行"])
        var id = ""
        if isUndo {
            id = try #require(try await start.library.organize(by: plan, at: at(30), restricted: .everything).run).id
        }
        var phone = try start.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.replace(Library.settingsFile, with: Data("{}".utf8))
        try FileManager.default.removeItem(at: phone.folder.appendingPathComponent(DeviceFolder.mac.log))
        phone.library = try phone.open()
        try phone.save(at: 100) { try $0.rename("分級|限制級", to: "成人") }
        try phone.save(at: 110) { try $0.move("私人|日記", to: "地點") }
        let log = try phone.contents(DeviceFolder.phone.log)
        let before = try Look(start.files)

        var settingsWritten = 0
        for number in 0... {
            var mac = try start.copy(to: root.appendingPathComponent("\(number)"))
            let onlooker = Onlooker(
                mac, log, before: number,
                taking: isUndo ? ["旅行/1.jpg", "京都/3.jpg"] : ["新/1.jpg", "旅行/3.jpg"])
            let left =
                isUndo
                ? try mac.library.undo(id, at: at(200)) { onlooker.look(before: $0) }.left.count
                : try await mac.library.organize(
                    by: plan, at: at(200), restricted: .everything, onStep: { onlooker.look(before: $0) }
                ).left.count
            guard onlooker.looks.count > number else { break }
            #expect(left == 2, "\(number)")
            settingsWritten += onlooker.looks.count { $0.step == .writeSettings }
            let done = try mac.look
            try mac.library.bringUpToDate()
            let end = try mac.look
            #expect(end.restricted.covers("分級|成人") && end.restricted.covers("地點|日記"))
            for (step, look) in onlooker.looks + [(.log, done)] {
                #expect(look.leaks(since: before, done: done, until: end) == [], "\(number), before \(step)")
            }
        }
        #expect(settingsWritten > 0)
    }

    /// The iPhone, which knew of no restricted tag, gave the private tag another name, and the photo another rating. The undo
    /// of the first rating leaves the photo for that, but writes the name into its record.
    @Test func restrictsBeforeAnUndoWhatOnlyALogRestricts() throws {
        var mac = try library(["旅行/1.jpg": ["分級|限制級"]], restricting: ["分級|限制級"])
        let id = try #require(try mac.library.change(["旅行/1.jpg"], at: at(30)) { $1.rating = 5 }).id
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.replace(Library.settingsFile, with: Data("{}".utf8))
        try FileManager.default.removeItem(at: phone.folder.appendingPathComponent(DeviceFolder.mac.log))
        phone.library = try phone.open()
        try phone.save(at: 100) { try $0.rename("分級|限制級", to: "成人") }
        _ = try phone.library.change(["旅行/1.jpg"], at: at(110)) { $1.rating = 3 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let steps = Mutex<[OrganizingStep]>([])

        let left = try mac.library.undo(id, at: at(200)) { step in steps.withLock { $0.append(step) } }.left

        let look = try Look(mac.files)
        #expect(look.names["旅行/1.jpg"] == ["分級|成人"] && look.hides("旅行/1.jpg"))
        #expect(left == ["旅行/1.jpg"] && steps.withLock { $0 } == [.writeSettings, .writeTagFile(in: "旅行")])
    }

    /// Another program changes the record each time that the run or the undo could have read it, before its line is logged.
    @Test(arguments: [false, true]) func startsOverWhereARecordChangesMeanwhile(isUndo: Bool) async throws {
        var start = try library(["旅行/1.jpg": []], restricting: [])
        // Another program wrote it, so no log states it.
        let first =
            #"{"records": [{"filename": "1.jpg", "size": 100, "title": "清水寺", "changed": "2026-12-20T06:10:00Z"}]}"#
        try start.replace(Self.tagFile, with: Data(first.utf8))
        let plan = try Self.plan(["旅行/1.jpg": isUndo ? "旅行" : "京都"])
        var id = ""
        if isUndo {
            let there = try Self.plan(["旅行/1.jpg": "京都"])
            id = try #require(try await start.library.organize(by: there, at: at(30)).run).id
        }
        let (photo, tagFile) = isUndo ? (PhotoPath("京都/1.jpg"), "京都/_photocase.json") : ("旅行/1.jpg", Self.tagFile)
        let phone = try start.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        _ = try phone.library.change([photo], at: at(100)) { $1.rating = 5 }
        let other = try start.copy(to: root.appendingPathComponent("other"))
        _ = try other.library.change([photo], at: at(50)) { $1.tags = ["地點|京都"] }
        let changed = try other.contents(tagFile)
        try start.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))

        for number in 1... {
            var mac = try start.copy(to: root.appendingPathComponent("\(number)"))
            let file = mac.folder.appendingPathComponent(tagFile)
            let isChanged = Mutex(false)
            mac.drive.whenAsked(for: tagFile) { time in
                guard time == number else { return }
                try changed.write(to: file)
                isChanged.withLock { $0 = true }
            }
            let stop: @Sendable (OrganizingStep) -> Void = { [mac] in
                if $0 == .log { mac.drive.whenAsked(for: tagFile) { _ in } }
            }
            if isUndo {
                try mac.library.undo(id, at: at(200), onStep: stop)
            } else {
                try await mac.library.organize(by: plan, at: at(200), onStep: stop)
            }
            guard isChanged.withLock({ $0 }) else {
                #expect(number > 1)
                break
            }
            try mac.library.bringUpToDate()
            let records = try mac.files.keys.filter { $0.hasSuffix(TagFile.name) }.flatMap {
                try TagFile(json: JSONObject(data: mac.contents($0))).records.map(\.stored.record.values)
            }
            #expect(records == [RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 5)], "\(number)")
        }
    }

    /// Runs `body` whenever the core is about to open a photo.
    private struct OpenedPhotos: CloudDrive {
        let body: @Sendable () -> Void

        func isDownloaded(_ file: URL) -> Bool {
            if file.pathExtension == "jpg" { body() }
            return true
        }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
        func download(_ file: URL) {}
    }

    /// The drive brings the settings as they were before anything was restricted, while a plan is checked, which looks for
    /// the date of a photo. The run has just brought the library up to date, and restricts the tags of its records again.
    @Test func restrictsAgainWhatOlderSettingsLack() async throws {
        var mac = try library(["旅行/1.jpg": ["分級|限制級"]], restricting: ["分級|限制級"])
        var rules = mac.library.rules
        (rules.renaming, rules.filenameRule) = (true, "{date} {keywords}")
        try mac.library.save(rules, at: at(25))
        try mac.library.bringUpToDate()
        let settings = mac.folder.appendingPathComponent(Library.settingsFile)
        let older = Data(#"{"renaming": true, "filenameRule": "{date} {keywords}"}"#.utf8)
        let times = Mutex(0)
        let drive = OpenedPhotos {
            times.withLock { $0 += 1 }
            do { try older.write(to: settings) } catch { Issue.record(error) }
        }
        mac.library = try Library.open(mac.folder, as: mac.device, cloudDrive: drive)
        let plan = Data(#"{"items": [{"path": "旅行/1.jpg", "folder": "京都", "keywords": "清水寺"}]}"#.utf8)

        let report = try await mac.library.organize(by: plan, at: at(200), restricted: .everything)

        let look = try mac.look
        let place = try #require(report.run?.moves.first?.to.path)
        #expect(times.withLock { $0 } > 0)
        #expect(place.hasPrefix("京都/") && look.names[place] == ["分級|限制級"] && look.hides(place))
    }

    /// The iPhone gave the restricted tag another name, and took the old one off. Its log and its settings come while the
    /// library is brought up to date for a dry run, and its tag file comes later.
    @Test func hidesAPhotoWhoseTagGetsAnotherNameMeanwhile() async throws {
        let start = try library(["旅行/1.jpg": ["分級|限制級"]], restricting: ["分級|限制級"])
        var phone = try start.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.save(at: 100) { try $0.rename("分級|限制級", to: "R18") }
        try phone.restrict(["分級|R18"], at: 110)
        let coming = try [DeviceFolder.phone.log, Library.settingsFile].map { ($0, try phone.contents($0)) }
        let plan = try Self.plan(["旅行/1.jpg": "京都"])
        for number in 1... {
            let mac = try start.copy(to: root.appendingPathComponent("\(number)"))
            let hasCome = Mutex(false)
            mac.drive.whenAsked(for: Self.tagFile) { [mac] time in
                guard time == number else { return }
                for (file, contents) in coming { try mac.replace(file, with: contents) }
                hasCome.withLock { $0 = true }
            }
            let items = try await mac.library.dryRun(of: plan).items
            #expect(items.map(\.isRestricted) == [true] && items[0].before == nil, "\(number)")
            guard hasCome.withLock({ $0 }) else { break }
        }
    }
}
