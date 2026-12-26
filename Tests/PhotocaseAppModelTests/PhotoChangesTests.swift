import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What the app shows of photos while changes of them wait.
@Suite struct PhotoChangesTests {
    private let locale = Locale(identifier: "zh_Hant_TW")
    private let secret: TagPath = "分級|限制級"

    private func item(_ name: String, _ record: ItemRecord) -> PhotoItem {
        PhotoItem(
            photo: PhotoPath(name), files: [name], kind: .photo, format: "png", size: 1, contents: .read,
            record: record)
    }

    private func change(_ photo: PhotoPath, _ change: PhotoChange) -> UnsavedChange {
        UnsavedChange(id: 0, photo: photo, change: change)
    }

    /// The photos that can be shown while restricted ones are hidden, with changes that were there when the list was made
    /// and with changes that came later.
    private func shown(
        _ items: [PhotoItem], _ early: [UnsavedChange] = [], late: [UnsavedChange]? = nil
    ) throws -> [String] {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-changes-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try Library.open(folder, as: Device.ofInstall(keptIn: folder, name: "test"))
        var known = KnownPhotos(
            refreshed: SortedPhotos(PhotoList(items: items), locale: locale), Restrictions(in: library, notMoved: []))
        known.saved(restricting: [secret])
        var photos = PhotosToShow(known, early, tagList: TagList(), locale: locale)
        if let late { photos.take(late) }
        let order = PhotoOrder(.filename, ascending: true)
        return try #require(photos.whileHiding).photos(at: .allPhotos, in: order, withSubfolders: true)
            .map(\.photo.path)
    }

    @Test func hidesAtOnceWhatAChangeMakesPrivate() throws {
        let items = [item("a.png", .none), item("b.png", .none)]
        let added = [change("a.png", .add(secret))]
        #expect(try shown(items) == ["a.png", "b.png"])
        #expect(try shown(items, added) == ["b.png"])
        #expect(try shown(items, late: added) == ["b.png"])
        // The person took it off again before it was saved.
        #expect(try shown(items, added, late: added + [change("a.png", .takeOff(secret))]) == ["a.png", "b.png"])
    }

    @Test func showsNothingForAChangeThatIsNotSaved() throws {
        let items = [
            item("a.png", .values(RecordValues(tags: [secret]))), item("b.png", .unreadable), item("c.png", .none),
        ]
        let changes = [
            change("a.png", .takeOff(secret)), change("b.png", .rating(3)), change("b.png", .add("地點|京都")),
        ]
        #expect(try shown(items) == ["c.png"])
        #expect(try shown(items, changes) == ["c.png"])
        #expect(try shown(items, late: changes) == ["c.png"])
    }

    /// Only a log can have a restricted tag that the app knows of, until the next refresh writes it.
    @Test func keepsAPhotoPrivateOfWhichTheTagFilesDoNotTellYet() throws {
        let old = item("a.png", .values(RecordValues(tags: ["地點|京都", secret])))
        let now = item("a.png", .values(RecordValues(rating: 4)))
        let kept = now.keepingRestricted(["分級"], of: old, but: [])
        #expect(kept.record == .values(RecordValues(tags: [secret], rating: 4)))
        #expect(try shown([kept, item("b.png", .none)]) == ["b.png"])
        // The person took it off, or it is there under another name.
        #expect(now.keepingRestricted(["分級"], of: old, but: [secret]) == now)
        let renamed = item("a.png", .values(RecordValues(tags: ["分級|成人"])))
        #expect(renamed.keepingRestricted(["分級"], of: old, but: []) == renamed)

        var (pair, alone) = (item("a.png", .none), item("a.png", .none))
        pair.otherTags = [secret]
        #expect(alone.keepingRestricted(["分級"], of: pair, but: []) == pair)
        alone.otherTags = ["地點|京都"]
        #expect(alone.keepingRestricted([], of: pair, but: []) == alone)
    }

    /// Some records of a list that is sorted already are other ones.
    @Test func sortsChangedPhotosAsANewListDoes() {
        var random = RandomNumbers()
        let titles = ["", "京都", "東京", "a", "B", "稻妻的雷"]
        func values() -> RecordValues {
            RecordValues(
                title: titles.randomElement(using: &random) ?? "", rating: Int.random(in: 0...5, using: &random))
        }
        for _ in 0..<50 {
            let items = (0..<12).map { item("\($0).png", $0 == 3 ? .unreadable : .values(values())) }
            let changed = items.filter { _ in Bool.random(using: &random) }.map {
                item($0.photo.path, .values(values()))
            }
            let new = items.map { old in changed.first { $0.photo == old.photo } ?? old }

            let photos = SortedPhotos(PhotoList(items: items), locale: locale)
                .replacing(Dictionary(uniqueKeysWithValues: changed.map { ($0.photo, $0) }), locale: locale)

            let made = SortedPhotos(PhotoList(items: new), locale: locale)
            #expect(photos.list == made.list && photos.items == made.items)
            for key in PhotoOrder.Key.allCases {
                for ascending in [true, false] {
                    let order = PhotoOrder(key, ascending: ascending)
                    let all = Array(items.indices)
                    #expect(photos.items(at: all, in: order) == made.items(at: all, in: order), "\(order)")
                }
            }
        }
    }

    @Test func isTheSameListWhereNoRecordIsAnother() {
        let items = [item("a.png", .none), item("b.png", .values(RecordValues(rating: 2)))]
        let photos = SortedPhotos(PhotoList(items: items), locale: locale)
        #expect(photos.replacing(["b.png": items[1]], locale: locale) === photos)
    }

    /// The same numbers in each run.
    private struct RandomNumbers: RandomNumberGenerator {
        var state: UInt64 = 13
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    // MARK: Downloads

    /// A drive that answers when the test says so.
    private actor Drive: PhotoDownloads {
        private(set) var asked = 0
        private var waiting: [CheckedContinuation<Void, any Error>] = []

        func download(_ file: URL) async throws {
            asked += 1
            try await withCheckedThrowingContinuation { waiting.append($0) }
        }

        func end(_ result: Result<Void, any Error>) {
            for continuation in waiting { continuation.resume(with: result) }
            waiting = []
        }
    }

    @MainActor @Test func fetchesAFileOnceForAllWhoWaitForIt() async {
        let drive = Drive()
        let downloads = Downloads(drive)
        let file = URL(fileURLWithPath: "/a.png")
        let (one, other) = (downloads.fetch(file), downloads.fetch(file))
        #expect(downloads.isUnderWay(file))
        while await drive.asked == 0 { await Task.yield() }
        await drive.end(.success(()))
        #expect(await one.value)
        #expect(await other.value)
        #expect(await drive.asked == 1)
        #expect(!downloads.isUnderWay(file))
    }

    @MainActor @Test func fetchesAFileAnewAfterItWasStopped() async {
        let drive = Drive()
        let downloads = Downloads(drive)
        let file = URL(fileURLWithPath: "/a.png")
        let stopped = downloads.fetch(file)
        while await drive.asked < 1 { await Task.yield() }
        downloads.stop(file)
        #expect(!downloads.isUnderWay(file))
        let next = downloads.fetch(file)
        while await drive.asked < 2 { await Task.yield() }
        // The end of the one that was stopped takes nothing from the one after it.
        await drive.end(.failure(CancellationError()))
        #expect(await !stopped.value)
        #expect(await !next.value)
        #expect(!downloads.isUnderWay(file))
    }
}
