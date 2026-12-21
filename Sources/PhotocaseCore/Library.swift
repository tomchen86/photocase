import Foundation

/// A folder opened as a photo library.
public struct Library: Sendable {
    /// The library's folder.
    public let folder: URL
    /// The organizing rules in the library's settings.
    public private(set) var rules: OrganizingRules
    /// The library's categories, tags, and pins.
    public private(set) var tagList: TagList
    /// The device this library was opened on, whose log takes its changes to records, or nil.
    public internal(set) var device: Device? = nil
    /// What the core asks about the cloud drive the library is in.
    var cloudDrive: any CloudDrive = SystemCloudDrive()

    static let settingsFile = "_photocase/settings.json"
    static let tagListFile = "_photocase/tag-list.json"
    static let templatesFolder = "_photocase/templates"

    /// Opens a folder as a library. Writes nothing.
    public static func open(_ folder: URL) throws -> Library {
        try open(folder, as: nil)
    }

    /// Without a device, records can be read and the library brought up to date, but not edited.
    public static func open(_ folder: URL, as device: Device?, cloudDrive: any CloudDrive = SystemCloudDrive()) throws
        -> Library
    {
        var library = Library(
            folder: folder, rules: .defaults, tagList: TagList(), device: device, cloudDrive: cloudDrive)
        library.rules = try Settings(in: library).rules
        if let object = try library.readObject(tagListFile) {
            library.tagList = try parse(tagListFile) { try TagList(json: object) }
        }
        return library
    }

    /// Creates a library in a folder from a template.
    public static func create(in folder: URL, from template: Template) throws -> Library {
        guard !exists(settingsFile, in: folder), !exists(tagListFile, in: folder) else {
            throw LibraryError.alreadyALibrary
        }
        let library = Library(folder: folder, rules: template.rules, tagList: template.tagList.forTemplate)
        var settings = JSONObject()
        template.rules.write(into: &settings)
        try library.write(.object(settings), to: settingsFile)
        try library.write(.object(library.tagList.json(forTemplate: false)), to: tagListFile)
        return library
    }

    /// A device logs changes to the restricted tags before writing the settings.
    public mutating func save(_ rules: OrganizingRules, at time: Date = Date()) throws {
        guard rules != self.rules else { return }
        var settings = try Settings(in: self)
        if device != nil, rules.restrictedTags != self.rules.restrictedTags {
            let logs = try DeviceLogs(in: self)
            let delta = settings.change(from: self.rules.restrictedTags, to: rules.restrictedTags, logs: logs, at: time)
            try log([], restrictions: delta, at: time)
        }
        rules.write(into: &settings.object)
        try write(.object(settings.object), to: Self.settingsFile)
        self.rules = rules
    }

    /// The same pending changes follow through to records and restrictions once, even when several copies
    /// of a tag list are saved. Both parts of the save share a single log line.
    @discardableResult
    public mutating func save(_ tagList: TagList, at time: Date = Date()) throws -> TagListSaveReport {
        let pending = tagList.pendingChanges
        let restricted = pending.reduce(rules.restrictedTags) { TagList.follow($0, $1.moves).paths }
        let tagMoves = pending.map { $0.moves.filter { !$0.isCategory } }.filter { !$0.isEmpty }
        let needsSettings = restricted != rules.restrictedTags
        let snapshot = tagMoves.isEmpty ? nil : try PhotoFolders(in: self)
        var settings = needsSettings ? try Settings(in: self) : nil
        var entries: [LoggedRecord] = []
        var delta: LoggedRestrictedTags?
        if snapshot != nil || (needsSettings && device != nil) {
            let logs = try DeviceLogs(in: self)
            if let snapshot {
                snapshot.replay(logs)
                entries = try snapshot.followTags(tagMoves, at: time)
            }
            if device != nil {
                delta = settings?.change(from: rules.restrictedTags, to: restricted, logs: logs, at: time)
            }
        }

        var saved = tagList
        saved.changes = []
        let change = try log(entries, restrictions: delta, at: time)
        try writeTagListIfChanged(saved)
        if var settings {
            OrganizingRules.writeRestrictedTags(restricted, into: &settings.object)
            try write(.object(settings.object), to: Self.settingsFile)
            rules.restrictedTags = restricted
        }
        try snapshot?.writeChanges(in: self)
        for change in pending { change.markApplied() }
        self.tagList = saved
        return TagListSaveReport(change: entries.isEmpty ? nil : change, unreadable: snapshot?.unreadable ?? [])
    }

    /// The names of the templates saved in this library.
    public func templateNames() throws -> [String] {
        let templates = try metadataURL(Self.templatesFolder)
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
        guard Self.isTemplateName(name), let object = try readObject(Self.templateFile(name)) else {
            throw LibraryError.noTemplate(named: name)
        }
        return try Self.parse(Self.templateFile(name)) { try Template(name: name, json: object) }
    }

    /// Saves this library's categories, tags, and organizing rules as a template of this library.
    public func saveAsTemplate(named name: String) throws {
        guard Self.isTemplateName(name) else { throw LibraryError.invalidTemplateName(name) }
        let file = Self.templateFile(name)
        var object = JSONObject()
        if let existing = try readObject(file) {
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

    static func templateFile(_ name: String) -> String {
        "\(templatesFolder)/\(name).json"
    }

    /// Whether a name can be a template's file name.
    private static func isTemplateName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !name.hasPrefix(".") && !name.contains("/")
    }

    private static func exists(_ file: String, in folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
    }

    /// Reports `file` as unreadable when its content is not what the core expects.
    static func parse<Value>(_ file: String, _ body: () throws -> Value) throws -> Value {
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
