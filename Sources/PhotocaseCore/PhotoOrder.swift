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
    /// The items in an order.
    /// - Parameter locale: The language whose order names follow, the person's own unless given.
    public func sorted(in order: PhotoOrder, locale: Locale = .current) -> [PhotoItem] {
        switch order.key {
        case .taken:
            let items = ascending(locale, by: { $0.taken?.time.number ?? .max })
            // Those without a date are last in both directions.
            let end = items.firstIndex { $0.taken == nil } ?? items.count
            return order.ascending ? items : items[..<end].reversed() + items[end...].reversed()
        case .filename:
            let items = ascending(locale)
            return order.ascending ? items : items.reversed()
        case .title:
            let items = ascending(
                locale,
                names: { item in
                    let title = item.record.values.title
                    return [title.isEmpty ? item.photo.filename : title]
                })
            return order.ascending ? items : items.reversed()
        case .rating:
            func place(_ item: PhotoItem) -> Int {
                let rating = item.record.values.rating
                return rating == 0 ? .max : order.ascending ? rating : -rating
            }
            // Those of the same rating stay as they are, the newest first.
            return sorted(in: PhotoOrder(.taken, ascending: false), locale: locale).sorted { place($0) < place($1) }
        }
    }

    /// The items sorted by date taken, in groups of a year, a month, or a day.
    public func grouped(by period: DatePeriod, ascending: Bool, locale: Locale = .current) -> [DateGroup] {
        var groups: [DateGroup] = []
        for item in sorted(in: PhotoOrder(.taken, ascending: ascending), locale: locale) {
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

    /// The items by a number, then by names, then by their filenames and their folders, in the order that the Finder has.
    private func ascending(
        _ locale: Locale, by number: (PhotoItem) -> Int = { _ in 0 }, names: (PhotoItem) -> [String] = { _ in [] }
    ) -> [PhotoItem] {
        let rows = indices.map { index in
            let item = self[index]
            return OrderedRow(
                index: index, number: number(item),
                names: (names(item) + [item.photo.filename, item.photo.folder]).map { name in
                    let characters = [UInt16](name.utf16)
                    return CFStringCreateWithCharacters(nil, characters, characters.count)
                })
        }
        let language = locale as CFLocale
        return rows.sortedInParts { $0.precedes($1, language) }.map { self[$0.index] }
    }
}

/// What tells the place of an item.
private struct OrderedRow {
    var index: Int
    var number: Int
    /// As the system's own strings, which take a third of the time to compare.
    var names: [CFString]

    func precedes(_ other: OrderedRow, _ language: CFLocale) -> Bool {
        if number != other.number { return number < other.number }
        for (name, otherName) in zip(names, other.names) {
            // As `localizedStandardCompare` compares, which takes no language.
            let result = CFStringCompareWithOptionsAndLocale(
                name, otherName, CFRange(location: 0, length: CFStringGetLength(name)),
                [
                    .compareCaseInsensitive, .compareNumerically, .compareWidthInsensitive, .compareForcedOrdering,
                    .compareLocalized,
                ], language)
            if result != .compareEqualTo { return result == .compareLessThan }
        }
        return false
    }
}

extension Array {
    /// The elements in order. Several parts are sorted at the same time first, since names take long to compare. Sorting
    /// the whole then only puts these together.
    fileprivate func sortedInParts(by precedes: (Element, Element) -> Bool) -> [Element] {
        let (count, size) = (count, 4000)
        var elements = self
        withoutActuallyEscaping(precedes) { precedes in
            elements.withUnsafeMutableBufferPointer { buffer in
                // Each part is only one thread's, and all are done before this returns.
                nonisolated(unsafe) let (buffer, precedes) = (buffer, precedes)
                DispatchQueue.concurrentPerform(iterations: (count + size - 1) / size) { part in
                    let range = part * size..<Swift.min(count, (part + 1) * size)
                    var elements = UnsafeMutableBufferPointer(rebasing: buffer[range])
                    elements.sort(by: precedes)
                }
            }
        }
        return elements.sorted(by: precedes)
    }
}

extension LocalTime {
    /// The time as a number, in the order of the times.
    fileprivate var number: Int {
        [month, day, hour, minute, second].reduce(year) { $0 * 100 + $1 }
    }
}
