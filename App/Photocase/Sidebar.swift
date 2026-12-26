import PhotocaseAppModel
import SwiftUI

struct Sidebar: View {
    let model: AppModel
    let picker: FolderPicker
    @Binding var column: NavigationSplitViewColumn

    var body: some View {
        List(selection: chosen) {
            ForEach(model.sidebar, id: \.kind) { section in
                Section(
                    isExpanded: Binding {
                        !section.isFolded
                    } set: {
                        model.fold(section.kind, !$0)
                    }
                ) {
                    PlaceTree(rows: section.rows) { row, _ in
                        PlaceLabel(row: row)
                            .contextMenu { PlaceMenu(model: model, place: row.place) }
                    }
                } header: {
                    Text(verbatim: section.title)
                }
            }
        }
        .overlay {
            if let text = model.sidebarText {
                ContentUnavailableView {
                    ProgressView()
                } description: {
                    Text(verbatim: text)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("照片庫")
        #if os(macOS)
            .navigationSplitViewColumnWidth(min: 210, ideal: 250)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { LibraryMenu(model: model, picker: picker) }
        }
    }

    private var chosen: Binding<Place?> {
        Binding {
            model.places.first
        } set: { place in
            guard let place else { return }
            model.show(place)
            column = .detail
        }
    }
}

/// Everything in the tag list and on the photos, as a tree.
struct AllTags: View {
    let model: AppModel

    var body: some View {
        List {
            PlaceTree(rows: model.allTags, isOpen: true) { row, _ in
                Button {
                    model.enter(row.place)
                } label: {
                    PlaceLabel(row: row).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        #if os(iOS)
            .listStyle(.plain)
        #endif
    }
}

/// Lines with those inside them, which a person opens and closes.
struct PlaceTree<Line: View>: View {
    let rows: [PlaceRow]
    /// Whether what is inside is seen at first.
    var isOpen = false
    /// Also gets whether what is inside is seen now, where there is something.
    @ViewBuilder let line: (PlaceRow, Binding<Bool>?) -> Line

    var body: some View {
        ForEach(rows, id: \.place) { row in
            if row.inside.isEmpty {
                line(row, nil)
            } else {
                Branch(row: row, areInnerOpen: isOpen, isOpen: isOpen, line: line)
            }
        }
    }

    private struct Branch: View {
        let row: PlaceRow
        /// Whether those inside it are open at first, which they are not only since this one is now.
        let areInnerOpen: Bool
        @State var isOpen: Bool
        let line: (PlaceRow, Binding<Bool>?) -> Line

        var body: some View {
            DisclosureGroup(isExpanded: $isOpen) {
                PlaceTree(rows: row.inside, isOpen: areInnerOpen, line: line)
            } label: {
                line(row, $isOpen)
            }
        }
    }
}

struct PlaceLabel: View {
    let row: PlaceRow

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: row.title)
                if let detail = row.detail {
                    Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        } icon: {
            if case .tag = row.place {
                Image(systemName: row.symbol).symbolVariant(.fill).foregroundStyle(Color(named: row.color))
            } else {
                Image(systemName: row.symbol)
            }
        }
        .badge(row.count.map { Text($0, format: .number) })
        .help(Text(verbatim: row.help))
    }
}

extension Color {
    /// The colour that the tag list names (`CategoryStyle.color`).
    init(named name: String?) {
        let colors: [String: Color] = [
            "blue": .blue, "purple": .purple, "pink": .pink, "red": .red, "orange": .orange, "yellow": .yellow,
            "green": .green, "mint": .mint, "teal": .teal, "cyan": .cyan, "indigo": .indigo, "brown": .brown,
        ]
        self = name.flatMap { colors[$0] } ?? .gray
    }
}
