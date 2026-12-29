import CoreGraphics
import PhotocaseAppModel
import PhotocaseCore

// SwiftUI has types of these names too. In the app they are the model's.
typealias Grid = PhotocaseAppModel.Grid
typealias GridLayout = PhotocaseAppModel.GridLayout

/// What stands in the grid, from the top down. Each is one section of the collection view.
enum GridPart {
    /// The folders, or the categories and tags, inside the place. None of them where they are folded.
    case places(InsideTitle, [PlaceRow])
    case title(String)
    /// Why there is no photo, under the places.
    case note(String)
    case photos(GridSection)
    /// The name of a place that was opened, and what stands under it, above everything else in a narrow window.
    case name(String, String?)

    var count: Int {
        switch self {
        case .places(_, let rows): rows.count
        case .title, .note, .name: 0
        case .photos(let section): section.items.count
        }
    }

    static func parts(of grid: Grid, hasName: Bool) -> [GridPart] {
        var parts: [GridPart] = hasName ? [.name(grid.title, grid.subtitle(at: nil, isScrolled: false))] : []
        if let title = InsideTitle(grid) {
            parts.append(.places(title, title.isFolded ? [] : grid.inside))
            if let text = grid.emptyText { parts.append(.note(text)) }
        }
        if let title = grid.photosTitle { parts.append(.title(title)) }
        return parts + grid.sections.map(GridPart.photos)
    }
}

/// Where everything in the grid stands, before it is drawn larger or smaller. It follows from a few numbers for each
/// part, so a photo far down has its place without anything above it being laid out.
struct GridPlan {
    /// The heights of what is text, which only the system can tell.
    struct Texts: Equatable {
        var title: CGFloat = 0
        /// Above the places.
        var inside: CGFloat = 0
        var label: CGFloat = 0
        var note: CGFloat = 0
        /// Under the picture of a place.
        var place: CGFloat = 0
        var name: CGFloat = 0
    }

    struct Part {
        var top: CGFloat
        /// Of what stands above the items.
        var headHeight: CGFloat
        var count = 0
        var columns = 1
        var item = CGSize.zero
        var spacing: CGFloat = 0
        var edge: CGFloat = 0
        /// Below the last row.
        var margin: CGFloat = 0

        private var rows: Int { (count + columns - 1) / columns }
        private var firstRow: CGFloat { top + headHeight }
        private var step: CGFloat { item.height + spacing }
        var bottom: CGFloat { firstRow + max(0, CGFloat(rows) * step - spacing) + margin }

        func frame(of index: Int) -> CGRect {
            CGRect(
                x: edge + CGFloat(index % columns) * (item.width + spacing),
                y: firstRow + CGFloat(index / columns) * step, width: item.width, height: item.height)
        }

        /// The items of the rows that are at least partly between two heights.
        func items(from top: CGFloat, to bottom: CGFloat) -> Range<Int> {
            guard count > 0, step > 0 else { return 0..<0 }
            let first = min(max(0, Int((top - firstRow) / step)), rows)
            let end = min(max(first, Int(((bottom - firstRow) / step).rounded(.up))), rows)
            return min(first * columns, count)..<min(end * columns, count)
        }
    }

    private(set) var parts: [Part] = []
    private(set) var width: CGFloat = 0
    var height: CGFloat { parts.last?.bottom ?? 0 }

    init() {}

    /// - Parameter margin: Where the places begin, on each side.
    init(_ parts: [GridPart], _ layout: GridLayout, _ texts: Texts, margin: CGFloat) {
        let (item, spacing, edge) = (CGFloat(layout.width), CGFloat(layout.spacing), CGFloat(layout.edge))
        width = 2 * edge + CGFloat(layout.columns) * (item + spacing) - spacing
        var top: CGFloat = 0
        for part in parts {
            var new = Part(top: top, headHeight: 0)
            switch part {
            case .places(_, let rows):
                let (gap, edge) = (CGFloat(16), margin)
                let columns = max(1, Int((width - 2 * edge + gap) / (150 + gap)))
                let picture = (width - 2 * edge - gap * CGFloat(columns - 1)) / CGFloat(columns)
                new.headHeight = texts.inside
                (new.count, new.columns, new.spacing, new.edge) = (rows.count, columns, gap, edge)
                new.item = CGSize(width: picture, height: picture + texts.place)
                new.margin = rows.isEmpty ? 0 : gap
            case .title: new.headHeight = texts.title
            case .note: new.headHeight = texts.note
            case .name: new.headHeight = texts.name
            case .photos(let section):
                new.headHeight = section.label == nil ? edge : texts.label
                (new.count, new.columns, new.spacing, new.edge) = (section.items.count, layout.columns, spacing, edge)
                new.item = CGSize(width: item, height: item)
                new.margin = spacing
            }
            self.parts.append(new)
            top = new.bottom
        }
    }

    /// The parts that are at least partly between two heights.
    func parts(from top: CGFloat, to bottom: CGFloat) -> Range<Int> {
        let first = place { $0.bottom > top }
        return first..<max(first, place { $0.top >= bottom })
    }

    /// The first part for which this holds, as it then does for all below.
    private func place(where holds: (Part) -> Bool) -> Int {
        var (low, high) = (0, parts.count)
        while low < high {
            let middle = (low + high) / 2
            if holds(parts[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}

/// The whole grid drawn larger or smaller around the middle of one photo, which stays at its height on the screen.
struct GridZoom {
    var photo: PhotoPath
    /// The middle of the photo in the plan.
    var middle: CGPoint
    /// How far below the top of the grid's view it is seen.
    var height: CGFloat
    var scale: CGFloat

    /// Where something of the plan is drawn, while the view shows its content from `top` on.
    func place(_ frame: CGRect, top: CGFloat) -> CGRect {
        CGRect(
            x: middle.x + (frame.minX - middle.x) * scale, y: top + height + (frame.minY - middle.y) * scale,
            width: frame.width * scale, height: frame.height * scale)
    }

    /// The height in the plan of what is drawn at a height.
    func height(inPlan drawn: CGFloat, top: CGFloat) -> CGFloat {
        middle.y + (drawn - top - height) / scale
    }
}
