#if os(macOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI
    import UniformTypeIdentifiers

    /// All Tags on a Mac: the categories at the left, and the tags of the open one at the right.
    struct TagColumns: View {
        let model: AppModel
        /// All Tags is that of the tags in no category.
        let open: Place
        @Binding var renamedLine: TagPath?
        @State private var selected: Place?
        /// What is dragged, which the system does not tell before it is dropped.
        @State private var dragged: TagPath?
        @State private var target: Place?
        /// Which of the two lists has the keys, and which had them before the field in a line of it.
        @FocusState private var side: Side?
        @State private var lastSide: Side?

        private enum Side { case categories, tags }

        var body: some View {
            HSplitView {
                if let all = model.tagPage(at: .allTags) {
                    categories(of: all).frame(minWidth: 150, idealWidth: 230, maxWidth: 360, maxHeight: .infinity)
                }
                Group {
                    if open == .sameNames, let names = model.sameNames {
                        SameNamesList(model: model, names: names) { _, line in line }
                    } else if let page = model.tagPage(at: open) {
                        VStack(spacing: 0) {
                            PageHeading(model: model, page: page, place: open)
                            Divider()
                            tags(of: page)
                        }
                    }
                }
                .frame(minWidth: 230, maxWidth: .infinity, maxHeight: .infinity)
            }
            .onChange(of: open) { selected = nil }
            .onChange(of: renamedLine) { if renamedLine == nil { side = lastSide } }
        }

        // MARK: - The categories

        private func categories(of page: TagPage) -> some View {
            List(selection: chosen) {
                Section {
                    PlaceTree(rows: page.categories.rows, isOpen: true) { row in
                        NameInLine(model: model, row: row, renamedLine: renamedLine) { PlaceLabel(row: row) }
                            .contextMenu {
                                PlaceMenu(model: model, place: row.place) { rename($0, in: .categories) }
                            }
                            .listRowSeparator(.hidden)
                            .itemProvider { drag(row) }
                            .modifier(target(row.place))
                    }
                } header: {
                    Text(verbatim: page.categories.title)
                }
                Section {
                    Label {
                        Text(verbatim: page.tags.title)
                    } icon: {
                        Image(systemName: "tag")
                    }
                    .badge(page.tags.rows.count)
                    .help("沒有放進任何分類的標籤。把標籤拖到這裡，就會從分類裡拿出來")
                    .modifier(target(.allTags))
                    .tag(Place.allTags)
                    if let names = page.sameNames { PlaceLabel(row: names).tag(names.place) }
                }
            }
            .focused($side, equals: .categories)
            .onDeleteCommand { open.item.map { model.perform(.delete, on: $0) } }
            .onKeyPress(.return) { rename(open, in: .categories) }
        }

        private var chosen: Binding<Place?> {
            Binding {
                open
            } set: { place in
                guard let place, place != open else { return }
                if place == .allTags { model.show(.allTags) } else { model.enter(place) }
            }
        }

        private func rename(_ item: TagPath, in side: Side) {
            (renamedLine, lastSide) = (item, side)
            model.perform(.rename, on: item)
            if model.tagForm == nil { renamedLine = nil }
        }

        private func rename(_ place: Place?, in side: Side) -> KeyPress.Result {
            // The key is that of the field, which the list hears of first.
            guard renamedLine == nil, let item = place?.item else { return .ignored }
            rename(item, in: side)
            return .handled
        }

        // MARK: - The tags

        private func tags(of page: TagPage) -> some View {
            Table(of: PlaceRow.self, selection: $selected) {
                TableColumn("標籤") { row in
                    NameInLine(model: model, row: row, renamedLine: renamedLine) {
                        PlaceName(row: row).help(Text(verbatim: row.help))
                    }
                }
                TableColumn("照片") { row in
                    Text(row.count ?? 0, format: .number).monospacedDigit().foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 48, ideal: 60, max: 90)
            } rows: {
                ForEach(page.tags.rows) { row in TableRow(row).itemProvider { drag(row) } }
            }
            .contextMenu(forSelectionType: Place.self) { places in
                if let place = places.first {
                    PlaceMenu(model: model, place: place) { rename($0, in: .tags) }
                } else {
                    CommandButton(model: model, command: .addTag)
                }
            } primaryAction: { places in
                places.first.map(model.enter)
            }
            .focused($side, equals: .tags)
            .onDeleteCommand { selected?.item.map { model.perform(.delete, on: $0) } }
            .onKeyPress(.return) { rename(selected, in: .tags) }
            .onChange(of: page.tags.rows) { rows, new in
                // One that was renamed is still selected.
                guard let old = selected, rows != new else { return }
                let place = old.item.flatMap(model.now).map(Place.tag)
                selected = new.contains { $0.place == place } ? place : nil
            }
            .overlay { TagsMissing(model: model, page: page) }
        }

        // MARK: - Dragging

        private func drag(_ row: PlaceRow) -> NSItemProvider? {
            guard let item = row.place.item else { return nil }
            // The mark of the last drag, where that ended without a word.
            (dragged, target) = (item, nil)
            let provider = NSItemProvider()
            provider.registerDataRepresentation(for: .draggedTag, visibility: .all) { done in
                done(Data(row.title.utf8), nil)
                return nil
            }
            return provider
        }

        private func target(_ place: Place) -> some ViewModifier {
            Target(
                isMarked: target == place,
                drop: Drop(model: model, place: place, dragged: dragged, target: $target))
        }

        private struct Target: ViewModifier {
            let isMarked: Bool
            let drop: Drop

            func body(content: Content) -> some View {
                content.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                    .background(
                        isMarked ? AnyShapeStyle(.tint.opacity(0.3)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 5)
                    )
                    .onDrop(of: [.draggedTag], delegate: drop)
            }
        }

        /// Takes what can go there, and nothing else is marked.
        private struct Drop: DropDelegate {
            let model: AppModel
            let place: Place
            let dragged: TagPath?
            @Binding var target: Place?

            func validateDrop(info: DropInfo) -> Bool {
                dragged.map { model.canDrop($0, on: place.item) } ?? false
            }

            func dropEntered(info: DropInfo) { target = place }

            func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

            func dropExited(info: DropInfo) {
                if target == place { target = nil }
            }

            func performDrop(info: DropInfo) -> Bool {
                target = nil
                guard let dragged else { return false }
                model.drop(dragged, on: place.item)
                return true
            }
        }
    }

    extension UTType {
        /// A category or a tag that is dragged in the app's own window. Info.plist has it too.
        fileprivate static let draggedTag = UTType(exportedAs: "io.github.tomchen86.photocase.dragged-tag")
    }

    /// What the open category is, above its tags.
    private struct PageHeading: View {
        let model: AppModel
        let page: TagPage
        let place: Place

        var body: some View {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: place.item == nil ? page.tags.title : page.title).font(.title2.weight(.semibold))
                    if let path = page.path { Text(verbatim: path).foregroundStyle(.secondary) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer()
                if let photos = page.photos {
                    Button {
                        model.enter(photos.place)
                    } label: {
                        Label {
                            ViewThatFits(in: .horizontal) {
                                Text("\(photos.title)（\(photos.count ?? 0) 張）")
                                Text("\(photos.count ?? 0) 張")
                            }
                        } icon: {
                            Image(systemName: photos.symbol)
                        }
                    }
                    .help(Text(verbatim: photos.help))
                    .accessibilityLabel(Text(verbatim: photos.title))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    /// A line, whose name is a field while it is renamed there.
    private struct NameInLine<Line: View>: View {
        let model: AppModel
        let row: PlaceRow
        let renamedLine: TagPath?
        @ViewBuilder let line: Line
        @FocusState private var isNaming: Bool

        var body: some View {
            if let item = row.place.item, item == renamedLine, let form = model.tagForm, form.kind == .rename(item) {
                VStack(alignment: .leading, spacing: 2) {
                    TextField(
                        "名稱",
                        text: Binding {
                            form.name
                        } set: {
                            if $0 != form.name { model.enterTag(name: $0) }
                        }
                    )
                    .textFieldStyle(.roundedBorder)
                    .focused($isNaming)
                    .disabled(!form.canEnter)
                    .onSubmit { model.saveTagForm() }
                    .onExitCommand { model.closeTagForm() }
                    // After a question too, for which the field was off.
                    .onChange(of: form.canEnter, initial: true) { isNaming = form.canEnter }
                    if let text = form.problem ?? form.text {
                        Text(verbatim: text).font(.caption)
                            .foregroundStyle(form.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                line
            }
        }
    }
#endif
