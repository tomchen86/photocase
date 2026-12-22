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
        []
    }

    /// The items sorted by date taken, in groups of a year, a month, or a day.
    public func grouped(by period: DatePeriod, ascending: Bool, locale: Locale = .current) -> [DateGroup] {
        []
    }
}
