import PhotocaseCore
import Testing

/// How the terms of a search expression are combined, and how its operators and quotes are written.
@Suite struct SearchExpressionTests {
    // MARK: - Terms and groups

    static let combined: [[WordCase]] = [
        cases("海 山", "海 AND 山", "海 & 山", "海&山") { $0.sea && $0.hill },
        cases("海 OR 山", "海 | 山", "海|山") { $0.sea || $0.hill },
        cases("-海") { !$0.sea },
        cases("海 -山") { $0.sea && !$0.hill },
        cases("-海 山") { !$0.sea && $0.hill },
        cases("海 OR 山 夜", "山 夜 OR 海", "海 | 山 & 夜") { $0.sea || ($0.hill && $0.night) },
        cases("海 OR -山 夜") { $0.sea || (!$0.hill && $0.night) },
        cases("(海 OR 山) 夜", "夜 (海 OR 山)", "(海|山)夜") { ($0.sea || $0.hill) && $0.night },
        cases("-(海 OR 山)") { !$0.sea && !$0.hill },
        cases("-(海 山)") { !($0.sea && $0.hill) },
        cases("((海) (山 OR (夜)))") { $0.sea && ($0.hill || $0.night) },
        cases("海 OR -(山 OR -(夜 OR 海))") { $0.sea || (!$0.hill && $0.night) },
    ]

    @Test(arguments: combined.flatMap(\.self))
    func SEARCH_1_1_combinesTermsAndGroups(row: WordCase) {
        #expect(row.titles.found == row.titles.expected)
    }

    // MARK: - How operators and signs are written

    @Test(arguments: [
        ("海 and 山", "海 and 山"), ("海 or 山", "海 or 山"), ("海 ＯＲ 山", "海 or 山"), ("ORANGE", "ORANGE 海"),
        ("海-山", "海-山"), ("海-(山)", "海-山"), ("#title:海-(山)", "海-山"),
    ])
    func SEARCH_2_1_takesWordsThatLookLikeOperatorsAsWords(expression: String, title: String) {
        let titles = ["海 山", "海 and 山", "海 or 山", "ORANGE 海", "海-山", "夜"]

        #expect(foundTitles(expression, in: titles) == [title])
    }

    static let fullWidth: [[WordCase]] = [
        cases("（海｜山）＆夜") { ($0.sea || $0.hill) && $0.night },
        cases("海　－山") { $0.sea && !$0.hill },
        cases("－（海｜山）") { !$0.sea && !$0.hill },
    ]

    @Test(arguments: fullWidth.flatMap(\.self))
    func SEARCH_2_1_readsFullWidthOperators(row: WordCase) {
        #expect(row.titles.found == row.titles.expected)
    }

    @Test(arguments: [
        ("＃video", ["海.mov"]),
        ("＃title：海", ["1.jpg"]),
        ("＃rating＞＝3", ["3.jpg", "5.jpg"]),
        ("＃rating＜3", ["1.jpg"]),
        ("＃rating＝2－4", ["3.jpg"]),
        ("#duration>1：30", ["海.mov"]),
        ("＠2025/1－2025/3", ["3.jpg"]),
    ])
    func SEARCH_2_1_readsFullWidthSignsInConditionsAndDates(expression: String, paths: [String]) {
        let items = [
            item("1.jpg", record: .holding(title: "海", rating: 1)),
            item("3.jpg", taken: "2025-02-14 12:00:00", record: .holding(title: "山", rating: 3)),
            item("5.jpg", taken: "2026-02-14 12:00:00", record: .holding(rating: 5)),
            item("海.mov", kind: .video, format: "mov", taken: "2024-02-14 12:00:00", duration: 95),
            item("山.mov", kind: .photo, duration: 60),
        ]

        #expect(found(expression, in: items) == paths)
    }

    // MARK: - Quotes

    static let titles = ["海 邊", "邊 海", "海  邊", "海 OR 山", "海 山", "#video", "@2025", "(1)", "-夜", "a|b"]

    @Test(arguments: [
        ("\"海 邊\"", ["海 邊"]),
        ("“海 邊”", ["海 邊"]),
        ("＂海 邊＂", ["海 邊"]),
        ("\"海 邊”", ["海 邊"]),
        ("海\" \"邊", ["海 邊"]),
        ("海 \"OR\" 山", ["海 OR 山"]),
        ("\"ｏｒ 山\"", ["海 OR 山"]),
        ("\"#video\"", ["#video"]),
        ("\"@2025\"", ["@2025"]),
        ("\"(1)\"", ["(1)"]),
        ("\"-夜\"", ["-夜"]),
        ("\"a|b\"", ["a|b"]),
        ("海 -\"海 邊\"", ["邊 海", "海  邊", "海 OR 山", "海 山"]),
        ("#title:\"海 邊\"", ["海 邊"]),
        ("#title:“海 邊”", ["海 邊"]),
    ])
    func SEARCH_3_1_keepsAQuotedTextTogether(expression: String, titles: [String]) {
        let video = item("影片.mov", kind: .video, format: "mov", taken: "2025-02-14 12:00:00")

        #expect(foundTitles(expression, in: Self.titles) == titles)
        #expect(found(expression, in: [video]).isEmpty)
    }
}
