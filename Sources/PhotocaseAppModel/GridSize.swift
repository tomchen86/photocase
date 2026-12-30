import Foundation

/// The five sizes of the thumbnails in a grid of a width (BROWSE-12.1).
struct GridSizes: Equatable {
    var width = 0.0
    var isCompact = false

    static let largest = 4

    /// - Parameter size: -1 for the columns past the smallest size, two more than that has (BROWSE-13.2).
    func layout(_ size: Int, scale: Double = 1) -> GridLayout {
        let (isPast, size) = (size < 0, max(size, 0))
        let smallestWidth: Double = isCompact ? [56, 76, 96, 128, 190][size] : [80, 110, 150, 220, 320][size]
        let spacing: Double = isCompact || size < 2 ? 2 : 8
        let edge: Double = isCompact ? 0 : 12
        let room = max(0, width - 2 * edge)
        let columns = max(1, Int((room + spacing) / (smallestWidth + spacing))) + (isPast ? 2 : 0)
        return GridLayout(
            size: size, columns: columns, width: (room - spacing * Double(columns - 1)) / Double(columns),
            spacing: spacing, edge: edge, scale: scale)
    }

    /// One of the widths that a column has at rest, and the sizes that have it: in a narrow window several can.
    typealias Step = (column: Double, sizes: [Int])

    /// From the smallest on.
    var steps: [Step] {
        (0...Self.largest).reduce(into: []) { steps, size in
            let column = layout(size).column
            if let last = steps.last, abs(column / last.column - 1) < 1e-9 {
                steps[steps.count - 1].sizes.append(size)
            } else {
                steps.append((column, [size]))
            }
        }
    }

    // MARK: Pinching (BROWSE-13.2)

    /// How much of what the fingers ask for past the ends the columns follow.
    private static let give = 0.15

    /// How wide the columns are drawn where the fingers ask for a width.
    func drawn(_ asked: Double) -> Double {
        let (least, most) = (layout(0).column, layout(Self.largest).column)
        if asked < least {
            // No narrower than those beneath, which would not reach the sides of a very wide window.
            return max(least * (1 - Self.give * (1 - asked / least)), 0.95 * least, layout(-1).column)
        }
        return asked > most ? min(most * (1 + Self.give * (asked / most - 1)), 1.25 * most) : asked
    }

    /// The other way round.
    func asked(for drawn: Double) -> Double {
        let (least, most) = (layout(0).column, layout(Self.largest).column)
        if drawn < least { return least * (1 - (1 - drawn / least) / Self.give) }
        return drawn > most ? most * (1 + (drawn / most - 1) / Self.give) : drawn
    }

    /// The size whose columns are nearest by ratio, and of equally near ones the one nearest to `start`.
    func nearest(to column: Double, from start: Int) -> Int {
        func distance(_ size: Int) -> (ratio: Double, steps: Int) {
            // Two sizes with the same columns are equally near, whatever the last digit says.
            ((abs(log(column / layout(size).column)) * 1e9).rounded(), abs(size - start))
        }
        return (0...Self.largest).min { distance($0) < distance($1) } ?? start
    }
}

extension AppModel.Direction {
    /// The place of the photo that an arrow key selects in a grid of sections, or the same one where there is none in
    /// that direction (BROWSE-19.1). No section is empty.
    /// - Parameter empty: How many places stay empty before the first photo of a section, where some do (BROWSE-55.1).
    func next(from place: (section: Int, item: Int), counts: [Int], columns: Int, empty: [Int: Int]) -> (
        section: Int, item: Int
    ) {
        let section = place.section
        // From here on by the places of a section, with the empty ones.
        let spot = place.item + empty[section, default: 0]
        /// The photo there, or the first one where the place is empty, or the last one where the section has ended.
        func photo(at spot: Int, of section: Int) -> (section: Int, item: Int) {
            (section, min(max(spot - empty[section, default: 0], 0), counts[section] - 1))
        }
        func lastSpot(of section: Int) -> Int { counts[section] - 1 + empty[section, default: 0] }
        switch self {
        case .left:
            if place.item > 0 { return (section, place.item - 1) }
            return section > 0 ? (section - 1, counts[section - 1] - 1) : place
        case .right:
            if place.item + 1 < counts[section] { return (section, place.item + 1) }
            return section + 1 < counts.count ? (section + 1, 0) : place
        case .up:
            if spot >= columns { return photo(at: spot - columns, of: section) }
            guard section > 0 else { return place }
            return photo(at: lastSpot(of: section - 1) / columns * columns + spot % columns, of: section - 1)
        case .down:
            if spot / columns < lastSpot(of: section) / columns { return photo(at: spot + columns, of: section) }
            return section + 1 < counts.count ? photo(at: spot % columns, of: section + 1) : place
        }
    }
}
