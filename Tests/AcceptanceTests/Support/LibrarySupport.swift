import Foundation
import PhotocaseCore
import Testing

// MARK: - Changing a library

extension Library {
    /// Sets the restricted tags and saves the rules.
    mutating func restrict(_ tags: [TagPath], at time: Date) throws {
        var rules = self.rules
        rules.restrictedTags = tags
        try save(rules, at: time)
    }

    /// Changes the library's tag list and saves it.
    @discardableResult
    mutating func editTagList(at time: Date, _ edit: (inout TagList) throws -> Void) throws -> TagListSaveReport {
        var tags = tagList
        try edit(&tags)
        return try save(tags, at: time)
    }
}

// MARK: - Files that cannot be read or written

extension TestFolder {
    /// Runs `body` while a file or a folder has other permissions, and then gives it the ones it had.
    func withPermissions(_ permissions: Int, on path: String, _ body: () throws -> Void) throws {
        let item = url.appendingPathComponent(path).path
        let before = try #require(try FileManager.default.attributesOfItem(atPath: item)[.posixPermissions])
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: item)
        defer { try? FileManager.default.setAttributes([.posixPermissions: before], ofItemAtPath: item) }
        try body()
    }

    /// Runs `body` while one file of the library cannot be replaced or changed. Every other one can be.
    func withAFileThatCannotBeReplaced(_ path: String, _ body: () throws -> Void) throws {
        let item = url.appendingPathComponent(path).path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: item)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: item) }
        try body()
    }

    /// Runs `body` while nothing can be written in `_photocase` but the logs of the devices that already have one.
    func withLibraryFilesThatCannotBeWritten(_ body: () throws -> Void) throws {
        try withPermissions(0o444, on: settingsFile) {
            try withPermissions(0o555, on: "_photocase", body)
        }
    }
}

// MARK: - Restricted tags

extension TestFolder {
    /// Expects these restricted tags, each once and in any order, in the library and in the folder opened again.
    func expectRestricted(
        _ expected: Set<TagPath>,
        in library: Library,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let written = try self.library(as: nil).rules.restrictedTags
        #expect(Set(library.rules.restrictedTags) == expected, "in the library", sourceLocation: sourceLocation)
        #expect(library.rules.restrictedTags.count == expected.count, sourceLocation: sourceLocation)
        #expect(Set(written) == expected, "in the folder", sourceLocation: sourceLocation)
        #expect(written.count == expected.count, sourceLocation: sourceLocation)
    }

    /// What a line of a log says about the restricted tags, or nil.
    func loggedRestrictedTags(_ line: [String: Any]?) -> (changed: String?, added: [String]?, removed: [String]?)? {
        guard let object = line?["restrictedTags"] as? [String: Any] else { return nil }
        return (object["changed"] as? String, object["added"] as? [String], object["removed"] as? [String])
    }
}
