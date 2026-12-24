import Foundation
import Testing

@testable import PhotocaseCore

/// Two or three devices work on one library, and a cloud drive brings what one of them does to the others file by file, in
/// any order. What happens is drawn by lot from the seed. All of it is in memory, with the functions by which the core
/// finds out which file each photo is and what that changes in the tag files.
@Suite struct ManyDevicesTests {
    /// For more libraries: `PHOTOCASE_SEEDS=1-100000 swift test --filter ManyDevicesTests`.
    @Test func devicesAgreeAndNoPhotoLosesWhatItWasGiven() throws {
        let given = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"]?.split(separator: "-").compactMap { Int($0) }
        for seed in (given?.first ?? 1)...(given?.last ?? 300) {
            var library = LibraryOfDevices(seed: seed)
            let problems = try library.problems()
            #expect(problems.isEmpty, "seed \(seed): \(problems.joined(separator: "; "))")
        }
    }
}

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
}

private struct Photo: Equatable {
    var place: PhotoPath
    var stamp: FileStamp
}

/// What really happened to a photo, which the core has to find out.
private struct Truth {
    /// The photos that were alike at some time, of one size and with times that are the same, have one number.
    var alike: Int
    /// What the photo carries in its file.
    var carried: TagPath?
    /// The tags that it was given, and whether the restricted one was among them. Nobody takes that one off.
    var tags: Set<TagPath> = []
    var isPrivate = false
    /// The time of the last change that a device made to it, and the rating that this gave it, or nil where two devices
    /// did so at one time.
    var last: (changed: Date, rating: Int?)?
    /// How many lines of each device's log somebody has to have to know all that was written about it.
    var lines: [Int: Int] = [:]
    /// Every place where it has been, and every size and time that it has had.
    var places: Set<PhotoPath>
    var stamps: [FileStamp]
    var isMoved = false
    /// Whether another program has changed it.
    var isChanged = false
    var hasKeptItsTime = false
    /// Whether a device wrote or took a record of it when it did not have the photo's file as it is in the drive.
    var isWrittenTooEarly = false
    /// Whether ADR-0012 names what happened to it as a case in which the core can take it for another one.
    var isUnclear = false
}

private struct LibraryOfDevices {
    /// What a drive does with the tag file that a device wrote before it had the last one of another device.
    enum Drive: CaseIterable { case keepsBoth, keepsLast, keepsFirst }

    struct Device {
        var photos: [Int: Photo] = [:]
        var tagFiles: [String: TagFile] = [:]
        /// Which of the versions in the drive each of these is.
        var versions: [String: Int] = [:]
        /// How many lines of each device's log are here.
        var lines: [Int]
        let cutsTimes: Bool
        let clock: TimeInterval
        let changesMade = ChangesMade()
    }

    enum Item {
        case photo(Int)
        case tagFile(String)
        case log(Int)
    }

    static let folders = ["", "匯入", "旅行"]
    static let restricted: TagPath = "分級|限制級"
    static let tags: [TagPath] = ["地點|京都", "地點|東京", "人物|家人"]

    var lot: Lot
    let drive: Drive
    /// Not every library has all that makes photos hard to tell from each other.
    let hasAlikePhotos: Bool
    let hasOtherPrograms: Bool
    let hasDeletedPhotos: Bool
    var photos: [Photo?] = []
    var tagFiles: [String: TagFile] = [:]
    var versions: [String: Int] = [:]
    var lines: [[LoggedChange]]
    var devices: [Device]
    var truth: [Truth] = []
    /// The folders of whose tag file there were two versions. One of them can have been the only one to have the record of
    /// a photo, or to say how another program changed it.
    var foldersWithTwoVersions: Set<String> = []
    /// The minutes that have passed.
    var now = 0

    init(seed: Int) {
        var lot = Lot(state: UInt64(seed))
        drive = Drive.allCases.randomElement(using: &lot)!
        (hasAlikePhotos, hasOtherPrograms, hasDeletedPhotos) = (lot.isDrawn(50), lot.isDrawn(50), lot.isDrawn(30))
        let count = Int.random(in: 2...3, using: &lot)
        lines = Array(repeating: [], count: count)
        devices = (0..<count).map { number in
            Device(
                lines: Array(repeating: 0, count: count), cutsTimes: lot.isDrawn(15),
                clock: TimeInterval(Int.random(in: -20...20, using: &lot) * 60 + number * 7))
        }
        self.lot = lot
    }

    /// What is wrong once something has happened many times and every device then has every file.
    mutating func problems() throws -> [String] {
        for _ in 0..<4 { add(on: 0) }
        for _ in 0..<Int.random(in: 5...40, using: &lot) { try step() }
        var problems: [String] = []

        for device in devices.indices { bringAll(to: device) }
        if devices.allSatisfy({ !$0.cutsTimes }) {
            let results = try devices.indices.map { text(of: try update(on: $0, writing: false)) }
            if Set(results).count > 1 { problems.append("the devices do not come to the same result") }
        }
        var rounds = 0
        while try devices.indices.contains(where: { try bringAndUpdate($0) }) {
            rounds += 1
            if rounds == 100 {
                problems.append("the devices write in turn, without an end")
                break
            }
        }

        var owners: [String: Int] = [:]
        for (number, photo) in photos.enumerated() {
            guard let photo else { continue }
            let record = tagFiles[photo.place.folder]?[photo.place.filename]
            let (truth, tags) = (truth[number], Set(record?.record.values.tags ?? []))
            if let identifier = record?.stated.photo, let other = owners.updateValue(number, forKey: identifier) {
                problems.append("\(other) and \(number) have one identifier")
            }
            guard !isUnclear(number) else { continue }
            let given = self.truth.filter { $0.alike == truth.alike }.reduce(Set<TagPath>()) { $0.union($1.tags) }
            if !tags.isSubset(of: given) { problems.append("\(number) has tags that nobody gave it: \(tags)") }
            if truth.isPrivate, !tags.contains(Self.restricted) { problems.append("\(number) lost its restricted tag") }
            if let last = truth.last,
                record?.record.changed != last.changed
                    || last.rating.map({ $0 != record?.record.values.rating }) == true
            {
                problems.append("\(number) does not have its last change")
            }
        }
        return problems
    }

    /// Whether the core cannot be sure which file a photo is, or can take one for it that was at one of its places. Where a
    /// device cuts times, the time that it states for a photo can be just that of another one of the same burst.
    private func isUnclear(_ number: Int) -> Bool {
        let cutsTimes = devices.contains(where: \.cutsTimes)
        return truth.indices.contains { other in
            let truth = truth[other]
            let isOne =
                truth.isUnclear || photos[other] == nil
                || truth.isChanged
                    && (truth.isWrittenTooEarly || truth.places.contains { foldersWithTwoVersions.contains($0.folder) })
                || (truth.isMoved || truth.isChanged || cutsTimes) && isAlikeAnother(other)
            return isOne
                && (other == number || truth.alike == self.truth[number].alike
                    || !truth.places.isDisjoint(with: self.truth[number].places))
        }
    }

    // MARK: - What happens

    private mutating func step() throws {
        now += 1
        let device = devices.indices.randomElement(using: &lot)!
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<15: try update(on: device)
        case 15..<30: try edit(on: device)
        case 30..<42: move(on: device)
        case 42..<48: try run(on: device)
        case 48..<52: add(on: device)
        case 52..<56 where hasAlikePhotos: copy(on: device)
        case 56..<64 where hasOtherPrograms: changeFile(on: device)
        case 64..<66 where hasDeletedPhotos: delete(on: device)
        default: if let item = waiting(for: device).randomElement(using: &lot) { bring(item, to: device) }
        }
    }

    private mutating func photo(on device: Int) -> (number: Int, photo: Photo)? {
        let here = devices[device].photos.keys.filter { photos[$0] != nil }.sorted()
        return here.randomElement(using: &lot).map { ($0, devices[device].photos[$0]!) }
    }

    /// A place that no photo has, on this device or in the drive.
    private mutating func freePlace(on device: Int) -> PhotoPath {
        let taken = Set(photos.compactMap { $0?.place } + devices[device].photos.values.map(\.place))
        return Self.folders.flatMap { folder in
            (1...photos.count + 3).map { PhotoPath(folder: folder, filename: "IMG_\($0).jpg") }
        }
        .filter { !taken.contains($0) }.prefix(12).randomElement(using: &lot)!
    }

    /// A new photo, sometimes one of a burst with another one.
    private mutating func add(on device: Int) {
        let place = freePlace(on: device)
        var stamp = FileStamp(size: [1000, 2000].randomElement(using: &lot)!, modified: 1_780_000_000 + now * 60)
        // Far from that of every other photo: the check would not know that two of them are alike by chance.
        stamp.modified += photos.count * 100
        var alike = photos.count
        if hasAlikePhotos, lot.isDrawn(25), let (other, photo) = photo(on: device) {
            stamp = photo.stamp
            stamp.modified += Int.random(in: 0...2, using: &lot)
            alike = truth[other].alike
        }
        let carried = lot.isDrawn(30) ? Self.tags[2] : nil
        truth.append(
            Truth(
                alike: alike, carried: carried, tags: Set([carried].compactMap(\.self)), places: [place],
                stamps: [stamp]))
        put(Photo(place: place, stamp: stamp), as: photos.count, on: device)
    }

    private mutating func copy(on device: Int) {
        guard let (other, photo) = photo(on: device) else { return }
        let place = freePlace(on: device)
        truth.append(
            Truth(
                alike: truth[other].alike, carried: truth[other].carried, tags: truth[other].tags, places: [place],
                stamps: [photo.stamp]))
        put(Photo(place: place, stamp: photo.stamp), as: photos.count, on: device)
    }

    private mutating func put(_ photo: Photo, as number: Int, on device: Int) {
        photos.append(photo)
        devices[device].photos[number] = seen(photo, on: device)
    }

    /// Somebody moves a photo in Finder.
    private mutating func move(on device: Int) {
        guard let (number, _) = photo(on: device) else { return }
        willMove(number, on: device)
        moveFile(number, to: freePlace(on: device), on: device)
    }

    private mutating func moveFile(_ number: Int, to place: PhotoPath, on device: Int) {
        photos[number]?.place = place
        devices[device].photos[number]?.place = place
        truth[number].places.insert(place)
    }

    /// A photo is moved before the library knows how another program changed it, or where that left it its time.
    private mutating func willMove(_ number: Int, on device: Int) {
        truth[number].isMoved = true
        if truth[number].hasKeptItsTime || truth[number].isChanged && !isUpToDate(number, on: device) {
            truth[number].isUnclear = true
        }
    }

    private func isAlikeAnother(_ number: Int) -> Bool {
        truth.indices.contains { $0 != number && truth[$0].alike == truth[number].alike }
    }

    /// Whether a device has a photo as it is in the drive, all that was written about it, and in its tag files what
    /// follows from that.
    private func isUpToDate(_ number: Int, on device: Int) -> Bool {
        guard let photo = photos[number], devices[device].photos[number] == seen(photo, on: device) else {
            return false
        }
        guard truth[number].lines.allSatisfy({ devices[device].lines[$0.key] >= $0.value }) else { return false }
        guard truth[number].last != nil || truth[number].carried != nil else { return true }
        var records = records(on: device)
        return records.changes(at: photo.place).at.isEmpty
            && record(at: photo.place, on: device)?.stamp?.isSame(as: photo.stamp) == true
    }

    private func record(at place: PhotoPath, on device: Int) -> StoredRecord? {
        devices[device].tagFiles[place.folder]?[place.filename]
    }

    /// Another program changes a photo.
    private mutating func changeFile(on device: Int) {
        guard let (number, seen) = photo(on: device), var photo = photos[number] else { return }
        let keepsTime = lot.isDrawn(15)
        photo.stamp.size += keepsTime || lot.isDrawn(80) ? 1 + number : 0
        if !keepsTime { photo.stamp.modified = 1_790_000_000 + now * 60 }
        // Somebody can have moved it since the last update, or another device can have given it its first values.
        if !isUpToDate(number, on: device) || truth[number].isMoved && keepsTime {
            truth[number].isUnclear = true
        }
        truth[number].isChanged = true
        truth[number].hasKeptItsTime = truth[number].hasKeptItsTime || keepsTime
        truth[number].stamps.append(photo.stamp)
        photos[number] = photo
        devices[device].photos[number] = self.seen(Photo(place: seen.place, stamp: photo.stamp), on: device)
    }

    private mutating func delete(on device: Int) {
        guard let (number, _) = photo(on: device) else { return }
        photos[number] = nil
        devices[device].photos[number] = nil
    }

    // MARK: - What the core does

    private func records(on device: Int) -> UpToDateRecords {
        let here = devices[device]
        var folders: [String: PhotoFolder] = [:]
        for name in Self.folders { folders[name] = PhotoFolder(path: name, tags: here.tagFiles[name] ?? TagFile()) }
        for photo in here.photos.values { folders[photo.place.folder]?.photos[photo.place.filename] = photo.stamp }
        let lines = zip(self.lines, here.lines).flatMap { lines, count in lines.prefix(count) }
        return UpToDateRecords(PhotoFolders(folders: folders, files: [:], unreadable: []), lines)
    }

    /// What was written about a photo that a device does not have, because it was deleted or the drive has yet to bring
    /// it, goes to the one that has its place there, or to one that is alike.
    private mutating func noteAbsentPhotos(on device: Int) {
        let here = devices[device]
        var written = here.tagFiles.flatMap { folder, file in
            file.records.map { (place: PhotoPath(folder: folder, filename: $0.name), stamp: $0.stored.stamp) }
        }
        for line in zip(lines, here.lines).flatMap({ $0.prefix($1) }) {
            written += line.records.map {
                ($0.photo, FileStamp(size: $0.size ?? 0, modified: $0.modified?.wholeSecond ?? 0))
            }
        }
        for (number, photo) in here.photos {
            let others = truth.indices.filter { $0 != number && here.photos[$0] == nil }
            let isAnothers = written.contains { place, stamp in
                guard let stamp else { return false }
                return place == photo.place && !truth[number].stamps.contains { $0.isSame(as: stamp) }
                    && others.contains { truth[$0].stamps.contains { $0.isSame(as: stamp) } }
                    || stamp.isSame(as: photo.stamp) && others.contains { truth[$0].alike == truth[number].alike }
                        && !here.photos.values.contains { $0.place == place }
            }
            if isAnothers { truth[number].isUnclear = true }
        }
    }

    /// Returns what it changes in the tag files, or with `writing` false what it would change.
    @discardableResult
    private mutating func update(on device: Int, writing: Bool = true) throws -> [RecordChange] {
        noteAbsentPhotos(on: device)
        var records = records(on: device)
        var changes = records.changesOfAll()
        let carried = Dictionary(
            devices[device].photos.map { ($0.value.place, truth[$0.key].carried) }, uniquingKeysWith: { one, _ in one })
        for place in records.placesWithoutRecord(after: changes) {
            guard let tag = carried[place].flatMap(\.self) else { continue }
            records.firstRecord(RecordValues(tags: [tag]), at: place).map { changes.add([$0]) }
        }
        if writing {
            // RECORDS-43.1
            guard !devices[device].changesMade.hasTwice(changes, in: records.folders) else { return [] }
            try write(changes, on: device)
        }
        return changes.at.values.inOrder(of: \.place.path)
    }

    private func text(of changes: [RecordChange]) -> String {
        changes.map { "\($0.place.path): \($0.record?.json.line ?? "none")" }.joined()
    }

    private mutating func edit(on device: Int) throws {
        guard let (number, photo) = photo(on: device) else { return }
        let change = drawnChange(on: device)
        noteAbsentPhotos(on: device)
        var records = records(on: device)
        let (changes, entries) = try records.edit([photo.place], at: change.time) { change.edit(&$1) }
        guard let entry = entries.first else { return }
        log(
            LoggedChange(id: "\(device)-\(now)", device: name(device), time: change.time, undoes: nil, records: entries)
        )
        didGive(entry, to: number, on: device)
        try write(changes, on: device)
    }

    /// Tags and a rating for one photo.
    private mutating func drawnChange(on device: Int) -> (time: Date, edit: (inout RecordValues) -> Void) {
        let time = Date(timeIntervalSince1970: 1_800_000_000 + Double(now) * 60 + devices[device].clock)
        let (tag, rating) = (Self.tags[0...1].randomElement(using: &lot)!, now % 6)
        let kind = Int.random(in: 0..<4, using: &lot)
        return (
            time,
            { values in
                values.rating = rating
                switch kind {
                case 0: values.tags.append(Self.restricted)
                case 1: values.tags.append(tag)
                case 2: values.tags.removeAll { $0 == tag }
                default: break
                }
            }
        )
    }

    private mutating func didGive(_ entry: LoggedRecord, to number: Int, on device: Int) {
        // The first values, where the device does not know that another program changed the photo.
        if truth[number].isChanged, !isUpToDate(number, on: device),
            devices[device].photos[number].map({ record(at: $0.place, on: device) == nil }) ?? true
        {
            truth[number].isUnclear = true
        }
        truth[number].lines[device] = lines[device].count
        truth[number].tags.formUnion(entry.after.tags.without(entry.before.tags))
        if entry.after.tags.contains(Self.restricted) { truth[number].isPrivate = true }
        if truth[number].last?.changed == entry.changed {
            truth[number].last?.rating = nil
        } else if truth[number].last.map({ entry.changed > $0.changed }) ?? true {
            truth[number].last = (entry.changed, entry.after.rating)
        }
    }

    /// A run of the tool, which logs what it is about to do and can be cut off before it has moved every file.
    private mutating func run(on device: Int) throws {
        let change = drawnChange(on: device)
        noteAbsentPhotos(on: device)
        var records = records(on: device)
        var line = LoggedChange(
            id: "\(device)-\(now)", device: name(device), time: change.time, undoes: nil, records: [])
        var numbers: [Int] = []
        for _ in 0..<2 {
            guard let (number, photo) = photo(on: device), !numbers.contains(number) else { continue }
            let to = freePlace(on: device)
            guard !line.moves.contains(where: { $0.to == to }) else { continue }
            var own = records.changes(at: photo.place)
            let before = records.record(at: photo.place, after: own)
            guard var entry = try records.edit(photo.place, at: change.time, in: &own, { change.edit(&$0) }) else {
                continue
            }
            entry.photo = to
            numbers.append(number)
            line.records.append(entry)
            line.moves.append(
                LoggedMove(
                    from: photo.place, to: to, size: entry.size, modified: entry.modified, stated: entry.stated,
                    record: before))
        }
        guard !numbers.isEmpty else { return }
        log(line)
        for (number, (entry, move)) in zip(numbers, zip(line.records, line.moves)) {
            willMove(number, on: device)
            didGive(entry, to: number, on: device)
            truth[number].places.insert(move.to)
            if lot.isDrawn(80) { moveFile(number, to: move.to, on: device) }
        }
        if lot.isDrawn(70) { try update(on: device) }
    }

    private mutating func log(_ line: LoggedChange) {
        guard let device = devices.indices.first(where: { name($0) == line.device }) else { return }
        lines[device].append(line)
        devices[device].lines[device] += 1
    }

    private func name(_ device: Int) -> PhotocaseCore.Device {
        PhotocaseCore.Device(id: "\(device)0000000-0000-4000-8000-000000000000", name: "\(device)")
    }

    // MARK: - What the drive does

    /// A tag file goes through the text that it has in the library.
    private mutating func write(_ changes: RecordChanges, on device: Int) throws {
        for (number, photo) in photos.enumerated()
        where devices[device].photos[number] != photo.map({ seen($0, on: device) }) {
            if changes.at.keys.contains(where: truth[number].places.contains) { truth[number].isWrittenTooEarly = true }
        }
        for (folder, changes) in Dictionary(grouping: changes.at.values, by: \.place.folder).inOrder(of: \.key) {
            var file = devices[device].tagFiles[folder] ?? TagFile()
            for change in changes.inOrder(of: \.place.filename) {
                let name = change.place.filename
                devices[device].changesMade.add(change.place, file[name], change.record)
                file[name] = try change.record.map { try StoredRecord(json: $0.json.objectValue()) }
            }
            devices[device].tagFiles[folder] = file
            if devices[device].versions[folder] != versions[folder] {
                // The device gets that of the drive later.
                foldersWithTwoVersions.insert(folder)
                devices[device].versions[folder] = -1
                switch drive {
                case .keepsBoth: tagFiles[folder, default: TagFile()].merge(file)
                case .keepsLast: tagFiles[folder] = file
                case .keepsFirst: continue
                }
                versions[folder, default: 0] += 1
            } else {
                tagFiles[folder] = file
                versions[folder, default: 0] += 1
                devices[device].versions[folder] = versions[folder]
            }
        }
    }

    private func seen(_ photo: Photo, on device: Int) -> Photo {
        var photo = photo
        if devices[device].cutsTimes { photo.stamp.modified -= photo.stamp.modified % 2 }
        return photo
    }

    /// What the drive has not brought to a device yet.
    private func waiting(for device: Int) -> [Item] {
        let here = devices[device]
        return photos.indices.filter { here.photos[$0] != photos[$0].map { seen($0, on: device) } }.map(Item.photo)
            + Self.folders.filter { here.versions[$0] != versions[$0] }.map(Item.tagFile)
            + lines.indices.filter { here.lines[$0] != lines[$0].count }.map(Item.log)
    }

    private mutating func bring(_ item: Item, to device: Int) {
        switch item {
        case .photo(let number):
            devices[device].photos[number] = nil
            guard let photo = photos[number] else { return }
            // The photo that is still at this place was moved away first.
            if let other = devices[device].photos.first(where: { $0.value.place == photo.place })?.key {
                bring(.photo(other), to: device)
            }
            devices[device].photos[number] = seen(photo, on: device)
        case .tagFile(let folder):
            devices[device].tagFiles[folder] = tagFiles[folder]
            devices[device].versions[folder] = versions[folder]
        case .log(let other):
            devices[device].lines[other] = lines[other].count
        }
    }

    private mutating func bringAll(to device: Int) {
        while let item = waiting(for: device).first { bring(item, to: device) }
    }

    private mutating func bringAndUpdate(_ device: Int) throws -> Bool {
        bringAll(to: device)
        return try !update(on: device).isEmpty
    }
}
