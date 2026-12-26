// Search expressions (`docs/specs/search/spec.md`).

/// What a person types to search, read once. Ask it for each item.
public struct SearchExpression: Sendable {
    /// How the core understood the expression, in Traditional Chinese, such as `（原神 或 崩壞）且 不含 漫畫`. Empty where
    /// no part of it applies.
    public var summary: String
    /// The parts that could not be understood or are unfinished, in the order they were typed.
    public var problems: [SearchProblem]
    /// Whether it has a bracket, an operator, a condition, or a date, also one that is wrong or unfinished.
    public var hasSigns: Bool
    /// The words, in the order they were typed.
    public var words: [SearchWord]
    private let steps: [SearchPart.Step]

    public init(_ text: String) {
        var reader = ExpressionReader(text)
        let whole = reader.read()
        summary = whole?.words ?? ""
        problems = reader.problems.sorted { $0.key < $1.key }.map(\.value)
        steps = whole?.steps ?? []
        (hasSigns, words) = (reader.hasSigns, reader.words)
    }

    /// Whether the expression finds an item. Where no part of it applies, it finds every item.
    public func matches(_ item: PhotoItem) -> Bool {
        var results: [Bool] = []
        // Made ready once for all words of the expression.
        lazy var texts = item.searchedTexts.map { ComparedText($0) }
        for step in steps {
            switch step {
            case .term(.word(let word)): results.append(texts.contains { word.isIn($0) })
            case .term(.condition(let finds)): results.append(finds(item))
            case .not: results.append(!results.removeLast())
            case .all(let count):
                let all = results.suffix(count).allSatisfy(\.self)
                results.removeLast(count)
                results.append(all)
            case .any(let count):
                let any = results.suffix(count).contains(true)
                results.removeLast(count)
                results.append(any)
            }
        }
        return results.last ?? true
    }
}

/// A word of a search expression.
public struct SearchWord: Equatable, Sendable {
    /// The whole text, without quotes.
    public var text: String
    /// Whether a `-` stands right before it.
    public var isExcluded: Bool
    /// Where it stands in the expression, with that `-`.
    public var range: Range<String.Index>

    public init(text: String, isExcluded: Bool, range: Range<String.Index>) {
        self.text = text
        self.isExcluded = isExcluded
        self.range = range
    }
}

/// A part of a search expression that does not count as it was typed.
public struct SearchProblem: Equatable, Sendable {
    /// The part as it was typed, such as `#rating>=9`, without a `-` before it.
    public var part: String
    /// Whether something is still missing, so that the person may be typing it. Otherwise the part is a mistake.
    public var isUnfinished: Bool
    /// What is wrong with the part and how to write it, in Traditional Chinese.
    public var explanation: String

    public init(part: String, isUnfinished: Bool, explanation: String) {
        self.part = part
        self.isUnfinished = isUnfinished
        self.explanation = explanation
    }
}

/// A term or a group that applies.
private struct SearchPart {
    /// The expression without brackets: each step after what it works on. Groups can be of any depth, and going down
    /// into them would use up the stack.
    enum Step: Sendable {
        case term(SearchTerm.Meaning)
        case not
        case all(Int)
        case any(Int)
    }

    enum Form {
        case term, not, all, any
    }

    var form: Form
    var words: String
    var steps: [Step]

    /// What finds only what this does not.
    var opposite: SearchPart {
        SearchPart(form: .not, words: form == .term ? "不含 \(words)" : "不是（\(words)）", steps: steps + [.not])
    }

    /// Several parts as one. A part alone stays what it is, and none gives none.
    static func combining(_ parts: [SearchPart], as form: Form) -> SearchPart? {
        guard parts.count > 1 else { return parts.first }
        let words = parts.map { part in
            (part.form == .all || part.form == .any) && part.form != form ? "（\(part.words)）" : part.words
        }
        let operation = form == .all ? "且" : "或"
        let joined = words.dropFirst().reduce(into: words[0]) { joined, next in
            joined += (joined.hasSuffix("）") ? "" : " ") + operation + (next.hasPrefix("（") ? "" : " ") + next
        }
        let step: Step = form == .all ? .all(parts.count) : .any(parts.count)
        return SearchPart(form: form, words: joined, steps: parts.flatMap(\.steps) + [step])
    }
}

/// Reads an expression from its start to its end.
private struct ExpressionReader {
    enum Kind {
        case space, open, close, and, or, minus, term
    }

    /// What stands between two brackets, or in the whole expression, as far as it is read.
    struct Group {
        /// The token of the `(`. None for the whole expression.
        var start: Int?
        var isExcluded = false
        /// The terms and groups that apply, each with whether an OR stands between it and the one before it.
        var parts: [(part: SearchPart, isAlternative: Bool)] = []
        /// Whether a term or a group stands in it, also one that is left out.
        var hasPart = false
        /// The tokens of the operators after the last term or group.
        var operators: [Int] = []
        /// Whether an OR stands after the last part that applies.
        var hasOr = false

        /// AND before OR.
        var combined: SearchPart? {
            var alternatives: [[SearchPart]] = []
            for (part, isAlternative) in parts {
                if isAlternative || alternatives.isEmpty {
                    alternatives.append([part])
                } else {
                    alternatives[alternatives.count - 1].append(part)
                }
            }
            return .combining(alternatives.compactMap { .combining($0, as: .all) }, as: .any)
        }
    }

    let tokens: [(kind: Kind, text: String, range: Range<String.Index>)]
    /// By the token that each starts with.
    var problems: [Int: SearchProblem] = [:]
    var hasSigns = false
    var words: [SearchWord] = []
    /// The groups that are open, each inside the one before it.
    private var groups = [Group()]

    init(_ typed: String) {
        let (text, places) = (Array(typed), Array(typed.indices) + [typed.endIndex])
        var tokens: [(kind: Kind, text: String, range: Range<String.Index>)] = []
        var position = 0
        while position < text.count {
            let start = position
            position += 1
            var kind: Kind
            switch text[start].halfWidthSign {
            case let character where character.isWhitespace: kind = .space
            case "(": kind = .open
            case ")": kind = .close
            case "&": kind = .and
            case "|": kind = .or
            case "-": kind = .minus
            default:
                kind = .term
                var isInQuotes = text[start].isQuote
                while position < text.count, isInQuotes || !text[position].endsTerm {
                    if text[position].isQuote { isInQuotes.toggle() }
                    position += 1
                }
            }
            let token = String(text[start..<position])
            if token == "AND" { kind = .and }
            if token == "OR" { kind = .or }
            tokens.append((kind, token, places[start]..<places[position]))
        }
        self.tokens = tokens
    }

    mutating func read() -> SearchPart? {
        /// The `-` right before a token.
        var minus: Int?
        for (index, token) in tokens.enumerated() {
            if let minus, token.kind != .term, token.kind != .open { reportMinus(minus) }
            if [.open, .close, .and, .or].contains(token.kind) { hasSigns = true }
            switch token.kind {
            case .space: break
            case .minus:
                minus = index
                continue
            case .and, .or:
                if groups[groups.count - 1].hasPart {
                    groups[groups.count - 1].operators.append(index)
                } else {
                    reportOperator(index)
                }
            case .term:
                let term = SearchTerm(token.text)
                problems[index] = term.problem
                if !term.isWord { hasSigns = true }
                if case .word = term.meaning {
                    let start = minus.map { tokens[$0].range.lowerBound } ?? token.range.lowerBound
                    let range = start..<token.range.upperBound
                    words.append(SearchWord(text: term.text, isExcluded: minus != nil, range: range))
                }
                let part = term.meaning.map { SearchPart(form: .term, words: term.words, steps: [.term($0)]) }
                add(part, not: minus != nil)
            case .open: groups.append(Group(start: index, isExcluded: minus != nil))
            case .close:
                if groups.count > 1 {
                    closeGroup(at: index)
                } else {
                    report(index, isUnfinished: false, "「\(token.text)」前面沒有對應的左括號")
                }
            }
            minus = nil
        }
        if let minus { reportMinus(minus) }
        while groups.count > 1 { closeGroup(at: nil) }
        for index in groups[0].operators { reportOperator(index) }
        return groups[0].combined
    }

    private mutating func closeGroup(at end: Int?) {
        let group = groups.removeLast()
        for index in group.operators { reportOperator(index) }
        if let start = group.start {
            if let end {
                if tokens[start + 1..<end].allSatisfy({ $0.kind == .space }) {
                    let text = tokens[start...end].map(\.text).joined()
                    report(start, text, isUnfinished: true, "「\(text)」裡面還沒有要找的字")
                }
            } else {
                report(start, isUnfinished: false, "「\(tokens[start].text)」後面沒有對應的右括號")
            }
        }
        add(group.combined, not: group.isExcluded)
    }

    /// Adds a term or a group to the group that it stands in. One that is left out is nil.
    private mutating func add(_ part: SearchPart?, not isExcluded: Bool) {
        var group = groups.removeLast()
        let ors = group.operators.filter { tokens[$0].kind == .or }
        let counts = ors.last ?? group.operators.last
        for index in group.operators where index != counts { reportOperator(index) }
        group.operators = []
        group.hasPart = true
        group.hasOr = group.hasOr || !ors.isEmpty
        if let part {
            group.parts.append((isExcluded ? part.opposite : part, group.hasOr))
            group.hasOr = false
        }
        groups.append(group)
    }

    private mutating func report(_ start: Int, _ part: String? = nil, isUnfinished: Bool, _ explanation: String) {
        problems[start] = SearchProblem(
            part: part ?? tokens[start].text, isUnfinished: isUnfinished, explanation: explanation)
    }

    private mutating func reportOperator(_ index: Int) {
        report(index, isUnfinished: true, "「\(tokens[index].text)」的前後都要有要找的字")
    }

    private mutating func reportMinus(_ index: Int) {
        report(index, isUnfinished: true, "「\(tokens[index].text)」要緊接在不要的字前面，中間沒有空格")
    }
}

extension Character {
    /// The sign that this one is the full-width form of, or the character itself.
    var halfWidthSign: Character {
        switch self {
        case "（": "("
        case "）": ")"
        case "｜": "|"
        case "＆": "&"
        case "－": "-"
        case "＃": "#"
        case "＠": "@"
        case "：": ":"
        case "＞": ">"
        case "＜": "<"
        case "＝": "="
        default: self
        }
    }

    var isQuote: Bool { "\"“”＂".contains(self) }

    /// Whether a term ends before this character, outside quotes.
    fileprivate var endsTerm: Bool { isWhitespace || "()|&".contains(halfWidthSign) }
}
