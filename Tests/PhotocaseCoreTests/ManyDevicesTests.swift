import Foundation
import Testing

@testable import PhotocaseCore

/// Two or three devices work on one library, and a cloud drive brings what one of them does to the others file by file, in
/// any order. What happens is drawn by lot from the seed. All of it is in memory, with the functions by which the core
/// finds out which file each photo is and what that changes in the tag files.
@Suite struct ManyDevicesTests {
    /// For more libraries: `PHOTOCASE_SEEDS=1-100000 swift test --filter ManyDevicesTests`.
    static let seeds: ClosedRange<Int> = {
        let given = ProcessInfo.processInfo.environment["PHOTOCASE_SEEDS"]?.split(separator: "-").compactMap { Int($0) }
        return (given?.first ?? 1)...(given?.last ?? 300)
    }()

    enum Walk { case plain, takesPlaces, comesLate, answers }

    /// With `takesPlaces`, a photo often leaves its place to another one, and at times a copy of it stays. With `answers`,
    /// people often copy photos, and say of those that look like others that they are not restricted.
    @Test(arguments: [Walk.plain, .takesPlaces, .answers])
    func devicesAgreeAndNoPhotoLosesWhatItWasGiven(walk: Walk) throws {
        for seed in Self.seeds {
            var library = LibraryOfDevices(seed: seed, walk)
            let problems = try library.problems()
            #expect(problems.isEmpty, "seed \(seed): \(problems.joined(separator: "; "))")
        }
    }

    /// Here each device keeps a photo list, a drive lists files late and keeps tag files away, or the photo list, or brings
    /// that of another device, exiftool edits photos, and only a tag file says that a photo is private. With `comesLate`, a
    /// drive also takes photos away before it brings them to where another device moved them, and their records before or
    /// after them.
    @Test(arguments: [Walk.plain, .comesLate, .answers])
    func noPrivatePhotoShowsOnceAListHadItNorACopyOfOne(walk: Walk) throws {
        let thumbnails = try KnownFilesTests().noThumbnails()
        for seed in Self.seeds {
            var library = LibraryOfDevices(seed: seed, walk, thumbnails: thumbnails)
            let problems = try library.problemsOfLists()
            #expect(problems.isEmpty, "seed \(seed): \(problems.joined(separator: "; "))")
        }
    }

    /// Here each device has a folder of its own, with the whole core. People make tags private and public again on each of
    /// them, and rename private ones, while a drive brings the settings, the tag list, the tag files, and the logs one by
    /// one, or takes the settings away, and what a device does can be cut off at one of its files. One such library takes
    /// more than half a second, so only each thirtieth seed has it.
    @Test func whatIsPrivateStaysSoUntilAPersonShowsIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tags-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try TagsOnDevices.makeStart(in: root)
        for seed in Self.seeds where seed.isMultiple(of: 30) {
            var devices = try TagsOnDevices(seed: seed, start, in: root)
            try await devices.work()
            #expect(devices.problems.isEmpty, "seed \(seed): \(devices.problems.joined(separator: "; "))")
            try devices.remove()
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
    /// The time of the last change that a device made to it, and whether this says that the photo is not restricted, as nobody
    /// has said again since, or nil where two devices did so at one time.
    var last: (changed: Date, isNotRestricted: Bool?)?
    /// The rating that the last change of its rating gave it, and the time of that, or nil where two devices did so at one time.
    var lastRating: (changed: Date, rating: Int?)?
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
    /// Whether a refresh found a record of it, or took it for a photo that had one, and whether this had the restricted tag.
    var hadRecord = false
    var hadRestrictedTag = false
    /// The identifiers of its records at a refresh: those that they stated, or would have got.
    var identifiers: Set<String> = []
    /// The sizes and times in them. With another one it is a new record, which the photo got when it did not have its own.
    var stampsOfRecords: Set<FileStamp> = []
    var hadIdentifier = false
    /// Whether a refresh took it for another photo than the one that the last list had: it was changed and moved, had the
    /// record of another one, left a folder that listed nothing, or left its place to one like it.
    var wasAnother = false
    /// The photos with which a refresh found it in one item, itself or what exiftool left of one of the two.
    var beside: Set<Int> = []
}

/// What the logs and the records of a device state of a photo, and whether all of the newest of that say that it is private,
/// or that a person has said that it is not restricted.
private struct KnownPhoto {
    var time: Date
    var isPrivate = true
    /// Whether it is a raw that has the restricted tag from its photo, or is missing and can have had it from one.
    var isOfItsPhoto = false
    var isAnswered = true
    var hasCopies = false
    var stamps: [FileStamp] = []
}

/// The photo list of a device, and what has to stay hidden in the next one.
private struct KeptList {
    var list: StoredPhotoList
    /// The photos that it has, and those that one before had last.
    var photos: [Int: Photo] = [:]
    /// The private photos that it had, as they were then.
    var hidden: [Int: Photo] = [:]
    /// The main files of those that were beside one.
    var mains: [Int: Photo] = [:]
    /// The main file that each photo that was hidden was beside last, the last change that its record stated then, and whether
    /// the photo was a raw that had no tag but those of this one, so that the record of this one is enough.
    var changes: [Int: (main: Int, time: Date, isEnough: Bool)] = [:]
    /// The private main files of the items that were hidden, by what was beside them, also once these main files are gone.
    var besides: [Int: (main: Int, photo: Photo)] = [:]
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
        /// The photo list that is in the library, and the one that the last refresh of this device gave, which can be still
        /// to replace it: the drive could not fetch the other one.
        var list: KeptList?
        var own: KeptList?
        var isLater = false
        /// What exiftool left of the photos that it edited.
        var originals: [Int: Photo] = [:]
        /// The folders that list nothing for now, and those whose tag file cannot be read.
        var unlisted: Set<String> = []
        var unreadable: Set<String> = []
    }

    enum Item {
        case photo(Int)
        case original(Int)
        case tagFile(String)
        case log(Int)
    }

    static let folders = ["", "匯入", "旅行"]
    static let restricted: TagPath = "分級|限制級"
    static let tags: [TagPath] = ["地點|京都", "地點|東京", "人物|家人"]
    /// A tag that goes with the restricted one and that only this photo gets, to find it wherever it is.
    static func mark(_ number: Int) -> TagPath { TagPath("\(marks)|\(number)") }
    static let marks = "記號"

    let walk: ManyDevicesTests.Walk
    var lot: Lot
    let drive: Drive
    /// Not every library has all that makes photos hard to tell from each other.
    let hasAlikePhotos: Bool
    let hasOtherPrograms: Bool
    let hasDeletedPhotos: Bool
    let hasDamagedFiles: Bool
    var photos: [Photo?] = []
    var tagFiles: [String: TagFile] = [:]
    var versions: [String: Int] = [:]
    var lines: [[LoggedChange]]
    var devices: [Device]
    var truth: [Truth] = []
    /// The photos of which a person has said that they are not restricted, at each place where they have been since, and
    /// each file that the core took for one when it knew of no other photo like it of which nobody has said so.
    var answered: [Photo] = []
    /// The folders of whose tag file there were two versions. One of them can have been the only one to have the record of
    /// a photo, or to say how another program changed it.
    var foldersWithTwoVersions: Set<String> = []
    /// The minutes that have passed.
    var now = 0
    /// Nil where no device keeps a photo list.
    let thumbnails: Thumbnails?
    var originals: [Int: Photo] = [:]
    /// The records as the last update left them.
    var records = RecordsNow(tags: [:], reported: [], restricted: [Self.restricted], moves: [])
    /// Whether the last update had changes that it did not write (RECORDS-43.2).
    var hasWithheld = false
    /// The tags of photos that updates lost, or gave to another one (RECORDS-46.1, RECORDS-48.1).
    var losses: [String] = []

    init(seed: Int, _ walk: ManyDevicesTests.Walk, thumbnails: Thumbnails? = nil) {
        (self.walk, self.thumbnails) = (walk, thumbnails)
        var lot = Lot(state: UInt64(seed))
        drive = Drive.allCases.randomElement(using: &lot)!
        (hasAlikePhotos, hasOtherPrograms, hasDeletedPhotos) = (lot.isDrawn(50), lot.isDrawn(50), lot.isDrawn(30))
        hasDamagedFiles = lot.isDrawn(30)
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
        for _ in 0..<Int.random(in: 5...40, using: &lot) {
            try step()
            if walk == .takesPlaces, lot.isDrawn(25) { takePlace(on: devices.indices.randomElement(using: &lot)!) }
            guard hasDamagedFiles, lot.isDrawn(25) else { continue }
            let (device, folder) = (
                devices.indices.randomElement(using: &lot)!, Self.folders.randomElement(using: &lot)!
            )
            if devices[device].unreadable.remove(folder) == nil { devices[device].unreadable.insert(folder) }
        }
        var problems: [String] = []

        for device in devices.indices { bringAll(to: device) }
        if devices.allSatisfy({ !$0.cutsTimes }) {
            let results = try devices.indices.map { text(of: try update(on: $0, writing: false)) }
            if Set(results).count > 1 { problems.append("the devices do not come to the same result") }
        }
        problems += try settle()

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
            let values = record?.record.values
            if let last = truth.last,
                record?.record.changed != last.changed
                    || last.isNotRestricted.map({ $0 != values?.isNotRestricted }) == true
                    || truth.lastRating?.rating.map({ $0 != values?.rating }) == true
            {
                problems.append("\(number) does not have its last change")
            }
        }
        return problems + losses
    }

    /// Every device gets every file, and brings the library up to date, until none of them writes. Each photo that is there
    /// then has its tag, or a record that has it waits for a person.
    private mutating func settle() throws -> [String] {
        for device in devices.indices { devices[device].unlisted = [] }
        var rounds = 0
        while try devices.indices.contains(where: { try bringAndUpdate($0) }) {
            rounds += 1
            if rounds == 100 { return ["the devices write in turn, without an end"] }
        }
        let marks = marks(in: tagFiles)
        return photos.indices.compactMap { number in
            guard let photo = photos[number], truth[number].tags.contains(Self.mark(number)), marks[number] == nil,
                !isUnclear(number), !canLoseTag(number, tagFiles[photo.place.folder]?[photo.place.filename])
            else { return nil }
            return "no record has the tag of \(number) in the end"
        }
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
        if walk == .answers, lot.isDrawn(30) {
            if lot.isDrawn(50) { try answer(on: device) } else { copy(on: device) }
            return
        }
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
        let here = devices[device]
        let numbers = here.photos.filter { number, photo in
            photos[number] != nil && !here.unlisted.contains(photo.place.folder)
                && !here.unreadable.contains(photo.place.folder)
        }
        return numbers.keys.sorted().randomElement(using: &lot).map { ($0, here.photos[$0]!) }
    }

    /// A place that no photo has, on this device or in the drive.
    private mutating func freePlace(on device: Int) -> PhotoPath {
        let taken = Set(photos.compactMap { $0?.place } + devices[device].photos.values.map(\.place))
        // A raw can come beside a photo.
        let ending = thumbnails != nil && lot.isDrawn(25) ? "CR2" : "jpg"
        return Self.folders.filter { !devices[device].unlisted.contains($0) }.flatMap { folder in
            (1...photos.count + 3).map { PhotoPath(folder: folder, filename: "IMG_\($0).\(ending)") }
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
        guard let (other, _) = photo(on: device) else { return }
        copy(other, on: device)
    }

    private mutating func copy(_ other: Int, on device: Int) {
        let (photo, place) = (devices[device].photos[other]!, freePlace(on: device))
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

    /// Somebody moves a photo, and then another one to where it was.
    private mutating func takePlace(on device: Int) {
        guard let (number, photo) = photo(on: device), let (other, _) = self.photo(on: device), other != number else {
            return
        }
        if lot.isDrawn(50) { copy(number, on: device) }
        willMove(number, on: device)
        moveFile(number, to: freePlace(on: device), on: device)
        // The photo that has its place in the drive by now is not brought to this device before it is moved itself.
        guard !photos.contains(where: { $0?.place == photo.place }) else { return }
        willMove(other, on: device)
        moveFile(other, to: photo.place, on: device)
    }

    private mutating func moveFile(_ number: Int, to place: PhotoPath, on device: Int) {
        if let photo = devices[device].photos[number], answered.contains(where: { $0.place == photo.place }) {
            answered.append(Photo(place: place, stamp: photo.stamp))
        }
        photos[number]?.place = place
        devices[device].photos[number]?.place = place
        truth[number].places.insert(place)
        let original = Self.original(of: place)
        guard devices[device].originals[number] != nil, lot.isDrawn(70), !isTaken(original, on: device) else { return }
        originals[number]?.place = original
        devices[device].originals[number]?.place = original
    }

    private static func original(of place: PhotoPath) -> PhotoPath {
        PhotoPath(folder: place.folder, filename: place.filename + "_original")
    }

    /// Whether what exiftool left of another photo is there.
    private func isTaken(_ original: PhotoPath, on device: Int) -> Bool {
        (Array(originals.values) + devices[device].originals.values).contains { $0.place == original }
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

    /// Another program changes a photo. exiftool leaves what it was beside it, where it has not done so before.
    private mutating func changeFile(on device: Int, isExiftool: Bool = false) {
        guard let (number, seen) = photo(on: device), var photo = photos[number] else { return }
        if isExiftool, originals[number] == nil, !isTaken(Self.original(of: photo.place), on: device) {
            originals[number] = Photo(place: Self.original(of: photo.place), stamp: photo.stamp)
            devices[device].originals[number] = Photo(place: Self.original(of: seen.place), stamp: seen.stamp)
        }
        let keepsTime = lot.isDrawn(15)
        photo.stamp.size += keepsTime || lot.isDrawn(80) ? 1 + number : 0
        // Two photos can be changed in one minute.
        if !keepsTime { photo.stamp.modified = 1_790_000_000 + now * 100 + number * 4 }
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

    /// The files that a device lists.
    private func listed(on device: Int) -> [Photo] {
        let here = devices[device]
        return (Array(here.photos.values) + here.originals.values).filter { !here.unlisted.contains($0.place.folder) }
    }

    private func listing(on device: Int) -> [String: [String: FileStamp]] {
        Dictionary(grouping: listed(on: device), by: \.place.folder).mapValues { files in
            Dictionary(files.map { ($0.place.filename, $0.stamp) }, uniquingKeysWith: { one, _ in one })
        }
    }

    private func records(on device: Int) -> UpToDateRecords {
        let (here, files) = (devices[device], listing(on: device))
        var folders: [String: PhotoFolder] = [:]
        for name in Self.folders where !here.unreadable.contains(name) {
            let tags = here.unlisted.contains(name) ? nil : here.tagFiles[name]
            folders[name] = PhotoFolder(path: name, tags: tags ?? TagFile())
            folders[name]?.photos = files[name] ?? [:]
        }
        return UpToDateRecords(
            PhotoFolders(folders: folders, files: files, unreadable: []), lines(on: device),
            restricted: [Self.restricted])
    }

    /// What a device has of the logs.
    private func lines(on device: Int) -> [LoggedChange] {
        zip(lines, devices[device].lines).flatMap { lines, count in lines.prefix(count) }
    }

    /// A photo whose record is in a tag file that cannot be read can get another one, with an identifier of its own.
    private mutating func noteUnknownRecords(on device: Int) {
        let here = devices[device]
        for folder in here.unreadable {
            for (name, stored) in here.tagFiles[folder]?.records ?? [] {
                let place = PhotoPath(folder: folder, filename: name)
                for (number, photo) in here.photos where photo.place.folder != folder {
                    let isIt =
                        truth[number].places.contains(place)
                        || stored.stamp.map { stamp in truth[number].stamps.contains { $0.isSame(as: stamp) } } == true
                    if isIt { truth[number].isUnclear = true }
                }
            }
        }
    }

    /// The records that have the tag of each photo, by its number and their places.
    private func marks(in tagFiles: [String: TagFile]) -> [Int: [PhotoPath: StoredRecord]] {
        var result: [Int: [PhotoPath: StoredRecord]] = [:]
        for (folder, file) in tagFiles {
            for (name, stored) in file.records {
                for tag in stored.record.values.tags where tag.names[0] == Self.marks {
                    result[Int(tag.names[1])!, default: [:]][PhotoPath(folder: folder, filename: name)] = stored
                }
            }
        }
        return result
    }

    /// The tags that an update took from photos which are there as their records say: none may be in no record any more, or
    /// in one that has no file and that nobody is told of. A tag file that cannot be read is told of itself.
    private func lost(since before: [Int: [PhotoPath: StoredRecord]], reported: Set<PhotoPath>, on device: Int)
        -> [String]
    {
        let (here, after) = (devices[device], marks(in: devices[device].tagFiles))
        let files = Set(listed(on: device).map(\.place))
        return before.keys.sorted().compactMap { number in
            guard let photo = here.photos[number],
                before[number]!.values.contains(where: { $0.stamp?.isSame(as: photo.stamp) == true })
            else { return nil }
            // The log that gives the tag, or takes it along, can come after a tag file. In the end it is there.
            let isComing = truth[number].lines.contains { here.lines[$0.key] < $0.value }
            guard let places = after[number]?.keys else {
                // One without a record has met neither of the limits.
                let canLose = record(at: photo.place, on: device).map { canLoseTag(number, $0) } ?? false
                return isComing || canLose || !isSeen(number, on: device)
                    ? nil : "\(now): on \(device), no record has the tag of \(number)"
            }
            // What is in a folder that lists nothing for now, only the photo list knows.
            let isKnown =
                here.unreadable.contains(photo.place.folder) || here.unlisted.contains(photo.place.folder)
                || places.contains {
                    files.contains($0) || reported.contains($0) || here.unreadable.contains($0.folder)
                        || here.unlisted.contains($0.folder)
                }
            return isKnown || isComing || isUnclear(number)
                ? nil : "\(now): on \(device), nobody is told of the record with the tag of \(number)"
        }
    }

    /// Whether this device lists a file that is like a photo. It lists none where the photo is in a folder that lists nothing for
    /// now. To the core this photo is gone, and so is its record once another photo is at the place (RECORDS-48.1).
    private func isSeen(_ number: Int, on device: Int) -> Bool {
        listed(on: device).contains { file in
            file.place.isNamedAsPhoto && truth[number].stamps.contains { $0.isSame(as: file.stamp) }
        }
    }

    /// Whether a photo that has the record `own` can have lost its tag, by a limit of the core: two devices can give a photo
    /// its first record under two names. Once another program changes the photo, nothing says that these are one (step 6),
    /// nor that the photo has a tag which no line under the name of the record states.
    private func canLoseTag(_ number: Int, _ own: StoredRecord?) -> Bool {
        let given = lines.joined().flatMap(\.records).filter { $0.after.tags.contains(Self.mark(number)) }
        return truth[number].isChanged && !given.isEmpty
            && !given.contains { $0.stated.photo == own?.stated.photo }
    }

    /// What photos elsewhere get of one that is in a folder whose tag file cannot be read (RECORDS-46.1). Another photo that
    /// came to a place where that one was can get the record there, and take it along.
    private func strays(of changes: RecordChanges, on device: Int) -> [String] {
        let here = devices[device]
        return here.photos.flatMap { number, photo in
            guard here.unreadable.contains(photo.place.folder), !truth[number].isChanged else { return [String]() }
            return changes.at.values.filter { change in
                let old = record(at: change.place, on: device)?.record.values.tags ?? []
                return (change.record?.record.values.tags.without(old) ?? []).contains(Self.mark(number))
                    && here.photos.contains {
                        $0.value.place == change.place && truth[$0.key].places.isDisjoint(with: truth[number].places)
                    }
            }.map { "\(now): \($0.place.path) gets the tag of \(number) on \(device)" }
        }
    }

    /// What was written about a photo that a device does not have, because it was deleted or the drive has yet to bring
    /// it, goes to the one that has its place there, or to one that is alike.
    private mutating func noteAbsentPhotos(on device: Int) {
        noteUnknownRecords(on: device)
        let here = devices[device]
        var written = here.tagFiles.flatMap { folder, file in
            file.records.map { (place: PhotoPath(folder: folder, filename: $0.name), stamp: $0.stored.stamp) }
        }
        for line in zip(lines, here.lines).flatMap({ $0.prefix($1) }) {
            written += line.records.map {
                ($0.photo, FileStamp(size: $0.size ?? 0, modified: $0.modified?.wholeSecond ?? 0))
            }
        }
        // To the core a photo in a folder whose tag file cannot be read is nowhere (step 7).
        let unknown = here.photos.filter { here.unreadable.contains($0.value.place.folder) }.keys
        for (number, photo) in here.photos {
            let others = truth.indices.filter { $0 != number && here.photos[$0] == nil }
            let isAnothers = written.contains { place, stamp in
                guard let stamp else { return false }
                return place == photo.place && !truth[number].stamps.contains { $0.isSame(as: stamp) }
                    && (others + unknown).contains { truth[$0].stamps.contains { $0.isSame(as: stamp) } }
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
        let reported = records.withoutFile
        var changes = records.changesOfAll()
        let carried = Dictionary(
            devices[device].photos.map { ($0.value.place, truth[$0.key].carried) }, uniquingKeysWith: { one, _ in one })
        for place in records.placesWithoutRecord(after: changes) {
            guard let tag = carried[place].flatMap(\.self) else { continue }
            records.firstRecord(RecordValues(tags: [tag]), at: place, after: changes).map { changes.add([$0]) }
        }
        records.followPhotos([Self.restricted], in: &changes)
        // RECORDS-43.2
        let isWithheld = writing && devices[device].changesMade.hasTwice(changes, in: records.folders)
        if writing, !isWithheld {
            losses += strays(of: changes, on: device)
            let before = marks(in: devices[device].tagFiles)
            try write(changes, on: device)
            losses += lost(since: before, reported: Set(reported.map(\.record)), on: device)
        }
        records.folders.withhold(changes)
        self.records.tags = records.folders.folders.mapValues(\.tags)
        self.records.reported = reported
        self.records.looks = records.looks([Self.restricted])
        self.records.moves = lines(on: device).inOrderOfChanges.flatMap { lines(on: device)[$0].moves }
        hasWithheld = isWithheld
        if walk == .answers { noteAnswers(on: device) }
        return isWithheld ? [] : changes.at.values.inOrder(of: \.place.path)
    }

    /// The files that have the answer about a photo by an update, where the device knows of no other photo like them of which
    /// nobody has given it.
    private mutating func noteAnswers(on device: Int) {
        let photos = knownPhotos(on: device)
        for file in listed(on: device) {
            guard let stored = records[file.place], stored.record.values.isNotRestricted,
                !photos.contains(where: { name, photo in
                    name != stored.stated.photo && !photo.isAnswered
                        && photo.stamps.contains { $0.isSame(as: file.stamp) }
                })
            else { continue }
            answered.append(file)
        }
    }

    /// What the logs and the last update state of each photo, by their identifiers. What states no identifier is about the
    /// photo at its place.
    private func knownPhotos(on device: Int) -> [String: KnownPhoto] {
        var photos: [String: KnownPhoto] = [:]
        let listed = listed(on: device)
        func isOfItsPhoto(_ place: PhotoPath, _ values: RecordValues) -> Bool {
            guard place.isRawOrVideo else { return false }
            return records.tags[place.folder]?.tagsOfPhotos[place.stem]?.contains(Self.restricted) == true
                || !listed.contains { $0.place == place } && values.hasNone(but: TagSet([Self.restricted]))
        }
        func add(_ said: Statement, _ values: RecordValues, _ changed: Date?) {
            let (name, time) = (said.identifier.photo ?? said.place.path, changed ?? .distantPast)
            var photo = photos[name] ?? KnownPhoto(time: time)
            if time > photo.time { (photo.time, photo.isPrivate, photo.isAnswered) = (time, true, true) }
            if time == photo.time {
                photo.isOfItsPhoto = isOfItsPhoto(said.place, values)
                if !values.tags.contains(Self.restricted) { photo.isPrivate = false }
                if !values.isNotRestricted { photo.isAnswered = false }
            }
            if said.identifier.copies != nil { photo.hasCopies = true }
            photo.stamps += said.stamps
            photos[name] = photo
        }
        for entry in lines(on: device).flatMap(\.records) {
            let modified = entry.modified?.wholeSecond
            let said = Statement(place: entry.photo, size: entry.size, modified: modified, identifier: entry.stated)
            add(said, entry.after, entry.changed)
        }
        for (folder, file) in records.tags {
            for (name, stored) in file.records {
                let place = PhotoPath(folder: folder, filename: name)
                let stamp = listed.first { $0.place == place }?.stamp ?? stored.stamp
                let said = Statement(
                    place: place, size: stamp?.size, modified: stamp?.modified, identifier: stored.stated)
                add(said, stored.record.values, stored.record.changed)
            }
        }
        return photos
    }

    private func text(of changes: [RecordChange]) -> String {
        changes.map { "\($0.place.path): \($0.record?.json.line ?? "none")" }.joined()
    }

    private mutating func edit(on device: Int) throws {
        guard let (number, photo) = photo(on: device) else { return }
        try edit(number, photo, on: device, drawnChange(on: device))
    }

    /// A person says of a photo that looks like others, and was given no restricted tag, that it is not restricted.
    private mutating func answer(on device: Int) throws {
        guard let (number, photo) = photo(on: device), isAlikeAnother(number), !truth[number].isPrivate,
            record(at: photo.place, on: device)?.record.values.tags.contains(Self.restricted) != true
        else { return }
        answered.append(photo)
        try edit(number, photo, on: device, (time(on: device), { _, values in values.isNotRestricted = true }))
    }

    private mutating func edit(
        _ number: Int, _ photo: Photo, on device: Int, _ change: (time: Date, edit: (Int, inout RecordValues) -> Void)
    ) throws {
        noteAbsentPhotos(on: device)
        var records = records(on: device)
        var (changes, entries) = try records.edit([photo.place], at: change.time) { change.edit(number, &$1) }
        guard let entry = entries.first else { return }
        records.followPhotos([Self.restricted], changedBy: entries, in: &changes)
        log(
            LoggedChange(id: "\(device)-\(now)", device: name(device), time: change.time, undoes: nil, records: entries)
        )
        didGive(entry, to: number, on: device)
        try write(changes, on: device)
    }

    private func time(on device: Int) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + Double(now) * 60 + devices[device].clock)
    }

    /// Tags and a rating for one photo.
    private mutating func drawnChange(on device: Int) -> (time: Date, edit: (Int, inout RecordValues) -> Void) {
        let time = time(on: device)
        let (tag, rating) = (Self.tags[0...1].randomElement(using: &lot)!, now % 6)
        let kind = Int.random(in: 0..<4, using: &lot)
        return (
            time,
            { number, values in
                values.rating = rating
                switch kind {
                case 0: values.tags += [Self.restricted, Self.mark(number)]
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
            truth[number].last?.isNotRestricted = nil
        } else if truth[number].last.map({ entry.changed > $0.changed }) ?? true {
            truth[number].last = (entry.changed, entry.after.isNotRestricted)
        }
        guard entry.before.rating != entry.after.rating else { return }
        if truth[number].lastRating?.changed == entry.changed {
            truth[number].lastRating?.rating = nil
        } else if truth[number].lastRating.map({ entry.changed > $0.changed }) ?? true {
            truth[number].lastRating = (entry.changed, entry.after.rating)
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
            guard var entry = try records.edit(photo.place, at: change.time, in: &own, { change.edit(number, &$0) })
            else { continue }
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
                devices[device].changesMade.add([(change.place, file[name]?.json, change.record?.json)])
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
            + photos.indices.filter { here.originals[$0] != originals[$0].map { seen($0, on: device) } }
            .map(Item.original)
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
        case .original(let number):
            devices[device].originals[number] = nil
            guard let original = originals[number] else { return }
            if let other = devices[device].originals.first(where: { $0.value.place == original.place })?.key {
                bring(.original(other), to: device)
            }
            devices[device].originals[number] = seen(original, on: device)
        case .tagFile(let folder):
            devices[device].tagFiles[folder] = tagFiles[folder]
            devices[device].versions[folder] = versions[folder]
        case .log(let other):
            devices[device].lines[other] = lines[other].count
        }
    }

    private mutating func bringAll(to device: Int) {
        devices[device].unreadable = []
        while let item = waiting(for: device).first { bring(item, to: device) }
    }

    private mutating func bringAndUpdate(_ device: Int) throws -> Bool {
        bringAll(to: device)
        return try !update(on: device).isEmpty
    }

    // MARK: - Photo lists

    /// The private photos that a device shows, although its last photo list did not, and those of which it does not know the
    /// record for no reason.
    mutating func problemsOfLists() throws -> [String] {
        var problems: [String] = []
        for _ in 0..<4 { add(on: 0) }
        for _ in 0..<Int.random(in: 10...50, using: &lot) {
            try step()
            problems += try stepOfLists()
            if walk == .comesLate, lot.isDrawn(15) { problems += try moveElsewhere() }
        }
        return try problems + settle() + losses
    }

    private mutating func stepOfLists() throws -> [String] {
        let device = devices.indices.randomElement(using: &lot)!
        let folder = Self.folders.randomElement(using: &lot)!
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<45: return try refresh(on: device)
        case 45..<55:
            guard let (_, photo) = photo(on: device) else { break }
            try tagInFile(photo, on: device)
        case 55..<65: changeFile(on: device, isExiftool: true)
        // The library's own folder always lists `_photocase`.
        case 65..<71 where !folder.isEmpty: devices[device].unlisted.insert(folder)
        case 71..<81:
            // A folder can list its photos before its tag file.
            if lot.isDrawn(50) { takeTagFile(of: folder, from: device) }
            devices[device].unlisted.remove(folder)
        case 81..<87: takeTagFile(of: folder, from: device)
        case 87..<89:
            tagFiles[folder] = nil
            versions[folder, default: 0] += 1
        case 89..<91: devices[device].unreadable.insert(folder)
        case 91..<95: devices[device].unreadable.remove(folder)
        // The photo list is in the library, so the drive brings that of another device, or has it away for a moment.
        case 95..<98:
            guard let list = devices.randomElement(using: &lot)!.list, list.list != devices[device].list?.list else {
                break
            }
            (devices[device].list, devices[device].isLater) = (list, false)
        case 98..<100: (devices[device].list, devices[device].isLater) = (nil, false)
        default: break
        }
        return []
    }

    /// Another device moves a private photo, often a raw beside another photo, or a photo together with its raw, and the
    /// drive brings what came of it one by one, with refreshes in between.
    private mutating func moveElsewhere() throws -> [String] {
        let two = devices.indices.shuffled(using: &lot).prefix(2)
        let (device, other) = (two[0], two[1])
        guard let (main, photo) = photo(on: device) else { return [] }
        var moved = [main]
        let raw = PhotoPath(
            folder: photo.place.folder, filename: photo.place.filename.split(separator: ".")[0] + ".CR2")
        let all = photos + devices.flatMap { $0.photos.values.map(Optional.some) }
        if lot.isDrawn(70), !all.contains(where: { $0?.place == raw }) {
            let new = Photo(place: raw, stamp: FileStamp(size: 3000, modified: 1_785_000_000 + now * 100))
            let number = photos.count
            truth.append(Truth(alike: number, places: [raw], stamps: [new.stamp]))
            put(new, as: number, on: device)
            moved = lot.isDrawn(40) ? [main, number] : [number]
        }
        // A raw that moves alone has the tag of its own, or from its photo, which stays.
        let tagged = lot.isDrawn(50) ? main : moved[0]
        try tagInFile(devices[device].photos[tagged]!, on: device, withSize: true)
        var problems = try refresh(on: device)

        for item in waiting(for: other) { bring(item, to: other) }
        devices[other].unlisted = []
        devices[other].unreadable = []
        guard let places = freePlaces(for: moved, on: other) else { return problems }
        for (number, place) in zip(moved, places) {
            willMove(number, on: other)
            moveFile(number, to: place, on: other)
        }
        try update(on: other)
        // What is gone from the old folder comes first, at times with its tag file.
        var folders = Set([photo.place.folder, places[0].folder]).sorted()
        let old: [Item] = lot.isDrawn(50) ? [.tagFile(photo.place.folder)] : []
        if !old.isEmpty, folders.count > 1 { folders.removeAll { $0 == photo.place.folder } }
        for item in (moved.map(Item.photo) + old).shuffled(using: &lot) {
            if case .photo(let number) = item { devices[device].photos[number] = nil } else { bring(item, to: device) }
            if lot.isDrawn(70) { problems += try refresh(on: device) }
        }
        for item in (folders.map(Item.tagFile) + moved.map(Item.photo)).shuffled(using: &lot) {
            bring(item, to: device)
            if lot.isDrawn(70) { problems += try refresh(on: device) }
        }
        return problems
    }

    /// Where a photo can go, or where a photo and its raw can go together, under the names that they have.
    private mutating func freePlaces(for moved: [Int], on device: Int) -> [PhotoPath]? {
        guard moved.count > 1 else { return [freePlace(on: device)] }
        // Another device can have given one of them another name meanwhile.
        let names = moved.compactMap { photos[$0]?.place.filename }
        guard Set(names).count == moved.count else { return nil }
        let taken = Set(photos.compactMap { $0?.place } + devices[device].photos.values.map(\.place))
        return Self.folders.map { folder in names.map { PhotoPath(folder: folder, filename: $0) } }
            .filter { taken.isDisjoint(with: $0) }.randomElement(using: &lot)
    }

    /// The drive brings it again.
    private mutating func takeTagFile(of folder: String, from device: Int) {
        guard versions[folder] != nil else { return }
        devices[device].tagFiles[folder] = nil
        devices[device].versions[folder] = -1
    }

    /// Another program gives a photo the restricted tag in the tag file, and no log says so: in its record, or in a new
    /// one that states no time. Without a size, this does not follow the photo (RECORDS-23.5).
    private mutating func tagInFile(_ photo: Photo, on device: Int, withSize: Bool = false) throws {
        let new = Record(filename: photo.place.filename, size: nil, values: RecordValues(), changed: nil)
        var stored = StoredRecord(new)
        if lot.isDrawn(60), let old = record(at: photo.place, on: device) { stored = old }
        stored.record.values.tags = (stored.record.values.tags + [Self.restricted]).distinct
        if lot.isDrawn(50) || withSize { stored.record.size = photo.stamp.size }
        var changes = RecordChanges()
        changes.add([RecordChange(place: photo.place, record: stored, last: nil)])
        try write(changes, on: device)
    }

    private mutating func refresh(on device: Int) throws -> [String] {
        let inLibrary = devices[device].list
        // The one that is still to replace the list in the library is the last list.
        let isLater = devices[device].isLater
        let last = isLater ? devices[device].own : inLibrary
        let own = isLater ? nil : devices[device].own.flatMap { $0.list == last?.list ? nil : $0 }
        let lists = [last, own].compactMap(\.self)
        var problems: [String] = []
        try update(on: device)
        guard let list = list(on: device, after: last?.list, and: own?.list) else { return [] }
        if own == nil, self.list(on: device, after: last?.list, and: last?.list) != list {
            problems.append("\(self.now): \(device) knows a record twice")
        }
        problems += copiesThatShow(in: list, on: device)
        let here = devices[device]
        let listed = here.photos.filter { !here.unlisted.contains($0.value.place.folder) }
        for (number, photo) in listed {
            if records[photo.place] != nil { truth[number].hadRecord = true }
            if isPrivate(photo.place) { truth[number].hadRestrictedTag = true }
            if let record = records[photo.place] {
                let own = identifier(record) ?? PhotoIdentifier(place: photo.place, stamp: photo.stamp)
                truth[number].identifiers.insert(own.text)
                truth[number].stampsOfRecords.insert(own.stamp)
            }
            if let stated = identifier(records[photo.place]) {
                truth[number].hadIdentifier = true
                if !truth[number].places.contains(stated.place) { truth[number].wasAnother = true }
            }
            for photos in lists.map(\.photos) {
                if let before = photos[number],
                    isAnother(number, photo, since: before, on: device)
                        || before.place != photo.place && here.unlisted.contains(before.place.folder)
                {
                    truth[number].wasAnother = true
                }
                for (other, before) in photos
                where other != number && before.place == photo.place && before.stamp.isSame(as: photo.stamp) {
                    truth[other].wasAnother = true
                    truth[number].wasAnother = true
                }
            }
            guard
                let files = item(of: photo, in: list)?.files.map({ PhotoPath(folder: photo.place.folder, filename: $0) }
                )
            else { continue }
            truth[number].beside.formUnion(
                (Array(listed) + Array(here.originals)).filter { files.contains($0.value.place) }.map(\.key))
        }
        var kept = KeptList(list: list, photos: (last?.photos ?? [:]).merging(listed) { $1 })
        for (number, photo) in listed {
            guard let item = item(of: photo, in: list) else { continue }
            let tags = (item.record?.tags ?? []) + (item.otherTags ?? [])
            let isHidden = item.recordIsUnreadable == true || tags.contains(Self.restricted.text)
            // The list of the device itself counts for a file that the one in the library does not name as it was.
            let stillPrivate = lists.filter { before in
                (before.list == last?.list || last?.list.names(before.hidden[number]) != true)
                    && isStillPrivate(number, photo, since: before, now: list, on: device)
            }
            if !isHidden,
                stillPrivate.contains(where: { !isBelieved(photo, in: item, since: $0.changes[number], on: device) })
            {
                problems.append("\(self.now): \(number) shows on \(device)")
            }
            if isHidden {
                let last = lists.lazy.compactMap { $0.changes[number] }.first
                let main = mainFile(of: item, beside: photo, on: device).map { main, time in
                    let own = records[photo.place]?.record.values.tags
                    let tags = records[listed[main]!.place]?.record.values.tags ?? []
                    let isEnough = own.map { photo.place.isRawOrVideo && $0.without(tags).isEmpty }
                    return (main, time ?? .distantPast, isEnough ?? (last?.main == main && last?.isEnough == true))
                }
                kept.changes[number] = main ?? last
            }
            if isHidden, !stillPrivate.isEmpty || isPrivate(photo.place) {
                kept.hidden[number] = photo
                kept.mains[number] = listed.values.first {
                    $0.place == PhotoPath(folder: photo.place.folder, filename: item.main) && $0 != photo
                }
            }
        }
        if let last { problems += besidesThatShow(listed, since: last, now: &kept, on: device) }
        for before in lists {
            for (number, photo) in before.hidden where listed[number] == nil && kept.hidden[number] == nil {
                let main = before.mains[number]
                // The item is still there, and had this photo beside its main file.
                let isBeside = main.map { main in listed.values.contains(main) } == true
                // Another one is at its path. To the core, that can be this one, changed.
                let isReplaced = listed.values.contains {
                    $0.place == photo.place && item(of: $0, in: list)?.recordIsUnreadable == true
                }
                // Of a raw that had no tag but its photo's, the list also knows a record that is still there without its file.
                let isOfItsPhoto =
                    isBeside && before.changes[number]?.isEnough == true && isPrivate(photo.place)
                let isKnown = isOfItsPhoto || (isBeside || isReplaced) && !hasRecordWithoutFile(number)
                guard before.list == last?.list || last?.list.names(photo) != true,
                    here.unlisted.contains(photo.place.folder) || isKnown,
                    !hasAnotherItsRecord(number, since: photo, before, now: list, on: device)
                else { continue }
                kept.hidden[number] = photo
                kept.mains[number] = main
                kept.changes[number] = before.changes[number]
            }
        }
        devices[device].own = kept
        devices[device].isLater = inLibrary != nil && lot.isDrawn(isLater ? 60 : 15)
        if !devices[device].isLater { devices[device].list = kept }

        let unknown = listed.filter { _, photo in
            guard let item = item(of: photo, in: list), !here.unreadable.contains(photo.place.folder) else {
                return false
            }
            return item.recordIsUnreadable == true && item.main == photo.place.filename
        }
        for (number, photo) in unknown where !canBeUnknown(number, photo, on: device) {
            problems.append("\(self.now): the record of \(number) is not known on \(device)")
        }
        for number in unknown.keys { truth[number].hadRecord = true }

        // Nothing has changed since, unless this update still has something to write, or reports another record: a file that
        // got a first record from another place counts from now on.
        let reported = records.reported
        if try update(on: device).isEmpty, !hasWithheld, records.reported == reported {
            let again = self.list(on: device, after: list)
            // Once the update has given a file an identifier of its own, a record with another one can be about this file
            // too. Until the next update the file looks like the photo of that record.
            var same = list
            same.looks = list.looks.map { looks in looks.filter { again?.looks?.contains($0) == true } }
                .flatMap { $0.isEmpty ? nil : $0 }
            if again != same { problems.append("\(self.now): another list on \(device)") }
        }
        return problems
    }

    /// The files that show although they look like another photo which is private by the newest that a tag file or a line of
    /// the logs states, and although no person has said of the main file of their item that it is not restricted
    /// (PHOTOLIST-39.2, RECORDS-49.1). What a person has said stays at the place, also where another file is there by now,
    /// and with a file of this filename.
    private func copiesThatShow(in list: StoredPhotoList, on device: Int) -> [String] {
        let (listed, photos) = (listed(on: device).filter(\.place.isNamedAsPhoto), knownPhotos(on: device))
        let shown = PhotoList(list).items.filter(PhotoFilter(hiddenTags: [Self.restricted]).matches)
        return listed.compactMap { file in
            guard
                let item = shown.first(where: {
                    $0.photo.folder == file.place.folder && $0.files.contains(file.place.filename)
                })
            else { return nil }
            let own = records[file.place]?.stated.photo ?? file.place.path
            // Without copies, an identifier that has no file is another name of the only photo that it fits (step 6).
            let isOnlyOne = listed.filter { $0.stamp.isSame(as: file.stamp) }.count == 1
            let other = photos.first { name, photo in
                name != own && photo.isPrivate && (photo.hasCopies || !isOnlyOne)
                    && (!photo.isOfItsPhoto || item.photo == file.place)
                    && photo.stamps.contains { $0.isSame(as: file.stamp) }
            }
            let isAnswered = answered.contains { photo in
                photo.place == item.photo
                    || photo.place.filename == item.photo.filename
                        && listed.contains { $0.place == item.photo && $0.stamp.isSame(as: photo.stamp) }
            }
            guard let other, !(item.record.values.isNotRestricted && isAnswered) else { return nil }
            return "\(now): \(file.place.path) shows on \(device), and is like \(other.key)"
        }
    }

    /// What was beside a private main file, and shows although this one is gone with its record (PHOTOLIST-37.3).
    private func besidesThatShow(
        _ listed: [Int: Photo], since last: KeptList, now kept: inout KeptList, on device: Int
    ) -> [String] {
        var problems: [String] = []
        for (number, photo) in listed {
            guard let item = item(of: photo, in: kept.list) else { continue }
            let tags = (item.record?.tags ?? []) + (item.otherTags ?? [])
            let isHidden = item.recordIsUnreadable == true || tags.contains(Self.restricted.text)
            let main = PhotoPath(folder: photo.place.folder, filename: item.main)
            if isHidden, main != photo.place, let other = listed.first(where: { $0.value.place == main })?.key,
                kept.hidden[other] != nil
            {
                kept.besides[number] = (other, listed[other]!)
                continue
            }
            guard let (other, before) = last.besides[number], let then = last.photos[number],
                // It is gone, or its record is lost.
                listed[other].map({ self.item(of: $0, in: kept.list)?.recordIsUnreadable == true }) != false,
                !isAnother(number, photo, since: then, on: device), !truth[number].wasAnother, !truth[other].wasAnother,
                !devices[device].unlisted.union(devices[device].unreadable).contains(before.place.folder),
                !hasRecordWithoutFile(other),
                !listed.contains(where: { $0.key != other && $0.value.place == before.place }),
                // Its record says that it is another photo that the list had.
                identifier(records[photo.place]).map({ stated in
                    identifiers(in: last.list).contains { $0 != then.place && $1.isSame(stated) }
                }) != true,
                !hasAnotherItsRecord(other, since: before, last, now: kept.list, on: device)
            else { continue }
            if isHidden {
                kept.besides[number] = (other, before)
            } else if !isBelieved(photo, in: item, since: last.changes[number], on: device) {
                problems.append("\(self.now): \(number) shows on \(device) without \(other), beside which it was")
            }
        }
        return problems
    }

    /// The photo list that a refresh of a device makes, or nil where it finds no photo.
    private func list(on device: Int, after last: StoredPhotoList?, and own: StoredPhotoList? = nil) -> StoredPhotoList?
    {
        let (here, listing) = (devices[device], listing(on: device))
        let items = listing.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        guard !items.isEmpty, let thumbnails else { return nil }
        return StoredPhotoList(
            items: items.map { MainFile(photo: $0.photo($0.candidates[0]), files: $0.files) },
            files: KnownFiles(listing, last: last, thumbnails: thumbnails, isUnlisted: here.unlisted.contains),
            records: records, after: last, and: own, isUnlisted: here.unlisted.contains, mayGetRecord: { _ in false })
    }

    private func item(of photo: Photo, in list: StoredPhotoList) -> StoredPhotoList.Item? {
        list.folders.first { $0.path == photo.place.folder }?.items.first { $0.files.contains(photo.place.filename) }
    }

    /// Whether a photo can be one whose record is lost, or that is or was in an item with such a one.
    private func canBeUnknown(_ number: Int, _ photo: Photo, on device: Int) -> Bool {
        func like(_ number: Int) -> Set<Int> {
            let own = truth[number]
            return Set(
                truth.indices.filter {
                    truth[$0].alike == own.alike || !truth[$0].places.isDisjoint(with: own.places)
                })
        }
        let others = like(number)
        // The main file that had it beside it can be in another item since.
        func beside(_ numbers: Set<Int>) -> Set<Int> {
            Set(numbers.flatMap { truth[$0].beside.subtracting([$0]) }.flatMap(like))
        }
        let near = beside(others)
        if near.union(beside(near)).contains(where: { hasLostRecord($0, on: device) }) { return true }
        if let record = records[photo.place]?.record {
            return record.changed == nil && !record.values.tags.contains(Self.restricted)
        }
        return others.contains { hasLostRecord($0, on: device) || hasRecordWithoutFile($0, on: device) }
    }

    /// Whether a photo had a record at a refresh, and a device does not have it now, or not the restricted tag of it.
    private func hasLostRecord(_ number: Int, on device: Int) -> Bool {
        guard truth[number].hadRecord else { return false }
        if truth[number].wasAnother || truth[number].stampsOfRecords.count > 1
            || truth[number].identifiers.count > 1 && isAlikeAnother(number)
        {
            return true
        }
        guard let photo = devices[device].photos[number], listed(on: device).contains(photo),
            let record = records[photo.place]
        else { return true }
        // It can have a first record, or that of a photo that is alike, instead.
        return truth[number].hadRestrictedTag && !isPrivate(photo.place)
            || identifier(record).map { !truth[number].places.contains($0.place) } ?? truth[number].hadIdentifier
    }

    /// Whether a tag file has a record that names a place where a photo was, and that can be the one that it had: only one
    /// without a file there, where a device is given.
    private func hasRecordWithoutFile(_ number: Int, on device: Int? = nil) -> Bool {
        let taken = Set(device.map { listed(on: $0).map(\.place) } ?? [])
        return records.tags.contains { folder, file in
            file.records.contains { name, record in
                if taken.contains(PhotoPath(folder: folder, filename: name)) { return false }
                let isIt =
                    record.record.changed != nil || !truth[number].hadRestrictedTag
                    || record.record.values.tags.contains(Self.restricted)
                return isIt
                    && (truth[number].places.contains(PhotoPath(folder: folder, filename: name))
                        || identifier(record).map { truth[number].places.contains($0.place) } == true)
            }
        }
    }

    /// Whether a photo is another one to the core than that of the last list: it was changed and moved in between
    /// (ADR-0012), unless exiftool did it and all that it left tells so.
    private func isAnother(_ number: Int, _ photo: Photo, since last: Photo, on device: Int) -> Bool {
        guard photo.place != last.place, !photo.stamp.isSame(as: last.stamp) else { return false }
        let original = devices[device].originals[number]
        return original?.place != Self.original(of: photo.place) || original?.stamp.isSame(as: last.stamp) != true
            || listed(on: device).contains { $0.place == last.place }
    }

    private func isPrivate(_ place: PhotoPath) -> Bool {
        records[place]?.record.values.tags.contains(Self.restricted) == true
    }

    /// Whether a photo shows also where its record is lost: a record of its own that states a time is believed, one of the
    /// main file beside it that states a later one than then (PHOTOLIST-37.3), and one that waits is reported
    /// (RECORDS-25.4).
    private func isBelieved(
        _ photo: Photo, in item: StoredPhotoList.Item, since last: (main: Int, time: Date, isEnough: Bool)?,
        on device: Int
    ) -> Bool {
        if records.reported.contains(where: { $0.couldTake.contains(photo.place) }) { return true }
        guard let (main, time) = mainFile(of: item, beside: photo, on: device) else {
            return records[photo.place]?.record.changed != nil
        }
        return main == last?.main
            && (last?.isEnough == true ? time != nil : time ?? .distantPast > last?.time ?? .distantPast)
    }

    /// The main file of a photo's item and the last change that its record states, or nil where it is the photo itself.
    private func mainFile(
        of item: StoredPhotoList.Item, beside photo: Photo, on device: Int
    ) -> (main: Int, time: Date?)? {
        let place = PhotoPath(folder: photo.place.folder, filename: item.main)
        guard place != photo.place else { return nil }
        let main = devices[device].photos.first { $0.value.place == place }
        return main.map { ($0.key, records[place]?.record.changed) }
    }

    /// Whether a photo was private in the last list, and has not got another record that states a time (PHOTOLIST-37.3),
    /// nor does another photo have its record now.
    private func isStillPrivate(
        _ number: Int, _ photo: Photo, since list: KeptList, now: StoredPhotoList, on device: Int
    ) -> Bool {
        guard let last = list.hidden[number], !isAnother(number, photo, since: last, on: device),
            records[photo.place]?.record.changed == nil
        else { return false }
        // It has the place of another photo that was just like it: to the core, that one is still there.
        if list.photos.contains(where: { other, before in
            other != number && before.place == photo.place && before.stamp.isSame(as: photo.stamp)
        }) {
            return false
        }
        // It has the record of another photo that the list had, one that had its name or one that is alike (ADR-0012).
        let known = identifiers(in: list.list)
        if let stated = identifier(records[photo.place]), known[last.place]?.isSame(stated) != true,
            known.contains(where: { place, its in
                // Where the identifier names this photo's own path, and that one is still as it was, this is not that one.
                let isAsItWas = list.photos.values.contains { before in
                    before.place == place && listed(on: device).contains(before)
                }
                let isIt = stated.place != photo.place || place == photo.place || !isAsItWas
                return place != last.place && its.isSame(stated) && isIt
            })
        {
            return false
        }
        if let stated = identifier(records[photo.place]), known.values.contains(where: { $0.isSame(stated) }),
            !truth[number].places.contains(stated.place)
                || !truth[number].stamps.contains(where: { $0.isSame(as: stated.stamp) })
        {
            return false
        }
        return !hasAnotherItsRecord(number, since: last, list, now: now, on: device)
    }

    /// Whether another photo has the record of a photo that was private in a list (ADR-0012): one that has its place now, or
    /// the one where its record was lost, one whose record states its identifier, or one that is alike, where each record of
    /// the private ones among these is there. A photo in a folder that lists nothing loses its record to such a one too, and
    /// the list does not remember that once the folder lists it again.
    private func hasAnotherItsRecord(
        _ number: Int, since last: Photo, _ list: KeptList, now: StoredPhotoList, on device: Int
    ) -> Bool {
        let known = identifiers(in: list.list)
        let lost = (list.list.away ?? []).filter { $0.photos.contains(last.place.path) }
        let places = [last.place] + lost.flatMap(\.records).map { PhotoPath($0.place) }
        let identifiers =
            places.compactMap { known[$0] } + lost.flatMap(\.records).compactMap { PhotoIdentifier($0.photo) }
        // To the list, each of these could be the photo as well, and one record that is there counts for one that is lost.
        let same = Set(lost.flatMap(\.photos).map { PhotoPath($0) }).subtracting([last.place])
        let here = devices[device].photos
        for (other, photo) in here where other != number {
            // To the core, this one is still there as it was.
            if photo.place == last.place, photo.stamp.isSame(as: last.stamp) { return true }
            // One that is not like it has its own.
            if places.contains(photo.place) || !truth[other].places.isDisjoint(with: same), isPrivate(photo.place),
                truth[number].stamps.contains(where: { $0.isSame(as: photo.stamp) })
            {
                return true
            }
            guard let stated = identifier(records[photo.place]) else { continue }
            if identifiers.contains(where: { $0.isSame(stated) }) { return true }
        }
        // Each record of a photo that appeared, and is like it, counts for one that shows.
        let appeared = here.values.filter { photo in
            photo.stamp.isSame(as: last.stamp) && isPrivate(photo.place)
                && !list.photos.values.contains { $0.place == photo.place && $0.stamp.isSame(as: photo.stamp) }
        }
        let showing = list.hidden.filter { other, before in
            guard other != number else { return true }
            guard before.stamp.isSame(as: last.stamp), let photo = here[other], let item = item(of: photo, in: now)
            else { return false }
            return item.recordIsUnreadable != true && records[photo.place]?.record.changed == nil
                && !isPrivate(photo.place)
        }
        if appeared.count >= showing.count { return true }
        let alike = here.filter { truth[$0.key].alike == truth[number].alike }
        // It is one of them itself, also while it is nowhere.
        let hidden = Set(alike.keys).union([number]).filter { list.hidden[$0] != nil }
        return alike.values.filter { isPrivate($0.place) }.count >= hidden.count
    }

    /// The identifiers of the photos that a list knows, by the places of their files or of their records.
    private func identifiers(in list: StoredPhotoList) -> [PhotoPath: PhotoIdentifier] {
        var result: [PhotoPath: PhotoIdentifier] = [:]
        for record in (list.away ?? []).flatMap(\.records) {
            result[PhotoPath(record.place)] = PhotoIdentifier(record.photo)
        }
        for folder in list.allFolders {
            for file in folder.files {
                let place = PhotoPath(folder: folder.path, filename: file.name)
                result[place] =
                    file.photo.flatMap(PhotoIdentifier.init) ?? PhotoIdentifier(place: place, stamp: file.stamp)
            }
        }
        return result
    }

    /// The identifier that a record states.
    private func identifier(_ record: StoredRecord?) -> PhotoIdentifier? {
        record?.stated.photo.flatMap(PhotoIdentifier.init)
    }
}

extension StoredPhotoList {
    /// Whether it names the file of a photo at its path, with its size and its time.
    fileprivate func names(_ photo: Photo?) -> Bool {
        guard let photo else { return false }
        return allFolders.contains { folder in
            folder.path == photo.place.folder
                && folder.files.contains { $0.name == photo.place.filename && $0.stamp == photo.stamp }
        }
    }
}

// MARK: - Tags that are made private and public again

/// Two or three devices that work on the tags of one library, each in its folder.
private struct TagsOnDevices {
    /// What a person does in a library, once with what the library has when this is made. It can be cut off and done again.
    typealias Work = (Library) throws -> (inout Library) throws -> Void

    struct Here {
        var folder: DeviceFolder
        /// In minutes.
        let clock: Double
        var files: [String: Data]
        var lines: [LoggedChange]
        /// Which of the versions in the drive each file is, but for one that the drive did not take.
        var versions: [String: Int]
        /// The files that the device has read, or written, as they are.
        var read: Set<String> = []
        /// The lines of the logs that those knew who wrote the settings that are here, and those that the drive keeps beside.
        var known: Set<String>
        var knownBeside: Set<String> = []
    }

    /// The tag that is private from the start. Nobody takes it off, whatever its name is, before the end.
    static let secret: TagPath = "私人|日記"
    static let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg", "京都/3.jpg", "京都/4.jpg"]
    /// Those that have it. Nobody takes it from them.
    static let secretPhotos = ["旅行/1.jpg", "京都/3.jpg"]
    static let names = ["甲", "乙", "丙", "丁", "戊"]
    static let all = [
        Device(id: "00000000-0000-4000-8000-000000000000", name: "0"),
        Device(id: "10000000-0000-4000-8000-000000000000", name: "1"),
        Device(id: "20000000-0000-4000-8000-000000000000", name: "2"),
    ]

    let folder: URL
    let drive: LibraryOfDevices.Drive
    var lot: Lot
    var devices: [Here]
    /// What the drive has.
    var files: [String: (contents: Data, version: Int, known: Set<String>)]
    /// The minutes that have passed.
    var now = 60.0
    /// Whether nobody has shown the private tag yet.
    var hasSecrets = true
    var problems: [String] = []

    static func makeStart(in root: URL) throws -> DeviceFolder {
        var start = try DeviceFolder(root.appendingPathComponent("start"), all[0], photos: photos)
        try start.save(at: 0) { list in
            for tag in ["私人|日記", "分級|限制級", "分級|普通級", "朋友|阿明", "地點|京都"] { try list.add(TagPath(tag)) }
        }
        try start.restrict([secret], at: 10)
        try start.library.change(photos, at: at(20)) { photo, values in
            values.tags = [secretPhotos.contains(photo.path) ? secret : "分級|限制級", "地點|京都"]
        }
        try start.library.saveAsTemplate(named: "旅行")
        for device in all.dropFirst() { try start.replace(device.log, with: Data()) }
        return start
    }

    init(seed: Int, _ start: DeviceFolder, in root: URL) throws {
        var lot = Lot(state: UInt64(seed))
        let folder = root.appendingPathComponent("\(seed)")
        self.folder = folder
        drive = LibraryOfDevices.Drive.allCases.randomElement(using: &lot)!
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let (contents, lines) = (try start.files, try start.library.loggedChanges())
        let known = Set(lines.map(\.id))
        files = contents.mapValues { ($0, 0, known) }
        devices = try Self.all.prefix(Int.random(in: 2...3, using: &lot)).map { device in
            var here = try start.copy(to: folder.appendingPathComponent(device.name), as: device)
            here.install = folder.appendingPathComponent("install \(device.name)")
            here.library = try here.open()
            return Here(
                folder: here, clock: Double(Int.random(in: -20...20, using: &lot)), files: contents,
                lines: lines, versions: contents.mapValues { _ in 0 }, known: known)
        }
        self.lot = lot
    }

    func remove() throws { try FileManager.default.removeItem(at: folder) }

    /// Many things happen, and then every device gets every file. After that, a person shows one tag, hides it again on
    /// another device, and shows all.
    mutating func work() async throws {
        for _ in 0..<Int.random(in: 10...40, using: &lot) { try await step() }
        try await bringAll()
        try checkWhatIsPrivate()

        let device = devices.indices.randomElement(using: &lot)!
        let before = Set(rules(on: device).map(\.key))
        guard let shown = rules(on: device).randomElement(using: &lot) else { return }
        hasSecrets = false
        try restrict(rules(on: device).without([shown]), takingOff: [shown], on: device, isWhole: true)
        try await bringAll()
        for device in devices.indices where Set(rules(on: device).map(\.key)) != before.subtracting([shown.key]) {
            problems.append("\(shown.text) was taken off, and \(device) has \(rules(on: device).map(\.text))")
        }
        let other = devices.indices.randomElement(using: &lot)!
        try restrict(rules(on: other) + [shown], on: other, isWhole: true)
        try await bringAll()
        for device in devices.indices where !before.isSubset(of: rules(on: device).map(\.key)) {
            problems.append("\(shown.text) was restricted again, and \(device) has \(rules(on: device).map(\.text))")
        }
        let last = devices.indices.randomElement(using: &lot)!
        try restrict([], takingOff: rules(on: last), on: last, isWhole: true)
        try await bringAll()
        for device in devices.indices where !rules(on: device).isEmpty {
            problems.append("all was taken off, and \(device) has \(rules(on: device).map(\.text))")
        }
    }

    private func rules(on device: Int) -> [TagPath] { devices[device].folder.library.rules.restrictedTags }

    /// What somebody sees on a device before something is done there. Without settings, the open library has what is
    /// restricted.
    private func look(on device: Int) throws -> Look {
        let files = devices[device].files
        return try Look(files, restricting: files[Library.settingsFile] == nil ? rules(on: device) : nil)
    }

    // MARK: - What happens

    private mutating func step() async throws {
        now += 1
        let device = devices.indices.randomElement(using: &lot)!
        let library = devices[device].folder.library
        let time = at(now + devices[device].clock)
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<18: try await update(on: device)
        case 18..<44:
            // Mostly one that somebody has made private or public before.
            let named = devices[device].lines.compactMap(\.restrictedTags).flatMap { $0.added + $0.removed }.distinct
            let tags = lot.isDrawn(70) ? named : library.tagList.items.map(\.path)
            guard let tag = tags.randomElement(using: &lot) else { return }
            if lot.isDrawn(40) { try await turnTwice(tag, on: device) } else { try await turn(tag, on: device) }
        case 44..<60:
            guard let edit = edit(of: library.tagList) else { return }
            try run(on: device) { library in
                var tagList = library.tagList
                try edit(&tagList)
                return { [tagList] in try $0.save(tagList, at: time) }
            }
        case 60..<68:
            let photo = Self.photos.randomElement(using: &lot)!
            let secrets = secretNames(in: lines)
            let given = library.tagList.tags.randomElement(using: &lot)
            let (rating, isTaken) = (Int(now) % 6, lot.isDrawn(40))
            try run(on: device) { _ in
                { library in
                    try library.change([photo], at: time) { _, values in
                        values.rating = rating
                        if isTaken, let tag = values.tags.first(where: { !secrets.contains($0) }) {
                            values.tags = values.tags.without([tag])
                        } else if let given {
                            values.tags.append(given)
                        }
                    }
                }
            }
        case 68..<73:
            let secrets = Set(secretNames(in: lines).map(\.key))
            func isSecret(_ values: RecordValues) -> Bool { !secrets.isDisjoint(with: values.tags.map(\.key)) }
            let changes = devices[device].lines.filter { line in
                !line.records.isEmpty && line.records.allSatisfy { isSecret($0.before) || !isSecret($0.after) }
            }
            guard let id = changes.randomElement(using: &lot)?.id else { return }
            try run(on: device) { _ in { try $0.undo(id, at: time) } }
        case 73..<76 where devices[device].files[Library.settingsFile] != nil: try open(on: device)
        case 73..<80: try openWithoutSettings(on: device)
        default:
            let files = waiting(for: device)
            // The settings often come before the logs.
            let settings = lot.isDrawn(40) ? files.first { $0 == Library.settingsFile } : nil
            if let file = settings ?? files.randomElement(using: &lot) { try bring(file, to: device) }
        }
    }

    /// Makes a public tag private, or a private one public. That is at once and for good: no update brings the tag back which
    /// knew all that this device knew.
    private mutating func turn(_ tag: TagPath, on device: Int) async throws {
        let isUpToDate = lot.isDrawn(50)
        if isUpToDate { try await update(on: device) }
        let rules = rules(on: device)
        guard rules.contains(tag) else {
            try restrict(rules + [tag], on: device)
            return
        }
        guard !secretNames(in: lines).contains(where: TagSet([tag]).covers) else { return }
        let isSaved = try restrict(rules.without([tag]), takingOff: [tag], on: device)
        if isSaved, self.rules(on: device).contains(tag) {
            problems.append("\(tag.text) was taken off on \(device) and stays")
        }
        guard isUpToDate, !self.rules(on: device).contains(tag) else { return }
        try await update(on: device)
        if self.rules(on: device).contains(tag) { problems.append("\(tag.text) comes back on \(device)") }
    }

    /// Does that twice, so that all is as it was. Another device hears of each time by the settings, by the log, or not yet.
    private mutating func turnTwice(_ tag: TagPath, on device: Int) async throws {
        let other = devices.indices.filter { $0 != device }.randomElement(using: &lot)!
        for _ in 1...2 {
            now += 1
            try await turn(tag, on: device)
            for file in [devices[device].folder.device.log, Library.settingsFile] where lot.isDrawn(60) {
                try bring(file, to: other)
            }
            if lot.isDrawn(60) { try await update(on: other) }
        }
    }

    /// The drive has taken the settings away, or did so before. The app opens the library without them, and makes none until
    /// they come back or a person saves some (BROWSE-38.2). What only they restricted is not known here then.
    private mutating func openWithoutSettings(on device: Int) throws {
        let (folder, file) = (devices[device].folder, Library.settingsFile)
        let settings = folder.folder.appendingPathComponent(file)
        folder.drive.remove(folder.drive.otherVersions(of: settings), of: settings)
        devices[device].files[file] = nil
        devices[device].versions[file] = -1
        (devices[device].known, devices[device].knownBeside) = ([], [])
        try devices[device].folder.goOnWithoutSettings()
        let before = try Look(devices[device].files, restricting: [])
        try didRun(on: device, since: before, takingOff: [], isUpdate: true, isCut: false)
    }

    /// One of the changes that a person can make in a tag list, or nil where it is not possible.
    private mutating func edit(of tagList: TagList) -> ((inout TagList) throws -> Void)? {
        let secrets = secretNames(in: lines)
        // Half of them change the name of the private tag, or of a category that it is in.
        let own = tagList.items.map(\.path).filter { secrets.contains(where: TagSet([$0]).covers) }
        let items = lot.isDrawn(50) && !own.isEmpty ? own : tagList.items.map(\.path)
        guard let item = items.randomElement(using: &lot) else { return nil }
        let name = Self.names.randomElement(using: &lot)!
        let category = tagList.categories.randomElement(using: &lot)
        let other = tagList.tags.randomElement(using: &lot)
        let isSecret = own.contains(item)
        let edit: (inout TagList) throws -> Void
        switch Int.random(in: 0..<100, using: &lot) {
        case 0..<45: edit = { _ = try $0.rename(item, to: name) }
        case 45..<75: edit = { _ = try $0.move(item, to: category) }
        case 75..<85 where other != nil: edit = { _ = try $0.merge(item, into: other!) }
        case 85..<90 where !isSecret: edit = { _ = try $0.delete(item) }
        default: edit = { _ = try $0.addTag(name, in: category) }
        }
        var tried = tagList
        return (try? edit(&tried)).map { edit }
    }

    /// Returns whether the rules were saved.
    @discardableResult
    private mutating func restrict(
        _ tags: [TagPath], takingOff off: [TagPath] = [], on device: Int, isWhole: Bool = false
    ) throws -> Bool {
        let time = at(now + devices[device].clock)
        return try run(on: device, takingOff: off, isWhole: isWhole, savesRules: true) { library in
            var rules = library.rules
            rules.restrictedTags = tags
            return { [rules] in try $0.save(rules, at: time) }
        }
    }

    /// An update, the one of the app, which also gives a list, or a refresh, in which it is the same.
    private mutating func update(on device: Int, isWhole: Bool = false) async throws {
        if !isWhole, lot.isDrawn(20) { try await refreshWhileFilesCome(on: device) }
        var list: PhotoList?
        if lot.isDrawn(30) {
            if !isWhole, lot.isDrawn(40) {
                list = try await refreshWithoutSomeFiles(on: device)
            } else {
                let before = try look(on: device)
                list = try await devices[device].folder.library.refresh().list
                try didRun(on: device, since: before, takingOff: [], isUpdate: true, isCut: false)
            }
        } else if lot.isDrawn(50) {
            try run(on: device, isUpdate: true, isWhole: isWhole) { _ in
                { library in
                    // One that is cut off gives none.
                    list = nil
                    list = try library.bringUpToDateWithList().list
                }
            }
        } else {
            try run(on: device, isUpdate: true, isWhole: isWhole) { _ in { try $0.bringUpToDate() } }
        }
        guard let list else { return }
        var next = try devices[device].folder.copy(to: folder.appendingPathComponent("next"))
        defer { try? FileManager.default.removeItem(at: next.folder) }
        try await checkNext(list, in: &next)
        guard hasSecrets else { return }
        let (look, filter) = (try look(on: device), PhotoFilter(hiddenTags: rules(on: device)))
        for item in list.items.filter(filter.matches)
        where Self.secretPhotos.contains(item.photo.path) && look.hides(item.photo.path) {
            problems.append("a list shows \(item.photo.path) on \(device)")
        }
    }

    /// Refreshes a copy of a device's library, while the drive brings some of the files that wait: right before the refresh
    /// brings the library up to date, or once the photos were read. At times others are thrown out, and there is no network.
    private mutating func refreshWhileFilesCome(on device: Int) async throws {
        let files = waiting(for: device).filter { _ in lot.isDrawn(60) }.map { ($0, self.files[$0]!.contents) }
        var copy = try devices[device].folder.copy(to: folder.appendingPathComponent("meanwhile"))
        copy.install = folder.appendingPathComponent("install meanwhile")
        defer { for folder in [copy.folder, copy.install!] { try? FileManager.default.removeItem(at: folder) } }
        var away: [String] = []
        if lot.isDrawn(30) {
            copy.library = try copy.open()
            try await copy.library.refresh()
            let all = try copy.files.keys.filter { !$0.contains("/templates/") } + [PhotoListCache.list]
            away = all.sorted().filter { file in !files.contains { $0.0 == file } && lot.isDrawn(50) }
        }
        // What the device wrote and the drive did not take stays beside the file that comes.
        let taken = drive != .keepsBoth ? nil : devices[device].files.filter { devices[device].versions[$0.key] != nil }
        let (here, done) = (copy, lot.isDrawn(50) ? 0 : Self.photos.count)
        do {
            let list = try await here.without(away) {
                try await copy.library.refresh { step in
                    guard step.done == done else { return }
                    do {
                        for (file, contents) in files {
                            if let taken, let there = try? here.contents(file), there != taken[file] {
                                here.drive.keep(there, of: file)
                            }
                            try here.replace(file, with: contents)
                        }
                    } catch { Issue.record(error) }
                }.list
            }
            try await checkNext(list, in: &copy)
        } catch LibraryError.notDownloaded where !away.isEmpty {
        }
    }

    /// The next refresh hides no photo that is in a list and shows (PHOTOLIST-6.4). `here` is a copy of the library with the
    /// rules that came with the list.
    private mutating func checkNext(_ list: PhotoList, in here: inout DeviceFolder) async throws {
        let shown = list.items.filter(PhotoFilter(hiddenTags: here.library.rules.restrictedTags).matches).map(\.photo)
        let next = try await here.library.refresh().list
        let filter = PhotoFilter(hiddenTags: here.library.rules.restrictedTags)
        for item in next.items where shown.contains(item.photo) && !filter.matches(item) {
            problems.append("the refresh after \(here.device.name) made a list hides \(item.photo.path) in it")
        }
    }

    // MARK: - What the core does

    /// The file at which something is cut off, and what somebody sees once it is done, and after an update.
    private struct Stop {
        let file: String
        /// Whether only the second time counts that an update writes the settings.
        let isLast: Bool
        let done: Look
        let end: Look
    }

    /// Does something on a device, sometimes cut off at one of the files that it writes, and then sometimes once more.
    /// Returns whether it came to its end.
    @discardableResult
    private mutating func run(
        on device: Int, takingOff off: [TagPath] = [], isUpdate: Bool = false, isWhole: Bool = false,
        savesRules: Bool = false, _ work: Work
    ) throws -> Bool {
        let here = devices[device].folder
        let run = try work(here.library)
        if !isWhole, lot.isDrawn(20) {
            try runWithoutSomeFiles(
                work, run, on: device, takingOff: off, isUpdate: isUpdate, savesRules: savesRules)
            return true
        }
        var stop = isWhole || !lot.isDrawn(20) ? nil : try drawStop(of: work, on: device, isUpdate: isUpdate)
        while true {
            let before = try look(on: device)
            var isCut = false
            do {
                if let stop {
                    try here.lock(stop.file, once: stop.isLast ? CutOffTests.template : nil) {
                        try run(&devices[device].folder.library)
                    }
                } else {
                    try run(&devices[device].folder.library)
                }
            } catch is TagListError {
            } catch {
                guard let stop else { throw error }
                isCut = true
                let look = try devices[device].folder.look
                let leaks = leaks(in: look, since: before, stop.done, stop.end, isUpdate: isUpdate)
                if !leaks.isEmpty { problems.append("cut off at \(stop.file), \(device) shows \(leaks)") }
            }
            try didRun(
                on: device, since: before, takingOff: off, isUpdate: isUpdate, isCut: isCut, savesRules: savesRules)
            guard isCut, lot.isDrawn(50) else { return !isCut }
            stop = nil
        }
    }

    /// Does something while the drive has thrown out some of the files, and mostly has no network for them. It comes to the
    /// same as with all of them, or it is refused, and nothing is written: where it is to change one of these, or where one
    /// is not what the device has read (LIBRARY-31.2, LIBRARY-36.1).
    private mutating func runWithoutSomeFiles(
        _ work: Work, _ run: (inout Library) throws -> Void, on device: Int, takingOff off: [TagPath], isUpdate: Bool,
        savesRules: Bool
    ) throws {
        let here = devices[device].folder
        let (before, look) = (try here.files, try look(on: device))
        var whole = try here.copy(to: folder.appendingPathComponent("whole"))
        defer { try? FileManager.default.removeItem(at: whole.folder) }
        var isPossible = true
        do { try work(whole.library)(&whole.library) } catch is TagListError { isPossible = false }
        let written = try whole.files(otherThanIn: here)
        // A device does not remember templates.
        let files = before.keys.filter { !$0.contains("/templates/") }.sorted().filter { _ in lot.isDrawn(50) }
        let canFetch = lot.isDrawn(30)
        do {
            try here.without(files, canFetch: canFetch) { try run(&devices[device].folder.library) }
            if try !isSame(devices[device].folder, as: whole, since: before, written, isUpdate: isUpdate) {
                problems.append("without \(files), \(device) comes to something else")
            }
        } catch is TagListError {
            if isPossible { problems.append("without \(files), \(device) cannot change the tag list") }
        } catch LibraryError.notDownloaded(let file, _) {
            if canFetch || isKnown(file, without: files, written, on: device) {
                problems.append("\(device) needs \(file)")
            }
            if try here.files != before { problems.append("without \(file), \(device) writes something") }
            do {
                try run(&devices[device].folder.library)
            } catch is TagListError {
                if isPossible { problems.append("\(device) cannot change the tag list any more") }
            }
        }
        try didRun(on: device, since: look, takingOff: off, isUpdate: isUpdate, isCut: false, savesRules: savesRules)
    }

    /// Whether what was done while files were away comes to the same as with all of them. An update leaves all tag files where
    /// it cannot change one, or has made the same changes twice (RECORDS-43.2). What it restricts is in the settings then too.
    private func isSame(
        _ here: DeviceFolder, as whole: DeviceFolder, since before: [String: Data], _ written: Set<String>,
        isUpdate: Bool
    ) throws -> Bool {
        let (after, look, done) = (try here.files, try here.look, try whole.look)
        if look == done { return true }
        let tagFiles = before.keys.filter { $0.hasSuffix(TagFile.name) }
        guard isUpdate, !written.isDisjoint(with: tagFiles), tagFiles.allSatisfy({ after[$0] == before[$0] }) else {
            return false
        }
        return Set(look.names[""]!.map(\.key)) == Set(done.names[""]!.map(\.key))
            && done.restrictedTags.without(look.restrictedTags).isEmpty
    }

    /// Whether a device can go by what it remembers of a file, since it does not change it. Without a tag file that it is to
    /// change, an update leaves them all, and then the settings can have to keep more than with them (LIBRARY-26.2).
    private func isKnown(_ file: String, without files: [String], _ written: Set<String>, on device: Int) -> Bool {
        let leavesTagFiles = files.contains { $0.hasSuffix(TagFile.name) && written.contains($0) }
        return devices[device].read.contains(file) && !written.contains(file)
            && !(file == Library.settingsFile && leavesTagFiles)
    }

    /// Refreshes while the drive has thrown out some of the files, and mostly has no network for them. The list says of each
    /// photo what it says with all of them, but for a record that only the last list of this device knows, or the refresh is
    /// refused as an update is.
    private mutating func refreshWithoutSomeFiles(on device: Int) async throws -> PhotoList? {
        let here = devices[device].folder
        let (before, look) = (try here.files, try look(on: device))
        var whole = try here.copy(to: folder.appendingPathComponent("whole"))
        defer { try? FileManager.default.removeItem(at: whole.folder) }
        let list = try await whole.library.refresh().list
        let written = try whole.files(otherThanIn: here)
        let cache = here.folder.appendingPathComponent(PhotoListCache.list)
        let all = before.keys + (FileManager.default.fileExists(atPath: cache.path) ? [PhotoListCache.list] : [])
        let files = all.filter { !$0.contains("/templates/") }.sorted().filter { _ in lot.isDrawn(50) }
        let canFetch = lot.isDrawn(30)
        var given: PhotoList?
        do {
            given = try await here.without(files, canFetch: canFetch) {
                try await devices[device].folder.library.refresh().list
            }
            if try !isSame(devices[device].folder, as: whole, since: before, written, isUpdate: true) {
                problems.append("without \(files), a refresh of \(device) comes to something else")
            }
        } catch LibraryError.notDownloaded(let file, _) {
            if canFetch || file == PhotoListCache.list || isKnown(file, without: files, written, on: device) {
                problems.append("a refresh of \(device) needs \(file)")
            }
            if try here.files != before { problems.append("without \(file), a refresh of \(device) writes something") }
            given = try await devices[device].folder.library.refresh().list
        }
        for item in list.items {
            let record = given?.items.first { $0.photo == item.photo }?.record
            if record != item.record, record != .unreadable {
                problems.append("without \(files), the list of \(device) has another record of \(item.photo)")
            }
        }
        try didRun(on: device, since: look, takingOff: [], isUpdate: true, isCut: false)
        return given
    }

    /// Opens the library again, and then while the drive cannot fetch the settings, or the tag list, or both.
    private mutating func open(on device: Int) throws {
        let here = devices[device].folder
        let library = try here.open()
        devices[device].folder.library = library
        for files in [[Library.settingsFile], [Library.tagListFile], FilesHad.all] {
            var other = library
            try here.without(files) { other = try here.open() }
            if other.rules != library.rules || other.tagList.items.map(\.path) != library.tagList.items.map(\.path) {
                problems.append("without \(files), \(device) opens the library with something else")
            }
        }
    }

    /// Does it in a copy, to know what it writes.
    private mutating func drawStop(of work: Work, on device: Int, isUpdate: Bool) throws -> Stop? {
        let start = devices[device].folder
        var whole = try start.copy(to: folder.appendingPathComponent("whole"))
        defer { try? FileManager.default.removeItem(at: whole.folder) }
        do { try work(whole.library)(&whole.library) } catch is TagListError { return nil }
        let done = try whole.look
        guard let file = try whole.files(otherThanIn: start).sorted().randomElement(using: &lot) else { return nil }
        try whole.library.bringUpToDate()
        let end = try whole.look
        let leaks = leaks(in: done, since: try look(on: device), done, end, isUpdate: isUpdate)
        if !leaks.isEmpty { problems.append("before an update, \(device) shows \(leaks)") }
        return Stop(
            file: file, isLast: isUpdate && file == Library.settingsFile && lot.isDrawn(50), done: done, end: end)
    }

    /// What shows too early. Only the name of a tag that was just added may, until the next update.
    private func leaks(
        in look: Look, since before: Look, _ done: Look, _ end: Look, isUpdate: Bool
    ) -> [String] {
        let isAdded = !isUpdate && done.names[""]!.count > before.names[""]!.count
        return look.leaks(since: before, done: done, until: end) { _, place in isAdded && place.isEmpty }
    }

    /// Checks what became of the restricted tags, and passes on to the drive what the device wrote.
    private mutating func didRun(
        on device: Int, since before: Look, takingOff off: [TagPath], isUpdate: Bool, isCut: Bool,
        savesRules: Bool = false
    ) throws {
        let here = devices[device].folder
        let (files, lines) = (try here.files, try DeviceLogs(in: here.library).lines)
        let after = try here.look
        if savesRules, !isCut {
            // What the next update restricts is hidden now (LIBRARY-39.1).
            var next = try here.copy(to: folder.appendingPathComponent("next"))
            defer { try? FileManager.default.removeItem(at: next.folder) }
            try next.library.bringUpToDate()
            let restricted = try next.look.restricted
            for (place, tags) in after.names {
                for tag in tags where restricted.covers(tag) && !after.restricted.covers(tag) {
                    problems.append("a save of the rules on \(device) shows \(tag.text) at \(place)")
                }
            }
        }
        devices[device].lines = lines
        let knew = devices[device].known.union(isUpdate ? devices[device].knownBeside : [])
        let left = before.restrictedTags.without(after.restrictedTags).without(off)
        for tag in left where !isTakenOff(tag, in: lines, by: knew) {
            problems.append("\(tag.text) leaves the settings of \(device)")
        }
        if hasSecrets, isUpdate, !isCut {
            for tag in secretNames(in: lines)
            where !after.restricted.covers(tag) || !TagSet(here.library.rules.restrictedTags).covers(tag) {
                problems.append("\(tag.text) shows on \(device)")
            }
        }

        if devices[device].files[Library.settingsFile] == nil {
            // Only a person's save makes some again (BROWSE-38.2).
            let hasSettings = files[Library.settingsFile] != nil
            if hasSettings, !savesRules { problems.append("\(device) has settings that nobody saved") }
            if !hasSettings, savesRules, !isCut { problems.append("\(device) lacks settings that a person saved") }
        }

        if isUpdate && !isCut || files[Library.settingsFile] != devices[device].files[Library.settingsFile] {
            devices[device].known = knew.union(lines.map(\.id))
            if isUpdate { devices[device].knownBeside = [] }
        }
        if isUpdate, !isCut { devices[device].read = Set(files.keys) }
        for (file, contents) in files.inOrder(of: \.key) where devices[device].files[file] != contents {
            devices[device].files[file] = contents
            devices[device].read.insert(file)
            let version = self.files[file]!.version
            // A log is written by its device alone.
            if devices[device].versions[file] == version || drive == .keepsLast || file.hasSuffix(".jsonl") {
                self.files[file] = (contents, version + 1, devices[device].known)
                devices[device].versions[file] = version + 1
            } else {
                devices[device].versions[file] = nil
            }
        }
    }

    // MARK: - What has to be so

    /// The lines of all logs.
    private var lines: [LoggedChange] { devices.indices.flatMap(ownLines) }

    private func ownLines(of device: Int) -> [LoggedChange] {
        devices[device].lines.filter { $0.device.id == Self.all[device].id }
    }

    /// The names of the private tag, as far as these lines tell: each that a change put in the place of another one, or the
    /// other way round, but for one that a person took off later, where the other one stayed. Only a change that puts it in
    /// the place of that one again brings it back, and not one the other way round, such as an undo (LIBRARY-33.2).
    private func secretNames(in lines: [LoggedChange]) -> [TagPath] {
        let changes = lines.flatMap { line in line.tagChanges.map { (from: $0.from, to: $0.to, time: line.time) } }
        var names = [Self.secret]
        var next = 0
        while next < names.count {
            let name = names[next]
            let own = changes.filter { $0.from == name || $0.to == name }
            for change in own {
                let other = change.from == name ? change.to : change.from
                let first = own.filter { $0.from == other || $0.to == other }.map(\.time).min()!
                let since = change.to == other ? change.time : first
                let isOff = lines.compactMap(\.restrictedTags).contains {
                    $0.changed > since && $0.removed.contains(other) && TagSet($0.added).covers(name)
                }
                if !names.contains(other), !isOff { names.append(other) }
            }
            next += 1
        }
        return names
    }

    /// Whether the last change to the restricted tags that names a tag in the logs here took it off, and nobody who wrote
    /// the settings knew of a later one that names it (LIBRARY-23.3, LIBRARY-38.1). One that only gives its place to
    /// another name of it, beside which a person took it off, does not bring it back (LIBRARY-33.2).
    private func isTakenOff(_ tag: TagPath, in lines: [LoggedChange], by known: Set<String>) -> Bool {
        let changes = lines.compactMap { line in line.restrictedTags.map { (id: line.id, tags: $0) } }
            .filter { ($0.tags.added + $0.tags.removed).contains(tag) }
        guard let (id, last) = changes.max(by: { $0.tags.changed < $1.tags.changed }), last.removed.contains(tag) else {
            return false
        }
        // Who knew of that and still wrote the tag keeps it only until the next update (LIBRARY-26.2).
        let isKnown = known.contains(id)
        let names = self.lines.filter { $0.time < last.changed }.flatMap(\.tagChanges)
            .compactMap { $0.from == tag ? $0.to : $0.to == tag ? $0.from : nil }
            .filter(TagSet(last.added).covers)
        return !self.lines.contains { line in
            known.contains(line.id)
                && (line.time > last.changed
                    && line.tagChanges.contains { $0.to == tag || !isKnown && $0.from == tag && !names.contains($0.to) }
                    || line.restrictedTags.map { $0.changed > last.changed && $0.added.contains(tag) } ?? false)
        }
    }

    /// Once every device has every file.
    private mutating func checkWhatIsPrivate() throws {
        let lines = lines
        for (number, here) in devices.enumerated() {
            let look = try Look(here.files)
            for photo in Self.secretPhotos where !look.hides(photo) { problems.append("\(number) shows \(photo)") }
            // The last change of a tag says whether it is restricted. Another name of it can keep it so.
            let changes = lines.compactMap(\.restrictedTags).sorted { $0.changed < $1.changed }
            for tag in changes.flatMap({ $0.added + $0.removed }).distinct {
                let named = changes.filter { ($0.added + $0.removed).contains(tag) }
                let isAdded = named.last!.added.contains(tag)
                // Of what two devices did at the same time, either can stay (LIBRARY-38.1).
                if named.contains(where: { $0.changed == named.last!.changed && $0.added.contains(tag) != isAdded }) {
                    continue
                }
                let hasOtherNames = lines.flatMap(\.tagChanges).contains { $0.from == tag || $0.to == tag }
                if look.restrictedTags.contains(tag) != isAdded, isAdded || !hasOtherNames {
                    problems.append("the last change of \(tag.text) is not what \(number) has")
                }
            }
        }
    }

    // MARK: - What the drive does

    private func waiting(for device: Int) -> [String] {
        files.filter { devices[device].versions[$0.key] != $0.value.version }.keys.sorted()
    }

    private mutating func bring(_ file: String, to device: Int) throws {
        let (contents, version, known) = files[file]!
        if drive == .keepsBoth, devices[device].versions[file] == nil {
            devices[device].folder.drive.keep(devices[device].files[file]!, of: file)
            if file == Library.settingsFile { devices[device].knownBeside.formUnion(devices[device].known) }
        }
        // Each version has a time of its own, as with any drive.
        try devices[device].folder.replace(file, with: contents, at: at(Double(version)))
        devices[device].files[file] = contents
        devices[device].read.remove(file)
        devices[device].versions[file] = version
        if file == Library.settingsFile { devices[device].known = known }
        if let writer = devices.indices.first(where: { devices[$0].folder.device.log == file }) {
            let others = devices[device].lines.filter { $0.device.id != Self.all[writer].id }
            devices[device].lines = others + ownLines(of: writer)
        }
    }

    /// Brings every file to every device, and has each of them brought up to date, until none of them writes any more.
    private mutating func bringAll() async throws {
        for _ in 0..<20 {
            var isDone = true
            for device in devices.indices {
                for file in waiting(for: device) { try bring(file, to: device) }
                // Otherwise it leaves a change to a record that it made twice.
                devices[device].folder.library = try devices[device].folder.open()
                let before = devices[device].files
                try await update(on: device, isWhole: true)
                if devices[device].files != before { isDone = false }
            }
            if isDone { return }
        }
        problems.append("the devices write in turn, without an end")
    }
}
