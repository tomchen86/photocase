import Foundation
import PhotocaseCore

/// The templates that are saved in the libraries of the list, as far as they are read (TEMPLATES-1.1).
///
/// A library can be on a disk that sleeps, or a file in a cloud that does not answer. So each file is read by itself,
/// and nothing waits for it, not even the other templates of its library.
@MainActor final class SavedTemplates {
    /// Tells that others are known now.
    var tell: () -> Void = {}

    private enum Reading: Hashable {
        case names(KeptLibrary.ID)
        case template(String, in: KeptLibrary.ID)
    }

    private let surroundings: Surroundings
    private let work: Work
    /// What finds the folder of each library.
    private var access: [KeptLibrary.ID: Data] = [:]
    /// The names that each library has, also of those that cannot be read.
    private var names: [KeptLibrary.ID: [String]] = [:]
    private var templates: [KeptLibrary.ID: [String: OfferedTemplate]] = [:]
    /// What is being read, with whether it is to be read once more then.
    private var underWay: [Reading: Bool] = [:]

    init(_ surroundings: Surroundings, _ work: Work) {
        (self.surroundings, self.work) = (surroundings, work)
    }

    /// The names of all templates of a library, also of those that cannot be read.
    func names(in library: KeptLibrary.ID) -> [String] { names[library] ?? [] }

    /// Those of a library that are read, in the order of their names.
    func all(in library: KeptLibrary.ID) -> [OfferedTemplate] {
        names(in: library).compactMap { templates[library]?[$0] }
    }

    func template(_ name: String, in library: KeptLibrary.ID) -> OfferedTemplate? { templates[library]?[name] }

    /// Reads what a library has by now. What is known of it stays until then.
    func read(_ library: KeptLibrary) {
        let id = library.id
        access[id] = library.access
        read(.names(id)) { [weak self, surroundings] access in
            let found = try? await Self.inAThreadOfItsOwn {
                try surroundings.folderAccess.lookingInto(access) { try SavedTemplate.names(in: $0) }
            }
            guard let self else { return }
            names[id] = found ?? []
            tell()
            for name in names(in: id) { readTemplate(name, in: id) }
        }
    }

    private func readTemplate(_ name: String, in library: KeptLibrary.ID) {
        read(.template(name, in: library)) { [weak self, surroundings] access in
            let found = try? await Self.inAThreadOfItsOwn {
                try surroundings.folderAccess.lookingInto(access) { folder in
                    let saved = try SavedTemplate(name, in: folder, surroundings.cloudDrive, readsLogs: false)
                    return OfferedTemplate(saved.template, restrictedTags: saved.restrictedTags)
                }
            }
            guard let self else { return }
            templates[library, default: [:]][name] = found
            tell()
        }
    }

    /// Never the same twice at a time: one that does not answer would keep one more thread at each refresh.
    private func read(_ what: Reading, _ body: @escaping @MainActor (Data) async -> Void) {
        guard underWay.updateValue(true, forKey: what) == nil else { return }
        work.begin()
        Task {
            while underWay[what] == true {
                underWay[what] = false
                let library =
                    switch what {
                    case .names(let library), .template(_, let library): library
                    }
                if let access = access[library] { await body(access) }
            }
            underWay[what] = nil
            work.end()
        }
    }

    private nonisolated static let threads = DispatchQueue(
        label: "photocase.templates", qos: .userInitiated, attributes: .concurrent)

    /// Runs what can wait for a drive or for another program. Swift has only a few threads, which the open library needs.
    nonisolated static func inAThreadOfItsOwn<Value: Sendable>(
        _ body: @escaping @Sendable () throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            threads.async { continuation.resume(with: Result(catching: body)) }
        }
    }
}

/// A template that a person can choose, with what is told of it.
struct OfferedTemplate: Sendable {
    let template: Template
    /// As many of its top-level categories as there is room for.
    private let categories: [TagPath]
    /// Those of them that neither its own rules nor its library restrict.
    private let notRestricted: [TagPath]

    /// - Parameter restrictedTags: What the library that it is saved in restricts. Nil where nobody knows.
    init(_ template: Template, restrictedTags: [TagPath]? = []) {
        let categories = Array(template.tagList.categories.lazy.filter { $0.above == nil }.prefix(100))
        (self.template, self.categories) = (template, categories)
        // Here and not for each look at it: a file can restrict tens of thousands of tags.
        let restricted = restrictedTags.map { TagSet(template.rules.restrictedTags + $0) }
        notRestricted = restricted.map { restricted in categories.filter { !restricted.covers($0) } } ?? []
    }

    /// The names of its top-level categories.
    /// - Parameter hidden: What the open library restricts while such photos are hidden, or nil where all is shown.
    func text(hiding hidden: TagSet?) -> String {
        Self.text(hidden.map { hidden in notRestricted.filter { !hidden.covers($0) } } ?? categories)
    }

    private static func text(_ categories: [TagPath]) -> String {
        categories.map(\.name).joined(separator: PhotocaseAppModel.text("、")).short
    }
}

extension FolderAccess {
    /// Runs `body` in a folder, and gives back the right to it.
    func lookingInto<Value>(_ saved: Data, _ body: (URL) throws -> Value) throws -> Value {
        let folder = try open(saved)
        defer { close(folder) }
        return try body(folder)
    }

    /// Reads a file that a person chose in the system's picker.
    func readTemplate(_ file: URL) throws -> Template {
        let isIn = file.startAccessingSecurityScopedResource()
        defer { if isIn { file.stopAccessingSecurityScopedResource() } }
        return try Template.read(file)
    }
}

extension String {
    /// Whether two templates of these names would be one, as most disks have it (LIBRARY-41.1).
    func isTemplateName(_ other: String) -> Bool {
        compare(other, options: .caseInsensitive) == .orderedSame
    }
}
