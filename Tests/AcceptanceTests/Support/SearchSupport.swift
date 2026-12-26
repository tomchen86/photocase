import PhotocaseCore
import Testing

// MARK: - Items

/// An item as a list gives it, which says only what is given here.
func item(
    _ path: String, files: [String]? = nil, kind: PhotoKind = .photo, format: String = "jpg", size: Int = 1200,
    contents: ItemContents = .read, taken: String? = nil, dateFrom source: DateTaken.Source = .photo,
    width: Int? = nil, height: Int? = nil, duration: Double? = nil, camera: String? = nil, place: Coordinates? = nil,
    record: ItemRecord = .none, otherTags: [TagPath] = [], like: [LookAlike] = []
) -> PhotoItem {
    let photo = PhotoPath(path)
    return PhotoItem(
        photo: photo, files: files ?? [photo.filename], kind: kind, format: format, size: size, contents: contents,
        taken: taken.map { DateTaken(time: clock($0), source: source) }, width: width, height: height,
        duration: duration, camera: camera, place: place, record: record, otherTags: otherTags, lookAlikes: like)
}

extension ItemRecord {
    /// A record that holds only what is given here.
    static func holding(
        _ tags: [TagPath] = [], title: String = "", description: String = "", rating: Int = 0, source: String = ""
    ) -> ItemRecord {
        .values(RecordValues(tags: tags, title: title, description: description, rating: rating, source: source))
    }
}

/// Reads a time such as `2025-03-14 23:59:59`.
func clock(_ text: String) -> LocalTime {
    let parts = text.split { "- :".contains($0) }.compactMap { Int($0) }
    precondition(parts.count == 6, "not a time: \(text)")
    return LocalTime(
        year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4], second: parts[5])
}

// MARK: - Finding

/// The paths of the items that an expression finds, in the order of the items.
func found(_ expression: String, in items: [PhotoItem]) -> [String] {
    let expression = SearchExpression(expression)
    return items.filter(expression.matches).map(\.photo.path)
}

/// The titles of the items that an expression finds, in the order of the items.
func foundTitles(_ expression: String, in titles: [String]) -> [String] {
    let expression = SearchExpression(expression)
    return titles.filter { expression.matches(item("0.jpg", record: .holding(title: $0))) }
}

// MARK: - Expressions of three words

/// Which of the words 海, 山, and 夜 the title of an item has.
struct Words: Sendable {
    var sea: Bool
    var hill: Bool
    var night: Bool

    /// The eight ways to have some of the words.
    static let all = [false, true].flatMap { sea in
        [false, true].flatMap { hill in [false, true].map { Words(sea: sea, hill: hill, night: $0) } }
    }

    var title: String {
        [sea ? "海" : nil, hill ? "山" : nil, night ? "夜" : nil].compactMap(\.self).joined(separator: " ")
    }
}

/// An expression with what it has to find among the eight items, and the parts it has to report.
struct WordCase: Sendable, CustomTestStringConvertible {
    var expression: String
    var reports: [String]
    var finds: @Sendable (Words) -> Bool

    var testDescription: String { "`\(expression)`" }

    init(_ expression: String, reports: [String] = [], finds: @escaping @Sendable (Words) -> Bool) {
        self.expression = expression
        self.reports = reports
        self.finds = finds
    }

    /// The titles that the expression finds among the eight, and those it has to find.
    var titles: (found: [String], expected: [String]) {
        (foundTitles(expression, in: Words.all.map(\.title)), Words.all.filter(finds).map(\.title))
    }
}

/// One case for each of the expressions, which all find the same.
func cases(_ expressions: String..., finds: @escaping @Sendable (Words) -> Bool) -> [WordCase] {
    expressions.map { WordCase($0, finds: finds) }
}
