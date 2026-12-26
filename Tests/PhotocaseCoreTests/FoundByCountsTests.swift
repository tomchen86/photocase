import Testing

@testable import PhotocaseCore

/// The app asks `FilterCounts` which items a filter finds, and never the filter itself.
@Suite struct FoundByCountsTests {
    /// The same numbers in each run.
    private struct Numbers: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (state >> 33) ^ (state << 17)
        }
    }

    private let tags: [TagPath] = [
        "地點|京都", "地點|大阪", "地點", "類型|漫畫", "類型|漫画", "角色|原神|胡桃", "角色|原神", "分級|限制級", "夜景",
    ]
    private let formats = ["jpg", "png", "gif", "mov"]

    private func item(_ number: Int, _ numbers: inout Numbers) -> PhotoItem {
        let values = RecordValues(
            tags: (0..<Int.random(in: 0...3, using: &numbers)).compactMap { _ in tags.randomElement(using: &numbers) },
            rating: Int.random(in: 0...5, using: &numbers))
        let records: [ItemRecord] = [.values(values), .values(values), .values(values), .none, .unreadable]
        return PhotoItem(
            photo: PhotoPath("\(number).jpg"), files: ["\(number).jpg"],
            kind: PhotoKind.allCases.randomElement(using: &numbers) ?? .photo,
            format: formats.randomElement(using: &numbers) ?? "jpg", size: 1, contents: .read,
            record: records.randomElement(using: &numbers) ?? .none,
            otherTags: Int.random(in: 0...9, using: &numbers) == 0 ? ["分級|限制級"] : [])
    }

    private func some<Value>(of all: [Value], _ numbers: inout Numbers) -> [Value] {
        Bool.random(using: &numbers)
            ? [] : Array(all.shuffled(using: &numbers).prefix(Int.random(in: 1...2, using: &numbers)))
    }

    @Test func findsWhatTheFilterFinds() {
        var numbers = Numbers(state: 15)
        var found = 0
        for _ in 0..<400 {
            let items = (0..<30).map { item($0, &numbers) }
            let filter = PhotoFilter(
                kinds: Set(some(of: PhotoKind.allCases, &numbers)), formats: Set(some(of: formats, &numbers)),
                minimumRating: Bool.random(using: &numbers) ? 0 : Int.random(in: 1...5, using: &numbers),
                requiredTags: some(of: tags, &numbers), requirement: Bool.random(using: &numbers) ? .all : .any,
                excludedTags: some(of: tags, &numbers), untaggedOnly: Int.random(in: 0...5, using: &numbers) == 0,
                hiddenTags: Bool.random(using: &numbers) ? [] : ["分級"])
            let isFound = FilterCounts(of: items, hiddenTags: filter.hiddenTags).isFound(by: filter)
            #expect(isFound == items.map(filter.matches), "\(filter)")
            found += isFound.count { $0 }
        }
        // Neither nothing nor everything.
        #expect((500...10_000).contains(found), "\(found)")
    }

    @Test func countsAmongSomeOfTheItems() {
        var numbers = Numbers(state: 51)
        let items = (0..<200).map { item($0, &numbers) }
        let included = items.map { _ in Bool.random(using: &numbers) }
        let some = zip(items, included).filter(\.1).map(\.0)
        let (all, ofSome) = (FilterCounts(of: items), FilterCounts(of: some))
        let options =
            PhotoKind.allCases.map(FilterOption.kind) + formats.map(FilterOption.format)
            + (1...5).map(FilterOption.minimumRating) + tags.map(FilterOption.tag) + [.untagged]
        for option in options {
            #expect(all.count(option, among: included) == ofSome.count(option), "\(option)")
            #expect(all.indices(of: option).count == all.count(option), "\(option)")
        }
    }
}
