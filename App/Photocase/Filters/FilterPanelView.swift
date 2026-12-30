import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What a capsule opens: beside it, or from the bottom where the window is as narrow as an iPhone.
struct FilterPanelView: View {
    let model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize

    static func width(_ typeSize: DynamicTypeSize) -> Double { typeSize.isAccessibilitySize ? 480 : 340 }

    var body: some View {
        let width = Self.width(typeSize)
        options
            .frame(idealWidth: width, idealHeight: height)
            #if os(macOS)
                .frame(width: width, height: height)
            #else
                .presentationDetents([.medium, .large])
            #endif
    }

    @ViewBuilder private var options: some View {
        #if os(macOS)
            // A form of the Mac makes all of its lines at once: 2.4 seconds for 3,000 tags.
            if let panel = model.filterPanel, let tags = panel.tags {
                ScrollView { TagSection(model: model, tags: tags, footer: panel.footer) }
            } else {
                form
            }
        #else
            form
        #endif
    }

    private var form: some View {
        Form {
            if let panel = model.filterPanel {
                if let tags = panel.tags { TagSection(model: model, tags: tags, footer: panel.footer) }
                ForEach(panel.groups, id: \.title) { group in
                    Section {
                        ForEach(group.options, id: \.option) { OptionRow(model: model, option: $0) }
                        if group == panel.groups.last {
                            ForEach(panel.switches, id: \.self) { CommandButton(model: model, command: $0) }
                        }
                    } header: {
                        Text(verbatim: group.title)
                    } footer: {
                        if group == panel.groups.last, let footer = panel.footer { Text(verbatim: footer) }
                    }
                }
                // Nothing is found, so there is no option, and nothing is chosen.
                if panel.tags == nil, panel.groups.isEmpty, let footer = panel.footer {
                    Text(verbatim: footer).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
            // Clear of the line that a sheet is pulled with.
            .contentMargins(.top, 28, for: .scrollContent)
        #endif
    }

    private var height: Double {
        switch model.filterPanel?.facet {
        case .rating: 300
        case .other: 180
        case .kind, .tags, nil: 520
        }
    }
}

/// One of the options, of which a person ticks some.
private struct OptionRow: View {
    let model: AppModel
    let option: FilterPanel.Option

    var body: some View {
        #if os(macOS)
            Toggle(
                isOn: Binding {
                    option.isChosen
                } set: { _ in
                    model.toggle(option.option)
                }
            ) { line }
            .toggleStyle(.checkbox)
        #else
            Button {
                model.toggle(option.option)
            } label: {
                HStack {
                    line
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                        .opacity(option.isChosen ? 1 : 0)
                }
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(option.isChosen ? .isSelected : [])
        #endif
    }

    private var line: some View {
        CountedLine(count: option.count) {
            if let symbol = option.option.symbol {
                Label {
                    Text(verbatim: option.title)
                } icon: {
                    Image(systemName: symbol)
                }
            } else {
                Text(verbatim: option.title)
            }
        }
    }
}

/// What a line of a panel is about, and how many photos that has: at its end, or under it where a person has chosen a
/// text so large that both have no room beside each other.
private struct CountedLine<Title: View>: View {
    let count: Int?
    @ViewBuilder let title: Title
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading) {
                title
                number
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                title
                Spacer(minLength: 4)
                number
            }
        }
    }

    @ViewBuilder private var number: some View {
        if let count { Text(count, format: .number).monospacedDigit().foregroundStyle(.secondary).fixedSize() }
    }
}

extension FilterOption {
    fileprivate var symbol: String? {
        switch self {
        case .kind(.photo): "photo"
        case .kind(.animated): "square.stack.3d.forward.dottedline"
        case .kind(.video): "video"
        case .kind(.raw): "camera.aperture"
        case .format, .minimumRating, .tag, .untagged, .favorite: nil
        }
    }
}

// MARK: - Tags

private struct TagSection: View {
    let model: AppModel
    let tags: TagChoices
    let footer: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        #if os(macOS)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    field.textFieldStyle(.plain).padding(10)
                    Divider()
                    requirement.padding(10)
                    LazyVStack(alignment: .leading, spacing: 0) { lines }
                }
                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
                if let footer {
                    Text(verbatim: footer).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 10)
                }
            }
            .padding(20)
        #else
            Section {
                field
                requirement
                lines
            } footer: {
                if let footer { Text(verbatim: footer) }
            }
        #endif
    }

    private var field: some View {
        TextField(
            "找分類或標籤",
            text: Binding {
                tags.searchText
            } set: {
                model.findTags($0)
            },
            prompt: Text("找分類或標籤")
        )
        .labelsHidden()
        .autocorrectionDisabled()
    }

    @ViewBuilder private var lines: some View {
        ForEach(rows, id: \.line.tag) { row in
            inList(
                TagRow(model: model, line: row.line, depth: row.depth) {
                    withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.2)) { model.pressName(of: row.line.tag) }
                })
        }
        if let text = tags.emptyText { inList(Text(verbatim: text).foregroundStyle(.secondary)) }
    }

    /// With the space and the line above it that a form gives.
    private func inList(_ line: some View) -> some View {
        #if os(macOS)
            VStack(alignment: .leading, spacing: 0) {
                Divider()
                line.padding(10)
            }
        #else
            line
        #endif
    }

    @ViewBuilder private var requirement: some View {
        let picker = Picker(
            "要有的標籤",
            selection: Binding {
                tags.requirement
            } set: {
                model.require($0)
            }
        ) {
            ForEach(tags.requirements, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
        }
        .labelsHidden()
        .disabled(!tags.canChooseRequirement)
        .help("要有好幾個標籤時：照片每一個都要有，或有其中一個就好")
        // The system's segments keep their size when a person chooses a larger text.
        if typeSize > .large { picker.pickerStyle(.inline) } else { picker.pickerStyle(.segmented) }
    }

    private struct Row {
        var line: TagChoices.Line
        var depth: Int
    }

    /// The lines that are seen, one after another.
    private var rows: [Row] {
        func rows(_ lines: [TagChoices.Line], _ depth: Int) -> [Row] {
            lines.flatMap { [Row(line: $0, depth: depth)] + ($0.isOpen ? rows($0.inside, depth + 1) : []) }
        }
        return rows(tags.lines, 0)
    }
}

/// The box of a category or a tag, and its name beside it.
private struct TagRow: View {
    let model: AppModel
    let line: TagChoices.Line
    let depth: Int
    let pressName: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if line.inside.isEmpty {
                Button(action: pressName) {
                    HStack(spacing: 8) {
                        TagBox(state: line.state)
                        name
                    }
                    .contentShape(.rect)
                }
                .help(Text(verbatim: line.help))
                .accessibilityLabel(Text(verbatim: spoken))
                .accessibilityValue(Text(verbatim: line.stateText))
            } else {
                Button {
                    model.pressBox(of: line.tag)
                } label: {
                    TagBox(state: line.state).padding(8).contentShape(.rect)
                }
                .padding(-8)
                .help(Text(verbatim: line.help))
                .accessibilityLabel(Text(verbatim: line.title))
                .accessibilityValue(Text(verbatim: line.stateText))
                Button(action: pressName) {
                    HStack(spacing: 8) {
                        name
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(line.isOpen ? 90 : 0))
                    }
                    .contentShape(.rect)
                }
                .help(line.isOpen ? "收合「\(line.title)」" : "展開「\(line.title)」")
                .accessibilityLabel(Text(verbatim: spoken))
                .accessibilityValue(line.isOpen ? "已展開" : "已收合")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, Double(depth) * 22)
    }

    /// The names begin at one place, however wide each symbol is.
    #if os(macOS)
        private let symbolWidth = 22.0
    #else
        @ScaledMetric private var symbolWidth = 30.0
    #endif

    private var name: some View {
        CountedLine(count: line.count) {
            HStack(spacing: 8) {
                Image(systemName: line.symbol).symbolVariant(.fill).foregroundStyle(Color(named: line.color))
                    .frame(width: symbolWidth)
                    .accessibilityHidden(true)
                Text(verbatim: line.title)
                if line.chosenInside > 0 {
                    Text(line.chosenInside, format: .number)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.tint, in: .capsule)
                }
            }
        }
    }

    /// What assistive technology calls the name with its numbers.
    private var spoken: String {
        let chosen = line.chosenInside > 0 ? String(localized: "裡面選了 \(line.chosenInside) 個") : nil
        let count = line.count.map { $0.formatted(.number) }
        return [line.title, chosen, count].compactMap(\.self).joined(separator: "，")
    }
}

/// Empty, with a tick for a tag that a photo has to have, or with a cross for one that it must not have.
private struct TagBox: View {
    let state: TagChoices.State
    #if os(macOS)
        private let side = 16.0
    #else
        @ScaledMetric private var side = 22.0
    #endif

    var body: some View {
        RoundedRectangle(cornerRadius: side / 4)
            .fill(state == .required ? Color.accentColor : state == .excluded ? .red : .clear)
            .strokeBorder(.secondary, lineWidth: state == .off ? 1.5 : 0)
            .overlay {
                if state != .off {
                    Image(systemName: state == .required ? "checkmark" : "xmark")
                        .font(.system(size: side * 0.6, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: side, height: side)
    }
}
