import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// The hearts that are not saved yet lie over the photos that are known. All has to be as if the photos had been listed with
/// them.
@Suite struct HeartsOverPhotosTests {
    private let locale = Locale(identifier: "zh_Hant_TW")

    /// The same numbers in each run.
    private struct RandomNumbers: RandomNumberGenerator {
        var state: UInt64 = 13
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    private func item(_ name: String, _ record: ItemRecord, _ contents: ItemContents = .read) -> PhotoItem {
        PhotoItem(
            photo: PhotoPath(name), files: [PhotoPath(name).filename], kind: .photo, format: "png", size: 1,
            contents: contents, record: record)
    }

    private func shown(_ items: [PhotoItem], read: Set<PhotoPath>? = nil) throws -> ShownPhotos {
        var tagList = TagList()
        _ = try tagList.addCategory("地點", in: nil)
        _ = try tagList.addTag("京都", in: "地點")
        return ShownPhotos(
            SortedPhotos(PhotoList(items: items), locale: locale), tagList: tagList, leavingOut: [], read: read,
            locale: locale)
    }

    /// A line with the photo of each cover alone, of which nothing else is shown.
    private func line(_ row: PlaceRow?) -> PlaceRow? {
        guard var row else { return nil }
        row.cover = row.cover.map { item($0.photo.path, .none) }
        row.inside = row.inside.compactMap(line)
        return row
    }

    @Test func areAsIfThePhotosHadBeenListedWithThem() throws {
        var random = RandomNumbers()
        for _ in 0..<60 {
            let items = (0..<14).map { number -> PhotoItem in
                let values = RecordValues(
                    tags: Bool.random(using: &random) ? ["地點|京都"] : [], rating: Int.random(in: 0...5, using: &random),
                    favorite: [nil, nil, true].randomElement(using: &random) ?? nil)
                let record = [ItemRecord.none, .unreadable, .values(values), .values(values)].randomElement(
                    using: &random)
                return item("\(["", "旅行/", "旅行/京都/"][number % 3])\(number).png", record ?? .none)
            }
            var hearts: [PhotoPath: Bool] = ["gone.png": true]
            for item in items where Bool.random(using: &random) { hearts[item.photo] = Bool.random(using: &random) }
            // While a library is read for the first time, some are not yet.
            let read = Bool.random(using: &random) ? nil : Set(items.map(\.photo).shuffled(using: &random).prefix(9))

            let given = try shown(items, read: read).giving(hearts)

            let listed = try shown(
                items.map { old in
                    var (new, values) = (old, old.record.values)
                    guard old.record != .unreadable, let hasOne = hearts[old.photo] else { return old }
                    values.isFavorite = hasOne
                    if values != old.record.values { new.record = .values(values) }
                    return new
                }, read: read)
            #expect(given.items == listed.items && given.library == listed.library)
            let options: [FilterOption] = [.favorite, .untagged, .minimumRating(3), .tag("地點|京都"), .kind(.photo)]
            for option in options { #expect(given.counts.count(option) == listed.counts.count(option), "\(option)") }
            let filter = PhotoFilter(minimumRating: 2, favoritesOnly: true)
            let (found, shouldBeFound) = (given.counts.isFound(by: filter), listed.counts.isFound(by: filter))
            for place in [Place.allPhotos, .favorites, .untagged, .unfiled, .folder("旅行"), .tag("地點|京都")] {
                let order = PhotoOrder(.rating, ascending: false)
                #expect(
                    given.photos(at: place, in: order, withSubfolders: true, found: found)
                        == listed.photos(at: place, in: order, withSubfolders: true, found: shouldBeFound), "\(place)")
                #expect(line(given.row(of: place)) == line(listed.row(of: place)), "\(place)")
                let areBeingRead = [given, listed].map { $0.isBeingRead(place, withSubfolders: true) }
                #expect(areBeingRead[0] == areBeingRead[1], "\(place)")
            }
        }
    }

    @Test func areTheSamePhotosWhereNothingChanges() throws {
        let photos = try shown([item("a.png", .values(RecordValues(favorite: true))), item("b.png", .none)])
        #expect(photos.giving(["a.png": true, "b.png": false, "c.png": true]) === photos)
    }

    /// The photo can carry a private tag that no device has read. A heart says nothing about that.
    @Test func doNotMakeAPhotoOneThatWasRead() {
        let heart = ItemRecord.values(RecordValues(favorite: true))
        #expect(item("a.png", .none, .pending).isUnread && item("a.png", heart, .pending).isUnread)
        #expect(!item("a.png", heart).isUnread && !item("a.png", .none).isUnread)
        let rated = ItemRecord.values(RecordValues(rating: 3, favorite: true))
        #expect(!item("a.png", rated, .pending).isUnread && !item("a.png", .unreadable, .pending).isUnread)
        #expect(!item("a.png", .values(RecordValues()), .pending).isUnread)
    }
}
