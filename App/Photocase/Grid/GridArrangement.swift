import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The parts of a grid in the columns of one size, and where all of it stands there.
@MainActor struct GridArrangement {
    private(set) var grid = Grid()
    private(set) var parts: [GridPart] = []
    /// Whether the name of the place is above everything else.
    private(set) var hasName = false
    private(set) var layout = GridLayout(size: 0, columns: 1, width: 0, spacing: 0, edge: 0, scale: 1)
    /// How many places stay empty before the first photo of a part, where some do (BROWSE-55.1).
    private(set) var empty: [Int: Int] = [:]
    private(set) var plan = GridPlan()
    private var texts = GridPlan.Texts()
    private var typeSize = DynamicTypeSize.large
    /// How far the camera and the corners of an iPhone that is held sideways reach into the grid.
    private(set) var inset: CGFloat = 0
    /// The number of the first photo of each part, or of the next one after it.
    private var firsts: [Int] = []

    init() {}

    /// - Parameters:
    ///   - model: Has the photo that is held in `layer`, and the menu at the title of the folders.
    ///   - old: What takes time is taken from there where it is the same.
    init(
        _ grid: Grid, _ layer: GridLayer, _ model: AppModel, hasName: Bool, _ typeSize: DynamicTypeSize,
        _ inset: CGFloat, from old: GridArrangement
    ) {
        self = old
        (self.grid, self.hasName, self.typeSize, self.inset) = (grid, hasName, typeSize, inset)
        layout = layer.layout
        layout.scale = 1
        let hasOtherPhotos = grid != old.grid || hasName != old.hasName
        if hasOtherPhotos {
            parts = GridPart.parts(of: grid, hasName: hasName)
            firsts = parts.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1.photos.count) }
        }
        empty = [:]
        for (photo, places) in [
            (model.heldPhoto, layer.held?.emptyPlaces), (layer.earlier?.photo, layer.earlier?.emptyPlaces),
        ] {
            if let places, places > 0, let place = photo.flatMap(model.number).flatMap(place) {
                empty[place.section] = places
            }
        }
        let isOther = hasOtherPhotos || !layout.hasPlaces(of: old.layout) || inset != old.inset
        if isOther || typeSize != old.typeSize { texts = measure(model) }
        if isOther || texts != old.texts || empty != old.empty {
            plan = GridPlan(parts, layout, texts, margin: margin, empty: empty)
        }
    }

    /// Whether everything stands where it does in another one.
    func hasPlaces(of other: GridArrangement) -> Bool {
        grid == other.grid && layout.hasPlaces(of: other.layout) && empty == other.empty && texts == other.texts
            && inset == other.inset && hasName == other.hasName
    }

    /// Where a photo is, by its number in the grid.
    func place(_ number: Int) -> IndexPath? {
        guard let end = firsts.last, number < end else { return nil }
        var (low, high) = (0, parts.count)
        while high - low > 1 {
            let middle = (low + high) / 2
            if firsts[middle] <= number { low = middle } else { high = middle }
        }
        // Parts without photos have the number of the next one.
        return IndexPath(item: number - firsts[low], section: low)
    }

    func photo(at place: IndexPath) -> PhotoPath? {
        guard parts.indices.contains(place.section) else { return nil }
        let photos = parts[place.section].photos
        return photos.indices.contains(place.item) ? photos[place.item].photo : nil
    }

    func frame(of place: IndexPath) -> CGRect { plan.parts[place.section].frame(of: place.item) }

    /// How round the corners of a thumbnail are.
    var radius: CGFloat { layout.edge == 0 ? 0 : layout.spacing > 2 ? 6 : 2 }

    // MARK: Texts

    /// Where every text and place of the grid begins: on one line with the photos. Where these fill the screen from side
    /// to side, the texts keep the distance that the system gives them, and stay clear of the camera (BROWSE-39.1).
    var margin: CGFloat { inset + (layout.edge > 0 ? CGFloat(layout.edge) : 16) }

    private func measure(_ model: AppModel) -> GridPlan.Texts {
        let width = CGFloat(layout.columns) * CGFloat(layout.column) + 2 * CGFloat(layout.edge)
        func height(_ text: some View, in width: CGFloat = width) -> CGFloat {
            HostingController(rootView: text.dynamicTypeSize(typeSize))
                .sizeThatFits(in: CGSize(width: width, height: 10_000)).height.rounded(.up)
        }
        var texts = GridPlan.Texts()
        var longest: GridSection.Label?
        for part in parts {
            switch part {
            case .places(let title, _):
                texts.inside = height(GridInsideTitle(model: model, title: title, margin: margin))
                texts.place = height(PlaceTile.Caption(title: "旅", count: 1), in: 150)
            case .title(let title): texts.title = height(GridTitle(text: title, margin: margin))
            case .note(let text): texts.note = height(GridNote(text: text, margin: margin))
            case .name(let name, let detail): texts.name = height(GridName(name: name, detail: detail, margin: margin))
            case .photos(let section):
                guard let label = section.label else { continue }
                if longest.map({ $0.length < label.length }) ?? true { longest = label }
            }
        }
        if let longest { texts.label = height(GridLabel(label: longest, margin: margin)) }
        return texts
    }
}

extension GridPart {
    fileprivate var photos: [PhotoItem] {
        if case .photos(let section) = self { section.items } else { [] }
    }
}

extension GridLayout {
    /// Whether every photo stands in the same place, before the scale.
    fileprivate func hasPlaces(of other: GridLayout) -> Bool {
        (columns, width, spacing, edge) == (other.columns, other.width, other.spacing, other.edge)
    }
}

extension GridSection.Label {
    fileprivate var length: Int { date.count + count.count }
}
