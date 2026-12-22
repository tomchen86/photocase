import Foundation
import PhotocaseCore
import Testing

/// What a search expression does with parts that are wrong or unfinished, and what it reports of them.
@Suite struct SearchProblemsTests {
    // MARK: - The rest applies

    static let partlyWrong: [[WordCase]] = [
        cases("海 #nosuch", "海 OR #nosuch", "#nosuch OR 海", "海 -#nosuch", "海 OR -#nosuch") { $0.sea },
        cases("海 (#nosuch OR 山)", "海 -(#nosuch OR -山)") { $0.sea && $0.hill },
        cases("海 OR #nosuch 山", "海 OR #nosuch AND 山", "海 AND #nosuch OR 山") { $0.sea || $0.hill },
        cases("海 OR -(#nosuch)", "海 OR (@2025/13 -#nosuch)") { $0.sea },
        cases("#nosuch", "-#nosuch", "#nosuch OR @2025/13", "-(#nosuch)", "", " 　") { _ in true },
    ]

    @Test(arguments: partlyWrong.flatMap(\.self))
    func SEARCH_11_1_appliesTheRest(row: WordCase) {
        #expect(row.titles.found == row.titles.expected)
    }

    // MARK: - What cannot be understood

    /// The parts, each with the ways in which the example that has to come with it can start.
    static let notUnderstood: [(part: String, examples: [String])] =
        ["#nosuch", "#nosuch:海", "#nosuch>=3", "#nosuch:", "#影片", "#animated", "#size>3", "＃ｖｉｄｅｏ", "#nosuch:\"海"]
        .map { ($0, ["#"]) }
        + ["#title>3", "#title=海"].map { ($0, ["#title:"]) }
        + ["#video:海", "#video=1"].map { ($0, ["#video"]) }
        + [
            "#rating:3", "#rating>=6", "#rating>=2.5", "#rating=a", "#rating>2-4", "#rating=1-2-3", "#rating>=３",
            "#rating=9-", "#rating>2-", "#rating>=\"9",
        ].map { ($0, comparisons(of: "#rating")) }
        + ["#duration>abc", "#duration>5x", "#duration>1:75", "#duration>1:5", "#duration>1e3", "#duration>nan"]
        .map { ($0, comparisons(of: "#duration")) }
        + ["#filesize>5tb", "#filesize>5b"].map { ($0, comparisons(of: "#filesize")) }
        + ["#width>=3m", "#width>=+3"].map { ($0, comparisons(of: "#width")) }
        + [
            "@2025/13", "@2025/0", "@2025/2/29", "@2025/4/31", "@0000", "@2025/13/", "@2025/13-", "@25", "@abc",
            "@2025.3", "@2025-03", "@2025-03-14", "@2025/1/2/3", "@2025/3/14/", "＠２０２５", "@2025／3",
        ].map { ($0, ["@"]) }

    static func comparisons(of name: String) -> [String] { [">", "<", "="].map { name + $0 } }

    @Test(arguments: notUnderstood)
    func SEARCH_11_1_reportsAPartThatItDoesNotUnderstand(part: String, examples: [String]) throws {
        for (expression, finds) in [(part, ["海", "山"]), ("海 -\(part)", ["海"])] {
            let problems = SearchExpression(expression).problems

            #expect(foundTitles(expression, in: ["海", "山"]) == finds, "\(expression)")
            #expect(problems.map(\.part) == [part], "\(expression)")
            let problem = try #require(problems.first)
            #expect(!problem.isUnfinished)
            #expect(isInChinese(problem), "\(problem.explanation)")
            #expect(
                understood(in: problem.explanation).contains { found in examples.contains { found.hasPrefix($0) } },
                "no example that is understood: \(problem.explanation)")
        }
    }

    /// The conditions and dates in a text that the core understands, in small letters. Each ends where neither a letter,
    /// a digit, nor a sign follows that could belong to it.
    func understood(in text: String) -> [String] {
        text.indices.filter { "#@".contains(text[$0]) }.flatMap { start in
            let rest = text[start...].prefix { !$0.isWhitespace }
            return rest.indices.filter { end in
                guard let next = rest[end...].dropFirst().first else { return true }
                return !(next.isASCII && (next.isLetter || next.isNumber)) && !".:/-<>=+／".contains(next)
            }.map { String(rest[...$0]) }
        }.filter {
            let expression = SearchExpression($0)
            return expression.problems.isEmpty && !expression.summary.isEmpty
        }.map { $0.lowercased() }
    }

    /// Whether an explanation has the part in it, and Chinese besides the part and the examples.
    func isInChinese(_ problem: SearchProblem) -> Bool {
        let besides = ([problem.part] + understood(in: problem.explanation).sorted { $0.count > $1.count })
            .reduce(problem.explanation) { $0.replacingOccurrences(of: $1, with: " ", options: .caseInsensitive) }
        return problem.explanation.contains(problem.part)
            && besides.unicodeScalars.contains { $0.properties.isIdeographic }
    }

    @Test func SEARCH_11_1_reportsEachPartInTheOrderTheyWereTyped() {
        let problems = SearchExpression("#nosuch (海 OR @2025/13) -#rating>=9 ＃title＞3 山 OR -").problems

        #expect(problems.map(\.part) == ["#nosuch", "@2025/13", "#rating>=9", "＃title＞3", "OR", "-"])
        #expect(problems.map(\.isUnfinished) == [false, false, false, false, true, true])
    }

    @Test func SEARCH_11_1_reportsNothingWhereNothingIsWrong() {
        let expression = SearchExpression("(海\"\" OR \"山 夜\") -#video #title:夜 @2025/1-2025/3")

        #expect(expression.problems.isEmpty)
        #expect(SearchExpression("").problems.isEmpty)
        #expect(
            expression.matches(item("a.jpg", taken: "2025-02-14 12:00:00", record: .holding(title: "海 夜"))))
    }

    // MARK: - What is unfinished

    static let unfinished: [WordCase] = [
        WordCase("海 OR", reports: ["OR"]) { $0.sea },
        WordCase("OR 海", reports: ["OR"]) { $0.sea },
        WordCase("(海 OR)", reports: ["OR"]) { $0.sea },
        WordCase("海 AND", reports: ["AND"]) { $0.sea },
        WordCase("海 |", reports: ["|"]) { $0.sea },
        WordCase("海 &", reports: ["&"]) { $0.sea },
        WordCase("海 AND OR 山", reports: ["AND"]) { $0.sea || $0.hill },
        WordCase("海 OR AND 山", reports: ["AND"]) { $0.sea || $0.hill },
        WordCase("海 & | 山", reports: ["&"]) { $0.sea || $0.hill },
        WordCase("海 AND & 山", reports: ["AND"]) { $0.sea && $0.hill },
        WordCase("海 -", reports: ["-"]) { $0.sea },
        WordCase("海 - 山", reports: ["-"]) { $0.sea && $0.hill },
        WordCase("海 --山", reports: ["-"]) { $0.sea && !$0.hill },
        WordCase("海 -OR 山", reports: ["-"]) { $0.sea || $0.hill },
        WordCase("海 ()", reports: ["()"]) { $0.sea },
        WordCase("海 ( )", reports: ["( )"]) { $0.sea },
        WordCase("海 OR ()", reports: ["()"]) { $0.sea },
        WordCase("海 \"\"", reports: ["\"\""]) { $0.sea },
        WordCase("海 \"", reports: ["\""]) { $0.sea },
        WordCase("海 -()", reports: ["()"]) { $0.sea },
        WordCase("海 #", reports: ["#"]) { $0.sea },
        WordCase("海 OR @", reports: ["@"]) { $0.sea },
        WordCase("海 -#", reports: ["#"]) { $0.sea },
        WordCase("海 #title:", reports: ["#title:"]) { $0.sea },
        WordCase("海 -#rating>=", reports: ["#rating>="]) { $0.sea },
        WordCase("海 #duration=30m-", reports: ["#duration=30m-"]) { $0.sea },
        WordCase("海 #TITLE：", reports: ["#TITLE："]) { $0.sea },
        WordCase("海 #width", reports: ["#width"]) { $0.sea },
        WordCase("海 #folder", reports: ["#folder"]) { $0.sea },
        WordCase("海 #title:\"\"", reports: ["#title:\"\""]) { $0.sea },
        WordCase("海 #title:\"", reports: ["#title:\""]) { $0.sea },
        WordCase("海 -#rating>=\"", reports: ["#rating>=\""]) { $0.sea },
        WordCase("海 @2025/", reports: ["@2025/"]) { $0.sea },
        WordCase("海 @2025/3/", reports: ["@2025/3/"]) { $0.sea },
        WordCase("海 @2025/1-", reports: ["@2025/1-"]) { $0.sea },
        WordCase("海 \"山", reports: ["\"山"]) { $0.sea && $0.hill },
        WordCase("海 “山", reports: ["“山"]) { $0.sea && $0.hill },
        WordCase("海 #title:\"山", reports: ["#title:\"山"]) { $0.sea && $0.hill },
        WordCase("海 -\"山", reports: ["\"山"]) { $0.sea && !$0.hill },
    ]

    @Test(arguments: unfinished)
    func SEARCH_12_1_reportsWhatIsStillBeingTypedAsUnfinished(row: WordCase) {
        let problems = SearchExpression(row.expression).problems

        #expect(row.titles.found == row.titles.expected)
        #expect(problems.map(\.part) == row.reports)
        #expect(problems.allSatisfy { $0.isUnfinished && isInChinese($0) })
        for problem in problems where "#@".contains(problem.part.prefix(1)) {
            let name = problem.part.lowercased().prefix { !":：><=/-0123456789".contains($0) }
            #expect(understood(in: problem.explanation).contains { $0.hasPrefix(name) }, "\(problem.explanation)")
        }
    }

    @Test func SEARCH_12_1_closesAnOpenQuoteAtTheEnd() {
        #expect(foundTitles("\"山 OR 夜", in: ["山 OR 夜", "山", "夜"]) == ["山 OR 夜"])
    }

    // MARK: - Brackets

    static let brackets: [WordCase] = [
        WordCase("(海 OR 山", reports: ["("]) { $0.sea || $0.hill },
        WordCase("夜 (海 OR 山", reports: ["("]) { $0.night && ($0.sea || $0.hill) },
        WordCase("夜 -((海 OR 山)", reports: ["("]) { $0.night && !($0.sea || $0.hill) },
        WordCase("海 (", reports: ["("]) { $0.sea },
        WordCase("海 OR 山) 夜", reports: [")"]) { $0.sea || ($0.hill && $0.night) },
        WordCase("海)山", reports: [")"]) { $0.sea && $0.hill },
        WordCase("海) OR 山", reports: [")"]) { $0.sea || $0.hill },
        WordCase("海 OR) 山", reports: [")"]) { $0.sea || $0.hill },
        WordCase("（海 OR 山", reports: ["（"]) { $0.sea || $0.hill },
        WordCase("海） 山", reports: ["）"]) { $0.sea && $0.hill },
    ]

    @Test(arguments: brackets)
    func SEARCH_13_1_reportsABracketWithoutTheOther(row: WordCase) {
        let problems = SearchExpression(row.expression).problems

        #expect(row.titles.found == row.titles.expected)
        #expect(problems.map(\.part) == row.reports)
        #expect(problems.allSatisfy { !$0.isUnfinished && isInChinese($0) })
    }
}
