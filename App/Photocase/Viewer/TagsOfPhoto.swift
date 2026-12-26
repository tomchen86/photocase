import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The tags of the open photo, a field for one more, and the tree of all tags (EDITING-4.1, EDITING-5.1).
struct TagsOfPhoto: View {
    static let fieldID = "tag"

    let model: AppModel
    let row: DetailRow
    let photo: PhotoPath
    let focus: FocusState<EditedText?>.Binding
    /// The photo for which the tree is open.
    @Binding var picking: PhotoPath?
    @State private var text = ""
    /// Which of the lines below the field the arrow keys have come to.
    @State private var chosen: Int?

    private var entry: TagEntry { model.viewer?.tagEntry ?? TagEntry() }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if row.places.isEmpty {
                Text(verbatim: row.text).foregroundStyle(.secondary)
            } else {
                Lines { ForEach(row.places, id: \.place) { TagOfPhoto(model: model, row: $0) } }
            }
            Group {
                field.id(Self.fieldID)
                offers
                Button("從標籤清單選擇", systemImage: "checklist") { picking = photo }
                    .buttonStyle(.borderless)
                    .frame(minHeight: Touch.size)
                    .help("從所有的分類和標籤裡，勾選這張照片的標籤")
                    .popover(
                        isPresented: Binding {
                            picking == photo
                        } set: {
                            if !$0 { picking = nil }
                        }
                    ) { TagTree(model: model, photo: photo, chosen: Set(row.places.map(\.place))) }
            }
            .disabled(model.viewer?.canChange != true)
        }
        .onChange(of: photo) { picking = nil }
        // It is empty once the tag was added.
        // Emptied, or with the new name of a tag that was renamed meanwhile (TAGMANAGER-11.1).
        .onChange(of: entry.text) { if entry.text.isEmpty || !InputMethod.isInAWord { text = entry.text } }
        .onChange(of: entry) { chosen = nil }
    }

    private var field: some View {
        EntryField(
            name: String(localized: "新增標籤"), prompt: String(localized: "新增標籤"), text: $text, isOneLine: true,
            isFocused: focus.wrappedValue == .tag,
            // The system can finish a word once the next photo is open already.
            enter: { if model.viewer?.photo == photo { model.typeTag($0) } }, submit: submit
        )
        .focused(focus, equals: .tag)
        #if os(iOS)
            .textInputAutocapitalization(.never)
        #endif
        .autocorrectionDisabled()
        .onKeyPress(keys: [.downArrow, .upArrow]) { press in
            let count = entry.offered.count + (entry.new == nil ? 0 : 1)
            guard count > 0, !InputMethod.isInAWord else { return .ignored }
            let next = chosen.map { $0 + (press.key == .downArrow ? 1 : -1) } ?? 0
            chosen = next < 0 ? nil : min(next, count - 1)
            return .handled
        }
    }

    /// Return adds the tag to which the arrow keys have come, and else the one that has the name.
    private func submit() {
        if let chosen, chosen < entry.offered.count { add(entry.offered[chosen]) } else { model.addTypedTag() }
        focus.wrappedValue = .tag
    }

    private func add(_ row: PlaceRow) {
        if case .tag(let tag) = row.place { model.add(tag) }
    }

    @ViewBuilder private var offers: some View {
        if let problem = entry.problem { Text(verbatim: problem).foregroundStyle(.red) }
        if !entry.offered.isEmpty || entry.new != nil {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(entry.offered.enumerated()), id: \.element.place) { index, row in
                    Button {
                        add(row)
                    } label: {
                        offer(index) { PlaceLabel(row: row.toAdd) }
                    }
                    .help("加上這個標籤")
                }
                if let new = entry.new {
                    Button(action: model.addTypedTag) {
                        offer(entry.offered.count) {
                            Label {
                                Text(verbatim: new)
                            } icon: {
                                Image(systemName: "plus")
                            }
                        }
                    }
                    .help("加上一個還不在標籤清單裡的標籤")
                }
            }
            .buttonStyle(.plain)
        }
        if !entry.categories.isEmpty {
            Menu("新增到某個分類…", systemImage: "folder.badge.plus") {
                ForEach(entry.categories, id: \.place) { row in
                    if case .tag(let category) = row.place {
                        Button {
                            model.addTypedTag(in: category)
                        } label: {
                            Text(verbatim: row.title)
                            if let detail = row.detail { Text(verbatim: detail) }
                        }
                    }
                }
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            #if os(macOS)
                .fixedSize()
            #endif
            .frame(minHeight: Touch.size)
            .help("把這個名稱加進標籤清單的一個分類，也加到這張照片")
        }
    }

    private func offer(_ index: Int, @ViewBuilder _ label: () -> some View) -> some View {
        label()
            .frame(maxWidth: .infinity, minHeight: Touch.size, alignment: .leading)
            .padding(.horizontal, 10)
            .background(.tint.opacity(index == chosen ? 0.25 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .accessibilityAddTraits(index == chosen ? .isSelected : [])
    }
}

extension PlaceRow {
    /// Without the number, which a line that adds a tag does not tell.
    fileprivate var toAdd: PlaceRow {
        var row = self
        row.count = nil
        return row
    }
}

/// A tag of the photo: a press goes to it, and one on its cross takes it off.
private struct TagOfPhoto: View {
    let model: AppModel
    let row: PlaceRow

    var body: some View {
        HStack(spacing: 0) {
            Button {
                model.follow(row.place)
            } label: {
                PlaceLabel(row: row.toAdd).multilineTextAlignment(.leading).frame(minHeight: Touch.size)
            }
            if case .tag(let tag) = row.place, model.viewer?.canChange == true {
                Button("拿掉標籤「\(tag.title)」", systemImage: "xmark") { model.takeOff(tag) }
                    .labelStyle(.iconOnly)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: Touch.size * 0.8, minHeight: Touch.size)
                    .contentShape(.rect)
                    .help("拿掉標籤「\(tag.title)」")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 10)
        .background(Color(named: row.color).opacity(0.16), in: .rect(cornerRadius: 9))
    }
}

/// All tags, to pick some for the photo for which it was opened.
private struct TagTree: View {
    let model: AppModel
    let photo: PhotoPath
    let chosen: Set<Place>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if os(iOS)
            NavigationStack {
                tree
                    .listStyle(.plain)
                    .navigationTitle("標籤清單")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { dismiss() }
                                .help("關閉標籤清單")
                        }
                    }
            }
            .frame(minWidth: 320, idealWidth: 360, minHeight: 360, idealHeight: 560)
            .asks(model)
        #else
            tree
                .frame(width: 320, height: 440)
                .asks(model)
        #endif
    }

    private var tree: some View {
        List {
            PlaceTree(rows: model.allTags) { row, isOpen in
                if case .tag(let tag) = row.place, model.isTag(row.place) {
                    Button {
                        model.pick(tag, for: photo)
                    } label: {
                        HStack {
                            PlaceLabel(row: row.toAdd).frame(maxWidth: .infinity, alignment: .leading)
                            if chosen.contains(row.place) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .contentShape(.rect)
                    }
                    .accessibilityAddTraits(chosen.contains(row.place) ? .isSelected : [])
                } else {
                    // A category only opens.
                    Button {
                        isOpen?.wrappedValue.toggle()
                    } label: {
                        PlaceLabel(row: row.toAdd).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                    }
                    .disabled(isOpen == nil)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// Puts views beside each other, and goes on below where one has no room.
private struct Lines: Layout {
    private let space = 6.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(of: subviews, in: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(of: subviews, in: bounds.width)) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(of views: Subviews, in width: CGFloat) -> [CGRect] {
        var (frames, at, bottom) = ([CGRect](), CGPoint.zero, 0.0)
        for view in views {
            var size = view.sizeThatFits(.unspecified)
            // One that is wider than the details takes several lines of text.
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if at.x > 0, at.x + size.width > width { at = CGPoint(x: 0, y: bottom + space) }
            frames.append(CGRect(origin: at, size: size))
            at.x += size.width + space
            bottom = max(bottom, at.y + size.height)
        }
        return frames
    }
}
