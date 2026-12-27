import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// The iPhone has refreshed the library after the Mac, and the drive tells the Mac of the newer photo list, but cannot fetch
/// it. The record of `1.jpg` states no time, that of `2.jpg` does, and nobody has given `3.jpg` one yet.
@Suite final class OwnListTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("own-list-\(UUID().uuidString)")
    private static let list = PhotoListCache.list
    private static let dated = ItemRecord.values(RecordValues(title: "有"))
    private static let undated = ItemRecord.values(RecordValues(tags: ["地點|京都"]))

    deinit { try? FileManager.default.removeItem(at: root) }

    /// The Mac, and the list of the iPhone, which has one photo more.
    private func start() async throws -> (mac: DeviceFolder, newer: Data) {
        let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg", "旅行/3.jpg"]
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: photos)
        mac.install = root.appendingPathComponent("install")
        mac.library = try mac.open()
        try mac.library.change(["旅行/2.jpg"], at: at(10)) { $1.title = "有" }
        let written = String(decoding: try mac.contents("旅行/_photocase.json"), as: UTF8.self)
        let more = #""records": [{"filename": "1.jpg", "tags": ["地點|京都"]},"#
        try mac.replace("旅行/_photocase.json", with: Data(written.replacing(#""records": ["#, with: more).utf8))
        try await mac.library.refresh()
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.replace("旅行/4.jpg", with: Data(repeating: 1, count: 104))
        try await phone.library.refresh()
        let newer = try phone.contents(Self.list)
        #expect(try newer != mac.contents(Self.list))
        try mac.replace(Self.list, with: newer)
        return (mac, newer)
    }

    private func records(_ list: PhotoList?) -> [ItemRecord] { list?.items.map(\.record) ?? [] }

    /// Also the list that somebody asks for before any refresh. It says of each record whether it states a time.
    @Test func tellsWhichRecordsAreKnown() async throws {
        var (mac, newer) = try await start()
        var known: PhotoList?
        try mac.without([Self.list]) { known = try mac.library.photoList() }
        #expect(records(known) == [.unreadable, Self.dated, .unreadable])
        let (refreshed, updated) = try await mac.without([Self.list]) {
            (try await mac.library.refresh().list, try mac.library.bringUpToDateWithList().list)
        }
        #expect(records(refreshed) == [.unreadable, Self.dated, .unreadable])
        #expect(records(updated) == records(refreshed))
        #expect(try mac.contents(Self.list) == newer)
        // With the list, all is known, and what this device alone went by does not count any more.
        known = try mac.library.photoList()
        #expect(records(known) == [Self.undated, Self.dated, .none, .none])
        let last = try await mac.library.refresh().list
        #expect(records(last) == [Self.undated, Self.dated, .none])
    }

    /// Whether a photo is restricted, only the newer list could tell. So a plan waits for it.
    @Test func isNotEnoughForAPlan() async throws {
        var (mac, _) = try await start()
        let plan = Data(#"{"items": [{"path": "旅行/2.jpg", "rating": 4}]}"#.utf8)
        let files = try mac.files
        let refusal = try await mac.without([Self.list]) {
            await #expect(throws: LibraryError.self) {
                try await mac.library.organize(by: plan, at: at(30), restricted: .everything)
            }
        }
        #expect(refusal == .notDownloaded(file: Self.list))
        #expect(try mac.files == files)
        #expect(try await mac.library.organize(by: plan, at: at(30), restricted: .everything).run != nil)
    }

    /// The list comes while the refresh runs, which starts over since the app gives a photo a tag just before its first record
    /// is written. It stays until the next refresh, which goes by it.
    @Test func leavesAListThatComesWhileItStartsOver() async throws {
        var (mac, newer) = try await start()
        try mac.replace("旅行/3.jpg", with: Story.photo(carrying: RecordValues(tags: ["地點|京都"])), at: at(0))
        let starts = Mutex(0)
        let here = mac
        let list = try await mac.without([Self.list]) {
            try await mac.library.refresh { step in
                guard step.done == 0,
                    starts.withLock({
                        $0 += 1
                        return $0
                    }) == 1
                else { return }
                do {
                    let file = here.folder.appendingPathComponent(Self.list)
                    try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
                    here.drive.throwOut([])
                    try here.library.change(["旅行/3.jpg"], at: at(20)) { $1.rating = 3 }
                } catch { Issue.record(error) }
            }.list
        }

        #expect(starts.withLock { $0 } == 2)
        #expect(records(list) == [.unreadable, Self.dated, .values(RecordValues(rating: 3))])
        #expect(try mac.contents(Self.list) == newer)
        let next = try await mac.library.refresh().list
        #expect(records(next) == [Self.undated, Self.dated, .values(RecordValues(rating: 3))])
        #expect(try mac.contents(Self.list) != newer)
    }
}
