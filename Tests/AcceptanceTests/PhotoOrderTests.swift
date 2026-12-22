import Foundation
import PhotocaseCore
import Testing

/// The order of items, and their groups by date.
@Suite struct PhotoOrderTests {
    let taiwan = Locale(identifier: "zh-Hant-TW")

    /// Expects an order of the items, whatever order they are given in.
    func expect(
        _ items: [PhotoItem], in order: PhotoOrder, are paths: [String],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for start in items.indices {
            let turned = Array(items[start...] + items[..<start])
            for given in [turned, turned.reversed()] {
                #expect(
                    given.sorted(in: order, locale: taiwan).map(\.photo.path) == paths,
                    "given as \(given.map(\.photo.path))", sourceLocation: sourceLocation)
            }
        }
    }

    // MARK: - Sorting

    @Test func SEARCH_18_1_sortsByDateTaken() {
        let items = [
            item("f2/IMG_10.jpg", taken: "2026-08-14 12:00:00"), item("f2/IMG_2.jpg", taken: "2026-08-14 12:00:00"),
            item("f1/b.jpg", taken: "2026-08-14 12:00:01"), item("f1/a.jpg", taken: "2025-08-14 12:00:00"),
            item("f1/IMG_2.jpg", contents: .pending), item("f1/IMG_1.jpg", contents: .pending),
        ]

        expect(
            items, in: PhotoOrder(.taken, ascending: true),
            are: ["f1/a.jpg", "f2/IMG_2.jpg", "f2/IMG_10.jpg", "f1/b.jpg", "f1/IMG_1.jpg", "f1/IMG_2.jpg"])
        expect(
            items, in: PhotoOrder(.taken, ascending: false),
            are: ["f1/b.jpg", "f2/IMG_10.jpg", "f2/IMG_2.jpg", "f1/a.jpg", "f1/IMG_2.jpg", "f1/IMG_1.jpg"])
    }

    @Test func SEARCH_18_1_sortsByFilename() {
        let items = [
            "f1/IMG_10.jpg", "f10/IMG_2.jpg", "f2/IMG_2.jpg", "f3/img_3.jpg", "f4/B.jpg", "f5/a.jpg", "f6/１.jpg",
            "f6/1.jpg",
        ].map { item($0) }
        let ascending = [
            "f6/1.jpg", "f6/１.jpg", "f5/a.jpg", "f4/B.jpg", "f2/IMG_2.jpg", "f10/IMG_2.jpg", "f3/img_3.jpg",
            "f1/IMG_10.jpg",
        ]

        expect(items, in: PhotoOrder(.filename, ascending: true), are: ascending)
        expect(items, in: PhotoOrder(.filename, ascending: false), are: ascending.reversed())
    }

    @Test func SEARCH_18_1_sortsByTitleOrFilename() {
        let items = [
            item("5.jpg", record: .holding(title: "a")), item("4.jpg", record: .holding(title: "c 10")),
            item("3.jpg", record: .holding(title: "c 10")), item("1.jpg", record: .holding(title: "c 9")),
            item("b.jpg", record: .holding()), item("d.jpg"), item("e.jpg", record: .unreadable),
        ]
        let ascending = ["5.jpg", "b.jpg", "1.jpg", "3.jpg", "4.jpg", "d.jpg", "e.jpg"]

        expect(items, in: PhotoOrder(.title, ascending: true), are: ascending)
        expect(items, in: PhotoOrder(.title, ascending: false), are: ascending.reversed())
    }

    @Test func SEARCH_18_1_sortsByRatingWithTheNewestFirst() {
        let items = [
            item("a.jpg", record: .holding(rating: 5)),
            item("b.jpg", taken: "2024-08-14 12:00:00", record: .holding(rating: 3)),
            item("c.jpg", taken: "2026-08-14 12:00:00", record: .holding(rating: 3)),
            item("c10.jpg", taken: "2026-08-14 12:00:00", record: .holding(rating: 3)),
            item("d.jpg", contents: .pending, record: .holding(rating: 3)),
            item("e.jpg", record: .holding(rating: 1)),
            item("f.jpg", taken: "2023-08-14 12:00:00", record: .holding()),
            item("g.jpg", taken: "2025-08-14 12:00:00"),
            item("h.jpg", taken: "2024-08-14 12:00:00", record: .unreadable),
        ]

        expect(
            items, in: PhotoOrder(.rating, ascending: true),
            are: ["e.jpg", "c10.jpg", "c.jpg", "b.jpg", "d.jpg", "a.jpg", "g.jpg", "h.jpg", "f.jpg"])
        expect(
            items, in: PhotoOrder(.rating, ascending: false),
            are: ["a.jpg", "c10.jpg", "c.jpg", "b.jpg", "d.jpg", "e.jpg", "g.jpg", "h.jpg", "f.jpg"])
    }

    @Test(arguments: [
        ("zh-Hant-TW", ["山.jpg", "安.jpg", "海.jpg"]), ("zh-Hans-CN", ["安.jpg", "海.jpg", "山.jpg"]),
    ])
    func SEARCH_18_1_sortsNamesAsThePersonsLanguageDoes(language: String, paths: [String]) {
        let items = ["海.jpg", "山.jpg", "安.jpg"].map { item($0) }

        let sorted = items.sorted(in: PhotoOrder(.filename, ascending: true), locale: Locale(identifier: language))

        #expect(sorted.map(\.photo.path) == paths)
    }

    // MARK: - Groups by date

    static let days: [(period: DatePeriod, groups: [String])] = [
        (.year, ["2024: a", "2025: c b d e", "none: f g"]),
        (.month, ["2024-3: a", "2025-3: c b d", "2025-4: e", "none: f g"]),
        (.day, ["2024-3-14: a", "2025-3-14: c b", "2025-3-15: d", "2025-4-14: e", "none: f g"]),
    ]

    @Test(arguments: days)
    func SEARCH_19_1_groupsByYearMonthOrDay(period: DatePeriod, groups: [String]) {
        let items = [
            item("g", contents: .pending), item("e", taken: "2025-04-14 12:00:00"),
            item("b", taken: "2025-03-14 18:00:00"), item("a", taken: "2024-03-14 12:00:00"),
            item("f", contents: .pending), item("d", taken: "2025-03-15 12:00:00"),
            item("c", taken: "2025-03-14 12:00:00"),
        ]
        /// A group as its date and the paths of its items.
        func text(_ group: DateGroup) -> String {
            let date = [group.year, group.month, group.day].compactMap { $0.map(String.init) }.joined(separator: "-")
            return "\(date.isEmpty ? "none" : date): \(group.items.map(\.photo.path).joined(separator: " "))"
        }
        /// The same groups with a date the other way round, and so the items in each group.
        let descending =
            (groups.dropLast().reversed() + groups.suffix(1)).map { group in
                let parts = group.components(separatedBy: ": ")
                return parts[0] + ": " + parts[1].split(separator: " ").reversed().joined(separator: " ")
            }

        #expect(items.grouped(by: period, ascending: true, locale: taiwan).map(text) == groups)
        #expect(items.grouped(by: period, ascending: false, locale: taiwan).map(text) == descending)
        #expect([PhotoItem]().grouped(by: period, ascending: true, locale: taiwan).isEmpty)
    }
}
