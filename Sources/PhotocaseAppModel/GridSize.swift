import Foundation

/// The five sizes of the thumbnails in a grid of a width (BROWSE-12.1).
struct GridSizes: Equatable {
    var width = 0.0
    var isCompact = false

    static let largest = 4

    func layout(_ size: Int, scale: Double = 1) -> GridLayout {
        let smallestWidth: Double = isCompact ? [56, 76, 96, 128, 190][size] : [80, 110, 150, 220, 320][size]
        let spacing: Double = isCompact || size < 2 ? 2 : 8
        let edge: Double = isCompact ? 0 : 12
        let room = max(0, width - 2 * edge)
        let columns = max(1, Int((room + spacing) / (smallestWidth + spacing)))
        return GridLayout(
            size: size, columns: columns, width: (room - spacing * Double(columns - 1)) / Double(columns),
            spacing: spacing, edge: edge, scale: scale)
    }

    /// The grid while two fingers are `fingers` times as far apart as when they came down on the size `start`
    /// (BROWSE-13.1).
    func layout(pinching fingers: Double, from start: Int) -> GridLayout {
        let layouts = (0...Self.largest).map { layout($0) }
        guard layouts[0].width > 0 else { return layouts[start] }
        let width = min(max(layouts[start].width * fingers, 0.85 * layouts[0].width), 1.25 * layouts[4].width)
        func distance(_ layout: GridLayout) -> (ratio: Double, steps: Int) {
            // Two sizes with the same columns are equally near, whatever the last digit says.
            ((abs(log(width / layout.width)) * 1e9).rounded(), abs(layout.size - start))
        }
        let nearest = layouts.min { distance($0) < distance($1) } ?? layouts[start]
        return layout(nearest.size, scale: width / nearest.width)
    }
}

extension AppModel.Direction {
    /// The place of the photo that an arrow key selects in a grid of sections, or the same one where there is none in
    /// that direction (BROWSE-19.1). No section is empty.
    func next(from place: (section: Int, item: Int), counts: [Int], columns: Int) -> (section: Int, item: Int) {
        let (section, item) = place
        let (count, column) = (counts[section], item % columns)
        switch self {
        case .left:
            if item > 0 { return (section, item - 1) }
            return section > 0 ? (section - 1, counts[section - 1] - 1) : place
        case .right:
            if item + 1 < count { return (section, item + 1) }
            return section + 1 < counts.count ? (section + 1, 0) : place
        case .up:
            if item >= columns { return (section, item - columns) }
            guard section > 0 else { return place }
            let last = counts[section - 1] - 1
            return (section - 1, min(last / columns * columns + column, last))
        case .down:
            if item / columns < (count - 1) / columns { return (section, min(item + columns, count - 1)) }
            return section + 1 < counts.count ? (section + 1, min(column, counts[section + 1] - 1)) : place
        }
    }
}
