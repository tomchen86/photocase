import PhotocaseCore
import Testing

/// What an app asks of an expression to help a person write it: its words, and whether it has more than words.
@Suite struct SearchWordsTests {
    /// The words of an expression as they were typed, such as `-漫畫`, each with its text and its `-`.
    struct Row: Sendable, CustomTestStringConvertible {
        var expression: String
        var words: [(typed: String, text: String, isExcluded: Bool)]

        var testDescription: String { "`\(expression)`" }

        init(_ expression: String, _ words: (typed: String, text: String, isExcluded: Bool)...) {
            (self.expression, self.words) = (expression, words)
        }
    }

    private func check(_ row: Row, hasSigns: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
        let expression = SearchExpression(row.expression)

        #expect(expression.hasSigns == hasSigns, sourceLocation: sourceLocation)
        #expect(expression.words.map(\.text) == row.words.map(\.text), sourceLocation: sourceLocation)
        #expect(expression.words.map(\.isExcluded) == row.words.map(\.isExcluded), sourceLocation: sourceLocation)
        #expect(
            expression.words.map { String(row.expression[$0.range]) } == row.words.map(\.typed),
            sourceLocation: sourceLocation)
        // A word that is typed twice stands in two places.
        let places = expression.words.map(\.range)
        #expect(
            zip(places, places.dropFirst()).allSatisfy { $0.upperBound <= $1.lowerBound },
            sourceLocation: sourceLocation)
    }

    static let plain = [
        Row("海邊 -漫畫 夜", ("海邊", "海邊", false), ("-漫畫", "漫畫", true), ("夜", "夜", false)),
        Row("　－漫畫　海邊　", ("－漫畫", "漫畫", true), ("海邊", "海邊", false)),
        Row("-\"雷電 將軍\" 雷電\"將 軍\"", ("-\"雷電 將軍\"", "雷電 將軍", true), ("雷電\"將 軍\"", "雷電將 軍", false)),
        Row(
            "海-山 or \"OR\" \"\" \"夜", ("海-山", "海-山", false), ("or", "or", false), ("\"OR\"", "OR", false),
            ("\"夜", "夜", false)),
        Row("海 --山 - 夜 -", ("海", "海", false), ("-山", "山", true), ("夜", "夜", false)),
        Row("海 海", ("海", "海", false), ("海", "海", false)),
        Row("-"), Row("\"\""), Row(" 　"), Row(""),
    ]

    @Test(arguments: plain) func SEARCH_20_1_givesTheWords(row: Row) {
        check(row, hasSigns: false)
    }

    static let withSigns =
        [
            "(海", "海)", "海 ()", "海 AND", "OR 海", "海 &", "海｜", "海 #video", "海 -#nosuch", "海 #", "海 ＃title：山",
            "海 @2025", "海 ＠", "海 @2025/13",
        ].map { Row($0, ("海", "海", false)) } + [Row("-(海 -山)", ("海", "海", false), ("-山", "山", true))]

    @Test(arguments: withSigns) func SEARCH_20_1_tellsThatThereAreSigns(row: Row) {
        check(row, hasSigns: true)
    }
}
