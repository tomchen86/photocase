import PhotocaseAppModel
import SwiftUI

struct Sidebar: View {
    let model: AppModel
    let picker: FolderPicker
    /// The folders that a person opened, for each library. Only in memory: kept on the device, they would name private folders.
    @State private var open: [UUID: Set<Place>] = [:]
    @State private var systemList = SidebarList()

    var body: some View {
        ScrollViewReader { list($0) }
            #if os(macOS)
                .navigationSplitViewColumnWidth(min: 210, ideal: 250)
            #endif
    }

    private func list(_ scroll: ScrollViewProxy) -> some View {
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
                            .onMove { from, to in model.movePin(of: section.rows, from, to) }
                    } else if section.kind == .folders {
                        // Each a line of its own (BROWSE-34.3). As `PlaceTree` has them, one inside another, the list
                        // works through all of them at each change: 1,400 folders in one took 1.5 seconds to open.
                        ForEach(section.rows.seen(open: openFolders.wrappedValue)) { seen in
                            FolderLine(model: model, seen: seen, isOpen: isOpen(seen.id))
                        }
                    } else {
                        ForEach(section.rows, id: \.place) { line($0) }
                    }
                } header: {
                    #if os(macOS)
                        Text(verbatim: section.title).sortsFolders(model, where: section.kind == .folders)
                    #else
                        if section.kind == .folders {
                            FoldersName(model: model, section: section)
                        } else {
                            Text(verbatim: section.title)
                        }
                    #endif
                }
            }
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) {
            turn(isOpen: $0.key == .rightArrow, scroll) ? .handled : .ignored
        }
        .background(SidebarAnchor(list: systemList))
        .onChange(of: lines) { old, new in
            if new.isSameLook(as: old) { systemList.keep(old.all, new.all) }
            #if os(macOS)
                systemList.mark(model.places.first, in: new.all)
            #endif
        }
        #if os(macOS)
            .onChange(of: model.places.first) { systemList.mark($1, in: lines.all) }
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
                // chosen.
                .selectionDisabled(isReading && row.place != model.places.first)
            #endif
    }

    private var lines: SidebarLines {
        SidebarLines(sections: model.sidebar, open: openFolders.wrappedValue, order: model.folderSortMenu.order)
    }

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
    private func turn(isOpen: Bool, _ scroll: ScrollViewProxy) -> Bool {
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
            scroll.scrollTo(outer.id)
        }
        return true
    }

    private var isReading: Bool {
        if case .reading = model.main { true } else { false }
    }

    private var chosen: Binding<Place?> {
        Binding {
            model.places.first
        } set: { place in
            #if os(macOS)
                if systemList.isMarking(place) { return }
            #endif
            guard let place else { return }
            model.show(place)
        }
    }
}

/// One line, whatever it has, by the `HStack` around all of it. Never put anything around that of which there can be
/// none or several, such as an `if`, a `switch`, a `Group`, or a `ForEach`, neither here nor where the list has this
/// line: it would work through all of them to count its lines, and 1,400 took 1.65 seconds to open.
private struct FolderLine: View {
    #if os(macOS)
        /// How wide the arrow is. Right of it begin the lines that are inside no other, and each level is 12 further in.
        /// The system has them 5 further left, but there a part of the arrow would be outside the line, and a press on
        /// that would choose the folder.
        static let edge = 14.0
        private static let step = 12.0
    #else
        /// The room for the arrow, which is at the far end of the line as in the system's own lists.
        static let edge = 19.0
        private static let step = 20.0
    #endif

    let model: AppModel
    let seen: SeenRow
    @Binding var isOpen: Bool

    var body: some View {
        HStack(spacing: 0) {
            #if os(macOS)
                PlaceLabel(row: seen.row).modifier(Opens(line: self))
            #else
                PlaceName(row: seen.row)
                Spacer(minLength: 8)
                // By hand: the list has the system's own number (`badge`) right of all else, and so of the arrow, too.
                if let count = seen.row.count { Text(count, format: .number).foregroundStyle(.secondary) }
            #endif
        }
        #if os(macOS)
            .padding(.leading, Self.edge + inner)
            .overlay(alignment: .leading) { if hasInside { arrow.padding(.leading, inner) } }
        #else
            .accessibilityElement(children: .combine)
            .modifier(Opens(line: self))
            .help(Text(verbatim: seen.row.help))
            .padding(.leading, inner)
            .padding(.trailing, hasInside ? Self.edge : 0)
            .overlay(alignment: .trailing) { if hasInside { arrow } }
        #endif
        // Never disabled as those of `Sidebar.line`: while nothing of a library can be shown, it has no folders here.
        .contextMenu { PlaceMenu(model: model, place: seen.id) }
    }

    fileprivate var hasInside: Bool { !seen.row.inside.isEmpty }
    private var inner: Double { Double(seen.depth) * Self.step }

    private var arrow: some View {
        Button {
            isOpen.toggle()
        } label: {
            Image(systemName: "chevron.forward")
                #if os(macOS)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: Self.edge, height: 24)
                #else
                    .font(.footnote.weight(.semibold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    // A finger may also press left of it.
                    .frame(width: 44, height: 44, alignment: .trailing)
                #endif
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }
}

/// What VoiceOver says of the arrow, and does instead of it.
private struct Opens: ViewModifier {
    let line: FolderLine

    func body(content: Content) -> some View {
        content
            .accessibilityValue(line.isOpen ? "已展開" : "已收合", isEnabled: line.hasInside)
            .accessibilityActions {
                if line.hasInside {
                    Button(line.isOpen ? "收合「\(line.seen.row.title)」" : "展開「\(line.seen.row.title)」") {
                        line.isOpen.toggle()
                    }
                }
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

extension AppModel {
    /// A person dragged a pin in a list of them.
    func movePin(of rows: [PlaceRow], _ from: IndexSet, _ to: Int) {
        guard let pin = from.first.flatMap({ rows[$0].place.item }) else { return }
        movePin(pin, before: to < rows.count ? rows[to].place.item : nil)
    }
}
