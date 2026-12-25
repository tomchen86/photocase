import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// How a person arranges tags in the app, for the tests of `docs/specs/tag-manager/spec.md`.

extension TestApp {
    // MARK: What a person does

    /// Opens All Tags, and one category after another there.
    func openAllTags(_ categories: TagPath...) {
        model.show(.allTags)
        for category in categories { model.enter(.category(category)) }
    }

    /// Chooses a line in the menu on an item, and waits for what comes of it.
    func choose(_ line: String, on item: TagPath, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let found = model.tagMenu(on: .tag(item)).first { $0.title == line }
        let action = try #require(
            found?.action, "no line \(line) on \(item.text)", sourceLocation: sourceLocation)
        model.perform(action, on: item)
        await model.finishWork()
    }

    /// Fills in what the app asks for, and saves it.
    func save(
        _ name: String? = nil, in category: TagPath?? = nil, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        try #require(model.tagForm != nil, "the app asks for nothing", sourceLocation: sourceLocation)
        if let name { model.enterTag(name: name) }
        if let category { model.enterTag(category: category) }
        model.saveTagForm()
        await model.finishWork()
    }

    /// Asks for a new tag or category, fills in its name and, where it is given, its category, and saves it.
    func add(
        _ command: Command = .addTag, _ name: String, in category: TagPath?? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        model.perform(command)
        try await save(name, in: category, sourceLocation: sourceLocation)
    }

    func rename(_ item: TagPath, to name: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await choose("重新命名", on: item, sourceLocation: sourceLocation)
        try await save(name, sourceLocation: sourceLocation)
    }

    func move(_ item: TagPath, to category: TagPath?, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await choose("移到…", on: item, sourceLocation: sourceLocation)
        try await save(in: category, sourceLocation: sourceLocation)
    }

    /// Answers the question that the app has asked, and waits for what comes of it.
    func answer(agree: Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try #require(model.question != nil, "the app asks nothing", sourceLocation: sourceLocation)
        model.answer(agree: agree)
        await model.finishWork()
    }

    // MARK: What is on the screen

    /// All that the app asks before a change, title and text.
    func asked(sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let question = try #require(model.question, "the app asks nothing", sourceLocation: sourceLocation)
        return question.title + question.text
    }

    /// The page of All Tags on the screen.
    func page(sourceLocation: SourceLocation = #_sourceLocation) throws -> TagPage {
        let page = model.places.last.flatMap(model.tagPage)
        return try #require(page, "no page of All Tags is shown", sourceLocation: sourceLocation)
    }

    func menu(on item: TagPath) -> [String] { model.tagMenu(on: .tag(item)).map(\.title) }

    var allTags: [String] { outline(model.allTags) }

    /// Each group of names that are used more than once, with path, kind, and number.
    var sameNames: [[String]] {
        (model.sameNames?.groups ?? []).map { group in
            group.rows.map { "\($0.title) \($0.detail ?? "") \($0.count ?? 0)" }
        }
    }
}

extension [PlaceRow] {
    /// The lines with their numbers, without what is in them.
    var lines: [String] { map { "\($0.title) \($0.count ?? -1)" } }
}

extension TestFolder {
    /// Makes photos that no program takes for the same one.
    func images(_ paths: String...) throws {
        for (number, path) in paths.enumerated() { try image(path, bytes: 3000 + 100 * number) }
    }

    /// The tag list as its file holds it now.
    func tagList() throws -> TagList { try library().tagList }

    func tags(of photo: PhotoPath) throws -> [TagPath] { try library().values(of: photo)?.tags ?? [] }

    /// Lets nothing replace a file, or lets everything do so again.
    func setReplaceable(_ path: String, _ isReplaceable: Bool) throws {
        try FileManager.default.setAttributes(
            [.immutable: !isReplaceable], ofItemAtPath: url.appendingPathComponent(path).path)
    }
}
