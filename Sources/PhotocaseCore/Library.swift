import Foundation

/// A folder opened as a photo library.
public struct Library: Sendable {
    /// The library's folder.
    public let folder: URL
    /// The organizing rules in the library's settings.
    public private(set) var rules: OrganizingRules
    /// The library's categories, tags, and pins.
    public private(set) var tagList: TagList
    /// The settings file's object as it was read or last written, or nil when the library has no settings file.
    private var settings: JSONObject?
    /// The device this library was opened on, whose log takes its changes to records, or nil.
    public internal(set) var device: Device? = nil
    /// What the core asks about the cloud drive the library is in.
    var cloudDrive: any CloudDrive = SystemCloudDrive()

    static let settingsFile = "_photocase/settings.json"
    static let tagListFile = "_photocase/tag-list.json"
    static let templatesFolder = "_photocase/templates"

    /// Opens a folder as a library. Writes nothing.
    public static func open(_ folder: URL) throws -> Library {
        let settings = try readObject(settingsFile, in: folder)
        let rules = try settings.map { object in
            try parse(settingsFile) { try OrganizingRules(json: object) }
        }
        let tagList = try readObject(tagListFile, in: folder).map { object in
            try parse(tagListFile) { try TagList(json: object) }
        }
        return Library(folder: folder, rules: rules ?? .defaults, tagList: tagList ?? TagList(), settings: settings)
    }

    /// Creates a library in a folder from a template.
    public static func create(in folder: URL, from template: Template) throws -> Library {
        guard !exists(settingsFile, in: folder), !exists(tagListFile, in: folder) else {
            throw LibraryError.alreadyALibrary
        }
        var library = Library(
            folder: folder, rules: template.rules, tagList: template.tagList.forTemplate, settings: nil)
        var settings = JSONObject()
        template.rules.write(into: &settings)
        try library.write(.object(settings), to: settingsFile)
        library.settings = settings
        try library.write(.object(library.tagList.json(forTemplate: false)), to: tagListFile)
        return library
    }

    /// Changes the organizing rules and writes the settings. Where a device changes the restricted tags, the change
    /// goes to its log first, with `time` as the time of the change (LIBRARY-22.1); that part is not implemented yet.
    public mutating func save(_ rules: OrganizingRules, at time: Date = Date()) throws {
        guard rules != self.rules else { return }
        var settings = self.settings ?? JSONObject()
        rules.write(into: &settings)
        try write(.object(settings), to: Self.settingsFile)
        self.settings = settings
        self.rules = rules
    }

    /// Changes the tag list and writes it. The restricted tags in the settings follow each category and tag that was
    /// renamed, moved, merged, or deleted in `tagList`, and the settings are written when one of them changed. A
    /// change follows once, at the first save after it, whichever `Library` value of the folder saves it: a later
    /// save does not apply it again, through this value or another, whether it saves the value saved before, changed
    /// further, or one read from `tagList` since. The records follow the same changes (RECORDS-26.1, RECORDS-27.1),
    /// with `time` as the time of the change; that part is not implemented yet.
    @discardableResult
    public mutating func save(_ tagList: TagList, at time: Date = Date()) throws -> TagListSaveReport {
        let pending = tagList.pendingChanges
        var restricted = rules.restrictedTags
        for change in pending {
            restricted = TagList.follow(restricted, change.moves).paths
        }
        var saved = tagList
        saved.changes = []
        try writeTagListIfChanged(saved)
        if restricted != rules.restrictedTags {
            var settings = self.settings ?? JSONObject()
            OrganizingRules.writeRestrictedTags(restricted, into: &settings)
            try write(.object(settings), to: Self.settingsFile)
            self.settings = settings
            rules.restrictedTags = restricted
        }
        for change in pending {
            change.markApplied()
        }
        self.tagList = saved
        return TagListSaveReport()
    }

    /// The names of the templates saved in this library.
    public func templateNames() throws -> [String] {
        let templates = folder.appendingPathComponent(Self.templatesFolder, isDirectory: true)
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: templates,
                includingPropertiesForKeys: [.isRegularFileKey]
            )
        else { return [] }
        return
            files
            .filter { file in
                let name = file.lastPathComponent
                let isFile = (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                return isFile && name.hasSuffix(".json") && !name.hasPrefix(".")
            }
            .map { String($0.lastPathComponent.dropLast(".json".count)) }
            .sorted()
    }

    /// Reads one of the templates saved in this library.
    public func template(named name: String) throws -> Template {
        guard Self.isTemplateName(name), let object = try Self.readObject(Self.templateFile(name), in: folder) else {
            throw LibraryError.noTemplate(named: name)
        }
        return try Self.parse(Self.templateFile(name)) { try Template(name: name, json: object) }
    }

    /// Saves this library's categories, tags, and organizing rules as a template of this library.
    public func saveAsTemplate(named name: String) throws {
        guard Self.isTemplateName(name) else { throw LibraryError.invalidTemplateName(name) }
        let file = Self.templateFile(name)
        var object = JSONObject()
        if let existing = try Self.readObject(file, in: folder) {
            _ = try Self.parse(file) { try Template(name: name, json: existing) }
            object = existing
        }
        Template(name: name, tagList: tagList.forTemplate, rules: rules).write(into: &object)
        try write(.object(object), to: file)
    }

    /// Adds the template's categories and tags that this library lacks, and replaces the organizing rules only when
    /// `replacingRules` is true. Writes what it changed.
    public mutating func apply(_ template: Template, replacingRules: Bool) throws {
        var applied = tagList
        try applied.addMissing(from: template.tagList)
        try writeTagListIfChanged(applied)
        tagList = applied
        if replacingRules {
            try save(template.rules)
        }
    }

    // MARK: - Files

    private static func templateFile(_ name: String) -> String {
        "\(templatesFolder)/\(name).json"
    }

    /// Whether a name can be a template's file name.
    private static func isTemplateName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !name.hasPrefix(".") && !name.contains("/")
    }

    private static func exists(_ file: String, in folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
    }

    /// The JSON object in one of the library's files, or nil when there is no such file.
    private static func readObject(_ file: String, in folder: URL) throws -> JSONObject? {
        let url = folder.appendingPathComponent(file)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), !isFolder.boolValue else {
            return nil
        }
        guard
            let data = try? Data(contentsOf: url),
            let text = String(data: data, encoding: .utf8),
            case .object(let object) = try? JSONValue.parse(text)
        else { throw LibraryError.unreadable(file: file) }
        return object
    }

    /// Reports `file` as unreadable when its content is not what the core expects.
    private static func parse<Value>(_ file: String, _ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch {
            throw LibraryError.unreadable(file: file)
        }
    }

    /// Writes the tag list, unless it holds what the library's tag list file already holds, or there is no such
    /// file and the tag list is empty.
    private func writeTagListIfChanged(_ newTagList: TagList) throws {
        let text = JSONValue.object(newTagList.json(forTemplate: false)).text
        let unchanged =
            Self.exists(Self.tagListFile, in: folder)
            ? text == JSONValue.object(tagList.json(forTemplate: false)).text
            : text == JSONValue.object(TagList().json(forTemplate: false)).text
        guard !unchanged else { return }
        try write(.object(newTagList.json(forTemplate: false)), to: Self.tagListFile)
    }

    private func write(_ value: JSONValue, to file: String) throws {
        let url = folder.appendingPathComponent(file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(value.text.utf8).write(to: url, options: .atomic)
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
