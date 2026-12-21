import Foundation

/// A folder opened as a photo library.
public struct Library: Sendable {
    /// The library's folder.
    public let folder: URL
    /// The organizing rules in the library's settings.
    public private(set) var rules: OrganizingRules
    /// The library's categories, tags, and pins.
    public private(set) var tagList: TagList

    /// Opens a folder as a library. Writes nothing.
    public static func open(_ folder: URL) throws -> Library {
        Library(folder: folder, rules: .unset, tagList: TagList())
    }

    /// Creates a library in a folder from a template.
    public static func create(in folder: URL, from template: Template) throws -> Library {
        Library(folder: folder, rules: .unset, tagList: TagList())
    }

    /// Changes the organizing rules and writes the settings.
    public mutating func save(_ rules: OrganizingRules) throws {
    }

    /// Changes the tag list and writes it. The restricted tags in the settings follow each category and tag that was
    /// renamed, moved, merged, or deleted in `tagList`, and the settings are written when one of them changed. A
    /// change follows once, at the first save after it, whichever `Library` value of the folder saves it: a later
    /// save does not apply it again, through this value or another, whether it saves the value saved before, changed
    /// further, or one read from `tagList` since.
    public mutating func save(_ tagList: TagList) throws {
    }

    /// The names of the templates saved in this library.
    public func templateNames() throws -> [String] {
        []
    }

    /// Reads one of the templates saved in this library.
    public func template(named name: String) throws -> Template {
        Template(name: name, tagList: TagList(), rules: .unset)
    }

    /// Saves this library's categories, tags, and organizing rules as a template of this library.
    public func saveAsTemplate(named name: String) throws {
    }

    /// Adds the template's categories and tags that this library lacks, and replaces the organizing rules only when
    /// `replacingRules` is true. Writes what it changed.
    public mutating func apply(_ template: Template, replacingRules: Bool) throws {
    }
}

/// Why the core could not read or write a library's own files.
public enum LibraryError: Error, Equatable, Sendable {
    /// A file is not valid JSON, holds a value of another kind than expected, or holds a tag list that breaks the
    /// rules for names. `file` is its path inside the library, such as `_photocase/settings.json`.
    case unreadable(file: String)
    /// The folder already has settings or a tag list, so no library is created there from a template.
    case alreadyALibrary
    /// A template's name cannot be empty, be only white space, start with `.`, or contain `/`.
    case invalidTemplateName(String)
    /// The library has no template with this name.
    case noTemplate(named: String)
}
