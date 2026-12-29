#if os(iOS)
    import PhotocaseAppModel
    import SwiftUI

    /// The page of `選集`, with a card for each place (BROWSE-61.2).
    struct CollectionsPage: View {
        let model: AppModel
        let picker: FolderPicker
        @Binding var position: ScrollPosition
        @State private var arrangesPins = false

        var body: some View {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom, spacing: 0) { Messages(model: model) }
                .navigationTitle(Text(verbatim: AppTab.collections.title))
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { menu }
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ToolbarItem(placement: .primaryAction) {
                        LibraryMenu(model: model, picker: picker, symbol: "externaldrive")
                    }
                }
                .sheet(isPresented: $arrangesPins) { PinsSheet(model: model) }
        }

        @ViewBuilder private var content: some View {
            switch model.main {
            // It stays as it is below a place, and below All Tags.
            case .photos, .allTags: cards
            case .noLibrary, .reading, .unavailable: NothingToShow(model: model, picker: picker)
            }
        }

        private var cards: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(model.collections, id: \.kind) { CardSection(model: model, section: $0) }
                }
                .padding(.vertical, 12)
            }
            .scrollPosition($position)
            // Another library has cards of its own, and is seen from its first one on.
            .id(model.libraries.first(where: \.isOpen)?.id)
        }

        private var menu: some View {
            Menu {
                Section {
                    Button("顯示全部") { fold(false) }.help("打開每一區")
                    Button("收合全部") { fold(true) }.help("只留下每一區的名稱")
                }
                Button("重新排列釘選…") { arrangesPins = true }
                    .help("把釘選的分類和標籤排成另一個順序")
                    .disabled(model.pins.count < 2)
            } label: {
                Label("更多", systemImage: "ellipsis")
            }
            .help("這一頁怎麼顯示")
            .disabled(model.collections.isEmpty)
        }

        private func fold(_ isFolded: Bool) {
            withAnimation { for section in model.collections { model.fold(section.kind, isFolded) } }
        }
    }

    private struct CardSection: View {
        let model: AppModel
        let section: SidebarSection
        @State private var width = 0.0
        @Environment(\.dynamicTypeSize) private var typeSize

        private static let margin = 20.0
        private static let gap = 11.0

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                header.padding(.horizontal, Self.margin)
                if !section.isFolded, !section.rows.isEmpty {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: Self.gap) {
                            ForEach(section.rows, id: \.place) { Card(model: model, row: $0, side: side) }
                        }
                    }
                    .contentMargins(.horizontal, Self.margin, for: .scrollContent)
                    .scrollIndicators(.never)
                    .frame(height: side)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                width = $0
            }
        }

        /// As many as have room, the last one of them cut off, so that a person sees that there are more.
        private var side: Double {
            let count = max(
                typeSize.isAccessibilitySize ? 1.6 : 2,
                (width / (typeSize.isAccessibilitySize ? 260 : 120)).rounded(.down))
            return max(60, (width - Self.margin - Self.gap * (count - 1).rounded(.down)) / (count - 0.08))
        }

        private var header: some View {
            HStack(spacing: 12) {
                name
                Spacer(minLength: 0)
                Button {
                    withAnimation { model.fold(section.kind, !section.isFolded) }
                } label: {
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold))
                        .rotationEffect(.degrees(section.isFolded ? -90 : 0))
                        .frame(width: 28, height: 28)
                        .background(Color.accentColor.opacity(0.12), in: .circle)
                        // As large as a finger needs it.
                        .padding(8).contentShape(.circle).padding(-8)
                }
                .foregroundStyle(.tint)
                .buttonStyle(.plain)
                .accessibilityLabel(section.isFolded ? Text("打開「\(section.title)」") : Text("收合「\(section.title)」"))
            }
        }

        @ViewBuilder private var name: some View {
            let title = Text(verbatim: section.title).font(.title2.bold())
            let state = section.isFolded ? Text("已收合") : Text("已展開")
            if let place = section.place {
                Button {
                    model.show(place)
                } label: {
                    HStack(spacing: 6) {
                        title
                        Image(systemName: "chevron.forward").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader).accessibilityValue(state)
            } else {
                title.accessibilityAddTraits(.isHeader).accessibilityValue(state)
                    .sortsFolders(model, where: section.kind == .folders)
            }
        }
    }

    /// A place, with its newest photo (BROWSE-63.3).
    private struct Card: View {
        let model: AppModel
        let row: PlaceRow
        let side: Double
        @State private var read: (file: URL, image: CGImage)?

        var body: some View {
            // Asked each time: a cover that is hidden now has none.
            let file = row.cover.flatMap { model.cell(of: $0.photo) }?.thumbnail
            let image = file.flatMap { read?.file == $0 ? read?.image : Thumbnails.shared.known($0) }
            Button {
                model.show(row.place)
            } label: {
                face(image).frame(width: side, height: side).clipShape(shape).contentShape(shape)
            }
            .buttonStyle(.plain)
            .contentShape(.contextMenuPreview, shape)
            .contextMenu { PlaceMenu(model: model, place: row.place) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [row.title, row.detail].compactMap(\.self).joined(separator: "，")))
            .accessibilityValue(Text(verbatim: row.cardText ?? ""))
            .accessibilityAddTraits(.isButton)
            .help(Text(verbatim: row.help))
            .task(id: file) {
                guard let file, let image = await Thumbnails.shared.image(file) else { return }
                read = (file, image)
            }
        }

        private var shape: some Shape { .rect(cornerRadius: 18) }

        private func face(_ image: CGImage?) -> some View {
            ZStack(alignment: .bottomLeading) {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill().frame(width: side, height: side)
                } else {
                    Color(.systemGray2)
                    Image(systemName: row.symbol).font(.system(size: side * 0.3)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: side, height: side)
                }
                // Without an edge, and as dark as white text needs it over a white photo.
                LinearGradient(
                    stops: [
                        // For the symbol, which is white too.
                        .init(color: .black.opacity(row.hasMark ? 0.3 : 0), location: 0),
                        .init(color: .clear, location: 0.35), .init(color: .black.opacity(0.3), location: 0.65),
                        .init(color: .black.opacity(0.6), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: row.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    if let detail = row.detail { Text(verbatim: detail).font(.caption2).lineLimit(1) }
                    Text(verbatim: row.cardText ?? "").font(.caption).monospacedDigit().lineLimit(1)
                }
                .minimumScaleFactor(0.85)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2)
                .padding(10)
            }
            // A white photo has an edge too.
            .overlay { shape.stroke(.primary.opacity(0.12), lineWidth: 1) }
            .overlay(alignment: .topTrailing) {
                if image != nil, row.hasMark {
                    Image(systemName: row.symbol).symbolVariant(row.color == nil ? .none : .fill).font(.footnote)
                        .foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2).padding(10)
                }
            }
        }
    }

    /// The pins in a list, in which a person drags them (TAGMANAGER-15.1).
    private struct PinsSheet: View {
        let model: AppModel
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                List {
                    ForEach(model.pins, id: \.place) { PlaceName(row: $0) }
                        .onMove { from, to in model.movePin(of: model.pins, from, to) }
                }
                .environment(\.editMode, .constant(.active))
                .navigationTitle("重新排列釘選")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("完成", role: .confirm) { dismiss() } }
                }
            }
            .presentationDetents([.medium, .large])
            // The pins of another library, or of none, are not these.
            .onChange(of: model.pins.isEmpty) { if model.pins.isEmpty { dismiss() } }
        }
    }

    extension AppModel {
        /// Those that a person can put in order: `喜好項目` stays before them.
        fileprivate var pins: [PlaceRow] {
            (collections.first { $0.kind == .pins }?.rows ?? []).filter { $0.place != .favorites }
        }
    }
#endif
