import Foundation
import PhotocaseCore
import Testing

// MARK: - What an open library is asked for

/// Everything that the core does for an open library and that can write in it (LIBRARY-35.1).
enum LibraryRequest: String, CaseIterable, CustomTestStringConvertible, Sendable {
    case bringUpToDate, refresh, saveRules, saveTagList, saveTemplate, applyTemplate, changeRecord, undo

    var testDescription: String { rawValue }
}

/// A library that a test has open, with one change in its log. `make` says what it holds.
struct HeldLibrary {
    var library: Library
    /// The change that gave `a.png` the tag `地點|京都`.
    let change: LoggedChange

    static let restricted: [TagPath] = ["分級|限制級"]
    static let tags: [TagPath] = ["分級|限制級", "地點|京都"]

    /// Makes a library of `a.png` and `旅行/b.png` with settings, a tag list, a template, a log, and a photo list.
    static func make(in folder: TestFolder) async throws -> HeldLibrary {
        try folder.image("a.png", .red)
        try folder.image("旅行/b.png", .blue)
        var library = try folder.library()
        try library.save(makeTagList(tags: tags), at: at("08:00"))
        try library.restrict(restricted, at: at("08:10"))
        try library.saveAsTemplate(named: "我的")
        let change = try #require(try library.set("a.png", at: at("09:00")) { $0.tags = ["地點|京都"] })
        try await library.refresh()
        return HeldLibrary(library: library, change: change)
    }

    /// Asks for something that changes a file of the library.
    mutating func ask(for request: LibraryRequest) async throws {
        switch request {
        case .bringUpToDate: try library.bringUpToDate()
        case .refresh: try await library.refresh()
        case .saveRules:
            var rules = library.rules
            rules.folderRule = "{yyyy}"
            try library.save(rules, at: at("10:00"))
        case .saveTagList: try library.editTagList(at: at("10:00")) { try $0.addTag("大阪", in: "地點") }
        case .saveTemplate: try library.saveAsTemplate(named: "另一個")
        case .applyTemplate:
            let template = Template(name: "旅行", tagList: try makeTagList(tags: ["活動|旅行"]), rules: library.rules)
            try library.apply(template, replacingRules: true)
        case .changeRecord: try library.set("a.png", at: at("10:00")) { $0.rating = 5 }
        case .undo: try library.undo(change.id, at: at("10:00"))
        }
    }

    /// Whether the folder has what `ask` was to change. An update and a refresh have a log to apply, `iPhoneLog`.
    static func isDone(_ request: LibraryRequest, in folder: TestFolder) throws -> Bool {
        let library = try folder.library()
        return switch request {
        case .bringUpToDate, .refresh: library.rules.restrictedTags == restricted + ["私人"]
        case .saveRules: library.rules.folderRule == "{yyyy}"
        case .saveTagList: library.tagList.tags.contains("地點|大阪")
        case .saveTemplate: try library.templateNames().contains("另一個")
        case .applyTemplate: library.tagList.tags.contains("活動|旅行")
        case .changeRecord: try library.values(of: "a.png")?.rating == 5
        case .undo: try library.values(of: "a.png")?.tags == []
        }
    }

    /// A line for the `iPhone`'s log, which restricts `私人`.
    static let iPhoneLog = logLine(
        id: "p1", time: at("08:30"), [], restrictedTags: loggedRestricted(changed: at("08:30"), added: ["私人"]))

    /// Expects the rules and the tag list that `make` gave the library.
    func expectWhatItHad(sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(library.rules.restrictedTags == Self.restricted, sourceLocation: sourceLocation)
        #expect(library.rules.folderRule == defaultRules.folderRule, sourceLocation: sourceLocation)
        #expect(Set(library.tagList.tags) == Set(Self.tags), sourceLocation: sourceLocation)
    }
}

// MARK: - What the core says is missing

/// Expects an error that names one of these files of the library as missing.
func expectMissing(_ error: (any Error)?, _ files: String..., sourceLocation: SourceLocation = #_sourceLocation) {
    guard case .missing(let file)? = error as? LibraryError else {
        Issue.record("not reported as missing: \(String(describing: error))", sourceLocation: sourceLocation)
        return
    }
    #expect(files.contains(file), sourceLocation: sourceLocation)
}

/// Expects an error that names the library's folder as missing.
func expectMissing(_ error: (any Error)?, folder: URL, sourceLocation: SourceLocation = #_sourceLocation) {
    guard let error = error as? CocoaError, error.code == .fileReadNoSuchFile, let path = error.filePath else {
        Issue.record("not reported as missing: \(String(describing: error))", sourceLocation: sourceLocation)
        return
    }
    // The system can write `/private` before the path. The name of a test's folder is its own.
    #expect(
        URL(fileURLWithPath: path).lastPathComponent == folder.lastPathComponent, sourceLocation: sourceLocation)
}

// MARK: - Files that are not listed

extension TestFolder {
    /// Moves a file or a folder to the same path in another folder, as when a drive does not list it any more.
    func move(_ path: String, away other: TestFolder) throws {
        let target = other.url.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url.appendingPathComponent(path), to: target)
    }

    /// Whether there is a file or a folder at a path. The folder itself has an empty one.
    func has(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path.isEmpty ? url.path : url.appendingPathComponent(path).path)
    }

    /// Lets nobody write in the folder and in each folder inside it, or lets its owner write there again.
    func setWritable(_ isWritable: Bool) throws {
        for path in [url.path] + contents.filter({ $0.hasSuffix("/") }).map({ url.appendingPathComponent($0).path }) {
            try FileManager.default.setAttributes(
                [.posixPermissions: isWritable ? 0o755 : 0o555], ofItemAtPath: path)
        }
    }
}
