import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// MARK: - What is on the screen

/// The row of capsules, the panel, and what stands under the search field, at a moment.
@MainActor struct Filters {
    var bar: FilterBar?
    var panel: FilterPanel?
    var suggestions: [SearchSuggestion]
    /// What the button for the row tells.
    var help: String

    init(_ model: AppModel) {
        bar = model.filterBar
        panel = model.filterPanel
        suggestions = model.suggestions
        help = model.state(of: .filter).help
    }
}

extension FilterBar {
    /// The texts of the four capsules, with `*` before a marked one.
    var titles: [String] { capsules.map { ($0.isMarked ? "*" : "") + $0.title } }
}

extension FilterPanel {
    /// The options of each group with their numbers, such as `影片 1`, with `*` before a chosen one.
    var options: [[String]] {
        groups.map { group in
            group.options.map { "\($0.isChosen ? "*" : "")\($0.title) \($0.count.map(String.init) ?? "?")" }
        }
    }

    /// The lines of the tags, the folded ones too, such as `角色 2 (1)`, where 1 is what is chosen inside. `✓` stands
    /// before a required one and `✕` before an excluded one, and a line inside another has two spaces before it.
    var lines: [String] {
        func outline(_ lines: [TagChoices.Line]) -> [String] {
            lines.flatMap { line in
                let sign = line.state == .required ? "✓" : line.state == .excluded ? "✕" : ""
                let count = line.count.map(String.init) ?? "?"
                let inside = line.chosenInside > 0 ? " (\(line.chosenInside))" : ""
                return ["\(sign)\(line.title) \(count)\(inside)"] + outline(line.inside).map { "  " + $0 }
            }
        }
        return outline(tags?.lines ?? [])
    }

    func line(_ tag: TagPath) -> TagChoices.Line? { allLines.first { $0.tag == tag } }

    var allLines: [TagChoices.Line] {
        func all(_ lines: [TagChoices.Line]) -> [TagChoices.Line] { lines.flatMap { [$0] + all($0.inside) } }
        return all(tags?.lines ?? [])
    }
}

// MARK: - What a person does

extension FilterOption {
    /// The panel that has it.
    fileprivate var facet: FilterFacet {
        switch self {
        case .kind, .format: .kind
        case .minimumRating: .rating
        case .tag: .tags
        case .untagged, .favorite: .other
        }
    }
}

extension TestApp {
    /// Enters a text in the search field, in the place of the one there, and waits for the result.
    func search(_ text: String) async {
        model.search(text)
        await model.finishWork()
    }

    /// Opens a panel, waits for its numbers, and leaves it open.
    @discardableResult func open(
        _ facet: FilterFacet, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> FilterPanel {
        model.openPanel(facet)
        await model.finishWork()
        return try panel(facet, sourceLocation: sourceLocation)
    }

    /// The panel that is open.
    func panel(_ facet: FilterFacet, sourceLocation: SourceLocation = #_sourceLocation) throws -> FilterPanel {
        let panel = try #require(model.filterPanel, "no panel is open", sourceLocation: sourceLocation)
        try #require(panel.facet == facet, sourceLocation: sourceLocation)
        return panel
    }

    /// Opens the panel of each option, presses it, and closes the panel.
    func toggle(_ options: FilterOption...) async { await toggle(options) }

    func toggle(_ options: [FilterOption]) async {
        for option in options {
            model.openPanel(option.facet)
            model.toggle(option)
            model.closePanel()
        }
        await model.finishWork()
    }

    /// Presses the box of a tag that is not chosen, once to require it, or twice to exclude it.
    func choose(_ tag: TagPath, _ state: TagChoices.State = .required) async {
        model.openPanel(.tags)
        for _ in 0..<(state == .off ? 0 : state == .required ? 1 : 2) { model.pressBox(of: tag) }
        model.closePanel()
        await model.finishWork()
    }

    /// The tags with a condition as their panel shows them, such as `✓地點|京都`, in no order.
    func chosenTags(sourceLocation: SourceLocation = #_sourceLocation) async throws -> Set<String> {
        let lines = try await open(.tags, sourceLocation: sourceLocation).allLines
        model.closePanel()
        return Set(lines.filter { $0.state != .off }.map { ($0.state == .required ? "✓" : "✕") + $0.tag.text })
    }

    /// The texts of the four capsules, with `*` before a marked one. Empty where there is no row.
    var capsules: [String] { model.filterBar?.titles ?? [] }
}

/// The four capsules while nothing is set.
let unsetCapsules = ["種類", "星等", "標籤", "其他"]

// MARK: - Libraries

extension TestFolder {
    /// Makes the folder a library whose photos, which are there already, have these records.
    func makeLibrary(
        tags: [TagPath] = [], restricted: [TagPath] = [], records: [PhotoPath: RecordValues]
    ) throws {
        try makeLibrary(tags: tags, restricted: restricted, photos: records.mapValues(\.tags))
        let library = try library()
        for (photo, values) in records.sorted(by: { $0.key.path < $1.key.path }) {
            try library.set(photo, at: at("08:30")) { $0 = values }
        }
    }
}
