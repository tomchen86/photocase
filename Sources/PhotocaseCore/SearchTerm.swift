import Foundation

// The words, conditions, and dates of a search expression (`docs/specs/search/spec.md`).

/// One term, read once.
struct SearchTerm {
    typealias Test = @Sendable (PhotoItem) -> Bool

    enum Meaning: Sendable {
        case word(ComparedText)
        /// A condition or a date, with whether an item matches it.
        case condition(Test)
    }

    /// Nil where the term is left out.
    private(set) var meaning: Meaning?
    private(set) var problem: SearchProblem?
    /// The term as a description of the expression has it.
    private(set) var words: String
    /// The term without quotes.
    let text: String
    /// Whether it is neither a condition nor a date.
    let isWord: Bool

    init(_ typed: String) {
        words = typed
        text = typed.unquoted
        let sign = typed.first?.halfWidthSign
        isWord = sign != "#" && sign != "@"
        let condition = sign == "#" ? Condition(typed) : nil
        let example = condition?.example ?? (sign == "@" ? "@2025、@2025/3、@2025/3/14 或 @2025/1-2025/3" : nil)
        func report(_ what: String, isUnfinished: Bool) -> SearchProblem {
            SearchProblem(
                part: typed, isUnfinished: isUnfinished,
                explanation: "「\(typed)」\(what)" + (example.map { "。寫法例如 \($0)" } ?? ""))
        }
        do throws(Refusal) {
            if let condition {
                meaning = .condition(try condition.test())
            } else if sign == "@" {
                meaning = .condition(try Self.dateTest(String(text.dropFirst())))
            } else {
                if text.isEmpty { throw .unfinished }
                if text != typed { words = "「\(text)」" }
                meaning = .word(ComparedText(text))
            }
            if typed.count(where: \.isQuote) % 2 == 1 {
                problem = report("少了後面的引號", isUnfinished: true)
            }
        } catch {
            problem =
                switch error {
                case .unfinished: report(example == nil ? "裡面還沒有要找的字" : "還沒寫完", isUnfinished: true)
                case .wrong(let reason): report("看不懂：\(reason)", isUnfinished: false)
                }
        }
    }

    /// Why a term is left out.
    enum Refusal: Error {
        case unfinished
        case wrong(String)
    }

    // MARK: - Dates

    /// - Parameter text: What follows the `@`, without quotes.
    private static func dateTest(_ text: String) throws(Refusal) -> Test {
        let text = String(text.map(\.halfWidthSign))
        let dates = text.split(separator: "-", omittingEmptySubsequences: false).map { days($0) }
        let known = dates.compactMap(\.self)
        guard dates.count <= 2, known.count == dates.count else {
            throw isUnfinishedDate(text) ? .unfinished : .wrong("沒有這個日期，或日期不是這樣寫的")
        }
        let (first, last) = (known[0], known[known.count - 1])
        let range =
            first.lowerBound <= last.upperBound
            ? first.lowerBound...last.upperBound : last.lowerBound...first.upperBound
        return { item in
            guard let time = item.taken?.time else { return false }
            return range.contains(day(time.year, time.month, time.day))
        }
    }

    /// Whether a month, a day, or a second date can follow the `/` or the `-` at the end, or a date the `@` alone.
    private static func isUnfinishedDate(_ text: String) -> Bool {
        guard let sign = text.last else { return true }
        let dates = text.dropLast().split(separator: "-", omittingEmptySubsequences: false)
        guard let last = dates.last, dates.count <= 2, dates.allSatisfy({ days($0) != nil }) else { return false }
        return sign == "-" ? dates.count == 1 : sign == "/" && last.count(where: { $0 == "/" }) < 2
    }

    /// A day as a number, in the order of the days.
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Int {
        (year * 100 + month) * 100 + day
    }

    /// The days of a year, a month, or a day that is written like `2025`, `2025/3`, or `2025/3/14`.
    private static func days(_ text: Substring) -> ClosedRange<Int>? {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count <= 3, parts[0].count == 4, parts.dropFirst().allSatisfy({ $0.count <= 2 }) else { return nil }
        let numbers = parts.compactMap { $0.isDigits ? Int($0) : nil }
        guard numbers.count == parts.count, numbers[0] > 0 else { return nil }
        let year = numbers[0]
        guard numbers.count > 1 else { return day(year, 1, 1)...day(year, 12, 31) }
        let month = numbers[1]
        guard let length = LocalTime.days(in: month, of: year) else { return nil }
        guard numbers.count > 2 else { return day(year, month, 1)...day(year, month, length) }
        return (1...length).contains(numbers[2]) ? day(year, month, numbers[2])...day(year, month, numbers[2]) : nil
    }
}

// MARK: - Conditions

/// A term that starts with `#`: a name, and for some a sign and a value.
private struct Condition {
    /// The name in small letters, as far as a sign or a quote.
    let name: String
    /// The sign after the name, in its half-width form. Empty where there is none.
    let sign: String
    /// What follows the sign, without quotes.
    let value: String

    init(_ typed: String) {
        let text = Array(typed.dropFirst())
        let nameEnd = text.firstIndex { $0.isQuote || ":><=".contains($0.halfWidthSign) } ?? text.count
        var signEnd = nameEnd
        if signEnd < text.count, !text[signEnd].isQuote {
            signEnd += 1
            if "><".contains(text[nameEnd].halfWidthSign), signEnd < text.count, text[signEnd].halfWidthSign == "=" {
                signEnd += 1
            }
        }
        // A quote right after the name is a part of it, and then no condition has the name.
        name = signEnd == nameEnd ? String(text).asciiLowercased : String(text[..<nameEnd]).asciiLowercased
        sign = String(text[nameEnd..<signEnd].map(\.halfWidthSign))
        value = String(text[signEnd...]).unquoted
    }

    func test() throws(SearchTerm.Refusal) -> SearchTerm.Test {
        if name.isEmpty, sign.isEmpty { throw .unfinished }
        if let texts = Self.texts[name], sign == ":" {
            if value.isEmpty { throw .unfinished }
            let text = ComparedText(value)
            return { item in texts(item).contains { text.isIn(ComparedText($0)) } }
        }
        if let number = Self.numbers[name], !sign.isEmpty, sign != ":" {
            return try number.test(sign, String(value.map(\.halfWidthSign)))
        }
        let simple = Self.simple[name] ?? Self.formatTest(name)
        if sign.isEmpty {
            if let simple { return simple }
            if Self.texts[name] != nil || Self.numbers[name] != nil { throw .unfinished }
        }
        if Self.texts[name] != nil { throw .wrong("#\(name) 後面要接「:」") }
        if Self.numbers[name] != nil { throw .wrong("#\(name) 後面要接「>」「>=」「<」「<=」或「=」") }
        throw .wrong(simple == nil ? "沒有這個條件" : "#\(name) 後面不接別的")
    }

    /// How to write a condition of this name, or any where there is none.
    var example: String {
        if Self.texts[name] != nil { return "#\(name):海" }
        if let number = Self.numbers[name] { return number.examples.map { "#\(name)\($0)" }.joined(separator: " 或 ") }
        return Self.simple[name] ?? Self.formatTest(name) == nil ? "#video、#title:海 或 #rating>=3" : "#\(name)"
    }

    /// The conditions without a value, besides the formats.
    private static let simple: [String: SearchTerm.Test] = [
        "photo": { $0.kind == .photo },
        "video": { $0.kind == .video },
        "ani": { $0.kind == .animated },
        "raw": { $0.kind == .raw },
        "portrait": { item in item.pixels.map { $0.height > $0.width } ?? false },
        "landscape": { item in item.pixels.map { $0.height < $0.width } ?? false },
        "square": { item in item.pixels.map { $0.height == $0.width } ?? false },
        "tag": { !$0.record.values.tags.isEmpty },
        "title": { !$0.record.values.title.isEmpty },
        "caption": { !$0.record.values.description.isEmpty },
        "source": { !$0.record.values.source.isEmpty },
        "location": { $0.place != nil },
        "rating": { $0.record.values.rating > 0 },
        "favorite": { $0.record.values.isFavorite },
        "camera": { $0.camera != nil },
    ]

    /// The condition of an extension of a photo, a raw, or a video.
    private static func formatTest(_ name: String) -> SearchTerm.Test? {
        guard let format = PhotoFormat(filename: ".\(name)"), format.ending == name else { return nil }
        let formatName = format.name
        return { $0.format == formatName }
    }

    /// The texts that a condition with `:` looks in.
    private static let texts: [String: @Sendable (PhotoItem) -> [String]] = [
        "title": { [$0.record.values.title] },
        "caption": { [$0.record.values.description] },
        "source": { [$0.record.values.source] },
        "filename": { [$0.photo.filename] },
        "tag": { $0.record.values.tags.map(\.text) },
        "folder": { [$0.photo.folder] },
        "camera": { [$0.camera ?? ""] },
    ]

    private static let numbers: [String: NumberCondition] = [
        "rating": NumberCondition(
            what: "從 0 到 5 的整數", examples: [">=3", "=2-4"], largest: 5,
            number: { item in
                if case .unreadable = item.record { return nil }
                return Double(item.record.values.rating)
            }),
        "duration": NumberCondition(
            what: "秒數、像 90s、1.5m、1h 的長度，或像 1:30 的時間", examples: [">1:30", "=30s-5m"],
            units: ["s": 1, "m": 60, "h": 3600], hasClock: true, number: { $0.duration?.rounded(.down) }),
        "filesize": NumberCondition(
            what: "位元組數，或像 800kb、1.5mb、2gb 的大小", examples: [">10mb", "=1mb-5mb"],
            units: ["k": 1e3, "kb": 1e3, "m": 1e6, "mb": 1e6, "g": 1e9, "gb": 1e9], number: { Double($0.size) }),
        "width": NumberCondition(what: "整數，單位是像素", examples: [">=1920"], number: { $0.width.map(Double.init) }),
        "height": NumberCondition(what: "整數，單位是像素", examples: [">=1080"], number: { $0.height.map(Double.init) }),
    ]
}

/// A condition that compares a number of an item. The numbers are floating-point, so that a value of any size can be
/// read: one that is too large for them is infinite, and larger than that of any item.
private struct NumberCondition: Sendable {
    /// What a value is, in words.
    let what: String
    let examples: [String]
    /// The largest value, where there is one. An item without a number then has 0, which counts only where it is named.
    var largest: Double?
    /// What each unit stands for. With units, a value can have decimals.
    var units: [String: Double] = [:]
    /// Whether a value can be written as `1:30` or `1:30:50`.
    var hasClock = false
    let number: @Sendable (PhotoItem) -> Double?

    func test(_ sign: String, _ text: String) throws(SearchTerm.Refusal) -> SearchTerm.Test {
        if text.isEmpty { throw .unfinished }
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        let values = parts.compactMap { value($0) }
        if sign == "=", parts.count == 2, parts[1].isEmpty, values.count == 1 { throw .unfinished }
        guard values.count == parts.count, parts.count == 1 || (parts.count == 2 && sign == "=") else {
            throw .wrong("值要是\(what)")
        }
        let (low, high) = (values.min() ?? 0, values.max() ?? 0)
        let countsZero = largest == nil || low == 0
        return { [number] item in
            guard let number = number(item), number > 0 || countsZero else { return false }
            return switch sign {
            case ">": number > low
            case ">=": number >= low
            case "<": number < low
            case "<=": number <= low
            default: low <= number && number <= high
            }
        }
    }

    private func value(_ text: Substring) -> Double? {
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        if hasClock, (2...3).contains(fields.count) {
            guard fields.allSatisfy(\.isDigits),
                fields.dropFirst().allSatisfy({ $0.count == 2 && (Double($0) ?? 60) < 60 })
            else { return nil }
            return fields.reduce(0) { $0 * 60 + (Double($1) ?? 0) }
        }
        let digits = text.prefix { $0.isDigit || $0 == "." }
        let unit = String(text.dropFirst(digits.count)).asciiLowercased
        guard let size = unit.isEmpty ? 1 : units[unit] else { return nil }
        let halves = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard halves.count <= (units.isEmpty ? 1 : 2), halves.allSatisfy(\.isDigits) else { return nil }
        // Whole numbers as far as possible: 8.2 has no exact floating-point form, and 82 has.
        let decimals = halves.count == 2 ? halves[1].prefix(20) : ""
        guard let whole = Double(halves[0] + decimals) else { return nil }
        let value = whole * size / pow(10, Double(decimals.count))
        if let largest, value > largest { return nil }
        return value
    }
}

// MARK: - Reading

extension StringProtocol {
    /// Whether this is one or more of the digits 0 to 9.
    fileprivate var isDigits: Bool { !isEmpty && allSatisfy(\.isDigit) }

    fileprivate var unquoted: String { String(filter { !$0.isQuote }) }

    /// With the letters A to Z small, and no other character changed: there are others whose small form is one of a to z.
    fileprivate var asciiLowercased: String { String(map { $0.isASCII ? Character($0.lowercased()) : $0 }) }
}

extension Character {
    fileprivate var isDigit: Bool { isASCII && isNumber }
}

extension ItemRecord {
    /// What is recorded. Nothing without a record, and with one that is not known.
    package var values: RecordValues {
        if case .values(let values) = self { values } else { RecordValues() }
    }
}

extension PhotoItem {
    /// The texts in which a word is looked for.
    var searchedTexts: [String] {
        let values = record.values
        return [photo.filename, photo.folder, values.title, values.description, values.source]
            + values.tags.map(\.text)
    }

    fileprivate var pixels: (width: Int, height: Int)? {
        guard let width, let height else { return nil }
        return (width, height)
    }
}
