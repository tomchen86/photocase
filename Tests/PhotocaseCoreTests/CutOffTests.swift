import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// The files of a library do not change together, and each write can be the last one: the system ends an app, or the disk is
/// full. Here changes are cut off at each of their files in turn, and somebody opens the library there. Whatever is private
/// in the end then never shows (ADR-0016).
@Suite struct CutOffTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("cut-off-\(UUID().uuidString)")

    enum Work: CaseIterable { case update, rating, savedTagList, undo, rules, template }

    private static let (settings, tagList, log) = (Library.settingsFile, Library.tagListFile, "a log")
    /// The core asks for its versions once an update has written what becomes private, and before the tag files.
    static let template = "templates/旅行.json"

    /// The files that each of these writes. An update writes the settings twice.
    private static func written(by work: Work, versions: Bool) -> Set<String> {
        let tagFiles: Set = ["旅行/_photocase.json", "京都/_photocase.json"]
        return switch work {
        case .update: tagFiles.union(versions ? [settings, tagList] : [settings])
        case .rating: tagFiles.union([log, settings])
        case .savedTagList: tagFiles.union([log, settings, tagList])
        case .undo: [log, settings, "京都/_photocase.json"]
        case .rules: [log, settings]
        case .template: [log, settings, tagList]
        }
    }

    /// With `versions`, the drive also keeps the iPhone's settings, tag list, and tag files beside those of the MacBook.
    @Test(arguments: Work.allCases, [true, false])
    func showsNothingWhereverItIsCutOff(_ work: Work, versions: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try libraryThatHasNotHeardOfThePhone(versions: versions)
        let before = try Look(start.files)
        var whole = try start.copy(to: root.appendingPathComponent("whole"))
        try Self.start(work, in: whole.library)(&whole.library)
        let files = try whole.files(otherThanIn: start)
        #expect(
            Set(files.map { $0.hasSuffix(".jsonl") ? Self.log : $0 }) == Self.written(by: work, versions: versions))
        let done = try Look(whole.files)
        try whole.library.bringUpToDate()
        let end = try Look(whole.files)
        #expect(done.leaks(since: before, done: done, until: end) == [])

        let stops = files.sorted().map { (file: $0, isLast: false) }
        for (file, isLast) in stops + (work == .update ? [(Self.settings, true)] : []) {
            var stopped = try start.copy(to: root.appendingPathComponent("stopped"))
            let run = try Self.start(work, in: stopped.library)
            #expect(throws: (any Error).self, "\(file)") {
                try stopped.lock(file, once: isLast ? Self.template : nil) { try run(&stopped.library) }
            }
            let (look, there) = (try Look(stopped.files), try stopped.open())
            #expect(there.rules.restrictedTags == look.restrictedTags, "\(file)")
            #expect(
                look.leaks(since: before, done: done, until: end) == [], "\(file)\(isLast ? ", the last time" : "")")

            // Done once more, it comes to the same end. A tag list that was saved before it was cut off is refused then.
            do { try run(&stopped.library) } catch is TagListError {}
            try stopped.library.bringUpToDate()
            #expect(try Look(stopped.files) == end, "\(file)")
            try FileManager.default.removeItem(at: stopped.folder)
        }
    }

    /// Makes the change that a person makes in this library, for a run that can be cut off and made again.
    static func start(_ work: Work, in library: Library) throws -> (inout Library) throws -> Void {
        let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg", "京都/3.jpg", "京都/4.jpg"]
        var (tagList, rules) = (library.tagList, library.rules)
        switch work {
        case .update: return { try $0.bringUpToDate() }
        case .rating: return { try $0.change(photos, at: at(300)) { $1.rating = 5 } }
        case .savedTagList:
            try tagList.rename("分級|限制級", to: "R18")
            try tagList.move("地點|京都", to: "工作")
            try tagList.rename("分級|大人", to: "成年")
            try tagList.move("朋友|阿明", to: "地點")
            try tagList.rename("私人", to: "秘密")
            return { [tagList] in try $0.save(tagList, at: at(300)) }
        case .undo:
            let id = try #require(library.loggedChanges().last { !$0.tagChanges.isEmpty && $0.device.name == "Mac" }).id
            return { try $0.undo(id, at: at(300)) }
        case .rules:
            rules.restrictedTags = ["分級|大人", "地點|京都"]
            return { [rules] in try $0.save(rules, at: at(300)) }
        case .template:
            try tagList.addTag("名古屋", in: "地點")
            rules.restrictedTags = ["朋友|阿明", "地點|名古屋"]
            let template = Template(name: "旅行", tagList: tagList, rules: rules)
            return { try $0.apply(template, replacingRules: true) }
        }
    }

    /// The MacBook's library. On the iPhone, which knew of no restricted tag, each private tag got another name, and one of
    /// them was taken off. Its log has come, and nobody has brought the library up to date since.
    func libraryThatHasNotHeardOfThePhone(versions: Bool) throws -> DeviceFolder {
        var mac = try DeviceFolder(
            root.appendingPathComponent("mac"), DeviceFolder.mac,
            photos: ["旅行/1.jpg", "旅行/2.jpg", "京都/3.jpg", "京都/4.jpg"])
        try mac.save(at: 0) {
            for tag in ["分級|限制級", "分級|普通級", "朋友|阿明", "私人|日記", "地點|京都", "工作|專案"] { try $0.add(TagPath(tag)) }
        }
        let tags: [PhotoPath: [TagPath]] = [
            "旅行/1.jpg": ["分級|限制級"], "旅行/2.jpg": ["朋友|阿明", "地點|京都"], "京都/3.jpg": ["私人|日記"],
            "京都/4.jpg": ["分級|普通級"],
        ]
        try mac.library.change(tags.keys.sorted { $0.path < $1.path }, at: at(10)) { $1.tags = tags[$0] ?? [] }
        try mac.restrict(["分級|限制級", "朋友|阿明", "私人"], at: 20)
        // The name that an undo takes back gets restricted only after the rename.
        try mac.save(at: 30) { try $0.rename("分級|普通級", to: "大人") }
        try mac.restrict(["分級|限制級", "朋友|阿明", "私人", "分級|大人"], at: 40)

        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.replace(Self.settings, with: Data("{}".utf8))
        try FileManager.default.removeItem(at: phone.folder.appendingPathComponent(DeviceFolder.mac.log))
        phone.library = try phone.open()
        try phone.save(at: 100) { try $0.rename("分級|限制級", to: "成人") }
        try phone.save(at: 110) { try $0.move("私人|日記", to: "地點") }
        try phone.restrict(["朋友|阿明"], at: 120)
        try phone.save(at: 130) { try $0.merge("朋友|阿明", into: "工作|專案") }
        try phone.restrict(["工作"], at: 140)

        try mac.library.saveAsTemplate(named: "旅行")
        try mac.replace(DeviceFolder.phone.log, with: try phone.contents(DeviceFolder.phone.log))
        if versions {
            for file in [Self.settings, Self.tagList, "旅行/_photocase.json", "京都/_photocase.json"] {
                mac.drive.keep(try phone.contents(file), of: file)
            }
        }
        return mac
    }
}

extension Device {
    /// The log of this device on the day of these tests.
    var log: String { "\(DeviceLogs.directory)/\(id)/2026-12-20.jsonl" }
}

/// A time on 2026-12-20, in minutes after 06:00 UTC.
func at(_ minutes: Double) -> Date { Date(timeIntervalSince1970: 1_797_746_400 + minutes * 60) }

/// A drive that keeps other versions of files, and has thrown some out, by the last two parts of their paths. `asked` hears
/// of each file before the core gets its versions.
final class KeptVersions: CloudDrive {
    fileprivate let versions: Mutex<[String: [FileVersion]]>
    fileprivate let asked = Mutex<@Sendable (String) -> Void>({ _ in })
    private let away = Mutex<Set<String>>([])

    init(_ versions: [String: [FileVersion]] = [:]) { self.versions = Mutex(versions) }

    func keep(_ contents: Data, of file: String) {
        versions.withLock { $0[file, default: []].append(FileVersion(id: UUID().uuidString, contents: contents)) }
    }

    func versions(of file: String) -> Int { versions.withLock { $0[file]?.count ?? 0 } }

    func throwOut(_ files: [String]) { away.withLock { $0 = Set(files.map { name(URL(fileURLWithPath: "/" + $0)) }) } }

    private func name(_ file: URL) -> String { file.pathComponents.suffix(2).joined(separator: "/") }
    func isDownloaded(_ file: URL) -> Bool { !away.withLock { $0.contains(name(file)) } }
    func otherVersions(of file: URL) -> [FileVersion] {
        asked.withLock { $0 }(name(file))
        return versions.withLock { $0[name(file)] ?? [] }
    }
    func remove(_ removed: [FileVersion], of file: URL) {
        versions.withLock { $0[name(file)]?.removeAll { version in removed.contains { $0.id == version.id } } }
    }
}

/// A device's folder with a library, and the library value that its app has open.
struct DeviceFolder {
    static let mac = Device(id: "22222222-2222-4222-8222-222222222222", name: "Mac")
    static let phone = Device(id: "11111111-1111-4111-8111-111111111111", name: "iPhone")

    let folder: URL
    let device: Device
    let drive: KeptVersions
    /// Where the device remembers what the library's own files held.
    var install: URL?
    var library: Library

    init(_ folder: URL, _ device: Device, photos: [PhotoPath]) throws {
        for (number, photo) in photos.enumerated() {
            let file = folder.appendingPathComponent(photo.path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: 100 + number).write(to: file)
        }
        (self.folder, self.device, drive) = (folder, device, KeptVersions())
        library = try Library.open(folder, as: device, cloudDrive: drive)
    }

    private init(copyOf other: DeviceFolder, at folder: URL, _ device: Device) throws {
        try FileManager.default.copyItem(at: other.folder, to: folder)
        (self.folder, self.device) = (folder, device)
        drive = KeptVersions(other.drive.versions.withLock { $0 })
        library = try Library.open(folder, as: device, cloudDrive: drive)
        (library.rules, library.tagList) = (other.library.rules, other.library.tagList)
    }

    func copy(to folder: URL, as device: Device? = nil) throws -> DeviceFolder {
        try DeviceFolder(copyOf: self, at: folder, device ?? self.device)
    }

    func open() throws -> Library { try Library.open(folder, as: device, cloudDrive: drive, keptIn: install) }

    mutating func save(at minutes: Double, _ edit: (inout TagList) throws -> Void) throws {
        var tagList = library.tagList
        try edit(&tagList)
        try library.save(tagList, at: at(minutes))
    }

    mutating func restrict(_ tags: [TagPath], at minutes: Double) throws {
        var rules = library.rules
        rules.restrictedTags = tags
        try library.save(rules, at: at(minutes))
    }

    func contents(_ file: String) throws -> Data { try Data(contentsOf: folder.appendingPathComponent(file)) }

    func replace(_ file: String, with contents: Data, at time: Date = Date()) throws {
        let url = folder.appendingPathComponent(file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
    }

    /// The library's files but for its cache, by their paths.
    var files: [String: Data] {
        get throws {
            let paths = try FileManager.default.subpathsOfDirectory(atPath: folder.path)
            let files = paths.filter { ($0.hasSuffix(".json") || $0.hasSuffix(".jsonl")) && !$0.contains("/cache/") }
            return Dictionary(uniqueKeysWithValues: try files.map { ($0, try contents($0)) })
        }
    }

    func files(otherThanIn other: DeviceFolder) throws -> Set<String> {
        let (here, there) = (try files, try other.files)
        return Set(here.keys).union(there.keys).filter { here[$0] != there[$0] }
    }

    /// Lets nobody replace a file, or make it, until `body` ends: from the start, or from the moment when the core asks for
    /// the versions of the file `once`.
    func lock(_ file: String, once: String? = nil, _ body: () throws -> Void) throws {
        let file = folder.appendingPathComponent(file)
        let isThere = FileManager.default.fileExists(atPath: file.path)
        let path = (isThere ? file : file.deletingLastPathComponent()).path
        let set: @Sendable (Bool) throws -> Void = {
            try FileManager.default.setAttributes([.immutable: $0], ofItemAtPath: path)
        }
        if let once {
            drive.asked.withLock { $0 = { if $0 == once { try? set(true) } } }
        } else {
            try set(true)
        }
        defer {
            drive.asked.withLock { $0 = { _ in } }
            try? set(false)
        }
        try body()
    }
}

extension TagList {
    /// Adds a tag, with the category that it is in.
    mutating func add(_ tag: TagPath) throws {
        let category = TagPath(names: Array(tag.names.dropLast()))
        if !categories.contains(category) { _ = try addCategory(category.names[0], in: nil) }
        _ = try addTag(tag.names[tag.names.count - 1], in: category)
    }
}

/// What somebody sees who opens a library with these files: the restricted tags of its settings, and the names in the tag
/// list and in the records.
struct Look: Equatable {
    let restrictedTags: [TagPath]
    let restricted: TagSet
    /// By a photo's path, and those in the tag list by an empty text.
    private(set) var names: [String: [TagPath]]

    init(_ files: [String: Data]) throws {
        func object(_ file: String) throws -> JSONObject {
            try files[file].map { try JSONObject(data: $0) } ?? JSONObject()
        }
        restrictedTags = try Settings(json: object(Library.settingsFile)).restrictedTags
        restricted = TagSet(restrictedTags)
        names = ["": try TagList(json: object(Library.tagListFile)).items.map(\.path)]
        for file in files.keys where file.hasSuffix(TagFile.name) {
            for (name, stored) in try TagFile(json: object(file)).records {
                names[file.dropLast(TagFile.name.count) + name] = stored.record.values.tags
            }
        }
    }

    /// Whether all is the same but the order.
    static func == (one: Look, other: Look) -> Bool {
        func set(_ tags: [TagPath]) -> Set<[String]> { Set(tags.map(\.key)) }
        return set(one.restrictedTags) == set(other.restrictedTags)
            && one.names.mapValues(set) == other.names.mapValues(set)
    }

    func hides(_ photo: String) -> Bool { names[photo]?.contains(where: restricted.covers) ?? false }

    /// What shows here, in the middle of a change, and is private: the names that are so at the end, after an update, but
    /// for those that showed at the start at the same place, and the photos that were hidden at the start and are so once
    /// the change is done. `mayShow` is asked for a name and its place.
    func leaks(
        since start: Look, done: Look, until end: Look, mayShow: (TagPath, String) -> Bool = { _, _ in false }
    ) -> [String] {
        func shown(_ look: Look, at place: String) -> [TagPath] {
            (look.names[place] ?? []).filter { !look.restricted.covers($0) }
        }
        let tags = names.keys.flatMap { place in
            shown(self, at: place).without(shown(start, at: place))
                .filter { end.restricted.covers($0) && !mayShow($0, place) }.map { "\($0.text) at \(place)" }
        }
        return tags + names.keys.filter { start.hides($0) && done.hides($0) && !hides($0) }
    }
}
