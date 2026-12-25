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

    /// Opens the library at each moment of a run, of its undo, and of the undo of that, as if the Mac had been switched off.
    @Test(arguments: seeds) func loseNothingWhereverTheyAreCutOff(seed: Int) async throws {
        var lot = Lot(state: UInt64(seed))
        let drawn = DrawnLibrary(by: &lot)
        let folder = try drawn.folder()
        let before = try folder.contents()
        let preview = try await Library.open(folder.url).dryRun(of: drawn.plan, restricted: .everything)
        #expect(try folder.contents() == before, "seed \(seed): a dry run")
        let after = before.after(preview)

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

        for (index, moment) in moments.kept.enumerated() {
            let note: Comment = "seed \(seed): a run that is cut off before change \(index), \(moment.step)"
            let hasRun = index > 0
            #expect(try moment.folder.contents().strayFiles(from: before, to: after) == [], note)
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
            if lot.isDrawn(50) { try moment.folder.bringUpToDate(as: Self.phone) }
            try expectUndone(run.id, in: moment.folder, as: lot.isDrawn(50) ? Self.mac : Self.phone, before, note)
        }

        let again = try library.undo(try #require(undo.undo).id, at: time(12), onStep: nil)
        #expect(again.left == [], "seed \(seed)")
        #expect(try folder.contents().differences(from: after) == "", "seed \(seed): the undo of the undo")
    }

    private func expectUndone(
        _ run: String, in folder: LibraryFolder, as device: Device, _ before: Contents, _ note: Comment
    ) throws {
        var library = try Library.open(folder.url, as: device)
        #expect(try library.undo(run, at: time(13)).left == [], note)
        let now = try folder.contents()
        #expect(now.differences(from: before) == "", note)
        #expect(try library.undo(run, at: time(14)) == UndoReport(), note)
        try folder.bringUpToDate(as: Self.phone)
        #expect(try folder.contents() == now, note)
    }

    /// The app, other programs, and a drive change the library before some of the steps.
    @Test(arguments: seeds) func loseNothingWhateverOthersDoMeanwhile(seed: Int) async throws {
        var lot = Lot(state: UInt64(seed) &+ 1_000_000)
        let drawn = DrawnLibrary(by: &lot)
        let folder = try drawn.folder()
        let before = try folder.contents()
        let after = before.after(try await Library.open(folder.url).dryRun(of: drawn.plan, restricted: .everything))
        let others = Others(folder, drawn, lot)

        var library = try Library.open(folder.url, as: Self.mac)
        let report = try await library.organize(by: drawn.plan, at: time(10), restricted: .everything) {
            others.act(before: $0, at: time(10))
        }
        let problems = try others.problems(left: report.left.map(\.photo), where: after)
        #expect(problems == [], "seed \(seed): a run, and \(others.done)")
        guard let run = report.run else { return }
        let undo = try library.undo(run.id, at: time(11)) { others.act(before: $0, at: time(11)) }
        let more = try others.problems(left: undo.left, where: before)
        #expect(more == [], "seed \(seed): its undo, and \(others.done)")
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
    private var moves: [PlannedFile] = []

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
        var isPrivate = false
        /// Whether what others did can change what becomes of it.
        var isTouched = false
    }

    private struct State {
        var lot: Lot
        var photos: [String: Photo] = [:]
        var done: [String] = []
        var locked: [PhotoPath] = []
        var readOnly: [String] = []
        var restricted = [DrawnLibrary.restricted]
    }

    private let folder: LibraryFolder
    private let first: Contents
    private let state: Mutex<State>

    init(_ folder: LibraryFolder, _ drawn: DrawnLibrary, _ lot: Lot) {
        self.folder = folder
        first = (try? folder.contents()) ?? Contents()
        var state = State(lot: lot)
        for file in drawn.files {
            state.photos[file.name] = Photo(
                data: file.data, hasRecord: file.values != nil,
                isPrivate: file.values?.tags.contains(DrawnLibrary.restricted) == true)
        }
        self.state = Mutex(state)
    }

    var done: [String] { state.withLock { $0.done } }

    func act(before step: OrganizingStep, at time: Date) {
        state.withLock { state in
            guard state.lot.isDrawn(20) else { return }
            do {
                let what = try act(before: step, at: time.addingTimeInterval(1), &state)
                if let what { state.done.append("\(what) before \(step)") }
            } catch CocoaError.fileWriteFileExists, CocoaError.fileWriteNoPermission, CocoaError.fileNoSuchFile {
                // Another one did something to this place already.
            } catch {
                Issue.record(error)
            }
        }
    }

    private static func name(in data: Data) -> String {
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
        /// Everything that these programs do to an item can change what becomes of all its files.
        func touch(_ place: PhotoPath) {
            for (other, data) in now.photos where other.folder == place.folder && other.stem == place.stem {
                state.photos[Self.name(in: data)]?.isTouched = true
            }
        }

        switch Int.random(in: 0..<10, using: &state.lot) {
        case 0, 1:
            try app.bringUpToDate()
            return "an update"
        case 2:
            guard isPhoto else { return nil }
            let isPrivate = state.lot.isDrawn(30)
            let tag = state.restricted[state.restricted.count - 1]
            try app.change([place], at: time) { _, values in
                values.title = name
                values.rating = values.rating == 1 ? 2 : 1
                if isPrivate { values.tags.append(tag) }
            }
            touch(place)
            state.photos[name]?.hasRecord = true
            if isPrivate { state.photos[name]?.isPrivate = true }
            return "a change of \(name) at \(place.path)"
        case 3:
            let new = "new \(state.done.count)"
            let data = Data((new + "\n" + String(repeating: ".", count: 300)).utf8)
            try folder.write(data, to: target, modified: time)
            state.photos[new] = Photo(data: data, isTouched: true)
            touch(target)
            return "\(new) at \(target.path)"
        case 4:
            guard let data = now.photos[place], let modified = FileStamp(of: folder.url(of: place))?.modified,
                PhotoFormat(filename: place.filename) == PhotoFormat(filename: target.filename)
            else { return nil }
            try folder.write(data, to: target, modified: Date(timeIntervalSince1970: TimeInterval(modified)))
            state.photos[name]?.copies += 1
            touch(place)
            touch(target)
            return "a copy of \(name) at \(target.path)"
        case 5:
            guard state.photos[name]?.copies == 1 else { return nil }
            try FileManager.default.removeItem(at: folder.url(of: place))
            state.photos[name]?.copies = 0
            touch(place)
            return "\(name) deleted at \(place.path)"
        case 6:
            guard state.photos[name]?.copies == 1, let data = state.photos[name]?.data else { return nil }
            let new = folder.url.appendingPathComponent(".new")
            try (data + Data("edited".utf8)).write(to: new)
            guard rename(new.path, folder.url(of: place).path) == 0 else {
                try FileManager.default.removeItem(at: new)
                return nil
            }
            state.photos[name]?.data = data + Data("edited".utf8)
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
            guard now.ownFiles[path] != nil else { return nil }
            try data.write(to: file, options: .atomic)
            for name in state.photos.keys { state.photos[name]?.isTouched = true }
            return "the old \(path)"
        default:
            guard state.restricted.count == 1 else { return nil }
            var tags = app.tagList
            try tags.rename(state.restricted[0], to: "R18")
            try app.save(tags, at: time)
            state.restricted.append("分級|R18")
            for (name, photo) in state.photos where photo.isPrivate { state.photos[name]?.isTouched = true }
            return "another name for the restricted tag"
        }
    }

    /// Lets go of everything, brings the library up to date, and says what is wrong with it. `expected` is what it would
    /// hold if nobody had done anything.
    func problems(left: [PhotoPath], where expected: Contents) throws -> [String] {
        try state.withLock { state in
            for (place, _) in try folder.contents().photos {
                try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: folder.url(of: place).path)
            }
            state.locked = []
            try folder.bringUpToDate(as: RunsByLotTests.phone)
            let now = try folder.contents()
            try folder.bringUpToDate(as: RunsByLotTests.mac)
            var problems = try folder.contents() == now ? [] : ["a second update changes the library"]

            let places = Dictionary(grouping: now.photos.keys) { now.photos[$0] ?? Data() }
            for (name, photo) in state.photos.sorted(by: { $0.key < $1.key }) {
                let found = places[photo.data] ?? []
                if found.count != photo.copies { problems.append("\(name) is at \(found.map(\.path))") }
                let values = found.compactMap { now.values[$0] }
                if photo.copies > 0, photo.hasRecord, !values.contains(where: { $0.title == name }) {
                    problems.append("\(name) at \(found.map(\.path)) has lost its record")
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
