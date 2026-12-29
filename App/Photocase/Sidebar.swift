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
                    if section.kind == .pins {
                        ForEach(section.rows, id: \.place) { line($0) }
                            .onMove { from, to in movePin(of: section.rows, from, to) }
                    } else {
                        PlaceTree(rows: section.rows) { row, _ in line(row) }
                    }
                } header: {
                    Text(verbatim: section.title)
                }
            }
            if let text = model.sidebarText {
                // Where the library cannot be opened there is no line, and the buttons are in the place of the photos.
                Button {
                    column = .detail
                } label: {
                    HStack {
                        Text(verbatim: text).font(.callout)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.footnote).accessibilityHidden(true)
                    }
                    .foregroundStyle(.secondary).contentShape(.rect)
                }
                .buttonStyle(.plain).listRowBackground(Color.clear)
            }
        }
        // Another library has a list of its own, in which nothing of the one before can be left. The open one is the first.
        .id(model.libraries.first?.id)
        .listStyle(.sidebar)
        .navigationTitle("照片庫")
        #if os(macOS)
            .navigationSplitViewColumnWidth(min: 210, ideal: 250)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { LibraryMenu(model: model, picker: picker) }
        }
    }

    private func line(_ row: PlaceRow) -> some View {
        PlaceLabel(row: row).contextMenu { PlaceMenu(model: model, place: row.place) }
            #if os(macOS)
                // Another line would stay marked while the app goes nowhere, and the open one is marked only where it can be
                // chosen. On an iPhone, a press leads to the place of the photos.
                .selectionDisabled(isReading && row.place != model.places.first)
            #endif
    }

    private var isReading: Bool {
        if case .reading = model.main { true } else { false }
    }

    private func movePin(of rows: [PlaceRow], _ from: IndexSet, _ to: Int) {
        guard let pin = from.first.flatMap({ rows[$0].place.item }) else { return }
        model.movePin(pin, before: to < rows.count ? rows[to].place.item : nil)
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
        PlaceName(row: row)
            .badge(row.count.map { Text($0, format: .number) })
            .help(Text(verbatim: row.help))
    }
}

/// A line without its number.
struct PlaceName: View {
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
            if let color = row.color {
                Image(systemName: row.symbol).symbolVariant(.fill).foregroundStyle(Color(named: color))
            } else {
                Image(systemName: row.symbol)
            }
        }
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
