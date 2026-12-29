import Foundation
import Testing

@testable import PhotocaseCore

/// Three programs have one library open. They change its photos, organize them, undo that, and say which folders are sets,
/// while somebody renames folders in Finder and a drive brings older tag files back as other versions. Each story is told
/// twice, the second time without a word about sets: after each look the records are the same in both, and the sets those
/// that were said last. What happens is drawn by lot from the seed.
@Suite struct SetsByLotTests {
    /// For more stories: `PHOTOCASE_SEEDS=1-1600 swift test --filter SetsByLotTests`.
    @Test func setsChangeNoRecord() async throws {
        let isGiven = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"] != nil
        let seeds = Array(isGiven ? ManyDevicesTests.seeds : 1...32)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let count = min(seeds.count, max(2, ProcessInfo.processInfo.activeProcessorCount - 1))
        let ends = try await withThrowingTaskGroup(of: [SetStory.End].self) { group in
            for part in 0..<count {
                group.addTask {
                    var ends: [SetStory.End] = []
                    for index in stride(from: part, to: seeds.count, by: count) {
                        let folder = root.appendingPathComponent("\(seeds[index])")
                        var story = try SetStory(seed: seeds[index], in: folder)
                        do { try await story.tell() } catch { story.end.problems.append("\(error)") }
                        ends.append(story.end)
                        try FileManager.default.removeItem(at: folder)
                    }
                    return ends
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }.sorted { $0.seed < $1.seed }
        }

        for end in ends.filter({ !$0.problems.isEmpty }).prefix(5) {
            Issue.record("seed \(end.seed): \((end.problems + end.told).joined(separator: "\n"))")
        }
        #expect(ends.count { !$0.problems.isEmpty } == 0)
        // The stories tell something.
        for part in ["sets", "undoes sets", "renames", "runs", "undoes a run", "version"] {
            #expect(ends.contains { $0.told.contains { $0.contains(part) } }, "\(part)")
        }
    }
}

/// One story, in a library that hears of sets, and in one that does not.
private struct SetStory {
    struct End: Sendable {
        let seed: Int
        var problems: [String] = []
        var told: [String] = []
    }

    struct World {
        let folder: DeviceFolder
        var programs: [Library]
        /// The identifiers of the changes, by the numbers of their steps.
        var changes: [Int: String] = [:]
        /// What each tag file held at some moments.
        var past: [String: [Data]] = [:]
    }

    /// What a step said of folders, or where it took one.
    enum Said {
        case values
        case sets([Word])
        /// It says something of both folders where it takes a set along.
        case run(from: String, to: String, sets: [Word])
    }

    /// What a step said of a folder: the other thing than what was so before.
    struct Word {
        let folder: String
        let before: Bool

        var undone: Word { Word(folder: folder, before: !before) }
    }

    static let photos: [PhotoPath] = ["漫畫/一/1.jpg", "漫畫/一/2.jpg", "漫畫/二/3.jpg", "旅行/4.jpg"]
    static let tags: [TagPath] = ["地點|京都", "朋友|阿明"]

    var lot: TinyWorldTests.Lot
    var worlds: [World]
    var end: End
    var number = 0
    /// Where the three folders are now, what was said last of each, and the number of the step that said it.
    var folders = ["漫畫/一", "漫畫/二", "旅行"]
    var isSet: [String: Bool] = [:]
    var words: [String: Int] = [:]
    var said: [Int: Said] = [:]
    let clocks: [Double]

    init(seed: Int, in root: URL) throws {
        var lot = TinyWorldTests.Lot(state: UInt64(seed))
        clocks = (0..<3).map { _ in Double(Int.random(in: -3...3, using: &lot)) }
        worlds = try ["with", "without"].map { name in
            let folder = try DeviceFolder(root.appendingPathComponent(name), Story.all[0], photos: Self.photos)
            let programs = try Story.all.prefix(3).enumerated().map { number, device in
                try Library.open(
                    folder.folder, as: device, cloudDrive: folder.drive,
                    keptIn: root.appendingPathComponent("\(name) \(number)"))
            }
            return World(folder: folder, programs: programs)
        }
        (self.lot, end) = (lot, End(seed: seed))
    }

    mutating func tell() async throws {
        for _ in 0..<Int.random(in: 8...24, using: &lot) {
            number += 1
            try await step()
            if lot.isDrawn(35) { try await look(by: Int.random(in: 0..<3, using: &lot)) }
        }
        for program in 0..<3 { try await look(by: program) }
    }

    private mutating func step() async throws {
        let program = Int.random(in: 0..<3, using: &lot)
        let time = at(100 + Double(number) * 5 + clocks[program])
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<22: try change(program, time)
        case 22..<50: try mark(program, time)
        case 50..<70: try undo(program, time)
        case 70..<80: try await organize(program, time)
        case 80..<88: try rename()
        case 88..<94: keepVersion()
        default: try await look(by: program)
        }
        for index in worlds.indices {
            for (path, contents) in try worlds[index].folder.files where path.hasSuffix(TagFile.name) {
                if worlds[index].past[path]?.last != contents { worlds[index].past[path, default: []].append(contents) }
            }
        }
    }

    private mutating func tell(_ text: String) { end.told.append("\(number) \(text)") }

    /// Where the photos are now.
    private var places: [PhotoPath] {
        zip(Self.photos, [0, 0, 1, 2]).map { PhotoPath(folder: folders[$1], filename: $0.filename) }
    }

    private mutating func change(_ program: Int, _ time: Date) throws {
        let photos = places.filter { _ in lot.isDrawn(50) }
        let (what, tag, number) = (Int.random(in: 0..<4, using: &lot), Self.tags.randomElement(using: &lot)!, number)
        for index in worlds.indices {
            let line = try worlds[index].programs[program].change(photos, at: time) { _, values in
                switch what {
                case 0: values.title = "\(number)"
                case 1: values.rating = values.rating == 0 ? number % 5 + 1 : 0
                case 2: values.description = values.description.isEmpty ? "\(number)" : ""
                default:
                    values.tags = values.tags.contains(tag) ? values.tags.without([tag]) : values.tags + [tag]
                }
            }
            worlds[index].changes[number] = line?.id
        }
        said[number] = .values
        tell("\(program) changes \(photos.map(\.path)): \(["title", "rating", "description", tag.text][what])")
    }

    private mutating func mark(_ program: Int, _ time: Date) throws {
        let (some, areSets) = (folders.filter { _ in lot.isDrawn(60) }, lot.isDrawn(65))
        let new = some.filter { isSet[$0] ?? false != areSets }
        let line = try worlds[0].programs[program].mark(some, asSets: areSets, at: time)
        let marked = line?.sets.map(\.folder) ?? []
        if marked != new { end.problems.append("\(number): marks \(marked), not \(new)") }
        worlds[0].changes[number] = line?.id
        let said = new.map { Word(folder: $0, before: !areSets) }
        if line != nil { self.said[number] = .sets(said) }
        say(said)
        tell("\(program) sets \(some) to \(areSets), new: \(new)")
    }

    /// These are the last words on their folders, also while the photos of one are elsewhere, until another is said.
    private mutating func say(_ said: [Word]) {
        for word in said { (isSet[word.folder], words[word.folder]) = (!word.before, number) }
    }

    private mutating func undo(_ program: Int, _ time: Date) throws {
        guard let step = said.keys.sorted().suffix(6).randomElement(using: &lot), let what = said[step] else { return }
        switch what {
        case .values:
            for index in worlds.indices {
                guard let id = worlds[index].changes[step] else { continue }
                worlds[index].changes[number] = try worlds[index].programs[program].undo(id, at: time).undo?.id
            }
            if worlds[0].changes[number] != nil { said[number] = .values }
            tell("\(program) undoes the values of \(step)")
        case .sets(let marked):
            guard let id = worlds[0].changes[step] else { return }
            let report = try worlds[0].programs[program].undo(id, at: time)
            let left = marked.filter { words[$0.folder] != step || !folders.contains($0.folder) }.map(\.folder)
            let found = report.leftFolders
            if found != left { end.problems.append("\(number): leaves \(found), not \(left)") }
            let back = marked.filter { !left.contains($0.folder) }.map(\.undone)
            if !back.isEmpty { (worlds[0].changes[number], said[number]) = (report.undo?.id, .sets(back)) }
            say(back)
            tell("\(program) undoes sets of \(step), but \(left)")
        case .run(let from, let to, let sets):
            guard let place = folders.firstIndex(of: to) else { return }
            // What is so again by itself is not said, and what somebody said since stays.
            let changed = sets.filter { isSet[$0.folder] ?? false != $0.before }
            let left = changed.filter { words[$0.folder] != step }.map(\.folder)
            for index in worlds.indices {
                guard let id = worlds[index].changes[step] else { continue }
                let report = try worlds[index].programs[program].undo(id, at: time)
                if !report.left.isEmpty { end.problems.append("\(number): world \(index) leaves \(report.left)") }
                let found = report.leftFolders
                if found != (index == 0 ? left : []) { end.problems.append("\(number): leaves \(found), not \(left)") }
                worlds[index].changes[number] = report.undo?.id
            }
            let back = changed.filter { !left.contains($0.folder) }.map(\.undone)
            said[number] = .run(from: to, to: from, sets: back)
            folders[place] = from
            say(back)
            tell("\(program) undoes a run, that of \(step): \(to) to \(from)")
        }
    }

    /// Takes all of a folder to a new one.
    private mutating func organize(_ program: Int, _ time: Date) async throws {
        let place = Int.random(in: 0..<3, using: &lot)
        let (from, to) = (folders[place], "整理/\(number)")
        let items = places.filter { $0.folder == from }.map { ["path": $0.path, "folder": to] }
        let plan = try JSONSerialization.data(withJSONObject: ["items": items])
        let sets = isSet[from] == true ? [Word(folder: from, before: true), Word(folder: to, before: false)] : []
        for index in worlds.indices {
            let report = try await worlds[index].programs[program].organize(by: plan, at: time)
            worlds[index].changes[number] = report.run?.id
            if !report.left.isEmpty { end.problems.append("\(number): world \(index) leaves \(report.left)") }
            let new = index == 0 && !sets.isEmpty ? [to] : []
            if report.newSets != new { end.problems.append("\(number): new sets \(report.newSets), not \(new)") }
        }
        said[number] = .run(from: from, to: to, sets: sets)
        folders[place] = to
        say(sets)
        tell("\(program) runs \(from) to \(to), a set: \(!sets.isEmpty)")
    }

    private mutating func rename() throws {
        let place = Int.random(in: 0..<3, using: &lot)
        let (from, to) = (folders[place], "改名 \(number)")
        for world in worlds {
            let folder = world.folder.folder
            try FileManager.default.moveItem(
                at: folder.appendingPathComponent(from), to: folder.appendingPathComponent(to))
        }
        folders[place] = to
        (isSet[to], isSet[from], words[from]) = (isSet[from], nil, nil)
        tell("Finder renames \(from) to \(to)")
    }

    /// The drive has an older tag file of a folder as another version.
    private mutating func keepVersion() {
        guard let folder = folders.randomElement(using: &lot) else { return }
        let (file, back) = ("\(folder)/\(TagFile.name)", Int.random(in: 1...4, using: &lot))
        for world in worlds {
            guard let past = world.past[file] else { continue }
            world.folder.drive.keep(
                past[max(0, past.count - back)], of: "\(PhotoPath(folder).filename)/\(TagFile.name)")
        }
        tell("a version of \(folder)")
    }

    /// What a program sees after a refresh.
    private mutating func look(by program: Int) async throws {
        var seen: [[String]] = []
        for index in worlds.indices {
            if number.isMultiple(of: 3) {
                try? FileManager.default.removeItem(
                    at: worlds[index].folder.folder.appendingPathComponent("_photocase/cache"))
            }
            let list = try await worlds[index].programs[program].refresh().list
            let sets = index == 0 ? Set(folders.filter { isSet[$0] == true }) : []
            if list.sets != sets { end.problems.append("\(number): world \(index) has \(list.sets), not \(sets)") }
            seen.append(
                try places.map { place in
                    let record = try worlds[index].programs[program].record(of: place)
                    let changed = record?.changed.map { "\($0.timeIntervalSince1970)" } ?? "-"
                    return "\(place.path) \(record.map { "\($0.values)" } ?? "none") \(changed)"
                })
        }
        if seen[0] != seen[1] { end.problems.append("\(number): \(zip(seen[0], seen[1]).filter { $0 != $1 })") }
        tell("\(program) looks")
    }
}
