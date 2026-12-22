// Search expressions (`docs/specs/search/spec.md`).

/// What a person types to search, read once. Ask it for each item.
public struct SearchExpression: Sendable {
    /// How the core understood the expression, in Traditional Chinese, such as `（原神 或 崩壞）且 不含 漫畫`. Empty where
    /// no part of it applies.
    public var summary: String
    /// The parts that could not be understood or are unfinished, in the order they were typed.
    public var problems: [SearchProblem]

    public init(_ text: String) {
        summary = ""
        problems = []
    }

    /// Whether the expression finds an item. Where no part of it applies, it finds every item.
    public func matches(_ item: PhotoItem) -> Bool {
        false
    }
}

/// A part of a search expression that does not count as it was typed.
public struct SearchProblem: Equatable, Sendable {
    /// The part as it was typed, such as `#rating>=9`, without a `-` before it.
    public var part: String
    /// Whether something still has to follow, so that the person may be typing it. Otherwise the part is a mistake.
    public var isUnfinished: Bool
    /// What is wrong with the part and how to write it, in Traditional Chinese.
    public var explanation: String

    public init(part: String, isUnfinished: Bool, explanation: String) {
        self.part = part
        self.isUnfinished = isUnfinished
        self.explanation = explanation
    }
}
