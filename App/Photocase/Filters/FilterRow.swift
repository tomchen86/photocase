import PhotocaseAppModel
import SwiftUI

/// The capsules above the grid.
struct FilterRow: View {
    let model: AppModel
    let bar: FilterBar
    /// Of the place that a person sees, and not of one below it.
    let isTop: Bool
    @State private var place = ScrollPosition()
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    capsules
                    result.padding(.horizontal, 16).padding(.bottom, 8)
                }
            } else {
                HStack(spacing: 10) {
                    capsules
                    result
                }
                .padding(.trailing, bar.count == nil ? 0 : 16)
            }
        }
        // The one before the others would come outside the screen.
        .onChange(of: bar.expression == nil) { place.scrollTo(edge: .leading) }
    }

    private var capsules: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if let expression = bar.expression {
                    CapsuleLabel(symbol: expression.state.symbol, text: expression.text, color: expression.state.color)
                        .help(Text(verbatim: expression.help))
                }
                ForEach(bar.capsules, id: \.facet) { FilterCapsule(model: model, capsule: $0, isTop: isTop) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.never)
        .scrollPosition($place)
    }

    /// How many photos there are, and how to have all of them again.
    @ViewBuilder private var result: some View {
        if let count = bar.count {
            HStack(spacing: 10) {
                Text(verbatim: count).monospacedDigit()
                Button {
                    model.clearFilters()
                } label: {
                    CapsuleLabel(text: String(localized: "清除"), color: nil)
                }
                .buttonStyle(.plain)
                .help("清除所有篩選條件，搜尋的文字會留著")
            }
            .font(.callout)
            .fixedSize()
        }
    }
}

/// A capsule with the panel that it opens.
private struct FilterCapsule: View {
    let model: AppModel
    let capsule: FilterBar.Capsule
    let isTop: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button {
            model.openPanel(capsule.facet)
        } label: {
            CapsuleLabel(
                symbol: capsule.facet.symbol, text: capsule.title, color: capsule.isMarked ? .accentColor : nil,
                opens: true)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(capsule.isMarked ? .isSelected : [])
        .help(Text(verbatim: capsule.help))
        .background(alignment: .leading) {
            // As wide as the panel, so that both begin at the same edge, and the panel stays there when the text of the
            // capsule gets longer.
            Color.clear.frame(width: FilterPanelView.width(typeSize)).popover(isPresented: isOpen, arrowEdge: .top) {
                FilterPanelView(model: model)
            }
        }
    }

    private var isOpen: Binding<Bool> {
        Binding {
            isTop && model.filterPanel?.facet == capsule.facet
        } set: {
            // Another one can be open by then.
            if !$0, isTop, model.filterPanel?.facet == capsule.facet { model.closePanel() }
        }
    }
}

private struct CapsuleLabel: View {
    var symbol: String?
    let text: String
    /// Nil where nothing is set.
    let color: Color?
    var opens = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).symbolVariant(color == nil ? .none : .fill).font(.caption)
            }
            Text(verbatim: text).lineLimit(1)
            if opens { Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).opacity(0.6) }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundStyle(color == nil ? Color.primary : .white)
        .background(color ?? .secondary.opacity(0.2), in: .capsule)
        // It can be read over any photo.
        .background(.background, in: .capsule)
        .contentShape(.capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
    }
}

extension FilterFacet {
    fileprivate var symbol: String {
        switch self {
        case .kind: "photo.on.rectangle"
        case .rating: "star"
        case .tags: "tag"
        case .other: "ellipsis.circle"
        }
    }
}

extension FilterBar.Expression.State {
    fileprivate var symbol: String {
        switch self {
        case .marked: "magnifyingglass"
        case .unfinished: "ellipsis"
        case .mistake: "exclamationmark.triangle"
        }
    }

    fileprivate var color: Color? {
        switch self {
        case .marked: .accentColor
        case .unfinished: nil
        case .mistake: .red
        }
    }
}

/// Shows the row and hides it. Its icon tells whether something is set.
struct FilterButton: View {
    let model: AppModel

    var body: some View {
        let symbol = model.isFiltered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
        Group {
            #if os(iOS)
                // The system fills a switch that is on with the accent colour, as if something were set.
                CommandButton(model: model, command: .filter, symbol: symbol, isSwitch: false)
                    .tint(model.isFiltered ? .accentColor : nil)
            #else
                CommandButton(model: model, command: .filter, symbol: symbol)
                    .foregroundStyle(model.isFiltered ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            #endif
        }
        .accessibilityValue(Text(verbatim: spoken))
    }

    private var spoken: String {
        let row = model.filterBar == nil ? String(localized: "已收起") : String(localized: "已顯示")
        return [row, model.filterText].compactMap(\.self).joined(separator: "，")
    }
}
