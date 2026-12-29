import Foundation

// The order of items, and their groups by date (`docs/specs/search/spec.md`).

/// The order in which items are shown.
public struct PhotoOrder: Equatable, Sendable {
    public enum Key: String, Sendable, CaseIterable {
        case taken, filename, title, rating
    }

    public var key: Key
    public var ascending: Bool

    public init(_ key: Key, ascending: Bool) {
        self.key = key
        self.ascending = ascending
    }
}

/// How long a group of items by date is.
public enum DatePeriod: String, Sendable, CaseIterable {
    case year, month, day
}

/// The items of one year, month, or day, or those without a date.
public struct DateGroup: Equatable, Sendable {
    /// Nil in the group of the items without a date, as are the month and the day.
    public var year: Int?
    /// Nil in a group of a year.
    public var month: Int?
    /// Nil in a group of a year or a month.
    public var day: Int?
    /// The items, in order.
    public var items: [PhotoItem]

    public init(year: Int?, month: Int?, day: Int?, items: [PhotoItem]) {
        self.year = year
        self.month = month
        self.day = day
        self.items = items
    }
}

extension [PhotoItem] {
    /// The items in an order. Names take long to compare, so sort a list once and search in the sorted one, which keeps
    /// the order, rather than sort what each search finds. Items that are in the order already take much less time.
    /// - Parameter locale: The language whose order names follow, the person's own unless given.
    public func sorted(in order: PhotoOrder, locale: Locale = .current) -> [PhotoItem] {
        let indices = indices(by: order.key, locale: locale)
        return (order.ascending ? indices.ascending : indices.descending).map { self[$0] }
    }

    /// The places of the items in the list, in both orders by a key. To compare the names once is enough for both.
    /// - Parameter before: All places, in orders that are almost right already, which takes much less time.
    package func indices(
        by key: PhotoOrder.Key, locale: Locale, after before: (ascending: [Int], descending: [Int])? = nil
    ) -> (ascending: [Int], descending: [Int]) {
        let start = before?.ascending ?? [Int](0..<count)
        switch key {
        case .taken:
            let items = ascending(locale, from: start, by: { $0.taken?.time.number ?? .max })
            // Those without a date are last in both directions.
            let end = items.firstIndex { self[$0].taken == nil } ?? items.count
            return (items, items[..<end].reversed() + items[end...].reversed())
        case .filename:
            let items = ascending(locale, from: start)
            return (items, items.reversed())
        case .title:
            let items = ascending(
                locale, from: start,
                name: { item in
                    let title = item.record.values.title
                    return title.isEmpty ? item.photo.filename : title
                })
            return (items, items.reversed())
        case .rating:
            // The newest first in both directions, and those without a date or without a rating last: so all of it is
            // the reverse of an order in which these are 0.
            func indices(ascending isAscending: Bool) -> [Int] {
                let start = before.map { (isAscending ? $0.ascending : $0.descending).reversed() } ?? start
                return ascending(
                    locale, from: start,
                    by: { item in
                        let rating = item.record.values.rating
                        let place = isAscending && rating > 0 ? 6 - rating : rating
                        return place * 100_000_000_000_000 + (item.taken?.time.number ?? 0)
                    }
                ).reversed()
            }
            return (indices(ascending: true), indices(ascending: false))
        }
    }

    /// The items sorted by date taken, in groups of a year, a month, or a day.
    public func grouped(by period: DatePeriod, ascending: Bool, locale: Locale = .current) -> [DateGroup] {
        sorted(in: PhotoOrder(.taken, ascending: ascending), locale: locale).divided(by: period)
    }

    /// The items, which are sorted by date taken already, in the same groups.
    package func divided(by period: DatePeriod) -> [DateGroup] {
        var groups: [DateGroup] = []
        for item in self {
            let time = item.taken?.time
            let month = period == .year ? nil : time?.month
            let day = period == .day ? time?.day : nil
            if groups.last.map({ ($0.year, $0.month, $0.day) == (time?.year, month, day) }) == true {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append(DateGroup(year: time?.year, month: month, day: day, items: [item]))
            }
        }
        return groups
    }

    /// The places of the items by a number, then by a name, then by their filenames and their folders, with names in the
    /// order that the Finder has.
    private func ascending(
        _ locale: Locale, from start: [Int], by number: (PhotoItem) -> Int = { _ in 0 },
        name: (PhotoItem) -> String = \.photo.filename
    ) -> [Int] {
        let finder = FinderOrder(locale)
        let rows = start.map { index in
            (index: index, number: number(self[index]), name: finder.systemString(name(self[index])))
        }
        return rows.sorted { one, other in
            if one.number != other.number { return one.number < other.number }
            var result = finder.compare(one.name, other.name)
            if result == .compareEqualTo {
                let (photo, otherPhoto) = (self[one.index].photo, self[other.index].photo)
                result = finder.compare(photo.filename, otherPhoto.filename)
                if result == .compareEqualTo { result = finder.compare(photo.folder, otherPhoto.folder) }
            }
            return result == .compareLessThan
        }.map(\.index)
    }
}

/// The order that the Finder has for names in a language.
private struct FinderOrder {
    private let language: CFLocale

    init(_ locale: Locale) {
        language = locale as CFLocale
    }

    /// The system's own strings take less than half the time to compare that Swift's do.
    func systemString(_ text: String) -> CFString {
        let characters = [UInt16](text.utf16)
        return CFStringCreateWithCharacters(nil, characters, characters.count)
    }

    func compare(_ one: CFString, _ other: CFString) -> CFComparisonResult {
        // As `localizedStandardCompare` does, which takes no language.
        CFStringCompareWithOptionsAndLocale(
            one, other, CFRange(location: 0, length: CFStringGetLength(one)),
            [
                .compareCaseInsensitive, .compareNumerically, .compareWidthInsensitive, .compareForcedOrdering,
                .compareLocalized, .compareNonliteral,
            ], language)
    }

    func compare(_ one: String, _ other: String) -> CFComparisonResult {
        compare(systemString(one), systemString(other))
    }
}

extension Sequence {
    /// The elements by their names, in the order that the Finder has in a language.
    package func inFinderOrder(_ locale: Locale, of name: (Element) -> String) -> [Element] {
        let finder = FinderOrder(locale)
        return map { (name: finder.systemString(name($0)), element: $0) }
            .sorted { finder.compare($0.name, $1.name) == .compareLessThan }
            .map(\.element)
    }
}

extension LocalTime {
    /// The time as a number, in the order of the times.
    fileprivate var number: Int {
        [month, day, hour, minute, second].reduce(year) { $0 * 100 + $1 }
    }
}
