import Foundation
import Testing

@testable import PhotocaseCore

/// Three devices give two photos tags, texts, stars, and hearts, and undo some of that, often before they have heard of what
/// the others did. The last of them has a version of the app that does not know of hearts. What happens is drawn by lot from
/// the seed. No heart may change what becomes of all else, and each photo has to end with the heart that the logs leave it.
@Suite struct HeartsAmongDevicesTests {
    /// For more: `PHOTOCASE_SEEDS=1-1600 swift test --filter HeartsAmongDevicesTests`.
    private static let seeds =
        ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"] == nil ? 1...40 : ManyDevicesTests.seeds
    private static let parts = 4

    /// With `isByHand`, another program writes into the tag files too, also hearts.
    @Test(arguments: 0..<parts, [false, true])
    func noHeartChangesAnythingElse(part: Int, isByHand: Bool) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "photocase-hearts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for seed in Self.seeds where seed % Self.parts == part {
            let folder = root.appendingPathComponent(String(seed))
            var devices = try HeartsOnDevices(seed: seed, isByHand: isByHand, in: folder)
            try devices.work()
            let story = devices.story.joined(separator: "\n")
            #expect(devices.problems.isEmpty, "seed \(seed): \(devices.problems.joined(separator: "\n"))\n\(story)")
            try FileManager.default.removeItem(at: folder)
        }
    }

    /// Where two clocks are behind, two devices can give a photo the same time: one takes its heart away, and the other, with
    /// the older version, gives it a tag and carries the heart along. The record that is kept can be from either.
    @Test func bringsNoHeartBackWhereTwoDevicesGaveOneTime() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "photocase-hearts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var devices = try HeartsOnDevices(in: root)
        try devices.workAtOneTime()
        #expect(devices.problems.isEmpty, "\(devices.problems)\n\(devices.story.joined(separator: "\n"))")
    }
}

private struct HeartsOnDevices {
    private static let photos: [PhotoPath] = ["1.jpg", "2.jpg"]
    /// The number of the device whose version does not know of hearts.
    private static let older = 2

    private var lot: TinyWorldTests.Lot
    private let isByHand: Bool
    private var devices: [DeviceFolder]
    private var minutes = 100.0
    /// How far the clock of each device is ahead.
    private let offsets: [Double]
    private(set) var problems: [String] = []
    private(set) var story: [String] = []

    init(seed: Int, isByHand: Bool, in root: URL) throws {
        (lot, self.isByHand) = (TinyWorldTests.Lot(state: UInt64(seed)), isByHand)
        offsets = [0, lot.isDrawn(50) ? 0 : 7, lot.isDrawn(50) ? 0 : -7]
        let mac = try DeviceFolder(root.appendingPathComponent("0"), DeviceFolder.mac, photos: Self.photos)
        devices = [mac]
        // Often there is a heart already that the older version carries along.
        if lot.isDrawn(60) { try change(0, what: lot.isDrawn(50) ? 0 : 3) }
        if lot.isDrawn(60) { try change(0) }
        if lot.isDrawn(30) { try change(0) }
        if isByHand, lot.isDrawn(60) { try write(0) }
        try copyToTheOthers(in: root)
    }

    /// One photo has a heart, and the clocks of the two other devices are behind.
    init(in root: URL) throws {
        (lot, isByHand, offsets) = (TinyWorldTests.Lot(state: 1), false, [0, -7, -7])
        devices = [try DeviceFolder(root.appendingPathComponent("0"), DeviceFolder.mac, photos: Self.photos)]
        try change(0, of: [Self.photos[0]], what: 0)
        try copyToTheOthers(in: root)
    }

    private mutating func copyToTheOthers(in root: URL) throws {
        let iPad = Device(id: "33333333-3333-4333-8333-333333333333", name: "iPad")
        for (number, device) in [DeviceFolder.phone, iPad].enumerated() {
            devices.append(try devices[0].copy(to: root.appendingPathComponent(String(number + 1)), as: device))
        }
    }

    mutating func work() throws {
        for _ in 0..<Int.random(in: 4...12, using: &lot) {
            minutes += Double(Int.random(in: 0...5, using: &lot))
            let number = Int.random(in: devices.indices, using: &lot)
            switch Int.random(in: 0..<100, using: &lot) {
            case 0..<45: try change(number)
            case 45..<62: try undo(number)
            case 62..<70 where isByHand: try write(number)
            default: try bring(to: number)
            }
        }
        try end()
    }

    mutating func workAtOneTime() throws {
        try change(1, of: [Self.photos[0]], what: 0)
        try change(Self.older, of: [Self.photos[0]], what: 8)
        try end()
        let times = try DeviceLogs(in: devices[0].open()).lines.flatMap(\.records).map(\.changed)
        if times.count != 3 || Set(times).count != 2 { problems.append("not at one time: \(times)") }
    }

    // MARK: What happens

    /// For a version that does not know of hearts, one is a field of a later version. For this one, so is one of another name.
    private mutating func use(_ number: Int, _ work: (inout Library) throws -> Void) throws {
        if number == Self.older { try rename("favorite", to: "heart", in: devices[number]) }
        devices[number].library = try devices[number].open()
        try work(&devices[number].library)
        if number == Self.older { try rename("heart", to: "favorite", in: devices[number]) }
    }

    private func rename(_ field: String, to other: String, in device: DeviceFolder) throws {
        for (file, contents) in try device.files {
            let text = String(decoding: contents, as: UTF8.self)
            let new = text.replacingOccurrences(of: "\"\(field)\"", with: "\"\(other)\"")
            if new != text { try device.replace(file, with: Data(new.utf8)) }
        }
    }

    private func time(_ number: Int) -> Date { at(minutes + offsets[number]) }

    private mutating func change(_ number: Int, of these: [PhotoPath]? = nil, what: Int? = nil) throws {
        let photos = these ?? (lot.isDrawn(25) ? Self.photos : [Self.photos[Int.random(in: 0...1, using: &lot)]])
        let what = what ?? Int.random(in: number == Self.older ? 5..<12 : 0..<12, using: &lot)
        let edit = edit(what)
        let time = time(number)
        try use(number) { library in try library.change(photos, at: time) { edit(&$1) } }
        story.append(
            "\(number) at \(minutes + offsets[number]) changes \(photos.map(\.path)) \(what): \(try text(number))")
    }

    private mutating func edit(_ what: Int) -> (inout RecordValues) -> Void {
        let rating = Int.random(in: 0...5, using: &lot)
        let title = ["", "清水寺", "夜景"].randomElement(using: &lot) ?? ""
        let tag = (["海邊", "京都", "家人"] as [TagPath]).randomElement(using: &lot) ?? "海邊"
        return { values in
            switch what {
            case 0...2: values.isFavorite.toggle()
            case 3, 4: (values.isFavorite, values.rating) = (!values.isFavorite, rating)
            case 5, 6: values.rating = rating
            case 7: values.title = title
            case 8, 9: values.tags = values.tags.without([tag]) + [tag]
            case 10: values.tags = values.tags.without([tag])
            default: values = RecordValues(favorite: values.favorite)
            }
        }
    }

    private mutating func undo(_ number: Int) throws {
        let lines = try DeviceLogs(in: devices[number].open()).lines
        guard let line = lines.randomElement(using: &lot) else { return }
        let time = time(number)
        try use(number) { try $0.undo(line.id, at: time) }
        story.append(
            "\(number) at \(minutes + offsets[number]) undoes that of \(line.time.timestamp): \(try text(number))")
    }

    /// Another program changes a record, and leaves it its time.
    private mutating func write(_ number: Int) throws {
        let edit = edit(Int.random(in: 0..<12, using: &lot))
        let photo = Self.photos[Int.random(in: 0...1, using: &lot)]
        var file = try tagFile(number)
        var record =
            file[photo.filename]
            ?? StoredRecord(
                Record(filename: photo.filename, size: nil, values: RecordValues(), changed: nil))
        edit(&record.record.values)
        file[photo.filename] = record
        try devices[number].replace(TagFile.name, with: Self.data(file))
        story.append("by hand on \(number) \(photo.path): \(try text(number))")
    }

    /// The drive brings a device some of the files of another one.
    private mutating func bring(to number: Int) throws {
        let from = (number + Int.random(in: 1...2, using: &lot)) % devices.count
        for other in devices.indices where other != number && lot.isDrawn(other == from ? 75 : 35) {
            try copyLog(of: other, to: number)
            story.append("the log of \(other) comes to \(number)")
        }
        if lot.isDrawn(60), let file = try devices[from].files[TagFile.name] {
            try devices[number].replace(TagFile.name, with: file)
            story.append("the tag file of \(from) comes to \(number)")
        }
        if lot.isDrawn(85) { try update(number) }
    }

    private func copyLog(of other: Int, to number: Int) throws {
        let log = devices[other].device.log
        if let contents = try devices[other].files[log] { try devices[number].replace(log, with: contents) }
    }

    // MARK: What has to be

    /// Brings a device up to date, where a version that does not know of hearts has to come to the same in all else.
    private mutating func update(_ number: Int) throws {
        let (new, old) = (try joined(number, withHearts: true), try joined(number, withHearts: false))
        if new != old { problems.append("the older version has it otherwise on \(number): \(old), not \(new)") }
        let logs = try devices[number].files.filter { $0.key.hasSuffix(".jsonl") }
        try use(number) { try $0.bringUpToDate() }
        if try devices[number].files.filter({ $0.key.hasSuffix(".jsonl") }) != logs { problems.append("a line more") }
        story.append("\(number) is up to date: \(try text(number))")
    }

    private struct Outcome: Equatable {
        var values: RecordValues
        let changed: Date?
        let isNone: Bool

        init(_ stored: StoredRecord) {
            (values, changed, isNone) = (stored.record.values, stored.record.changed, stored.saysNone)
        }

        var withoutHeart: Outcome {
            var other = self
            other.values.favorite = nil
            return other
        }
    }

    /// What the photos have once a device is up to date, without their hearts.
    private func joined(_ number: Int, withHearts: Bool) throws -> [String: Outcome] {
        let library = try devices[number].open()
        var lines = try DeviceLogs(in: library).lines
        let folders = try PhotoFolders(in: library)
        if !withHearts {
            for line in lines.indices {
                for entry in lines[line].records.indices {
                    lines[line].records[entry].before.favorite = nil
                    lines[line].records[entry].after.favorite = nil
                }
            }
            for name in folders.folders[""]?.tags.names ?? [] {
                folders.folders[""]?.tags[name]?.record.values.favorite = nil
            }
        }
        var records = UpToDateRecords(folders, lines, restricted: [])
        let changes = records.changesOfAll()
        var outcomes: [String: Outcome] = [:]
        for photo in Self.photos {
            let kept = folders.folders[""]?.tags[photo.filename]
            guard let record = changes.at[photo].map(\.record) ?? kept else { continue }
            outcomes[photo.path] = Outcome(record).withoutHeart
        }
        return outcomes
    }

    /// All files have come to all. Of the tag files the drive keeps one, and it can be any of them.
    private mutating func end() throws {
        for number in devices.indices {
            for other in devices.indices where other != number { try copyLog(of: other, to: number) }
        }
        let lines = try DeviceLogs(in: devices[0].open()).lines
        for file in try devices.compactMap({ try $0.files[TagFile.name] }).shuffled(using: &lot) {
            for number in devices.indices { try devices[number].replace(TagFile.name, with: file) }
            story.append("all have the logs of all, and one tag file: \(try text(0))")
            for number in devices.indices { try update(number) }
            let ends = try outcomes(0)
            if try outcomes(1) != ends { problems.append("the devices do not agree: \(try text(0)); \(try text(1))") }
            for photo in Self.photos where !isByHand {
                let hasHeart = Self.hasHeart(photo, by: lines)
                if hasHeart != (ends[photo.path]?.values.isFavorite == true) {
                    problems.append("\(photo.path) \(hasHeart ? "lost its heart" : "has a heart")")
                }
            }
        }

        let ends = try outcomes(0)
        // Neither version takes back what the other one wrote. The older one can write another heart into a record, and this
        // one puts it right again. What another program wrote, and left the record its time, can go with the next change.
        if let file = try devices[0].files[TagFile.name] { try devices[Self.older].replace(TagFile.name, with: file) }
        try update(Self.older)
        let isKept = try outcomes(Self.older).mapValues(\.withoutHeart) == ends.mapValues(\.withoutHeart)
        if let file = try devices[Self.older].files[TagFile.name] { try devices[0].replace(TagFile.name, with: file) }
        try update(0)
        guard !isByHand else { return }
        if !isKept { problems.append("the older one changes it") }
        if try outcomes(0) != ends { problems.append("it does not stay") }
    }

    /// Whether the last change that gave a photo a heart or took one away, and that is not undone, gave it one.
    private static func hasHeart(_ photo: PhotoPath, by lines: [LoggedChange]) -> Bool {
        let entries = lines.enumerated().flatMap { number, line in
            line.records.filter { $0.photo == photo && ($0.before.favorite ?? $0.after.favorite) != nil }
                .map { (line, number, $0) }
        }.sorted { ($0.2.changed, $0.1) < ($1.2.changed, $1.1) }
        // Of each line, the change to which it goes back, and of each change, whether it is undone.
        var (roots, isUndoing, isUndone) = ([String: String](), [String: Bool](), [String: Bool]())
        for (line, _, _) in entries {
            if let undone = line.undoes {
                roots[line.id] = roots[undone] ?? undone
                isUndoing[line.id] = isUndoing[undone] != true
                isUndone[roots[undone] ?? undone] = isUndoing[line.id]
            } else {
                roots[line.id] = line.id
            }
        }
        let last = entries.last { line, _, entry in
            line.undoes == nil && isUndone[line.id] != true && entry.before.isFavorite != entry.after.isFavorite
        }
        return last?.2.after.isFavorite == true
    }

    private func tagFile(_ number: Int) throws -> TagFile {
        try devices[number].files[TagFile.name].map { try TagFile(json: JSONObject(data: $0)) } ?? TagFile()
    }

    private func outcomes(_ number: Int) throws -> [String: Outcome] {
        Dictionary(uniqueKeysWithValues: try tagFile(number).records.map { ($0.name, Outcome($0.stored)) })
    }

    private func text(_ number: Int) throws -> String {
        try tagFile(number).records.map { name, stored in
            let values = stored.record.values
            let heart = values.favorite.map { $0 ? "♥" : "♡" } ?? ""
            return
                "\(name) \(stored.record.changed?.timestamp.dropFirst(11).prefix(5) ?? "-") \(stored.saysNone ? "none " : "")"
                + "\(heart) \(values.rating) \(values.title) \(values.tags.map(\.text))"
        }.joined(separator: ", ")
    }

    private static func data(_ file: TagFile) throws -> Data {
        Data(JSONValue.object(JSONObject([("records", .array(file.records.map(\.stored.json)))])).text.utf8)
    }
}
