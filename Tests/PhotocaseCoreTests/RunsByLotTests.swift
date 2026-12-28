import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// Runs and undos of libraries and plans that are drawn by lot from the seed. Every photo says in its file which one it is,
/// and in the title of its record.
@Suite struct RunsByLotTests {
    /// For more libraries: `PHOTOCASE_SEEDS=1-1000 swift test --filter RunsByLotTests`.
    static let seeds: ClosedRange<Int> = {
        let given = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"]?.split(separator: "-").compactMap { Int($0) }
        return (given?.first ?? 1)...(given?.last ?? 12)
    }()

    static let mac = Device(id: "11111111-1111-4111-8111-111111111111", name: "MacBook")
    static let phone = Device(id: "22222222-2222-4222-8222-222222222222", name: "iPhone")
    static let pad = Device(id: "33333333-3333-4333-8333-333333333333", name: "iPad")

    /// Opens the library at each moment of a run, of its undo, and of the undo of that, as if the Mac had been switched off.
    @Test(arguments: seeds) func loseNothingWhereverTheyAreCutOff(seed: Int) async throws {
        var lot = Lot(state: UInt64(seed))
        let drawn = DrawnLibrary(by: &lot)
        let folder = try drawn.folder()
        let before = try folder.contents().upToDate
        let preview = try await Library.open(folder.url).dryRun(of: drawn.plan, restricted: .everything)
        #expect(try folder.contents() == before, "seed \(seed): a dry run")
        let after = before.after(preview)
        try await expectAllOrNothingWithoutAFile(seed, in: folder, after) {
            try await $0.organize(by: drawn.plan, at: time(10), restricted: .everything).left.map(\.photo)
        }

        var library = try Library.open(folder.url, as: Self.mac)
        let moments = Moments(folder)
        let report = try await library.organize(by: drawn.plan, at: time(10), restricted: .everything) {
            moments.add($0)
        }
        #expect(report.left == [], "seed \(seed)")
        guard let run = report.run else {
            #expect(try folder.contents() == before, "seed \(seed): a run that changes nothing")
            return
        }
        #expect(try folder.contents().differences(from: after) == "", "seed \(seed): the run")
        try await expectAllOrNothingWithoutAFile(seed, in: folder, before) {
            try $0.undo(run.id, at: time(11), onStep: nil).left
        }

        for (index, moment) in moments.kept.enumerated() {
            let note: Comment = "seed \(seed): a run that is cut off before change \(index), \(moment.step)"
            let hasRun = index > 0
            #expect(try moment.folder.contents().strayFiles(from: before, to: after) == [], note)
            try await expectHidden(of: before, in: moment.folder, note)
            if lot.isDrawn(50) {
                try moment.folder.bringUpToDate(as: Self.phone)
                let now = try moment.folder.contents()
                #expect(now.differences(from: before.partly(as: after, now, hasRun: hasRun)) == "", note)
                try moment.folder.bringUpToDate(as: Self.mac)
                #expect(try moment.folder.contents() == now, note)
            }
            guard hasRun else { continue }
            try expectUndone(run.id, in: moment.folder, as: lot.isDrawn(50) ? Self.mac : Self.phone, before, note)
        }

        let undoMoments = Moments(folder)
        let undo = try library.undo(run.id, at: time(11)) { undoMoments.add($0) }
        #expect(undo.left == [], "seed \(seed)")
        #expect(try folder.contents().differences(from: before) == "", "seed \(seed): the undo")
        for (index, moment) in undoMoments.kept.enumerated() {
            let note: Comment = "seed \(seed): an undo that is cut off before change \(index), \(moment.step)"
            #expect(try moment.folder.contents().strayFiles(from: before, to: after) == [], note)
            try await expectHidden(of: before, in: moment.folder, note)
            if lot.isDrawn(50) { try moment.folder.bringUpToDate(as: Self.phone) }
            try expectUndone(run.id, in: moment.folder, as: lot.isDrawn(50) ? Self.mac : Self.phone, before, note)
        }

        let undoID = try #require(undo.undo).id
        let lastMoments = Moments(folder)
        let again = try library.undo(undoID, at: time(12)) { lastMoments.add($0) }
        #expect(again.left == [], "seed \(seed)")
        #expect(try folder.contents().differences(from: after) == "", "seed \(seed): the undo of the undo")
        for (index, moment) in lastMoments.kept.enumerated() {
            let note: Comment = "seed \(seed): the undo of the undo, cut off before change \(index), \(moment.step)"
            #expect(try moment.folder.contents().strayFiles(from: before, to: after) == [], note)
            try await expectHidden(of: before, in: moment.folder, note)
            if lot.isDrawn(50) { try moment.folder.bringUpToDate(as: Self.phone) }
            try expectUndone(undoID, in: moment.folder, as: lot.isDrawn(50) ? Self.mac : Self.phone, after, note)
        }
    }

    /// Runs or undoes something where the drive cannot fetch one of the library's own files, which the device had read before.
    private func expectAllOrNothingWithoutAFile(
        _ seed: Int, in folder: LibraryFolder, _ expected: Contents,
        _ work: (inout Library) async throws -> [PhotoPath]
    ) async throws {
        var lot = Lot(state: UInt64(seed) &+ 3_000_000)
        let (copy, install, drive) = (try LibraryFolder(copyOf: folder), try LibraryFolder(), ForgetfulDrive())
        var library = try Library.open(copy.url, as: Self.mac, cloudDrive: drive, keptIn: install.url)
        try library.bringUpToDate()
        let start = try copy.contents()
        let file = lot.one(of: start.ownFiles.keys.sorted())
        let note: Comment = "seed \(seed): without \(file)"
        drive.throwOut([file], of: copy)
        try copy.allow(false, file)
        var isRefused = false
        do { #expect(try await work(&library) == [], note) } catch LibraryError.notDownloaded(file, _) {
            isRefused = true
        }
        try copy.allow(true, file)
        if isRefused {
            #expect(try copy.contents() == start, note)
            #expect(try await work(&library) == [], note)
        }
        #expect(try copy.contents().differences(from: expected) == "", "seed \(seed): \(isRefused) without \(file)")
    }

    /// Expects that no file of a private item shows, in a listing or in a dry run, also where it is apart from the photo with
    /// the record (PHOTOLIST-38.2), and that the record of every other one is known.
    private func expectHidden(of before: Contents, in folder: LibraryFolder, _ note: Comment) async throws {
        let copy = try LibraryFolder(copyOf: folder)
        var library = try Library.open(copy.url, as: Self.phone)
        let items = try await library.refresh().list.items
        let now = try copy.contents()
        func name(_ place: PhotoPath) -> String { Others.name(in: now.photos[place] ?? Data()) }
        let tagged = Set(now.values.filter { $0.value.tags.contains(DrawnLibrary.restricted) }.map { name($0.key) })
        // In a drawn library, all files with one name in one folder are one item.
        let secret = Set(
            Dictionary(grouping: before.photos) { [$0.key.folder, $0.key.stem] }.values
                .map { $0.map { Others.name(in: $0.value) } }.filter { !tagged.isDisjoint(with: $0) }.joined())
        func isSecret(_ item: PhotoItem) -> Bool {
            item.files.contains { secret.contains(name(PhotoPath(folder: item.photo.folder, filename: $0))) }
        }
        let restricted = library.rules.restrictedTags
        #expect(items.filter { isSecret($0) && !$0.isHidden(by: restricted) }.map(\.photo) == [], note)
        #expect(items.filter { !isSecret($0) && $0.record == .unreadable }.map(\.photo) == [], note)

        let plan = items.filter(isSecret).enumerated().map { ["path": $1.photo.path, "folder": "大阪/\($0)"] }
        guard !plan.isEmpty else { return }
        let data = try JSONSerialization.data(withJSONObject: ["items": plan])
        let preview = try await Library.open(folder.url, as: Self.mac).dryRun(of: data)
        #expect(preview.items.count == plan.count && preview.items.allSatisfy(\.isRestricted), note)
    }

    private func expectUndone(
        _ run: String, in folder: LibraryFolder, as device: Device, _ before: Contents, _ note: Comment
    ) throws {
        var library = try Library.open(folder.url, as: device)
        let isRun = try !library.loggedChanges().contains { $0.id == run && $0.moves.isEmpty }
        let left = try library.undo(run, at: time(13)).left
        #expect(!isRun || left == [], note)
        let now = try folder.contents()
        #expect(now.differences(from: before) == "", note)
        // A run that moves nothing is a change like any other: undone again, it reports what it finds changed.
        #expect(try !isRun || library.undo(run, at: time(14)) == UndoReport(), note)
        try folder.bringUpToDate(as: Self.phone)
        #expect(try folder.contents() == now, note)
    }

    /// The app, other programs, and a drive change the library before some of the steps, and now and then the whole library
    /// goes away at one of them, as a disk that is pulled out. The drive also throws out the library's own files, and what the
    /// Mac remembers of one is often wrong: others change it within the same second, and leave it as long as it was.
    @Test(arguments: seeds) func loseNothingWhateverOthersDoMeanwhile(seed: Int) async throws {
        var lot = Lot(state: UInt64(seed) &+ 1_000_000)
        let drawn = DrawnLibrary(by: &lot)
        let folder = try drawn.folder()
        let before = try folder.contents().upToDate
        let after = before.after(try await Library.open(folder.url).dryRun(of: drawn.plan, restricted: .everything))
        let others = try Others(folder, drawn, lot, after)

        let run = Mutex<String?>(nil)
        var left: [PhotoPath] = []
        do {
            var library = try others.library()
            left = try await library.organize(
                by: drawn.plan, at: time(10), restricted: .everything,
                onStep: { others.act(before: $0, at: time(10)) }, onLogged: { id in run.withLock { $0 = id } }
            ).left.map(\.photo)
        } catch  where others.canStop(by: error) {}
        try others.bringBack()
        let problems =
            try others.halfDone(left, of: after.moves, since: before) + others.problems(left: left, where: after)
        #expect(problems == [], "seed \(seed): a run, and \(others.done)")

        guard let id = run.withLock({ $0 }) else { return }
        let start = try folder.contents()
        left = []
        do {
            var library = try others.library()
            left = try library.undo(id, at: time(11)) { others.act(before: $0, at: time(11)) }.left
        } catch  where others.canStop(by: error) {}
        try others.bringBack()
        let back = after.moves.map { PlannedFile(from: $0.to, to: $0.from) }
        let more = try others.halfDone(left, of: back, since: start) + others.problems(left: left, where: before)
        #expect(more == [], "seed \(seed): its undo, and \(others.done)")
    }

    /// A drive drops tag files that alone said which photos are private. Programs then change photos, and runs and undos move
    /// them. A listing and a dry run take each of them for restricted all the time (PHOTOLIST-37.3, ORGANIZE-19.1).
    @Test(arguments: seeds) func hideEveryPhotoWhoseRecordIsLost(seed: Int) async throws {
        var lot = Lot(state: UInt64(seed) &+ 2_000_000)
        let drawn = DrawnLibrary(by: &lot)
        let (folder, cache) = (try drawn.folder(), try LibraryFolder())
        let (install, drive) = (try LibraryFolder(), ForgetfulDrive())
        var library = try Library.open(folder.url, as: Self.mac, cloudDrive: drive, keptIn: install.url)
        try await library.refresh()
        // Two that are alike to the core can be taken for each other (ADR-0012).
        let secret = drawn.files.filter { file in
            file.values?.tags.contains(DrawnLibrary.restricted) == true
                && drawn.files.filter { $0.size == file.size && $0.modified == file.modified }.count == 1
        }
        let names = Set(secret.map(\.name))
        // The photo list of a device to which none of these have come.
        let other = try LibraryFolder(copyOf: folder)
        for file in secret { try FileManager.default.removeItem(at: other.url(of: file.place)) }
        try other.write(Data("another photo".utf8), to: "z.jpg", modified: time(1))
        try FileManager.default.removeItem(at: other.url.appendingPathComponent(PhotoListCache.folder))
        var stranger = try Library.open(other.url, as: Self.phone)
        try await stranger.refresh()
        let list = try Data(contentsOf: other.url.appendingPathComponent(PhotoListCache.list))
        // Whether it is there, so that only the Mac knows of them (PHOTOLIST-37.3).
        var isStrange = false
        var (done, runs): ([String], [String]) = ([], [])
        for step in 0..<Int.random(in: 3...7, using: &lot) {
            let now = try folder.contents()
            let places = now.photos.keys.sorted { $0.path < $1.path }
            switch step == 0 ? 0 : Int.random(in: 0..<10, using: &lot) {
            case 0, 1:
                for path in Set(places.map(\.folder)).sorted() where lot.isDrawn(60) {
                    try? FileManager.default.removeItem(at: folder.url.appendingPathComponent(TagFile.path(in: path)))
                    done.append("the tag file of '\(path)' is lost")
                }
            case 2, 3:
                let ofSecret = places.filter { names.contains(Others.name(in: now.photos[$0] ?? Data())) }
                let place = lot.one(of: ofSecret.isEmpty || lot.isDrawn(20) ? places : ofSecret)
                try ((now.photos[place] ?? Data()) + Data("edited".utf8)).write(to: folder.url(of: place))
                try FileManager.default.setAttributes(
                    [.modificationDate: time(1 + step)], ofItemAtPath: folder.url(of: place).path)
                done.append("\(place.path) is changed")
            case 4:
                try await library.refresh()
                (isStrange, done) = (false, done + ["a refresh"])
            case 6:
                try list.write(to: folder.url.appendingPathComponent(PhotoListCache.list), options: .atomic)
                (isStrange, done) = (true, done + ["the list of a device that knows none of them"])
            case 5 where !runs.isEmpty:
                done.append("run \(runs.count) is undone")
                try library.undo(runs.removeLast(), at: time(10 + step), onStep: nil)
            default:
                let plan = try JSONSerialization.data(withJSONObject: ["items": Self.moves(of: places, &lot)])
                do {
                    guard let run = try await library.organize(by: plan, at: time(10 + step)).run else { continue }
                    runs.append(run.id)
                    done.append("run \(runs.count): \(run.moves.map { "\($0.from.path) to \($0.to.path)" })")
                } catch is PlanError { continue }
            }
            let away = try folder.contents().ownFiles.keys.sorted().filter { _ in lot.isDrawn(30) }
            drive.throwOut(away + (lot.isDrawn(30) ? [PhotoListCache.list] : []), of: folder)
            done.append("\(away) thrown out")
            let copy = try LibraryFolder(copyOf: folder)
            let found = try copy.contents().photos.filter { names.contains(Others.name(in: $0.value)) }.map(\.key)
            func isShown(_ main: PhotoPath) -> Bool {
                found.contains { $0.folder == main.folder && $0.stem == main.stem }
            }
            var shown: [String] = []
            let all = found.map { place in ["path": place.path, "folder": "大阪"] }
            for item in all {
                // One that is no main file, or that a record could be waiting for, is refused.
                let plan = try JSONSerialization.data(withJSONObject: ["items": [item]])
                let previews = [
                    try? await library.dryRun(of: plan),
                    isStrange ? nil : try? await Library.open(copy.url).dryRun(of: plan),
                ]
                shown += previews.compactMap(\.self).flatMap(\.items).filter { !$0.isRestricted }
                    .map { "\($0.files[0].from.path) in a dry run" }
            }
            guard !isStrange else {
                #expect(shown == [], "seed \(seed): \(done)")
                continue
            }
            var other = try Library.open(copy.url, as: Self.phone)
            let items = try await other.list(.path(""), previews: false, cache: cache.url)
            shown += items.filter { !$0.isRestricted && isShown($0.photo) }.map { "\($0.photo.path) in a listing" }
            #expect(shown == [], "seed \(seed): \(done)")
        }
    }

    private static func moves(of places: [PhotoPath], _ lot: inout Lot) -> [[String: String]] {
        var items: [[String: String]] = []
        for (folder, places) in Dictionary(grouping: places, by: \.folder).sorted(by: { $0.key < $1.key }) {
            let mains = ItemFiles.items(in: folder, names: places.map(\.filename)).map { $0.photo($0.candidates[0]) }
            for main in mains.sorted(by: { $0.path < $1.path }) where lot.isDrawn(60) {
                var item = ["path": main.path, "folder": lot.one(of: ["", "匯入", "旅行", "京都/清水寺"])]
                if lot.isDrawn(40) { item["keywords"] = lot.one(of: ["海邊", "夜景"]) }
                items.append(item)
            }
        }
        return items
    }
}

private func time(_ hour: Int) -> Date { Date(timeIntervalSince1970: 1_798_000_000 + TimeInterval(hour * 3600)) }

/// Numbers that are the same on every run (SplitMix64).
private struct Lot: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var number = state
        number = (number ^ (number >> 30)) &* 0xBF58_476D_1CE4_E5B9
        number = (number ^ (number >> 27)) &* 0x94D0_49BB_1331_11EB
        return number ^ (number >> 31)
    }

    mutating func isDrawn(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &self) < percent }
    mutating func one<Value>(of values: [Value]) -> Value { values[Int.random(in: 0..<values.count, using: &self)] }
}

private struct DrawnLibrary {
    struct File {
        let name: String
        let place: PhotoPath
        let size: Int
        let modified: Date
        var values: RecordValues?

        /// Its name, and as much more as makes the size.
        var data: Data { Data((name + "\n").utf8) + Data(repeating: 0x2E, count: size - name.utf8.count - 1) }
    }

    static let restricted: TagPath = "分級|限制級"
    static let place: TagPath = "地點|京都"

    private(set) var files: [File] = []
    private(set) var plan = Data()
    private var rule = ""
    /// Whether the app wrote the records, with identifiers and a log, or another program did, with neither.
    private var isOfTheApp = false

    init(by lot: inout Lot) {
        for _ in 0..<Int.random(in: 3...7, using: &lot) {
            let folder = lot.one(of: ["", "匯入", "旅行", "匯入/相機"])
            let stem = lot.one(of: ["a", "b", "海邊"])
            let endings = lot.one(of: [["jpg"], ["jpg"], ["HEIC", "MOV"], ["JPG", "CR2"], ["png", "xmp"], ["mp4"]])
            let names = endings.map { "\(stem).\($0)" }
            guard !files.contains(where: { $0.place.folder == folder && $0.place.stem == stem }) else { continue }
            for name in names {
                // Some are alike for the core: of one size, and last modified at the same time.
                let alike = lot.isDrawn(20) ? files.last : nil
                let number = files.count
                var file = File(
                    name: "photo \(number)", place: PhotoPath(folder: folder, filename: name),
                    size: alike?.size ?? 100 + number, modified: alike?.modified ?? time(-number))
                if lot.isDrawn(name.hasSuffix("xmp") || name.hasSuffix("MOV") ? 0 : 60) {
                    let tags = [Self.restricted, Self.place].filter { _ in lot.isDrawn(40) }
                    file.values = RecordValues(tags: tags, title: file.name, rating: Int.random(in: 0...3, using: &lot))
                }
                files.append(file)
            }
        }
        rule = lot.one(of: ["{keywords}", "{keywords} {original}"])

        var items: [[String: Any]] = []
        for folder in Set(files.map(\.place.folder)).sorted() {
            let names = files.map(\.place).filter { $0.folder == folder }.map(\.filename)
            let mains = ItemFiles.items(in: folder, names: names).map { $0.photo($0.candidates[0]) }
            for main in mains.sorted(by: { $0.path < $1.path }) where lot.isDrawn(75) {
                var item: [String: Any] = ["path": main.path]
                if lot.isDrawn(80) {
                    item["folder"] = lot.one(of: ["", "匯入", "旅行", "京都/清水寺", "匯入/新", "匯入/相機"])
                }
                if lot.isDrawn(50) { item["keywords"] = lot.one(of: ["海邊", "夜景", "A"]) }
                if lot.isDrawn(40), let file = files.first(where: { $0.place == main }) {
                    item["title"] = file.name
                    item["rating"] = Int.random(in: 4...5, using: &lot)
                }
                if lot.isDrawn(15) { item["tags"] = lot.one(of: [[], [Self.place.text]]) }
                items.append(item)
            }
        }
        items.shuffle(using: &lot)
        plan = (try? JSONSerialization.data(withJSONObject: ["items": items])) ?? Data()
        isOfTheApp = lot.isDrawn(50)
    }

    /// Makes the library in a new folder.
    func folder() throws -> LibraryFolder {
        let folder = try LibraryFolder()
        var library = try Library.open(folder.url)
        var tags = library.tagList
        try tags.addTags([Self.restricted, Self.place])
        try library.save(tags)
        var rules = library.rules
        (rules.renaming, rules.filenameRule, rules.restrictedTags) = (true, rule, [Self.restricted])
        try library.save(rules)
        for file in files { try folder.write(file.data, to: file.place, modified: file.modified) }
        guard !isOfTheApp else {
            let app = try Library.open(folder.url, as: RunsByLotTests.phone)
            for file in files {
                guard let values = file.values else { continue }
                try app.change([file.place], at: time(8)) { $1 = values }
            }
            return folder
        }
        for (path, files) in Dictionary(grouping: files.filter { $0.values != nil }, by: \.place.folder) {
            var tags = TagFile()
            for file in files {
                let record = Record(
                    filename: file.place.filename, size: file.size, values: file.values ?? RecordValues(),
                    changed: time(8))
                tags[file.place.filename] = StoredRecord(record)
            }
            try tags.write(to: folder.url.appendingPathComponent(TagFile.path(in: path)))
        }
        return folder
    }
}

/// A folder that goes with this value.
private final class LibraryFolder: Sendable {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-lot-\(UUID().uuidString)")

    init(copyOf other: LibraryFolder? = nil) throws {
        if let other {
            try FileManager.default.copyItem(at: other.url, to: url)
        } else {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func url(of place: PhotoPath) -> URL { url.appendingPathComponent(place.path) }

    /// Whether somebody can read a file. The drive cannot fetch one that nobody can read.
    func allow(_ canRead: Bool, _ file: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: canRead ? 0o644 : 0o000], ofItemAtPath: url.appendingPathComponent(file).path)
    }

    /// Writes a new file. Fails where something is there.
    func write(_ data: Data, to place: PhotoPath, modified: Date) throws {
        let file = url(of: place)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
    }

    func bringUpToDate(as device: Device) throws {
        var library = try Library.open(url, as: device)
        try library.bringUpToDate()
    }

    func contents() throws -> Contents {
        var contents = Contents()
        for case let path as String in FileManager.default.enumerator(atPath: url.path) ?? .init() {
            guard !path.hasPrefix("_photocase/cache") else { continue }
            let place = PhotoPath(path)
            guard let data = try? Data(contentsOf: url(of: place)) else {
                if !path.hasPrefix(Library.ownFolder) { contents.folders.insert(path) }
                continue
            }
            if place.filename == TagFile.name {
                contents.records[place.folder] = try TagFile(json: JSONObject(data: data)).records.map(\.stored)
            }
            if place.filename == TagFile.name || path.hasPrefix(Library.ownFolder) {
                contents.ownFiles[path] = data
            } else {
                contents.photos[place] = data
            }
        }
        return contents
    }
}

/// A drive that has thrown some files out, and fetches each of them again for whoever reads it.
private final class ForgetfulDrive: CloudDrive {
    private let away = Mutex<Set<String>>([])

    func throwOut(_ files: [String], of folder: LibraryFolder) {
        away.withLock { $0 = Set(files.map { folder.url.lastPathComponent + "/" + $0 }) }
    }

    func isDownloaded(_ file: URL) -> Bool {
        let path = file.path
        return !away.withLock { $0.contains(where: path.hasSuffix) }
    }
    func otherVersions(of file: URL) -> [FileVersion] { [] }
    func remove(_ versions: [FileVersion], of file: URL) {}
    func download(_ file: URL) {}
}

/// What a library holds.
private struct Contents: Equatable {
    var photos: [PhotoPath: Data] = [:]
    var folders: Set<String> = []
    var ownFiles: [String: Data] = [:]
    var records: [String: [StoredRecord]] = [:]
    /// The values of the records, and the names from before the first run, by the paths of their photos.
    private var expected: (values: [PhotoPath: RecordValues], names: [PhotoPath: String])?

    var values: [PhotoPath: RecordValues] {
        if let expected { return expected.values }
        return inPlaces { $0.record.values == RecordValues() ? nil : $0.record.values }
    }
    var names: [PhotoPath: String] { expected?.names ?? inPlaces(\.originalFilename) }

    private func inPlaces<Value>(_ value: (StoredRecord) -> Value?) -> [PhotoPath: Value] {
        var result: [PhotoPath: Value] = [:]
        for (folder, records) in records {
            for record in records {
                result[PhotoPath(folder: folder, filename: record.record.filename)] = value(record)
            }
        }
        return result
    }

    static func == (one: Contents, other: Contents) -> Bool {
        one.photos == other.photos && one.folders == other.folders && one.ownFiles == other.ownFiles
    }

    /// The library once it is up to date: a raw or a video beside a private photo is private too.
    var upToDate: Contents {
        var (result, values) = (self, values)
        for (folder, places) in Dictionary(grouping: photos.keys, by: \.folder) {
            for item in ItemFiles.items(in: folder, names: places.map(\.filename)) {
                let main = item.photo(item.candidates[0])
                guard main.family != .video, values[main]?.tags.contains(DrawnLibrary.restricted) == true else {
                    continue
                }
                for place in item.files.map(item.photo) where place != main && place.isRawOrVideo {
                    let own = values[place] ?? RecordValues()
                    values[place] = own
                    values[place]?.tags = (own.tags + [DrawnLibrary.restricted]).distinct
                }
            }
        }
        result.expected = (values, names)
        return result
    }

    /// The library as a dry run says that it will be.
    func after(_ preview: OrganizingPreview) -> Contents {
        var (after, values, names) = (self, values, names)
        for item in preview.items {
            for file in item.files where file.from != file.to {
                after.photos[file.to] = after.photos.removeValue(forKey: file.from)
                values[file.to] = values.removeValue(forKey: file.from)
                names[file.to] = names.removeValue(forKey: file.from)
                var folder = file.to.folder
                while !folder.isEmpty {
                    after.folders.insert(folder)
                    folder = PhotoPath(folder).folder
                }
            }
            let main = item.files[0]
            if let after = item.after { values[main.to] = after == RecordValues() ? nil : after }
            if main.from.filename != main.to.filename, names[main.to] == nil { names[main.to] = main.from.filename }
            after.moves += item.files
        }
        after.folders.subtract(preview.removedFolders)
        after.expected = (values, names)
        return after
    }

    /// Where each file of a run was, and where it is after that.
    var moves: [PlannedFile] = []

    /// What the records are after the run was cut off, with the files where they are `now`.
    func partly(as after: Contents, _ now: Contents, hasRun: Bool) -> Contents {
        var (partly, values, names) = (now, values, names)
        for file in hasRun ? after.moves : [] {
            let isMoved = file.from != file.to && now.photos[file.to] != nil
            values[file.from] = nil
            values[isMoved ? file.to : file.from] = after.values[file.to]
            if isMoved { names[file.to] = after.names[file.to] }
        }
        partly.expected = (values, names)
        return partly
    }

    /// The files that are not whole at one of the two places that they have.
    func strayFiles(from before: Contents, to after: Contents) -> [String] {
        let places = Dictionary(grouping: photos.keys) { photos[$0] ?? Data() }
        var strays = before.photos.filter { places[$0.value]?.count != 1 }.map(\.key)
        for (place, data) in photos where before.photos[place] != data && after.photos[place] != data {
            strays.append(place)
        }
        return strays.map(\.path)
    }

    /// Where this is not what was expected, but for the library's own files, or an empty text.
    func differences(from expected: Contents) -> String {
        var texts: [String] = []
        if photos != expected.photos { texts.append("the files are \(photos.keys.map(\.path).sorted())") }
        if folders != expected.folders { texts.append("the folders are \(folders.sorted())") }
        for (place, values) in values where values != expected.values[place] {
            texts.append("\(place.path) has \(values), not \(String(describing: expected.values[place]))")
        }
        for (place, values) in expected.values where self.values[place] == nil {
            texts.append("\(place.path) does not have \(values)")
        }
        if names != expected.names { texts.append("the first names are \(names), not \(expected.names)") }
        return texts.joined(separator: "; ")
    }
}

/// The library before each change of a run or an undo.
private final class Moments: Sendable {
    private let folder: LibraryFolder
    private let moments = Mutex<[(step: OrganizingStep, folder: LibraryFolder)]>([])

    init(_ folder: LibraryFolder) { self.folder = folder }

    var kept: [(step: OrganizingStep, folder: LibraryFolder)] { moments.withLock { $0 } }

    func add(_ step: OrganizingStep) {
        do {
            let copy = try LibraryFolder(copyOf: folder)
            moments.withLock { $0.append((step, copy)) }
        } catch {
            Issue.record(error, "the library cannot be copied")
        }
    }
}

/// What the app, other programs, and a drive do beside a run, and what must be so afterwards.
private final class Others: Sendable {
    private struct Photo {
        var data: Data
        /// How many files there are with these bytes, none once somebody has deleted it.
        var copies = 1
        /// Whether it had a record before the run, or the app gave it one since.
        var hasRecord = false
        /// What the app gave it last, unless somebody has undone a change since.
        var rating: Int?
        /// What the iPad gave it before the run, once its log is here, and nil where something newer can count.
        var earlyRating: Int?
        /// Whether the app has changed its record since, which is then newer than what the iPad says.
        var isChangedLater = false
        /// Whether the run gives it values.
        var isGivenValues = false
        /// Whether another one is like it for the core, or it is not where the run or the undo has put it.
        var isHardToKnow = false
        var isPrivate = false
        var isEdited = false
        /// Which files belong together, or nil for one that came later.
        var item: PhotoPath?
        /// Whether what others did can change what becomes of it.
        var isTouched = false
    }

    private struct State {
        var lot: Lot
        var photos: [String: Photo] = [:]
        var done: [String] = []
        var locked: [PhotoPath] = []
        /// Where these programs have put a file, or have taken the folder away in which one was about to go.
        var filled: Set<PhotoPath> = []
        /// Where a drive has brought the record of a photo that has not come yet.
        var awaited: Set<PhotoPath> = []
        var restricted = [DrawnLibrary.restricted]
        /// Whether a program has changed one of two files that are alike to the core, or a drive has brought an old tag file.
        /// Where both happen, the other file gets the record (ADR-0012).
        var isTwinEdited = false
        var hasOldTagFile = false
        /// Whether the library is not at its place.
        var isGone = false
        /// Whether somebody undoes the run, or has. What came late then counts no more for a photo that the run gave values.
        var isUndone = false
        /// How many lines the run has logged. The second one says what it leaves.
        var lines = 0
        /// What the drive does is drawn from here.
        var ofDrive: Lot
        /// The tag file that the drive cannot fetch until the next step.
        var lacked: String?
        var hasLacked = false
    }

    private let folder: LibraryFolder
    private let first: Contents
    /// Where each file of the run was, and where it goes.
    private let moves: [PlannedFile]
    /// The library of an iPad that is offline since before the run, and that has given each photo a rating.
    private let offline: LibraryFolder
    private let state: Mutex<State>
    private let drive = ForgetfulDrive()
    private let install: LibraryFolder

    /// `after` is what the run makes of the library.
    init(_ folder: LibraryFolder, _ drawn: DrawnLibrary, _ lot: Lot, _ after: Contents) throws {
        (self.folder, moves, offline) = (folder, after.moves, try LibraryFolder(copyOf: folder))
        (first, install) = (try folder.contents(), try LibraryFolder())
        let pad = try Library.open(offline.url, as: RunsByLotTests.pad)
        var state = State(lot: lot, ofDrive: Lot(state: lot.state &+ 4_000_000))
        for file in drawn.files {
            let place = after.moves.first { $0.from == file.place }?.to ?? file.place
            state.photos[file.name] = Photo(
                data: file.data, hasRecord: file.values != nil,
                isGivenValues: first.values[file.place] != after.values[place],
                isHardToKnow: drawn.files.count { $0.size == file.size && $0.modified == file.modified } > 1,
                isPrivate: file.values?.tags.contains(DrawnLibrary.restricted) == true,
                item: PhotoPath(folder: file.place.folder, filename: file.place.stem))
            guard file.place.isNamedAsPhoto else { continue }
            try pad.change([file.place], at: time(9)) {
                ($1.title, $1.rating) = (file.name, Self.earlyRating(of: file))
            }
        }
        self.state = Mutex(state)
    }

    /// Another one than it has.
    private static func earlyRating(of file: DrawnLibrary.File) -> Int { file.values?.rating == 3 ? 2 : 3 }

    var done: [String] { state.withLock { $0.done } }
    var isGone: Bool { state.withLock { $0.isGone } }

    /// The library that the Mac has open.
    func library() throws -> Library {
        try Library.open(folder.url, as: RunsByLotTests.mac, cloudDrive: drive, keptIn: install.url)
    }

    /// Whether a run can end with this error: it has to read a tag file to say what it leaves.
    func canStop(by error: any Error) -> Bool {
        guard case LibraryError.notDownloaded = error else { return isGone }
        return state.withLock { $0.hasLacked }
    }

    /// The drive throws out some of the library's own files, one of which it then cannot fetch.
    private func throwOut(before step: OrganizingStep, _ state: inout State) throws {
        guard state.ofDrive.isDrawn(40) else { return }
        let files = try folder.contents().ownFiles.keys.sorted().filter { _ in state.ofDrive.isDrawn(50) }
        drive.throwOut(files, of: folder)
        state.done.append("\(files) thrown out before \(step)")
        let tagFiles = files.filter { $0.hasSuffix(TagFile.name) }
        guard !tagFiles.isEmpty, state.ofDrive.isDrawn(25) else { return }
        let file = state.ofDrive.one(of: tagFiles)
        try folder.allow(false, file)
        (state.lacked, state.hasLacked) = (file, true)
        for name in state.photos.keys { state.photos[name]?.isTouched = true }
        state.done.append("no \(file) before \(step)")
    }

    private var away: URL { folder.url.appendingPathExtension("away") }

    /// Puts the library back where it was, if it went away. Nothing may have come to its place.
    func bringBack() throws {
        try state.withLock { state in
            if let file = state.lacked { try folder.allow(true, file) }
            state.lacked = nil
            guard state.isGone else { return }
            // Fails where something is there.
            try FileManager.default.moveItem(at: away, to: folder.url)
            state.isGone = false
        }
    }

    func act(before step: OrganizingStep, at time: Date) {
        state.withLock { state in
            if step == .log { state.lines += 1 }
            defer {
                if !state.isGone {
                    do { try throwOut(before: step, &state) } catch { Issue.record(error) }
                }
            }
            if let file = state.lacked, !state.isGone {
                do { try folder.allow(true, file) } catch { Issue.record(error) }
                state.lacked = nil
            }
            // A photo can be for a moment where the record of another one has just come, until the run has seen this.
            let isInBetween = state.awaited.contains { FileManager.default.fileExists(atPath: folder.url(of: $0).path) }
            guard !state.isGone, !isInBetween, state.lot.isDrawn(20) else { return }
            do {
                if state.lot.isDrawn(8) {
                    // Where a run breaks off, each file can be at either place.
                    try FileManager.default.moveItem(at: folder.url, to: away)
                    state.isGone = true
                    for name in state.photos.keys { state.photos[name]?.isTouched = true }
                    state.done.append("the library is gone before \(step)")
                    return
                }
                let what = try act(before: step, at: time.addingTimeInterval(1), &state)
                if let what { state.done.append("\(what) before \(step)") }
            } catch CocoaError.fileWriteFileExists, CocoaError.fileWriteNoPermission, CocoaError.fileNoSuchFile {
                // Another one did something to this place already.
            } catch {
                Issue.record(error)
            }
        }
    }

    static func name(in data: Data) -> String {
        String(decoding: data.prefix { $0 != 0x0A }, as: UTF8.self)
    }

    private func act(before step: OrganizingStep, at time: Date, _ state: inout State) throws -> String? {
        let now = try folder.contents()
        let places = now.photos.keys.sorted { $0.path < $1.path }
        guard !places.isEmpty else { return nil }
        let place = state.lot.one(of: places)
        let name = Self.name(in: now.photos[place] ?? Data())
        let isPhoto = place.isNamedAsPhoto
        // The place that the step is about, or another one.
        var target = PhotoPath(
            folder: state.lot.one(of: ["", "匯入", "旅行"]), filename: state.lot.one(of: ["c.jpg", "a.jpg"]))
        if case .move(_, let to) = step, state.lot.isDrawn(70) { target = to }
        var app = try Library.open(folder.url, as: RunsByLotTests.phone)
        /// Everything that these programs do to a file can change what becomes of its whole item, and what they put at a
        /// place, what becomes of the item that is to get this name.
        func touch(_ place: PhotoPath?) {
            guard let place else { return }
            func hasItsName(_ other: PhotoPath) -> Bool {
                FileName.key(other.folder) == FileName.key(place.folder)
                    && FileName.key(other.stem) == FileName.key(place.stem)
            }
            let names = now.photos.filter { hasItsName($0.key) }.values.map(Self.name)
            let others = moves.filter { hasItsName($0.from) || hasItsName($0.to) }.map(\.from)
            let items = Set(names.compactMap { state.photos[$0]?.item }).union(
                others.map { PhotoPath(folder: $0.folder, filename: $0.stem) })
            for (name, photo) in state.photos where photo.item.map(items.contains) == true {
                state.photos[name]?.isTouched = true
            }
        }

        /// Whether somebody has moved a photo in Finder whose record has not come along yet.
        func hasLeftItsRecord(_ place: PhotoPath) -> Bool {
            let records = now.records[place.folder] ?? []
            return place.folder == "存檔" && !records.contains { $0.record.filename == place.filename }
                && state.photos[Self.name(in: now.photos[place] ?? Data())]?.hasRecord == true
        }

        /// Whether nothing but the log of the iPad says something of a photo. What another program does to the file before the
        /// next update can then keep this from it, as with any photo that has no record yet.
        func isOnlyInALog(_ place: PhotoPath) -> Bool {
            state.photos[name]?.earlyRating != nil
                && now.records[place.folder]?.contains { $0.record.filename == place.filename } != true
        }

        switch Int.random(in: 0..<16, using: &state.lot) {
        case 0, 1:
            try app.bringUpToDate()
            return "an update"
        case 2:
            guard isPhoto else { return nil }
            let isPrivate = state.lot.isDrawn(30)
            let tag = state.restricted[state.restricted.count - 1]
            var rating = 0
            try app.change([place], at: time) { _, values in
                values.title = name
                rating = values.rating == 1 ? 2 : 1
                values.rating = rating
                if isPrivate { values.tags.append(tag) }
            }
            touch(place)
            state.photos[name]?.hasRecord = true
            state.photos[name]?.isChangedLater = true
            state.photos[name]?.rating = rating
            if isPrivate { state.photos[name]?.isPrivate = true }
            return "a change of \(name) at \(place.path)"
        case 3:
            guard !state.awaited.contains(target) else { return nil }
            let new = "new \(state.done.count)"
            let data = Data((new + "\n" + String(repeating: ".", count: 300)).utf8)
            try folder.write(data, to: target, modified: time)
            state.photos[new] = Photo(data: data, isTouched: true)
            state.filled.insert(target)
            touch(target)
            return "\(new) at \(target.path)"
        case 4:
            guard let data = now.photos[place], let modified = FileStamp(of: folder.url(of: place))?.modified,
                PhotoFormat(filename: place.filename) == PhotoFormat(filename: target.filename),
                !state.awaited.contains(target), !isOnlyInALog(place)
            else { return nil }
            try folder.write(data, to: target, modified: Date(timeIntervalSince1970: TimeInterval(modified)))
            state.photos[name]?.copies += 1
            state.photos[name]?.isHardToKnow = true
            state.filled.insert(target)
            touch(place)
            touch(target)
            return "a copy of \(name) at \(target.path)"
        case 5:
            // Of two files that are alike to the core, the one that is left can get the record of the other (ADR-0012).
            let stamps = places.compactMap { FileStamp(of: folder.url(of: $0)) }
            guard state.photos[name]?.copies == 1, let own = FileStamp(of: folder.url(of: place)),
                stamps.filter({ own.isSame(as: $0) }).count == 1
            else { return nil }
            try FileManager.default.removeItem(at: folder.url(of: place))
            state.photos[name]?.copies = 0
            touch(place)
            return "\(name) deleted at \(place.path)"
        case 6:
            let stamps = places.compactMap { FileStamp(of: folder.url(of: $0)) }
            guard state.photos[name]?.copies == 1, let data = state.photos[name]?.data,
                let own = FileStamp(of: folder.url(of: place))
            else { return nil }
            // It keeps its record where that says how many files are alike. Else one of these gets it (ADR-0012). One that
            // was moved in Finder since the last update loses it.
            let twins = stamps.filter { own.isSame(as: $0) }.count - 1
            let record = now.records[place.folder]?.first { $0.record.filename == place.filename }
            guard twins == 0 || twins <= record?.stated.copies ?? 0 && !state.hasOldTagFile, !hasLeftItsRecord(place),
                !isOnlyInALog(place)
            else { return nil }
            let new = folder.url.appendingPathComponent(".new")
            try (data + Data("edited".utf8)).write(to: new)
            guard rename(new.path, folder.url(of: place).path) == 0 else {
                try FileManager.default.removeItem(at: new)
                return nil
            }
            state.photos[name]?.data = data + Data("edited".utf8)
            state.photos[name]?.isEdited = true
            state.photos[name]?.isHardToKnow = true
            if twins > 0 { state.isTwinEdited = true }
            touch(place)
            return "\(name) edited at \(place.path)"
        case 7:
            guard state.locked.isEmpty else { return nil }
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: folder.url(of: place).path)
            state.locked.append(place)
            touch(place)
            return "\(place.path) locked"
        case 8:
            // The drive brings a tag file as it was before the run.
            guard
                let (path, data) = first.ownFiles.filter({ $0.key.hasSuffix("/" + TagFile.name) }).min(by: {
                    $0.key < $1.key
                })
            else { return nil }
            let file = folder.url.appendingPathComponent(path)
            guard now.ownFiles[path] != nil, !state.isTwinEdited else { return nil }
            try data.write(to: file, options: .atomic)
            state.hasOldTagFile = true
            state.awaited = state.awaited.filter { TagFile.path(in: $0.folder) != path }
            for name in state.photos.keys { state.photos[name]?.isTouched = true }
            return "the old \(path)"
        case 9:
            // Somebody moves it in Finder to where no plan moves anything. One that is alike can then be taken for it, and
            // one that a program has changed before the last update has lost its record (ADR-0012).
            let stamps = places.compactMap { FileStamp(of: folder.url(of: $0)) }
            guard state.photos[name]?.copies == 1, state.photos[name]?.isEdited == false,
                let own = FileStamp(of: folder.url(of: place)), stamps.filter({ own.isSame(as: $0) }).count == 1,
                !isOnlyInALog(place)
            else { return nil }
            state.photos[name]?.isHardToKnow = true
            let new = PhotoPath(folder: "存檔", filename: place.filename)
            try FileManager.default.createDirectory(
                at: folder.url.appendingPathComponent(new.folder), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: folder.url(of: place), to: folder.url(of: new))
            touch(place)
            return "\(name) moved from \(place.path) to \(new.path)"
        case 10:
            // Somebody removes a folder that holds no photo any more, with the tag file in it, but not with the record of one
            // that was moved in Finder.
            let empty = now.folders.filter { folder in
                !places.contains { $0.folder == folder || $0.folder.hasPrefix(folder + "/") }
            }
            guard let path = empty.min(), !places.contains(where: { hasLeftItsRecord($0) }) else { return nil }
            try FileManager.default.removeItem(at: folder.url.appendingPathComponent(path))
            state.awaited = state.awaited.filter { $0.folder != path && !$0.folder.hasPrefix(path + "/") }
            if case .move(let from, let to) = step {
                touch(from)
                if to.folder == path || to.folder.hasPrefix(path + "/") { state.filled.insert(to) }
            }
            return "the empty folder \(path) removed"
        case 11:
            // The drive brings the record of a photo that has not come yet. An older version of the core states no identifier.
            guard case .move(let from, let to) = step, PhotoPath.isFilename(to.filename), now.photos[to] == nil else {
                return nil
            }
            let path = TagFile.path(in: to.folder)
            var tags = try now.ownFiles[path].map { try TagFile(json: JSONObject(data: $0)) } ?? TagFile()
            guard tags[to.filename] == nil else { return nil }
            var record = StoredRecord(
                Record(filename: to.filename, size: 7, values: RecordValues(title: "awaited"), changed: time))
            if state.lot.isDrawn(50) {
                let stamp = FileStamp(size: 7, modified: time.wholeSecond)
                record.modified = stamp.modified
                record.stated.photo = PhotoIdentifier(place: to, stamp: stamp).text
            }
            tags[to.filename] = record
            try tags.write(to: folder.url.appendingPathComponent(path))
            state.awaited.insert(to)
            state.filled.insert(to)
            touch(from)
            return "the record of a photo that has not come at \(to.path)"
        case 12:
            // The user undoes in the app what is not even done.
            guard let last = try app.loggedChanges().last(where: { !$0.moves.isEmpty }) else { return nil }
            state.filled.formUnion(try app.undo(last.id, at: time).undo?.moves.map(\.to) ?? [])
            for name in state.photos.keys {
                state.photos[name]?.isTouched = true
                state.photos[name]?.rating = nil
                state.photos[name]?.earlyRating = nil
            }
            state.isUndone = true
            return "an undo"
        case 13, 14:
            // The drive brings the log of the iPad, and not its tag files. What comes once a run has said what it leaves is
            // older than that, and does not count.
            let log = "_photocase/logs/\(RunsByLotTests.pad.id)"
            if case .removeFolder = step { return nil }
            guard step != .log, !now.ownFiles.keys.contains(where: { $0.hasPrefix(log) }) else { return nil }
            try FileManager.default.copyItem(
                at: offline.url.appendingPathComponent(log), to: folder.url.appendingPathComponent(log))
            let given = try offline.contents()
            for (place, data) in given.photos {
                let name = Self.name(in: data)
                guard let photo = state.photos[name] else { continue }
                state.photos[name]?.isTouched = true
                guard !photo.isHardToKnow, !photo.isChangedLater,
                    !((state.isUndone || state.lines > 1) && photo.isGivenValues)
                else { continue }
                state.photos[name]?.earlyRating = given.values[place]?.rating
                // An undo gives one that the run gave values those from before the run, which can be none.
                if place.isNamedAsPhoto, !photo.isGivenValues { state.photos[name]?.hasRecord = true }
            }
            return "the log of the iPad"
        default:
            guard state.restricted.count == 1 else { return nil }
            var tags = app.tagList
            try tags.rename(state.restricted[0], to: "R18")
            try app.save(tags, at: time)
            state.restricted.append("分級|R18")
            // The records with this tag follow it.
            for (name, photo) in state.photos where photo.isPrivate || photo.isGivenValues {
                state.photos[name]?.isChangedLater = true
                // Such a change states all values as they are by the logs. Those of a run that is logged are newer than what
                // the iPad did, and stay in it where the run then leaves the photo (RECORDS-42.1).
                if photo.isGivenValues, step != .log { state.photos[name]?.earlyRating = nil }
            }
            for (place, data) in now.photos where state.photos[Self.name(in: data)]?.isPrivate == true { touch(place) }
            return "another name for the restricted tag"
        }
    }

    /// What was reported as left and was moved all the same, though nothing kept it from going back (ORGANIZE-9.1).
    /// `start` is the library from before these moves.
    func halfDone(_ left: [PhotoPath], of moves: [PlannedFile], since start: Contents) throws -> [String] {
        try state.withLock { state in
            let now = try folder.contents()
            let halfDone = moves.filter { file in
                guard file.from != file.to, now.photos[file.from] == nil, let there = now.photos[file.to],
                    let old = start.photos[file.from], Self.name(in: old) == Self.name(in: there)
                else { return false }
                return left.contains { $0.folder == file.from.folder && $0.stem == file.from.stem }
                    && !state.locked.contains(file.to) && state.filled.isDisjoint(with: [file.from, file.to])
            }
            return halfDone.map { "\($0.from.path) was left, and is at \($0.to.path)" }
        }
    }

    /// Lets go of everything, brings the library up to date, and says what is wrong with it. `expected` is what it would
    /// hold if nobody had done anything.
    func problems(left: [PhotoPath], where expected: Contents) throws -> [String] {
        try state.withLock { state in
            for (place, _) in try folder.contents().photos {
                try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: folder.url(of: place).path)
            }
            (state.locked, state.filled) = ([], [])
            try folder.bringUpToDate(as: RunsByLotTests.phone)
            let now = try folder.contents()
            try folder.bringUpToDate(as: RunsByLotTests.mac)
            var problems = try folder.contents() == now ? [] : ["a second update changes the library"]

            if !state.isUndone {
                // What the run gave a photo is newer than what the iPad did, unless it left the item.
                let items = Set(left.map { PhotoPath(folder: $0.folder, filename: $0.stem) })
                for (name, photo) in state.photos where photo.isGivenValues && photo.item.map(items.contains) != true {
                    state.photos[name]?.earlyRating = nil
                }
                state.isUndone = true
            }
            let places = Dictionary(grouping: now.photos.keys) { now.photos[$0] ?? Data() }
            for (name, photo) in state.photos.sorted(by: { $0.key < $1.key }) {
                let found = places[photo.data] ?? []
                if found.count != photo.copies { problems.append("\(name) is at \(found.map(\.path))") }
                let values = found.compactMap { now.values[$0] }
                if photo.copies > 0, photo.hasRecord, !values.contains(where: { $0.title == name }) {
                    problems.append("\(name) at \(found.map(\.path)) has lost its record")
                }
                let given = photo.rating ?? (photo.isHardToKnow ? nil : photo.earlyRating)
                if photo.copies > 0, let rating = given, !values.contains(where: { $0.rating == rating }) {
                    problems.append("\(name) at \(found.map(\.path)) has lost the rating \(rating)")
                }
                // A copy that somebody made of the file alone has no record, as beside no run.
                if photo.isPrivate, photo.copies > 0,
                    !found.contains(where: {
                        now.values[$0].map { TagSet($0.tags).contains(any: state.restricted) } ?? false
                    })
                {
                    problems.append("\(name) at \(found.map(\.path)) is no longer private")
                }
                if !photo.isTouched, let place = found.first {
                    let before = expected.photos.first { $0.value == photo.data }?.key
                    if place != before { problems.append("\(name) is at \(place.path), not \(before?.path ?? "")") }
                    if now.values[place] != before.flatMap({ expected.values[$0] }) {
                        problems.append("\(name) has \(String(describing: now.values[place]))")
                    }
                    if left.contains(place) { problems.append("\(name) is reported") }
                }
            }
            for place in state.awaited where now.photos[place] != nil || now.values[place]?.title != "awaited" {
                problems.append("the record that waits at \(place.path) is lost")
            }
            for (place, values) in now.values where !values.title.isEmpty {
                if let data = now.photos[place], Self.name(in: data) != values.title {
                    problems.append("\(Self.name(in: data)) at \(place.path) has the record of \(values.title)")
                }
            }
            if Set(now.photos.values) != Set(state.photos.values.filter { $0.copies > 0 }.map(\.data)) {
                problems.append("other files are there: \(now.photos.keys.map(\.path).sorted())")
            }
            return problems
        }
    }
}

extension TagSet {
    fileprivate func contains(any tags: [TagPath]) -> Bool { tags.contains(where: contains) }
}
