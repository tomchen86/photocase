import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

#if os(iOS)
    /// All Tags or an open category on an iPhone and an iPad, where one level slides over the last, as in Settings.
    struct TagLevel: View {
        let model: AppModel
        let picker: FolderPicker
        let place: Place
        let index: Int

        var body: some View {
            if place == .sameNames, let names = model.sameNames {
                SameNamesList(model: model, names: names) { row, line in link(to: row) { line } }
            } else if let page = model.tagPage(at: place) {
                List {
                    if let photos = page.photos { Section { link(to: photos) { PlaceLabel(row: photos) } } }
                    lines(page.categories)
                    lines(page.tags)
                    if let names = page.sameNames { Section { link(to: names) { PlaceLabel(row: names) } } }
                }
                .overlay { TagsMissing(model: model, picker: picker, page: page) }
            }
        }

        @ViewBuilder private func lines(_ lines: TagPage.Lines) -> some View {
            if !lines.rows.isEmpty {
                Section {
                    ForEach(lines.rows, id: \.place) { row in
                        link(to: row) { PlaceLabel(row: row) }
                            .contextMenu { PlaceMenu(model: model, place: row.place) }
                            .swipeActions { swipes(row) }
                    }
                } header: {
                    Text(verbatim: lines.title)
                }
            }
        }

        private func link(to row: PlaceRow, @ViewBuilder label: () -> some View) -> some View {
            NavigationLink(value: Step(index: index + 1, place: row.place), label: label)
        }

        /// The first is what a full swipe does. It has no role, since with one the list takes the line away before the
        /// person has agreed.
        private func swipes(_ row: PlaceRow) -> some View {
            let items = model.tagMenu(on: row.place)
            return ForEach(items.filter { $0.action == .delete } + items.filter { $0.action == .rename }, id: \.action)
            {
                item in
                Button(item.title, systemImage: item.action.symbol) {
                    if let tag = row.place.item { model.perform(item.action, on: tag) }
                }
                .tint(item.action == .delete ? .red : .blue)
            }
        }
    }
#endif

/// What stands on a page that has nothing.
struct TagsMissing: View {
    let model: AppModel
    let picker: FolderPicker
    let page: TagPage

    var body: some View {
        if let text = page.emptyText {
            // It scrolls where there are more templates than have room.
            ViewThatFits(in: .vertical) {
                explanation(text)
                ScrollView { explanation(text).padding(.vertical) }
            }
        }
    }

    /// - Parameter text: `TagPage.emptyText`, where the first of several lines says what is there.
    private func explanation(_ text: String) -> some View {
        let lines = text.split(separator: "\n", maxSplits: 1)
        return ContentUnavailableView {
            Label {
                if lines.count > 1 { Text(verbatim: String(lines[0])) } else { Text("沒有標籤") }
            } icon: {
                Image(systemName: "tag")
            }
        } description: {
            Text(verbatim: String(lines.last ?? ""))
        } actions: {
            // A Mac would put all of them side by side.
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    CommandButton(model: model, command: .addTag)
                    CommandButton(model: model, command: .addCategory)
                }
                // Only All Tags has no line for its own photos.
                if page.photos == nil { TemplatesToStartFrom(model: model, picker: picker) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
        }
    }
}

/// The names that are used more than once.
struct SameNamesList<Line: View>: View {
    let model: AppModel
    let names: SameNames
    /// Makes a line lead to its place.
    @ViewBuilder let line: (PlaceRow, AnyView) -> Line

    var body: some View {
        List {
            if names.emptyText == nil {
                Section {
                    Text(verbatim: names.text).font(.callout).foregroundStyle(.secondary)
                }
            }
            ForEach(names.groups, id: \.rows.first?.place) { group in
                Section {
                    ForEach(group.rows, id: \.place) { row in
                        line(row, AnyView(label(row)))
                            .contextMenu { PlaceMenu(model: model, place: row.place) }
                    }
                }
            }
        }
        .overlay {
            if let text = names.emptyText {
                ContentUnavailableView {
                    Label {
                        Text(verbatim: text)
                    } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder private func label(_ row: PlaceRow) -> some View {
        let merges = model.tagMenu(on: row.place).filter {
            if case .merge = $0.action { true } else { false }
        }
        HStack {
            PlaceLabel(row: row)
            if let tag = row.place.item, !merges.isEmpty {
                Menu {
                    ForEach(merges, id: \.action) { item in
                        Button(item.title) { model.perform(item.action, on: tag) }
                    }
                } label: {
                    Label("合併", systemImage: TagAction.merge(into: tag).symbol).labelStyle(.iconOnly)
                        #if os(iOS)
                            .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                        #endif
                }
                .buttonStyle(.borderless)
                .fixedSize()
                .help("把它合併到名稱一樣的另一個")
            }
        }
    }
}
