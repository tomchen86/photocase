import Foundation
import Testing

@testable import PhotocaseCore

/// Two or three devices work on one library, each in a folder of its own and with the whole core. They change photos, organize
/// them, and undo what they or others did, and a drive brings what each of them writes to the others file by file, late, and
/// in any order. Some of the photos carry a title and a private tag, which a device can read late. One device can have a later
/// version, which gives each photo that it changes a field that the core does not know. In some stories they also say which
/// folders are sets, which must cost no photo anything. What happens is drawn by lot from the seed.
@Suite struct UndosByLotTests {
    /// For more stories, with their counts: `PHOTOCASE_SEEDS=1-2000 swift test -c release -Xswiftc -enable-testing --filter UndosByLotTests`.
    /// `PHOTOCASE_STORY=1` in front of that tells what happened in each.
    static let seeds: ClosedRange<Int>? = {
        let given = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"]?.split(separator: "-").compactMap { Int($0) }
        return given.map { ($0.first ?? 1)...($0.last ?? 1) }
    }()

    enum Kind: CaseIterable, Sendable {
        /// Each device hears of everything before it does something.
        case inTurn, inTurnWithSets
        case apart, withRuns, withRunsAndSets

        var isInTurn: Bool { self == .inTurn || self == .inTurnWithSets }
        var hasRuns: Bool { self == .withRuns || self == .withRunsAndSets }
        var hasSets: Bool { self == .inTurnWithSets || self == .withRunsAndSets }
    }

    @Test(arguments: Kind.allCases) func nothingIsLostByAnUndo(kind: Kind) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("undos-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try Story.makeStart(in: root)
        let seeds = Array(Self.seeds ?? 1...24)
        let count = min(seeds.count, max(2, ProcessInfo.processInfo.activeProcessorCount - 1))
        let ends = try await withThrowingTaskGroup(of: [Story.End].self) { group in
            for part in 0..<count {
                group.addTask {
                    var ends: [Story.End] = []
                    for index in stride(from: part, to: seeds.count, by: count) {
                        var story = try Story(seed: seeds[index], kind, start, in: root)
                        do { try await story.tell() } catch { story.end.problems.append("\(error)") }
                        ends.append(story.end)
                        try story.remove()
                    }
                    return ends
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }.sorted { $0.seed < $1.seed }
        }

        for end in ends where !end.problems.isEmpty {
            Issue.record("\(kind), seed \(end.seed): \(end.problems.joined(separator: "; "))\n\(end.story)")
        }
        if kind.isInTurn {
            for end in ends where !end.losses.isEmpty {
                Issue.record("\(kind), seed \(end.seed): \(end.losses.keys.sorted())\n\(end.story)")
            }
        }
        let clear = ends.filter { end in end.losses.contains { $0.value && Story.neverClear.contains($0.key) } }
        #expect(clear.map(\.seed) == [], "\(kind): \(clear.first?.story ?? "")")
        guard Self.seeds != nil else { return }
        for loss in Set(ends.flatMap(\.losses.keys)).sorted() {
            let all = ends.filter { $0.losses[loss] != nil }
            let clear = all.filter { $0.losses[loss] == true }.map(\.seed)
            print("COUNT \(kind) | \(loss) | \(all.count) | clear \(clear.count) | \(clear.prefix(12))")
        }
        print("COUNT \(kind) | stories | \(ends.count) | with an undo \(ends.count { $0.hasUndos })")
        if ProcessInfo.processInfo.environment["PHOTOCASE_STORY"] != nil {
            for end in ends { print("STORY \(kind) \(end.seed) \(end.losses)\n\(end.story)") }
        }
    }
}

struct Story {
    /// What became of a story. Of each loss it says whether it is a clear one: every device that changed the photo later had
    /// heard of what is lost. The others are what ADR-0004 decided: the newer record wins as a whole.
    struct End: Sendable {
        let seed: Int
        var problems: [String] = []
        var losses: [String: Bool] = [:]
        var story = ""
        var hasUndos = false
    }

    struct Here {
        var folder: DeviceFolder
        /// In minutes.
        let clock: Double
        var files: [String: Data]
        /// Which of the versions in the drive each file is, but for one that the drive did not take.
        var versions: [String: Int]
        /// Where each photo is here, and which of its moves that is.
        var photos: [(place: PhotoPath, version: Int)]
    }

    static let neverClear: Set<String> = ["a private photo shows", "a field is lost"]
    static let secret: TagPath = "分級|限制級"
    static let tags: [TagPath] = [secret, "地點|京都", "朋友|阿明"]
    static let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg"]
    static let folders = ["旅行", "京都"]
    static let field = "mood"
    static let all = (0..<3).map { Device(id: "\($0)0000000-0000-4000-8000-000000000000", name: "\($0)") }

    let seed: Int
    let kind: UndosByLotTests.Kind
    let folder: URL
    var lot: TinyWorldTests.Lot
    var devices: [Here]
    /// Whether the drive keeps both files where two devices wrote one, or only the one that came last.
    let keepsBoth: Bool
    /// The device with a later version.
    let later: Int?
    /// What the drive has. A file that is gone has no contents.
    var files: [String: (contents: Data?, version: Int)]
    var places: [(place: PhotoPath, version: Int)]
    /// The first photo carries this in its file.
    let carried: RecordValues
    /// The lines that the logs of a device had when it wrote one.
    var knew: [String: Set<String>] = [:]
    /// The field of the later version in each line, by the photo.
    var moods: [(line: String, photo: Int, mood: Int)] = []
    var now = 60.0
    var end: End

    static func makeStart(in root: URL) throws -> DeviceFolder {
        var start = try DeviceFolder(root.appendingPathComponent("start"), all[0], photos: photos)
        try start.save(at: 0) { list in for tag in tags { try list.add(tag) } }
        try start.restrict([secret], at: 10)
        return start
    }

    init(seed: Int, _ kind: UndosByLotTests.Kind, _ start: DeviceFolder, in root: URL) throws {
        var lot = TinyWorldTests.Lot(state: UInt64(seed))
        (self.seed, self.kind, end) = (seed, kind, End(seed: seed))
        let folder = root.appendingPathComponent("\(kind) \(seed)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        (self.folder, keepsBoth) = (folder, lot.isDrawn(50))
        carried =
            lot.isDrawn(60) ? RecordValues(tags: [lot.isDrawn(50) ? Self.secret : Self.tags[1]], title: "自帶") : .init()
        places = Self.photos.map { ($0, 0) }
        let count = Int.random(in: 2...3, using: &lot)
        later = lot.isDrawn(50) ? 0 : nil
        var devices: [Here] = []
        for device in Self.all.prefix(count) {
            var here = try start.copy(to: folder.appendingPathComponent(device.name), as: device)
            here.install = folder.appendingPathComponent("install \(device.name)")
            try here.replace(Self.photos[0].path, with: Self.photo(carrying: carried), at: at(0))
            here.library = try here.open()
            // Without a network, a device cannot read what the photo carries.
            if !kind.isInTurn, lot.isDrawn(50) { here.drive.throwOut(Self.folders.map { "\($0)/1.jpg" }) }
            let files = try here.files
            let clock = kind.isInTurn ? 0 : Double(Int.random(in: -4...4, using: &lot)) + Double(devices.count) / 10
            devices.append(
                Here(folder: here, clock: clock, files: files, versions: files.mapValues { _ in 0 }, photos: places))
        }
        self.devices = devices
        files = devices[0].files.mapValues { ($0, 0) }
        self.lot = lot
    }

    func remove() throws { try FileManager.default.removeItem(at: folder) }

    /// A JPEG that holds nothing but what it carries.
    static func photo(carrying values: RecordValues) -> Data {
        let names = values.tags.map { "<rdf:li>\($0.names.last!)</rdf:li>" }.joined()
        let xmp = """
            http://ns.adobe.com/xap/1.0/\0<x:xmpmeta xmlns:x="adobe:ns:meta/">\
            <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description \
            xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:subject><rdf:Bag>\(names)</rdf:Bag></dc:subject>\
            <dc:title><rdf:Alt><rdf:li xml:lang="x-default">\(values.title)</rdf:li></rdf:Alt></dc:title>\
            </rdf:Description></rdf:RDF></x:xmpmeta>
            """.utf8
        let length = xmp.count + 2
        return Data([0xFF, 0xD8, 0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 255)] + xmp + [0xFF, 0xD9])
    }

    mutating func tell() async throws {
        if kind.isInTurn { try bringAll() }
        for _ in 0..<Int.random(in: 6...22, using: &lot) { try await step() }
        for device in devices { device.folder.drive.throwOut([]) }
        try bringAll()
        try look()
    }

    private mutating func note(_ text: String) { end.story += "  \(text)\n" }

    // MARK: - What happens

    private mutating func step() async throws {
        now += 1
        let device = devices.indices.randomElement(using: &lot)!
        let time = at(now + devices[device].clock)
        if kind.hasSets, lot.isDrawn(35) {
            try mark(on: device, at: time)
            if kind.isInTurn { try bringAll() }
            return
        }
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<30: try change(on: device, at: time)
        case 30..<46: try undo(on: device, at: time)
        case 46..<54 where kind.hasRuns: try await organize(on: device, at: time)
        case 46..<62: try update(device)
        case 62..<66: devices[device].folder.drive.throwOut([])
        default: try bringOne(to: device)
        }
        if kind.isInTurn { try bringAll() }
    }

    private mutating func mark(on device: Int, at time: Date) throws {
        let (folder, areSets) = (Self.folders.randomElement(using: &lot)!, lot.isDrawn(60))
        guard devices[device].photos.contains(where: { $0.place.folder == folder }),
            let line = try devices[device].folder.library.mark([folder], asSets: areSets, at: time)
        else { return }
        try didWrite(line, on: device)
        note("\(time.minutes) \(device) says of \(folder) that it is a set: \(areSets)")
    }

    private mutating func change(on device: Int, at time: Date) throws {
        let number = Self.photos.indices.randomElement(using: &lot)!
        let (place, tag) = (devices[device].photos[number].place, Self.tags.randomElement(using: &lot)!)
        let (what, title, rating) = (Int.random(in: 0..<100, using: &lot), "\(Int(now))", Int(now) % 5 + 1)
        let line = try devices[device].folder.library.change([place], at: time) { _, values in
            switch what {
            case 0..<35: values.title = title
            case 35..<45: values.title = ""
            case 45..<55: values.rating = rating
            default: values.tags = values.tags.contains(tag) ? values.tags.without([tag]) : values.tags + [tag]
            }
        }
        guard let line else { return }
        if device == later { try addField(to: line, on: device) }
        try didWrite(line, on: device)
        let entry = line.records[0]
        note("\(time.minutes) \(device) changes \(place): \(entry.before.short) -> \(entry.after.short)")
    }

    /// The later version states its field in the log and in the record.
    private mutating func addField(to line: LoggedChange, on device: Int) throws {
        let (here, mood) = (devices[device].folder, Int(now))
        let log = here.device.log
        var lines = String(decoding: try here.contents(log), as: UTF8.self).split(separator: "\n").map(String.init)
        var json = try JSONObject(data: Data(lines.removeLast().utf8))
        guard case .array(let records)? = json["records"] else { return }
        json["records"] = .array(
            records.map { record in
                guard case .object(var entry) = record, case .object(var after)? = entry["after"] else { return record }
                after[Self.field] = .number("\(mood)")
                entry["after"] = .object(after)
                return .object(entry)
            })
        lines.append(String(JSONValue.object(json).line.dropLast()))
        try here.replace(log, with: Data((lines.joined(separator: "\n") + "\n").utf8), at: line.time)
        for entry in line.records {
            guard let number = number(of: entry) else { continue }
            moods.append((line.id, number, mood))
            let place = devices[device].photos[number].place
            let file = "\(place.folder)/\(TagFile.name)"
            var json = try JSONObject(data: here.contents(file))
            guard case .array(let records)? = json["records"] else { continue }
            json["records"] = .array(
                records.map { record in
                    guard case .object(var own) = record, own["filename"] == .string(place.filename) else {
                        return record
                    }
                    own[Self.field] = .number("\(mood)")
                    return .object(own)
                })
            try here.replace(file, with: Data(JSONValue.object(json).text.utf8), at: line.time)
        }
    }

    private mutating func undo(on device: Int, at time: Date) throws {
        let lines = try devices[device].folder.library.loggedChanges().filter {
            !$0.records.isEmpty || !$0.moves.isEmpty
        }
        guard let line = lines.suffix(5).randomElement(using: &lot) else { return }
        let report = try devices[device].folder.library.undo(line.id, at: time)
        findPhotos(on: device)
        guard let undo = report.undo else { return }
        end.hasUndos = true
        try didWrite(undo, on: device)
        note(
            "\(time.minutes) \(device) undoes that of \(line.time.minutes) by \(line.device.name)\(line.undoes == nil ? "" : ", an undo"): \(undo.records.map { "\($0.before.short) -> \($0.after.short)" })"
        )
    }

    private mutating func organize(on device: Int, at time: Date) async throws {
        let items = devices[device].photos.map(\.place).filter { _ in lot.isDrawn(60) }.map { place in
            ["path": place.path, "folder": Self.folders.first { $0 != place.folder }!]
        }
        let plan = try JSONSerialization.data(withJSONObject: ["items": items])
        let run = try await devices[device].folder.library.organize(by: plan, at: time, restricted: .everything).run
        findPhotos(on: device)
        guard let run else { return }
        try didWrite(run, on: device)
        note("\(time.minutes) \(device) organizes \(items.map { $0["path"]! })")
    }

    private mutating func update(_ device: Int) throws {
        try devices[device].folder.library.bringUpToDate()
        try didWrite(nil, on: device)
        note("\(device) is brought up to date: \(records(on: device))")
    }

    private func records(on device: Int) -> [String] {
        devices[device].photos.map { photo in
            (try? devices[device].folder.library.record(of: photo.place)).flatMap(\.self).map {
                "\($0.values.short) \($0.changed?.minutes ?? "-")"
            } ?? "none"
        }
    }

    // MARK: - The drive

    /// Passes on what the device wrote.
    private mutating func didWrite(_ line: LoggedChange?, on device: Int) throws {
        if let line { knew[line.id] = Set(try devices[device].folder.library.loggedChanges().map(\.id)) }
        let after = try devices[device].folder.files
        for file in Set(after.keys).union(devices[device].files.keys).sorted()
        where devices[device].files[file] != after[file] {
            devices[device].files[file] = after[file]
            let version = files[file]?.version ?? -1
            // A log is written by its device alone.
            if devices[device].versions[file] ?? -1 == version || !keepsBoth || file.hasSuffix(".jsonl") {
                files[file] = (after[file], version + 1)
                devices[device].versions[file] = version + 1
            } else {
                devices[device].versions[file] = -2
            }
        }
    }

    /// Finds the photos in the device's folder after a run or an undo, and passes on where they are. A run gives a photo the
    /// name `1 (2).jpg` where a record has its own one, and that record's file is missing.
    private mutating func findPhotos(on device: Int) {
        for (number, photo) in devices[device].photos.enumerated() {
            let found = Self.folders.flatMap { folder in
                let files = devices[device].folder.folder.appendingPathComponent(folder)
                return ((try? FileManager.default.contentsOfDirectory(atPath: files.path)) ?? [])
                    .filter { $0.hasPrefix("\(number + 1)") }.map { PhotoPath(folder: folder, filename: $0) }
            }
            if found.count != 1 { end.problems.append("photo \(number + 1) is at \(found.map(\.path))") }
            guard let place = found.first, place != photo.place else { continue }
            places[number] = (place, places[number].version + 1)
            devices[device].photos[number] = places[number]
        }
    }

    private enum Waiting {
        case file(String)
        case photo(Int)
    }

    private func waiting(for device: Int) -> [Waiting] {
        files.filter { devices[device].versions[$0.key] ?? -1 != $0.value.version }.keys.sorted().map { .file($0) }
            + places.indices.filter { devices[device].photos[$0].version != places[$0].version }.map { .photo($0) }
    }

    private mutating func bringOne(to device: Int) throws {
        guard let next = waiting(for: device).randomElement(using: &lot) else { return }
        try bring(next, to: device)
        switch next {
        case .file(let file): note("\(device) gets \(file)")
        case .photo(let number): note("\(device) gets the place of \(number + 1)")
        }
    }

    private mutating func bring(_ next: Waiting, to device: Int) throws {
        let here = devices[device].folder
        switch next {
        case .photo(let number):
            let (from, to) = (devices[device].photos[number].place, places[number].place)
            if from != to {
                let new = here.folder.appendingPathComponent(to.path)
                try FileManager.default.createDirectory(
                    at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: here.folder.appendingPathComponent(from.path), to: new)
            }
            devices[device].photos[number] = places[number]
        case .file(let file):
            let (contents, version) = files[file]!
            if keepsBoth, devices[device].versions[file] == -2, let own = devices[device].files[file], contents != nil {
                here.drive.keep(own, of: file)
            }
            if let contents {
                try here.replace(file, with: contents, at: at(Double(version)))
            } else if devices[device].files[file] != nil {
                try FileManager.default.removeItem(at: here.folder.appendingPathComponent(file))
            }
            devices[device].files[file] = contents
            devices[device].versions[file] = version
        }
    }

    /// Brings everything to every device, in any order, and has each of them brought up to date, until none of them writes
    /// any more.
    private mutating func bringAll() throws {
        for _ in 0..<12 {
            var isDone = true
            for device in devices.indices.shuffled(using: &lot) {
                for next in waiting(for: device).shuffled(using: &lot) { try bring(next, to: device) }
                devices[device].folder.library = try devices[device].folder.open()
                let before = devices[device].files
                try devices[device].folder.library.bringUpToDate()
                try didWrite(nil, on: device)
                if devices[device].files != before { isDone = false }
            }
            if isDone, devices.indices.allSatisfy({ waiting(for: $0).isEmpty }) { return }
        }
        end.problems.append("the devices write in turn, without an end: \(devices.indices.map(records(on:)))")
    }

    // MARK: - What has become of it

    private func number(of entry: LoggedRecord) -> Int? {
        entry.size == 101 ? 1 : 0
    }

    /// Compares what the photos have in the end with what each last change of a value that nobody has undone gave them.
    private mutating func look() throws {
        let library = devices[0].folder.library
        let lines = try library.loggedChanges()
        note("in the end: \(records(on: 0))")
        for device in devices.indices.dropFirst() where devices[device].files != devices[0].files {
            end.problems.append("\(device) has other files than 0")
        }
        for folder in Set(devices[0].photos.map(\.place.folder)).sorted() {
            let said = lines.flatMap(\.sets).filter { $0.folder == folder }.map(\.mark)
            let last = said.max { $1.isNewer(than: $0) }
            // Where nobody ever said anything there can be no tag file.
            let mark = (try? library.readTagFile(in: folder))?.mark
            if mark != last {
                end.problems.append("\(folder): \(String(describing: mark)), not \(String(describing: last))")
            }
        }
        /// Of each line the change to which it goes back, and in how many steps.
        let roots = Dictionary(
            uniqueKeysWithValues: lines.map { line in
                var (root, steps) = (line, 0)
                while let next = root.undoes.flatMap({ id in lines.first { $0.id == id } }) {
                    (root, steps) = (next, steps + 1)
                }
                return (line.id, (change: root.id, steps: steps))
            })
        for number in Self.photos.indices {
            // In the order of the times that they gave the record.
            let entries = lines.flatMap { line in
                line.records.filter { self.number(of: $0) == number }.map { (line: line, entry: $0) }
            }.sorted { $0.entry.changed < $1.entry.changed }
            /// The line that undoes a change: the last of those that go back to it says whether it is undone.
            var undone: [String: LoggedChange] = [:]
            for (line, _) in entries {
                let root = roots[line.id]!
                undone[root.change] = root.steps.isMultiple(of: 2) ? nil : line
            }
            let left = entries.filter { $0.line.undoes == nil && undone[$0.line.id] == nil }
            let record = try library.record(of: devices[0].photos[number].place)?.values ?? RecordValues()
            let first = number == 0 ? carried : RecordValues()

            /// Whether each who changed the photo later had heard of all that was logged about it before. Without a line, whether
            /// each who changed it, or gave it the tag, had heard of one that states what the photo carries: whoever wrote that
            /// had read it. A tag that somebody gives without knowing that the photo has it goes once that is undone.
            func isClear(_ line: LoggedChange?, _ tag: TagPath?) -> Bool {
                guard let line else {
                    let read = entries.filter { $0.entry.before.title == first.title }.map(\.line.id)
                    let givers = entries.filter {
                        [$0.entry.before, $0.entry.after].count { tag.map($0.tags.contains) == true } == 1
                    }
                    return (left + givers).allSatisfy { knew[$0.line.id]?.isDisjoint(with: read) == false }
                }
                let time = entries.last { $0.line.id == line.id }?.entry.changed ?? line.time
                return left.allSatisfy { later in
                    later.entry.changed <= time
                        || knew[later.line.id]?.isSuperset(
                            of: entries.filter { $0.entry.changed < later.entry.changed }.map(\.line.id)) == true
                }
            }
            func lose(_ what: String, _ line: LoggedChange?, _ tag: TagPath? = nil) {
                end.losses[what] = end.losses[what] == true || isClear(line, tag)
            }
            func compare<Value: Equatable>(_ name: String, _ value: (RecordValues) -> Value) {
                let given = left.last { value($0.entry.before) != value($0.entry.after) }
                let (own, wanted) = (value(record), value(given?.entry.after ?? first))
                guard own != wanted else { return }
                let givers = entries.filter {
                    $0.line.undoes == nil && value($0.entry.after) == own && value($0.entry.before) != own
                }
                if own != value(RecordValues()), let undo = givers.last.flatMap({ undone[$0.line.id] }) {
                    lose("an undone \(name) is there again", undo)
                } else {
                    lose(
                        given == nil ? "a \(name) that the photo carries is not read" : "a \(name) is lost", given?.line
                    )
                }
            }
            compare("title") { $0.title }
            compare("rating") { $0.rating }
            for tag in Self.tags {
                let tagged = left.last { $0.entry.before.tags.contains(tag) != $0.entry.after.tags.contains(tag) }
                let isIt = (tagged?.entry.after ?? first).tags.contains(tag)
                guard record.tags.contains(tag) != isIt else { continue }
                if isIt {
                    lose(
                        tagged == nil ? "a tag that the photo carries is not read" : "a tag is lost", tagged?.line, tag)
                    if tag == Self.secret { lose("a private photo shows", tagged?.line, tag) }
                } else {
                    let giver = entries.last {
                        $0.line.undoes == nil && $0.entry.after.tags.contains(tag)
                            && !$0.entry.before.tags.contains(tag)
                    }
                    let undo = giver.flatMap { undone[$0.line.id] }
                    lose(
                        undo == nil ? "a tag that was taken off is there" : "an undone tag is there",
                        undo ?? tagged?.line)
                }
            }
            let given = entries.compactMap { entry in
                moods.first { $0.line == entry.line.id && $0.photo == number }?.mood
            }.last
            // A folder in which no photo ever had a record has no tag file.
            let file = try? devices[0].folder.contents("\(devices[0].photos[number].place.folder)/\(TagFile.name)")
            var mood: JSONValue?
            if case .array(let records)? = try file.map({ try JSONObject(data: $0) })?["records"] {
                for case .object(let own) in records where own["filename"] == .string(Self.photos[number].filename) {
                    mood = own[Self.field]
                }
            }
            if let given, mood != .number("\(given)") {
                end.losses[mood == nil ? "a field is lost" : "a field has an older value"] = mood == nil
            }
        }
    }
}

extension RecordValues {
    fileprivate var short: String {
        "\(title)\(rating == 0 ? "" : "*\(rating)")[\(tags.map { $0 == Story.secret ? "PRIVATE" : $0.names.last! }.joined(separator: " "))]"
    }
}

extension Date {
    /// The minutes after the start of the story.
    fileprivate var minutes: String {
        String(format: "%.1f", (timeIntervalSince1970 - at(0).timeIntervalSince1970) / 60)
    }
}
