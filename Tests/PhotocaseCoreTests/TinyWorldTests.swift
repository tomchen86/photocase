import Foundation
import Testing

@testable import PhotocaseCore

/// Few photos that no size or time makes alike, two folders, and names that put them into one item or not. They come and go,
/// their records too, and a person changes some. What has to be hidden is told by which photo each file is, and not by its path.
@Suite struct TinyWorldTests {
    struct Lot: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var number = state
            number = (number ^ (number >> 30)) &* 0xBF58_476D_1CE4_E5B9
            number = (number ^ (number >> 27)) &* 0x94D0_49BB_1331_11EB
            return number ^ (number >> 31)
        }
        mutating func isDrawn(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &self) < percent }
    }
    struct Failure: Sendable { var seed: Int, kind: String, story: [String], steps: Int }

    /// For more: `PHOTOCASE_SEEDS=1-60000 swift test -c release -Xswiftc -enable-testing --filter TinyWorldTests`.
    /// Of those, 28590, 49314, 53593, and 56944 fail, by a limit of the photo list: a public JPEG with a record from before
    /// takes the path of a private one, or of the one beside a private raw, and shows with the raw that is there.
    @Test func noPhotoShowsWhosePrivateRecordIsLost() async throws {
        let isGiven = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"] != nil
        let lines = await Self.worlds(isGiven ? ManyDevicesTests.seeds : 1...2000, try KnownFilesTests().noThumbnails())
        #expect(lines.count == 1, "\(lines.joined(separator: "\n"))")
    }

    static let secret: TagPath = "分級|限制級"
    static let kinds = ["jpg", "jpg", "cr2", "cr2", "mov"]

    struct World {
        var lot: Lot
        let thumbnails: Thumbnails
        var places: [PhotoPath?]
        /// What the tag file has for the photo at its place.
        var records: [StoredRecord?]
        var isPrivate: [Bool]
        /// Records that stay where the photo was.
        var left: [PhotoPath: StoredRecord] = [:]
        var time = 1_000.0
        var last: StoredPhotoList?
        /// The records as the last refresh found them, by the photo.
        var known: [Bool]
        /// The photos whose private record is lost, each with the main files of the items that have or had it, and the change
        /// of each that says nothing.
        var lost: [Int: [Int: Double]] = [:]
        var mains: [Int: Int] = [:]
        /// What was at the path of a photo whose record is lost, and can be it, changed.
        var standIns: [Int: Set<Int>] = [:]
        var lastPlaces: [Int: PhotoPath] = [:]
        var story: [String] = []
        var problems: [String] = []

        func stamp(_ number: Int) -> FileStamp { FileStamp(size: 10 + number, modified: 1_000 * (number + 1)) }
        func changed(_ number: Int) -> Double { records[number]?.record.changed?.timeIntervalSince1970 ?? 0 }
        func text(_ number: Int) -> String {
            let name = ["J", "K", "R", "X", "M"][number]
            let record = records[number].map { r in
                "[\(r.record.values.tags.contains(TinyWorldTests.secret) ? "PRIVATE" : "public")\(r.record.changed.map { " \(Int($0.timeIntervalSince1970))" } ?? "")]"
            }
            return "\(name)\(isPrivate[number] ? "*" : "") \(places[number]?.path ?? "-") \(record ?? "")"
        }

        func record(_ tags: [TagPath], _ number: Int, changed: Double? = nil) -> StoredRecord {
            var record = StoredRecord(
                Record(
                    filename: "", size: nil, values: RecordValues(tags: tags),
                    changed: changed.map { Date(timeIntervalSince1970: $0) }))
            record.stated.photo =
                PhotoIdentifier(place: PhotoPath(folder: "丁", filename: "\(number).jpg"), stamp: stamp(number)).text
            return record
        }

        init(seed: Int, thumbnails: Thumbnails) {
            lot = Lot(state: UInt64(seed))
            self.thumbnails = thumbnails
            let count = TinyWorldTests.kinds.count
            places = Array(repeating: nil, count: count)
            records = Array(repeating: nil, count: count)
            isPrivate = Array(repeating: false, count: count)
            known = Array(repeating: false, count: count)
            isPrivate[lot.isDrawn(50) ? 0 : 2] = true
            for number in 0..<count where number == 0 || number == 2 || lot.isDrawn(50) {
                places[number] = number == 0 ? "甲/a.jpg" : number == 2 ? "甲/a.cr2" : freePlace(number)
                if isPrivate[number] {
                    records[number] = record([TinyWorldTests.secret], number, changed: lot.isDrawn(20) ? 500 : nil)
                } else if lot.isDrawn(40) {
                    records[number] = record(["地點|京都"], number, changed: lot.isDrawn(50) ? 600 : nil)
                }
            }
        }

        mutating func freePlace(_ number: Int) -> PhotoPath? {
            var free: [PhotoPath] = []
            for folder in ["甲", "乙"] {
                for name in ["a", "b"] {
                    let place = PhotoPath(folder: folder, filename: "\(name).\(TinyWorldTests.kinds[number])")
                    if !places.contains(place) { free.append(place) }
                }
            }
            return free.randomElement(using: &lot)
        }

        mutating func step() {
            let number = Int.random(in: 0..<places.count, using: &lot)
            time += 10
            switch Int.random(in: 0..<100, using: &lot) {
            case 0..<40:  // It goes elsewhere, comes, or goes, with its record or without.
                let stays = lot.isDrawn(10)
                if stays, let place = places[number], let record = records[number] { left[place] = record }
                let isThere = places[number] != nil
                places[number] = isThere && lot.isDrawn(25) ? nil : freePlace(number)
                if stays || lot.isDrawn(50) || places[number] == nil && lot.isDrawn(50) { records[number] = nil }
                story.append("  \(isThere ? "move" : "come") \(text(number))\(stays ? ", its record stays" : "")")
            case 40..<60:  // A person changes it.
                guard places[number] != nil else { return }
                if let record = records[number] {
                    records[number] = self.record(record.record.values.tags, number, changed: time)
                } else {
                    // Whoever gives a photo another record says that it is not private.
                    gaveUp.insert(number)
                    records[number] = record(["地點|京都"], number, changed: time)
                }
                story.append("  change \(text(number))")
            case 60..<80:
                records[number] = nil
                story.append("  lose \(text(number))")
            case 80..<90:
                if isPrivate[number] { records[number] = record([TinyWorldTests.secret], number) }
                gaveUp.remove(number)
                story.append("  give back \(text(number))")
            default:
                left = [:]
            }
            for place in places.compactMap(\.self) { left[place] = nil }
        }

        /// The photos that a person said since the last refresh are not private.
        var gaveUp: Set<Int> = []

        mutating func refresh() -> Bool {
            // What no refresh has seen is lost with the record.
            for number in gaveUp where places[number] != nil && records[number] != nil { isPrivate[number] = false }
            gaveUp = []
            let there = places.indices.filter { places[$0] != nil }
            let listing = Dictionary(grouping: there) { places[$0]!.folder }.mapValues { numbers in
                Dictionary(uniqueKeysWithValues: numbers.map { (places[$0]!.filename, stamp($0)) })
            }
            var tags = listing.mapValues { _ in TagFile() }
            for (place, record) in left { tags[place.folder, default: TagFile()][place.filename] = record }
            for number in there {
                if let record = records[number] { tags[places[number]!.folder]![places[number]!.filename] = record }
            }
            let items = listing.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
            guard !items.isEmpty else { return false }
            let list = StoredPhotoList(
                items: items.map { MainFile(photo: $0.photo($0.candidates[0]), files: $0.files) },
                files: KnownFiles(listing, last: last, thumbnails: thumbnails) { _ in false },
                records: RecordsNow(tags: tags, reported: [], restricted: [TinyWorldTests.secret], moves: []),
                after: last,
                and: nil,
                isUnlisted: { _ in false }, mayGetRecord: { _ in false })
            // The items, by the photos.
            var main: [Int: Int] = [:]
            var (isHidden, isUnknown): (Set<Int>, Set<Int>) = ([], [])
            for folder in list.folders {
                for item in folder.items {
                    let files = item.files.compactMap { name in
                        there.first { places[$0] == PhotoPath(folder: folder.path, filename: name) }
                    }
                    let its = there.first { places[$0] == PhotoPath(folder: folder.path, filename: item.main) }!
                    for file in files { main[file] = its }
                    if item.recordIsUnreadable == true { isUnknown.insert(its) }
                    let tags = (item.record?.tags ?? []) + (item.otherTags ?? [])
                    if item.recordIsUnreadable == true || tags.contains(TinyWorldTests.secret.text) {
                        isHidden.formUnion(files)
                    }
                }
            }
            // What is lost now, and which items that concerns.
            var now: [Int: [Int: Double]] = [:]
            var standInsNow: [Int: Set<Int>] = [:]
            for photo in places.indices where isPrivate[photo] {
                let isFound =
                    records[photo] != nil && places[photo] != nil
                    || left.values.contains {
                        $0.stated.photo == record([], photo).stated.photo
                    }
                guard !isFound, known[photo] || lost[photo] != nil else { continue }
                var since: [Int: Double] = [:]
                func add(_ main: Int, _ time: Double) { since[main] = max(since[main] ?? 0, time) }
                let (before, here) = (mains[photo], main[photo])
                for (item, time) in lost[photo] ?? [:] {
                    guard let its = main[item] else { continue }
                    let isNew = here == its && before != item
                    add(its, its == item && !isNew ? time : changed(its))
                }
                if lost[photo] == nil, let before, before != photo, let its = main[before] { add(its, changed(its)) }
                if before == photo {
                    for (other, its) in mains where its == photo && other != photo {
                        if let its = main[other], its != photo { add(its, changed(its)) }
                    }
                }
                if let here, here != photo, since[here] == nil { add(here, changed(here)) }
                var stands = standIns[photo] ?? []
                if lost[photo] == nil, let path = lastPlaces[photo] {
                    stands.formUnion(there.filter { places[$0] == path && $0 != photo })
                }
                let all = stands.filter { places[$0] != nil }
                stands = all.filter { changed($0) == 0 }
                // Nobody is there to remember it, or the file at its path has a record of its own, which is the last found there.
                if here == nil, stands.isEmpty, since.isEmpty || !all.isEmpty { continue }
                now[photo] = since
                (standIns[photo], standInsNow[photo]) = (stands, stands)
            }
            story.append(
                "refresh " + there.map(text).joined(separator: ", ")
                    + (left.isEmpty ? "" : ", left \(left.keys.map(\.path))"))
            story.append("   hidden \(isHidden.sorted()) unknown \(isUnknown.sorted()) lost \(now)")
            for (photo, since) in now {
                if main[photo] == photo, !isHidden.contains(photo) { problems.append("SHOWS the photo \(photo)") }
                for (item, time) in since where changed(item) <= time && !isHidden.contains(item) {
                    problems.append("SHOWS \(item), which \(main[photo] == item ? "has" : "had") \(photo)")
                }
            }
            for item in isUnknown {
                let isRight = now.contains { photo, since in
                    item == photo || since[item].map { changed(item) <= $0 } == true
                }
                // A record that is not private can be lost too, and a photo at the path of a lost one can be it.
                if !isRight, now.isEmpty, !isAnyLost { problems.append("HIDES \(item) for nothing") }
            }
            for photo in places.indices {
                if places[photo] != nil {
                    known[photo] = records[photo] != nil
                } else if now[photo] == nil {
                    known[photo] = false
                }
                if records[photo] != nil, !isPrivate[photo] { wasPublic.insert(photo) }
            }
            (lost, mains, last, standIns) = (now, main, list, standInsNow)
            for photo in places.indices { lastPlaces[photo] = places[photo] }
            return true
        }
        var wasPublic: Set<Int> = []
        /// Whether a record that is not private is lost, or a private one that nobody remembers, by these rules.
        var isAnyLost: Bool {
            places.indices.contains {
                (records[$0] == nil || places[$0] == nil) && (wasPublic.contains($0) || known[$0] || isPrivate[$0])
            }
        }

        mutating func run() -> String? {
            _ = refresh()
            for _ in 0..<Int.random(in: 2...9, using: &lot) {
                for _ in 0..<Int.random(in: 1...2, using: &lot) { step() }
                guard refresh() else { return nil }
                if let problem = problems.first { return problem }
            }
            // Whatever is hidden shows once a person has changed it.
            for number in places.indices where places[number] != nil {
                time += 10
                isPrivate[number] = false
                records[number] = record(["地點|京都"], number, changed: time)
            }
            left = [:]
            story.append("  a person changes all")
            _ = refresh()
            if last?.folders.contains(where: { $0.items.contains { $0.recordIsUnreadable == true } }) == true {
                return "HIDES for good"
            }
            return problems.first
        }
    }

    static func worlds(_ seeds: ClosedRange<Int>, _ thumbnails: Thumbnails, limit: Int = 3) async -> [String] {
        let width = 6
        var failures: [Failure] = []
        await withTaskGroup(of: [Failure].self) { group in
            for part in 0..<width {
                group.addTask {
                    var result: [Failure] = []
                    for seed in seeds where seed % width == part {
                        var world = World(seed: seed, thumbnails: thumbnails)
                        guard let problem = world.run() else { continue }
                        let kind = problem.filter { !$0.isNumber }
                        result.append(Failure(seed: seed, kind: kind, story: world.story, steps: world.story.count))
                    }
                    return result
                }
            }
            for await part in group { failures += part }
        }
        var lines = ["TINY \(seeds): \(failures.count) failed"]
        for (kind, all) in Dictionary(grouping: failures, by: \.kind).sorted(by: { $0.value.count > $1.value.count }) {
            lines.append("TINYKIND \(all.count) \(kind)")
            for one in all.sorted(by: { ($0.steps, $0.seed) < ($1.steps, $1.seed) }).prefix(limit) {
                lines.append("TINYSEED \(one.seed) \(one.kind)")
                lines += one.story.map { "    " + $0 }
            }
        }
        return lines
    }
}
