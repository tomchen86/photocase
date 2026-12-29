import Foundation
import PhotocaseCore
import Synchronization
import Testing

@testable import PhotocaseAppModel

/// Does not say whether `旅行/b.png` is downloaded before `letGo`, so that a refresh stands still there.
private final class HoldingDrive: CloudDrive {
    private let isHeld = Mutex(true)

    func letGo() { isHeld.withLock { $0 = false } }

    func isDownloaded(_ file: URL) -> Bool {
        while file.path.hasSuffix("旅行/b.png"), isHeld.withLock({ $0 }) { Thread.sleep(forTimeInterval: 0.02) }
        return true
    }
    func otherVersions(of file: URL) throws -> [FileVersion] { [] }
    func remove(_ versions: [FileVersion], of file: URL) throws {}
    func download(_ file: URL) throws {}
}

/// The photos of a library that come while it is read for the first time.
@MainActor @Suite struct PhotosThatComeTests {
    private let locale = Locale(identifier: "zh_Hant_TW")
    private let secret: TagPath = "分級|限制級"

    /// Numbers that look random and are the same in each run.
    private struct Lot: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    private func taken(_ lot: inout Lot) -> DateTaken? {
        if Int.random(in: 0..<5, using: &lot) == 0 { return nil }
        let time = LocalTime(
            year: .random(in: 2024...2026, using: &lot), month: .random(in: 1...3, using: &lot),
            day: .random(in: 1...3, using: &lot), hour: .random(in: 0...1, using: &lot), minute: 0, second: 0)
        return DateTaken(time: time, source: .photo)
    }

    private func record(_ lot: inout Lot) -> ItemRecord {
        if Bool.random(using: &lot) { return .none }
        let tags: [TagPath] = [[], [secret], ["地點|京都"]].randomElement(using: &lot) ?? []
        return .values(
            RecordValues(
                tags: tags, title: ["", "山", "海 2", "海 10"].randomElement(using: &lot) ?? "",
                rating: .random(in: 0...5, using: &lot)))
    }

    private func item(_ number: Int, _ lot: inout Lot, isRead: Bool = true) -> PhotoItem {
        let name = "IMG \(number).png"
        let photo = PhotoPath(folder: ["", "旅行", "旅行/京都"].randomElement(using: &lot) ?? "", filename: name)
        return PhotoItem(
            photo: photo, files: [name], kind: .photo, format: "png", size: number, contents: isRead ? .read : .pending,
            taken: isRead ? taken(&lot) : nil, record: record(&lot))
    }

    private func orders(of photos: SortedPhotos) -> [[PhotoPath]] {
        PhotoOrder.Key.allCases.flatMap { key in
            [true, false].map { ascending in
                photos.items(
                    where: photos.items.map { _ in true }, in: PhotoOrder(key, ascending: ascending)
                ).map(\.photo)
            }
        }
    }

    @Test func sortsAfterAnotherListAsItSortsAnew() {
        for seed in 0..<200 {
            var lot = Lot(state: UInt64(seed))
            var items = (0..<Int.random(in: 0...40, using: &lot)).map { item($0, &lot) }
            let last = SortedPhotos(PhotoList(items: items), locale: locale)
            for index in items.indices {
                switch Int.random(in: 0..<6, using: &lot) {
                case 0: items[index].taken = taken(&lot)
                case 1: items[index].record = record(&lot)
                default: break
                }
            }
            items = items.filter { _ in Int.random(in: 0..<8, using: &lot) != 0 }
            for number in 0..<Int.random(in: 0...5, using: &lot) { items.append(item(100 + number, &lot)) }
            items.shuffle(using: &lot)
            // A list that is damaged can have a photo twice.
            if seed.isMultiple(of: 10), let item = items.first { items.append(item) }

            let list = PhotoList(items: items)
            let (after, anew) = (
                SortedPhotos(list, after: last, locale: locale), SortedPhotos(list, locale: locale)
            )
            #expect(orders(of: after) == orders(of: anew), "seed \(seed)")
            #expect(after.items == anew.items && after.list == list, "seed \(seed)")
            for period in DatePeriod.allCases {
                #expect(
                    anew.items.divided(by: period).allSatisfy {
                        after.dates.title(of: $0) == anew.dates.title(of: $0)
                    })
            }
        }
    }

    /// Whatever is read in whatever order: a photo that came stays for as long as it is there, and no restricted one is
    /// among those that are shown while they are hidden.
    @Test func takesNoPhotoAwayAndShowsNoRestrictedOne() async throws {
        var restrictions: Restrictions?
        try await withLibrary { _, folder in
            let device = try Device.ofInstall(keptIn: folder.deletingLastPathComponent(), name: "test")
            restrictions = Restrictions(in: try Library.open(folder, as: device), notMoved: [])
        }
        let found = try #require(restrictions)
        #expect(found.tags == [secret])
        for seed in 0..<200 {
            var lot = Lot(state: UInt64(1000 + seed))
            let count = Int.random(in: 1...20, using: &lot)
            let items = (0..<count).map { item($0, &lot, isRead: false) }
            func read(_ item: PhotoItem) -> PhotoItem {
                var item = item
                (item.contents, item.taken) = (.read, taken(&lot))
                return item
            }
            var known = KnownPhotos(begun: SortedPhotos(PhotoList(items: items), locale: locale), restrictedTags: [])
            var came: Set<PhotoPath> = []
            func check(_ now: [PhotoItem], isUpToDate: Bool) {
                let photos = PhotosToShow(known, [], tagList: TagList(), locale: locale)
                func shown(_ photos: ShownPhotos) -> [PhotoItem] {
                    photos.photos(at: .allPhotos, in: PhotoOrder(.taken, ascending: false), withSubfolders: true)
                }
                let there = came.intersection(now.map(\.photo))
                #expect(Set(shown(photos.whileShowing).map(\.photo)) == there, "seed \(seed)")
                #expect(photos.whileShowing.library.first?.count == now.count, "seed \(seed)")
                #expect((photos.whileHiding != nil) == isUpToDate, "seed \(seed)")
                guard let hiding = photos.whileHiding else { return }
                #expect(!hiding.items.contains { $0.record.values.tags.contains(secret) }, "seed \(seed)")
                #expect(
                    Set(shown(hiding).map(\.photo))
                        == there.subtracting(now.filter { $0.record.values.tags == [secret] }.map(\.photo)),
                    "seed \(seed)")
            }
            check(items, isUpToDate: false)
            for item in items.shuffled(using: &lot).prefix(count / 2) {
                known = known.reading([read(item)], locale)
                came.insert(item.photo)
            }
            check(items, isUpToDate: false)

            // The refresh starts over, some photos are gone, and others have another record.
            var now = items.filter { _ in Int.random(in: 0..<6, using: &lot) != 0 }
            for index in now.indices { now[index].record = record(&lot) }
            var given: Set<PhotoPath> = []
            for index in now.indices where Int.random(in: 0..<3, using: &lot) == 0 {
                now[index] = read(now[index])
                given.insert(now[index].photo)
            }
            known = KnownPhotos(found: PhotoList(items: now), found, read: given, after: known, locale)
            came.formUnion(given)
            check(now, isUpToDate: true)
            let rest = now.filter { !given.contains($0.photo) }.shuffled(using: &lot).map(read)
            known = known.reading(rest, locale)
            came.formUnion(rest.map(\.photo))
            check(now, isUpToDate: true)
        }
    }

    @Test func takesTheFileOfSeveralVideosThatWasRead() {
        func video(_ name: String, _ contents: ItemContents, tags: [TagPath]) -> PhotoItem {
            PhotoItem(
                photo: PhotoPath(name), files: ["a.mov", "a.mp4"], kind: .video, format: "mov", size: 1,
                contents: contents, record: .values(RecordValues(tags: tags)))
        }
        let list = SortedPhotos(PhotoList(items: [video("a.mov", .pending, tags: [secret])]), locale: locale)
        let known = KnownPhotos(begun: list, restrictedTags: []).reading([video("a.mp4", .read, tags: ["山"])], locale)
        #expect(known.read == ["a.mp4"] && known.all.items.map(\.photo) == ["a.mp4"])
        #expect(known.all.items.first?.otherTags == [secret])
    }

    /// The first 100 are on the screen long before the next one is done, and a hundredth of the photos can be more than those.
    @Test func tellsHowManyAreDoneOnceTheFirstOnesAreThere() {
        func told(_ total: Int) -> [Int] {
            (0...total).filter { RefreshProgress(done: $0, total: total).isTold }
        }
        #expect(told(35_000).prefix(3) == [0, 100, 350] && told(35_000).last == 35_000)
        #expect(told(35_000).count == 102)
        #expect(told(301).contains(100) && told(3) == [0, 1, 2, 3] && told(0) == [0])
    }

    /// `更多` above the grid, which has the lines of the menu on a photo.
    @Test func makesNoSelectedPhotoPrivateUntilAllIsRead() async throws {
        let drive = HoldingDrive()
        defer { drive.letGo() }
        try await withLibrary(drive: drive) { model, library in
            let folder = library.deletingLastPathComponent()
            let (new, template) = (folder.appendingPathComponent("新"), folder.appendingPathComponent("空.json"))
            try FileManager.default.createDirectory(
                at: new.appendingPathComponent("旅行"), withIntermediateDirectories: true)
            try Data(#"{"tagList": {"categories": []}}"#.utf8).write(to: template)
            _ = try Library.create(in: new, from: Template(contentsOf: template))
            for name in ["a.png", "旅行/b.png"] { try Data(name.utf8).write(to: new.appendingPathComponent(name)) }

            // None would come before the library is up to date.
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            model.choose(new)
            try #require(try await wait { photos(model) == ["a.png"] })
            model.perform(.select)
            model.press("a.png")
            #expect(model.selectionMenu.map(\.action) == [.copy])
            drive.letGo()
            await model.finishWork()
            #expect(photos(model) == ["a.png", "旅行/b.png"] && model.selection == ["a.png"])
            #expect(model.selectionMenu.map(\.action) == [.copy, .favorite, .makePrivate])
        }
    }

    // MARK: - Under a finger

    /// Waits up to five seconds.
    private func wait(until isSo: () -> Bool) async throws -> Bool {
        for _ in 0..<100 where !isSo() { try await Task.sleep(for: .milliseconds(50)) }
        return isSo()
    }

    private func photos(_ model: AppModel) -> Set<PhotoPath> {
        Set(model.grid.sections.flatMap(\.items).map(\.photo))
    }

    @Test func letsNoPhotoInWhileAFingerMovesTheGrid() async throws {
        try await withLibrary(more: ["旅行/c.png"]) { model, library in
            var isMoving = true
            model.isGridMoving = { isMoving }
            let before = photos(model)
            #expect(before.contains("旅行/a.png") && before.contains("旅行/c.png"))
            let new = library.appendingPathComponent("旅行/new.png")
            try Data("new".utf8).write(to: new)
            model.perform(.refresh)
            await model.finishWork()
            #expect(photos(model) == before)
            // The sidebar does not move under the finger.
            #expect(model.sidebar.flatMap(\.rows).first { $0.place == .folder("旅行") }?.count == 3)
            // What the person does counts at once, and with it what has come.
            model.show(.folder("旅行"))
            #expect(photos(model) == ["旅行/a.png", "旅行/c.png", "旅行/new.png"])
            model.show(.allPhotos)

            // What is gone goes at once.
            try FileManager.default.removeItem(at: new)
            model.perform(.refresh)
            await model.finishWork()
            #expect(photos(model) == before)

            try Data("newer".utf8).write(to: new)
            model.perform(.refresh)
            await model.finishWork()
            #expect(photos(model) == before)
            isMoving = false
            #expect(try await wait { photos(model) == before.union(["旅行/new.png"]) })
        }
    }

    @Test func hidesAtOnceWhileAFingerMovesTheGrid() async throws {
        try await withLibrary { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            #expect(photos(model) == ["旅行/a.png", "秘密/b.png"])
            model.isGridMoving = { true }
            model.perform(.hideRestricted)
            #expect(photos(model) == ["旅行/a.png"])
        }
    }
}
