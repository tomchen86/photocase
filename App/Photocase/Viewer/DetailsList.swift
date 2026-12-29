import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What is known of the open photo, and where a person changes it. Each line is as high as its text needs, at any size of
/// text.
struct DetailsList: View {
    let model: AppModel
    let rows: [DetailRow]
    /// How high the sheet with them is on an iPhone held upright. It covers the bar of the photo, so it has its own
    /// (VIEWER-37.1).
    var sheet: PresentationDetent?
    @FocusState private var focus: EditedText?
    /// The photo for which the tree of tags is open.
    @State private var picking: PhotoPath?

    /// From top to bottom.
    private static let fields: [EditedText] = [.title, .description, .tag, .source]

    private var photo: PhotoPath? { model.viewer?.photo }

    var body: some View {
        ScrollViewReader { list in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let look = model.viewer?.restrictedLook {
                        WhyRestricted(model: model, look: look, help: "以後隱藏私密照片時，這張還是會顯示") {
                            model.sayThatItIsNotRestricted()
                        } other: {
                            model.sayThatItIsThatPhoto()
                        }
                    }
                    if let look = model.viewer?.restrictedFile {
                        WhyRestricted(model: model, look: look, help: "只拿掉那個檔案的標籤，這張照片的記錄不會更動") {
                            model.takeTagOffTheFile()
                        }
                    }
                    ForEach(rows, id: \.kind) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: row.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(hasOwnName(row))
                            content(of: row)
                                // What the system still writes into a field that goes is not for the next photo.
                                .id(photo)
                        }
                        .accessibilityElement(children: isText(row) ? .combine : .contain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            #if os(iOS)
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if let sheet, let viewer = model.viewer, viewer.typing == nil, !viewer.isAlone {
                        // At the place of the bar below, so that nothing jumps: the system draws a low sheet a little
                        // smaller, and 8 points from the edges of the screen.
                        ViewerTools(model: model)
                        .scaleEffect(sheet == .medium ? 1 / 0.96 : 1)
                        .padding(.bottom, sheet == .medium ? 22 : BarIcon.edge)
                    }
                }
                .ignoresSafeArea(.container, edges: sheet == nil ? [] : .bottom)
            #endif
            // The way out of a text of several lines on an iPhone, where Return begins a new line.
            .scrollDismissesKeyboard(.immediately)
            // The tags that are offered have the room above the keyboard. The field is not quite at the edge, where the
            // sheet of an iPhone has its handle.
            .onChange(of: model.viewer?.tagEntry.text) {
                if focus == .tag { list.scrollTo(TagsOfPhoto.fieldID, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            }
        }
        // `標籤` opens them for a person who is in a field at once.
        .onAppear { focus = model.viewer?.typing }
        .onChange(of: focus) { follow(focus) }
        .onChange(of: model.viewer?.typing) { _, typing in if focus != typing { focus = typing } }
        // Not while it belongs to the input method.
        .onKeyPress(.escape) { !InputMethod.isInAWord && model.press(.escape) ? .handled : .ignored }
        .onKeyPress(keys: [.tab, "\u{19}"], phases: .down) { tab(isBack: $0.modifiers.contains(.shift)) }
        .asks(model, isOnTop: picking == nil && model.tagForm == nil)
    }

    /// Nobody is in a field for which the app has to ask first (EDITING-9.1).
    private func follow(_ field: EditedText?) {
        guard field != model.viewer?.typing else { return }
        if let field { model.beginTyping(field) } else { model.endTyping() }
        if focus != model.viewer?.typing { focus = model.viewer?.typing }
    }

    /// From one field to the next one, and from the last one back to the photo.
    private func tab(isBack: Bool) -> KeyPress.Result {
        guard let focus, !InputMethod.isInAWord, let place = Self.fields.firstIndex(of: focus) else { return .ignored }
        #if os(macOS)
            // The system does it, and comes to buttons too where the person wants that. But it writes a tab into a text of
            // several lines.
            guard focus == .description else { return .ignored }
        #endif
        let next = place + (isBack ? -1 : 1)
        self.focus = Self.fields.indices.contains(next) ? Self.fields[next] : nil
        return .handled
    }

    /// Whether it is only read.
    private func isText(_ row: DetailRow) -> Bool {
        switch row.kind {
        case .title, .description, .rating, .tags, .source: false
        case .date, .folder, .filename, .size, .dimensions, .duration, .camera: row.places.isEmpty
        }
    }

    /// Whether the field or the stars tell assistive technology the name of the line.
    private func hasOwnName(_ row: DetailRow) -> Bool {
        [.title, .description, .rating, .source].contains(row.kind)
    }

    @ViewBuilder private func content(of row: DetailRow) -> some View {
        switch row.kind {
        case .title: TextOfPhoto(model: model, row: row, field: .title, focus: $focus)
        case .description: TextOfPhoto(model: model, row: row, field: .description, focus: $focus)
        case .rating: Stars(model: model, row: row)
        case .tags: if let photo { TagsOfPhoto(model: model, row: row, photo: photo, focus: $focus, picking: $picking) }
        case .source:
            TextOfPhoto(model: model, row: row, field: .source, focus: $focus)
            if let address = row.address {
                Link("打開來源網址", destination: address)
                    .help(Text(verbatim: address.absoluteString))
            }
        case .date, .folder, .filename, .size, .dimensions, .duration, .camera:
            if row.places.isEmpty {
                Text(verbatim: row.text)
                    .foregroundStyle(row.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
            }
            ForEach(row.places, id: \.place) { place in
                Button {
                    model.follow(place.place)
                } label: {
                    PlaceLabel(row: place).multilineTextAlignment(.leading)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Why the photo counts as restricted without a restricted tag of its own, and what ends that (VIEWER-23.1, VIEWER-28.1,
/// VIEWER-30.1).
private struct WhyRestricted: View {
    let model: AppModel
    let look: RestrictedLook
    let help: LocalizedStringKey
    let end: () -> Void
    var other: () -> Void = {}
    /// The text that has stood there for a second. The buttons are off until then: the next text takes the place of one at
    /// once, and the second press of a double click is not for that one, which nobody has read yet.
    @State private var read: RestrictedLook?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: look.text).textSelection(.enabled)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
            .buttonStyle(.bordered)
            .disabled(read != look || model.viewer?.canChange != true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 9))
        .task(id: look) {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { read = look }
        }
    }

    @ViewBuilder private var buttons: some View {
        button(look.button, help, end)
        if let title = look.other { button(title, "這張會有那張照片的標籤、文字和星等", other) }
    }

    private func button(_ title: String, _ help: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title).multilineTextAlignment(.leading) }
            .frame(minHeight: Touch.size)
            .help(help)
    }
}

/// A field for one of the texts. What it holds is its own while the person is there, and the model only gets it
/// (EDITING-2.1).
private struct TextOfPhoto: View {
    let model: AppModel
    let row: DetailRow
    let field: EditedText
    let focus: FocusState<EditedText?>.Binding
    @State private var text = ""

    private var recorded: String { row.isEmpty ? "" : row.whole ?? row.text }
    private var isTyping: Bool { model.viewer?.typing == field }

    var body: some View {
        EntryField(
            name: row.name, prompt: row.isEmpty ? row.text : "", text: $text, short: row.whole == nil ? nil : row.text,
            isOneLine: field != .description,
            isFocused: focus.wrappedValue == field,
            // The system can finish a word once the person is in another field already.
            enter: { if isTyping { model.type($0) } }, submit: { focus.wrappedValue = nil }
        )
        .focused(focus, equals: field)
        .disabled(model.viewer?.canChange != true)
        #if os(iOS)
            .keyboardType(field == .source ? .URL : .default)
            .textInputAutocapitalization(field == .source ? .never : nil)
        #endif
        .autocorrectionDisabled(field == .source)
        .onChange(of: isTyping, initial: true) {
            text = recorded
            if isTyping { model.textInField = { InputMethod.finished(text) } }
        }
        .onChange(of: recorded) { if !isTyping { text = recorded } }
    }
}

/// The rating. For assistive technology it is one element, which is raised and lowered.
private struct Stars: View {
    let model: AppModel
    let row: DetailRow

    private static let commands: [Command] = [.rate0, .rate1, .rate2, .rate3, .rate4, .rate5]

    private var rating: Int { row.isEmpty ? 0 : Int(row.text) ?? 0 }

    /// As large as five of them have room beside each other.
    private var stars: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { star in
                // A second press on the same star takes the rating off.
                let new = star == rating ? 0 : star
                Button {
                    model.rate(new)
                } label: {
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(star <= rating ? .yellow : .secondary)
                        .padding(.trailing, 10)
                        .frame(minHeight: Touch.size)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(Text(verbatim: model.state(of: Self.commands[new]).help))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// That there is none, or that nobody knows it.
    @ViewBuilder private var note: some View {
        if row.isEmpty { Text(verbatim: row.text).foregroundStyle(.secondary) }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                stars
                note
            }
            VStack(alignment: .leading) {
                stars
                note
            }
        }
        .disabled(model.viewer?.canChange != true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.name))
        .accessibilityValue(row.isEmpty ? Text(verbatim: row.text) : Text("\(rating) 顆星"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.rate(min(rating + 1, 5))
            case .decrement: model.rate(max(rating - 1, 0))
            @unknown default: break
            }
        }
    }
}

/// How high the small buttons of the details are at least.
enum Touch {
    #if os(iOS)
        static let size = 40.0
    #else
        static let size = 24.0
    #endif
}
