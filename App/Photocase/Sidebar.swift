import PhotocaseAppModel
import SwiftUI

struct Sidebar: View {
    let model: AppModel
    let picker: FolderPicker
    @Binding var column: NavigationSplitViewColumn
    #if os(macOS)
        /// The folders that a person opened, for each library. Only in memory: kept on the device, they would name private folders.
        @State private var open: [UUID: Set<Place>] = [:]
    #endif

    var body: some View {
        #if os(macOS)
            ScrollViewReader { list($0) }.navigationSplitViewColumnWidth(min: 210, ideal: 250)
        #else
            list()
        #endif
    }

    private func list(_ scroll: ScrollViewProxy? = nil) -> some View {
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
                        #if os(macOS)
                            // Each a line of its own (BROWSE-34.2). As `PlaceTree` has them, one inside another, the list works
                            // through all of them at each change: 1,400 folders in one took 1.5 seconds to open.
                            ForEach(section.rows.seen(open: openFolders.wrappedValue)) { seen in
                                FolderLine(model: model, seen: seen, isOpen: isOpen(seen.id))
                            }
                        #else
                            PlaceTree(rows: section.rows) { row, _ in line(row) }
                        #endif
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
        #if os(macOS)
            .onKeyPress(keys: [.leftArrow, .rightArrow]) {
                turn(isOpen: $0.key == .rightArrow, scroll) ? .handled : .ignored
            }
        #endif
        // Another library has a list of its own, in which nothing of the one before can be left. The open one is the first.
        .id(model.libraries.first?.id)
        .listStyle(.sidebar)
        .navigationTitle("照片庫")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { LibraryMenu(model: model, picker: picker) }
        }
    }

    private func line(_ row: PlaceRow) -> some View {
        PlaceLabel(row: row)
            #if os(macOS)
                .padding(.leading, FolderLine.edge)
            #endif
            .contextMenu { PlaceMenu(model: model, place: row.place) }
            #if os(macOS)
                // Another line would stay marked while the app goes nowhere, and the open one is marked only where it can be
                // chosen. On an iPhone, a press leads to the place of the photos.
                .selectionDisabled(isReading && row.place != model.places.first)
            #endif
    }

    #if os(macOS)
        private var openFolders: Binding<Set<Place>> {
            let library = model.libraries.first?.id
            return Binding {
                library.flatMap { open[$0] } ?? []
            } set: {
                if let library { open[library] = $0 }
            }
        }

        private func isOpen(_ folder: Place) -> Binding<Bool> {
            let folders = openFolders
            return Binding {
                folders.wrappedValue.contains(folder)
            } set: {
                if $0 { folders.wrappedValue.insert(folder) } else { folders.wrappedValue.remove(folder) }
            }
        }

        /// → opens the marked folder. ← closes it, and where there is nothing to close, goes to the folder that it is in.
        private func turn(isOpen: Bool, _ scroll: ScrollViewProxy?) -> Bool {
            guard let folders = model.sidebar.first(where: { $0.kind == .folders }), !folders.isFolded else {
                return false
            }
            let seen = folders.rows.seen(open: openFolders.wrappedValue)
            guard let index = seen.firstIndex(where: { $0.id == model.places.first }) else { return false }
            let (row, depth) = (seen[index].row, seen[index].depth)
            if isOpen {
                guard !row.inside.isEmpty else { return false }
                openFolders.wrappedValue.insert(row.place)
            } else if openFolders.wrappedValue.remove(row.place) == nil {
                guard let outer = seen[..<index].last(where: { $0.depth < depth }) else { return false }
                chosen.wrappedValue = outer.id
                // It can be a thousand lines above, and the list does not go to a line that the app marks.
                scroll?.scrollTo(outer.id)
            }
            return true
        }
    #endif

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

#if os(macOS)
    /// One line, whatever it has, by the `HStack` around all of it. Never put anything around that of which there can be
    /// none or several, such as an `if`, a `switch`, a `Group`, or a `ForEach`, neither here nor where the list has this
    /// line: it would work through all of them to count its lines, and 1,400 took 1.65 seconds to open.
    private struct FolderLine: View {
        /// How wide the arrow is. Right of it begin the lines that are inside no other, and each level is 12 further in.
        /// The system has them 5 further left, but there a part of the arrow would be outside the line, and a press on
        /// that would choose the folder.
        static let edge = 14.0

        let model: AppModel
        let seen: SeenRow
        @Binding var isOpen: Bool

        var body: some View {
            HStack(spacing: 0) {
                PlaceLabel(row: seen.row)
                    .accessibilityValue(isOpen ? "已展開" : "已收合", isEnabled: hasInside)
                    .accessibilityActions {
                        if hasInside {
                            Button(isOpen ? "收合「\(seen.row.title)」" : "展開「\(seen.row.title)」") { isOpen.toggle() }
                        }
                    }
            }
            .padding(.leading, Self.edge + inner)
            .overlay(alignment: .leading) { if hasInside { arrow.padding(.leading, inner) } }
            // Never disabled as those of `Sidebar.line`: while nothing of a library can be shown, it has no folders here.
            .contextMenu { PlaceMenu(model: model, place: seen.id) }
        }

        private var hasInside: Bool { !seen.row.inside.isEmpty }
        private var inner: Double { Double(seen.depth) * 12 }

        private var arrow: some View {
            Button {
                isOpen.toggle()
            } label: {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: Self.edge, height: 24)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
    }
#endif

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
