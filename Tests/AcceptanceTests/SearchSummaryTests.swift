import PhotocaseCore
import Testing

/// How the core says in words what it understood of a search expression.
@Suite struct SearchSummaryTests {
    @Test(arguments: [
        ("(原神 OR 崩壞) -漫畫", "（原神 或 崩壞）且 不含 漫畫"),
        ("原神 & 插畫", "原神 且 插畫"),
        ("原神 OR 插畫 漫畫", "原神 或（插畫 且 漫畫）"),
        ("漫畫 (原神 | 崩壞) 插畫", "漫畫 且（原神 或 崩壞）且 插畫"),
        ("原神 -(漫畫 OR 插畫)", "原神 且 不是（漫畫 或 插畫）"),
        ("-(原神 崩壞)", "不是（原神 且 崩壞）"),
        ("(原神) AND (崩壞 AND (插畫))", "原神 且 崩壞 且 插畫"),
        ("原神 OR (崩壞 OR 插畫)", "原神 或 崩壞 或 插畫"),
        ("-(原神)", "不含 原神"),
        ("“雷電 將軍” -\"a OR b\"", "「雷電 將軍」 且 不含 「a OR b」"),
        ("\"（a） b\" 原神", "「（a） b」 且 原神"),
        ("原神－崩壞", "原神－崩壞"),
        ("原神\"崩壞 插畫\"", "「原神崩壞 插畫」"),
        ("原神 \"插畫", "原神 且 「插畫」"),
        ("-(-原神)", "不是（不含 原神）"),
        ("#video OR -＠2025/1－2025/3", "#video 或 不含 ＠2025/1－2025/3"),
        ("#title:\"雷電 將軍\"", "#title:\"雷電 將軍\""),
        ("(原神 OR #nosuch) 漫畫", "原神 且 漫畫"),
        ("原神 -(#nosuch 漫畫) OR", "原神 且 不含 漫畫"),
        ("#nosuch", ""),
        ("-(#nosuch)", ""),
        ("()", ""),
        ("", ""),
    ])
    func SEARCH_14_1_saysHowAnExpressionWasUnderstood(expression: String, words: String) {
        #expect(SearchExpression(expression).summary == words)
    }
}
