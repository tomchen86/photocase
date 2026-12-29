import PhotocaseAppModel
import SwiftUI

/// What stands above the folders, or the categories and tags, inside a place. Folded, nothing else of them is there.
struct InsideTitle: Equatable {
    var text: String
    var count: String
    var isFolded: Bool
    /// Only folders can be sorted.
    var isOfFolders = false

    init(text: String, count: String, isFolded: Bool, isOfFolders: Bool) {
        (self.text, self.count, self.isFolded, self.isOfFolders) = (text, count, isFolded, isOfFolders)
    }

    /// Nil where nothing is inside.
    init?(_ grid: Grid) {
        guard let text = grid.insideTitle, let first = grid.inside.first else { return nil }
        let isOfFolders = if case .folder = first.place { true } else { false }
        self.init(
            text: text, count: grid.insideCount ?? "", isFolded: grid.isInsideFolded, isOfFolders: isOfFolders)
    }
}

/// A press on it folds what is below it, or shows that again (BROWSE-70.1).
struct GridInsideTitle: View {
    let model: AppModel
    let title: InsideTitle
    let margin: CGFloat
    @State private var isArrowDown: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter isPressed: Whether a person has just pressed it, so that the arrow turns from where it was.
    init(model: AppModel, title: InsideTitle, margin: CGFloat, isPressed: Bool = false) {
        (self.model, self.title, self.margin) = (model, title, margin)
        _isArrowDown = State(initialValue: title.isFolded == isPressed)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                model.foldInside(!title.isFolded)
            } label: {
                name.padding(EdgeInsets(top: 14, leading: margin, bottom: 10, trailing: 12)).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(title.isFolded ? Text("已收合") : Text("已展開"))
            .help(title.isFolded ? Text("打開這一區") : Text("只留下這一區的名稱"))
            Spacer(minLength: 0)
            if title.isOfFolders {
                // Its icon ends where the photos do.
                FolderSortButton(model: model).padding(.trailing, max(0, margin - (FolderSortButton.side - 18) / 2))
                    // The height of the line is that of the name.
                    .padding(.vertical, -10).padding(.top, 4)
            }
        }
        .onAppear {
            withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.2)) { isArrowDown = !title.isFolded }
        }
    }

    private var name: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            layout {
                Text(verbatim: title.text).font(.title3.weight(.semibold))
                Text(verbatim: title.count).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                .rotationEffect(.degrees(isArrowDown ? 90 : 0)).accessibilityHidden(true)
        }
    }
}
