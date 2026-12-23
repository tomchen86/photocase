import PhotocaseCore
import Testing

/// Expressions that no person types and one can paste.
@Suite struct LongExpressionsTests {
    let item = PhotoItem(
        photo: "海.jpg", files: ["海.jpg"], kind: .photo, format: "jpg", size: 1000, contents: .read, width: 800,
        height: 600)

    @Test func readsGroupsOfAnyDepth() {
        let depth = 2000
        let deep = String(repeating: "山 OR (海 (", count: depth) + "海" + String(repeating: "))", count: depth)

        #expect(SearchExpression(deep).problems.isEmpty)
        #expect(SearchExpression(deep).matches(item))
        #expect(!SearchExpression(String(repeating: "-(", count: 2 * depth + 1) + "海").matches(item))
        #expect(SearchExpression(String(repeating: "(", count: 100_000)).problems.count == 100_000)
    }

    @Test(arguments: ["", ".5gb", "gb", "." + String(repeating: "9", count: 1000)])
    func readsNumbersOfAnyLength(end: String) {
        let number = String(repeating: "9", count: 1000) + end

        #expect(SearchExpression("#filesize<\(number)").problems.isEmpty)
        #expect(SearchExpression("#filesize<\(number)").matches(item))
        #expect(!SearchExpression("#filesize>=\(number)").matches(item))
        #expect(SearchExpression("#filesize=1-\(number)").matches(item))
    }
}
