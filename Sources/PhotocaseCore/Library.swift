import Foundation

/// A folder opened as a photo library.
public struct Library: Sendable {
    /// The library's folder.
    public let folder: URL
    /// The organizing rules in the library's settings.
    public internal(set) var rules: OrganizingRules
    /// The library's categories, tags, and pins.
    public internal(set) var tagList: TagList
    /// The device this library was opened on, whose log takes its changes to records, or nil.
    public internal(set) var device: Device? = nil
    /// What the core asks about the cloud drive the library is in.
    var cloudDrive: any CloudDrive = SystemCloudDrive()
    /// What this device remembers of the library's own files, or nil where nobody said where to keep that.
    private(set) var remembered: RememberedFiles?
    var changesMade = ChangesMade()
    let filesHad = FilesHad()
    let carryingNothing = CarryingNothing()
    /// Has what this library value would write, where it writes nothing.
    var draft: Draft?
    /// Whether settings that this library was opened without are made only where a person saves them, and not from the
    /// logs, as LIBRARY-23.3 has it: made from these alone, they would look like the library's own on every device. Until
    /// then, `rules` alone has what the logs restrict.
    package var makesNoSettings = false

    /// The name of the folder with a library's own files.
    static let ownFolder = "_photocase"

    /// Whether a folder of this name is a library's own, in this library or in one inside it. In capitals or not: on
    /// most Macs `_PHOTOCASE` is the same folder.
    static func isOwnFolder(_ name: some StringProtocol) -> Bool {
        name.compare(ownFolder, options: .caseInsensitive) == .orderedSame
    }

    /// Whether a path in a library is the folder in which the prototype of the app kept its lists and small copies of the
    /// photos, or in there (ADR-0027). Only the one at the top is the prototype's.
    static func isOfPrototype(_ path: String) -> Bool {
        path.split(separator: "/").first?.compare("_photo-agent", options: .caseInsensitive) == .orderedSame
    }

    static let settingsFile = "_photocase/settings.json"
    static let tagListFile = "_photocase/tag-list.json"
    static let templatesFolder = "_photocase/templates"

    /// Opens a folder as a library. Writes nothing. Refuses a folder that is not there.
    public static func open(_ folder: URL) throws -> Library {
        try open(folder, as: nil)
    }

    /// Deletes what the core keeps in an install's folder of the library in `folder`, as when a person removes it from the
    /// app (LIBRARY-37.1). The library itself stays as it is, and its folder can be gone.
    public static func forget(_ folder: URL, keptIn install: URL) throws {
        try RememberedFiles.forget(folder, keptIn: install)
    }

    /// Opens a folder as a library on a device. Without a device, records can be read and the library brought up
    /// to date, and a change to records is refused with `RecordsError.noDevice`. `install` is the folder in which the app
    /// or the tool keeps its own data on this device (`Device.ofInstall`): there the core keeps what the library's own
    /// files held, for when the drive cannot fetch one of them (LIBRARY-36.1), until it is to `forget` the library.
    public static func open(
        _ folder: URL, as device: Device?, cloudDrive: any CloudDrive = SystemCloudDrive(), keptIn install: URL? = nil
    ) throws -> Library {
        // Without a device, records can be read and the library brought up to date, but not edited.
        var library = Library(
            folder: folder, rules: .defaults, tagList: TagList(), device: device, cloudDrive: cloudDrive)
        if let install {
            try library.checkIsThere()
            library.remembered = RememberedFiles(of: folder, keptIn: install)
        }
        try library.readAgain()
        return library
    }

    /// Takes the tag list and the rules as the files hold them now: where the library has no settings and makes none, with
    /// what the logs restrict.
    package mutating func readAgain() throws {
        // In this order, what is restricted is never older than the names, also while somebody renames a tag.
        tagList = try readTagList()
        var settings = try Settings(in: self)
        if settings.areInMemoryOnly { settings.apply(try DeviceLogs(in: self)) }
        rules = settings.rules
    }

    /// Which of the settings and the tag list this library has not had, when it was opened or since, by their paths. All
    /// copies of this value have the same answer.
    package var filesNotHad: [String] { FilesHad.all.filter { !filesHad.has($0) } }

    /// Creates a library in a folder from a template.
    public static func create(in folder: URL, from template: Template) throws -> Library {
        guard !isLibrary(folder) else { throw LibraryError.alreadyALibrary }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let library = Library(folder: folder, rules: template.rules, tagList: template.tagList.forTemplate)
        var settings = JSONObject()
        template.rules.write(into: &settings)
        try library.write(.object(settings), to: settingsFile)
        try library.write(.object(library.tagList.json), to: tagListFile)
        return library
    }

    /// Changes, in the settings as they are now, the organizing rules in which `rules` differ from those that this
    /// library has, and writes nothing where they do not differ. Of the restricted tags it adds and takes off those in
    /// which the two differ. This library then has the rules that the settings hold. Where a device changes the
    /// restricted tags, the change goes to its log first, with `time` as the time of the change (LIBRARY-22.3).
    public mutating func save(_ rules: OrganizingRules, at time: Date = Date()) throws {
        try save(rules, changedFrom: self.rules, at: time)
    }

    /// Does the same with the rules in which `rules` differ from `old`, whatever this library has. Settings that the library
    /// was opened without (`makesNoSettings`) are made also where nothing differs, with the restricted tags of `old`, those
    /// that this library knows by now, and the times that the logs have of them (LIBRARY-38.1).
    package mutating func save(_ rules: OrganizingRules, changedFrom old: OrganizingRules, at time: Date = Date())
        throws
    {
        try save(rules, at: time) { _ in old }
    }

    /// `old` tells from the settings as they are now which rules `rules` are a change of. A change to the restricted tags
    /// restricts at once what an update would, right before it and right after (LIBRARY-39.1).
    private mutating func save(
        _ rules: OrganizingRules, at time: Date, changedFrom old: (Settings) throws -> OrganizingRules
    ) throws {
        try changing(Self.settingsFile) {
            var settings = try Settings(in: self)
            let old = try old(settings)
            var added = rules.restrictedTags.distinct.without(old.restrictedTags)
            let removed = old.restrictedTags.distinct.without(rules.restrictedTags)
            let isRestricting = !added.isEmpty || !removed.isEmpty
            var logs = isRestricting ? try device.map { _ in try DeviceLogs(in: self) } : nil
            if let logs {
                // The next update reports what it cannot read, and removes the versions that it takes in.
                var report = UpToDateReport()
                let own = settings.restrictedTags
                settings = try mergeSettings(logs, report: &report).merged
                // An update would take off again what only another version has and the logs ended.
                let ended = settings.ended(by: logs).without(own)
                settings.restrict(settings.restrictedTags.without(ended), after: logs)
            }
            if settings.areInMemoryOnly {
                let restricted = (settings.restrictedTags + old.restrictedTags).distinct
                settings.restrict(restricted, after: try logs ?? DeviceLogs(in: self))
            }
            try settings.change(from: old, to: rules)
            var line: LoggedChange?
            if isRestricting {
                if let known = logs {
                    let change = settings.change(adding: added, takingOff: removed, in: rules, known, at: time)
                    line = try self.line([], restrictions: change, at: time)
                    if let line { logs?.append(line) }
                    // A tag that goes only with its category stays until an update has changed the records.
                    added = change.added + change.removed.without(removed)
                }
                let kept = settings.restrictedTags.without(removed)
                settings.restrict(kept + added.without(kept), after: logs)
                if let logs { settings.apply(logs) }
            }
            return ((line, settings), settings.isChanged)
        } write: { line, settings in
            try log(line)
            try write(settings, isAsked: true)
        }
    }

    /// Does what was done to `tagList` in the tag list as its file holds it now, and writes that. Each change is saved
    /// once, at the first save after it, through any library value: a later save does not make it again, whether it
    /// saves the value saved before, changed further, or one read from `tagList` since. Refuses all of them, with a
    /// `TagListError`, where one does not fit the file any more (LIBRARY-28.1).
    ///
    /// The new path of a restricted category or tag is restricted beside the old one (LIBRARY-17.3, LIBRARY-24.1), and
    /// the records follow the tags (RECORDS-26.1, RECORDS-27.1), with `time` as the time of the change. `progress` is told
    /// how many of the records are written, while the files are held: it hands that on and returns at once.
    @discardableResult
    public mutating func save(
        _ tagList: TagList, at time: Date = Date(), progress: (@Sendable (RefreshProgress) -> Void)? = nil
    ) throws -> TagListSaveReport {
        try changing(Self.tagListFile) {
            let changes = tagList.changes.filter { !$0.isApplied }
            let file = try readTagList()
            var saved = file
            var made: [(change: TagListChange, moves: [PathMove])] = []
            do {
                for change in changes where !change.isInTagList {
                    made.append((change, try saved.redo(change.edit)))
                }
            } catch let refusal as TagListError {
                do { rules = try Settings(in: self).rules } catch LibraryError.unreadable {}
                self.tagList = file
                throw refusal
            }
            saved.changes = []
            return ((changes, file, saved, made), !saved.isWritten(as: file))
        } write: { changes, file, saved, made in
            // An earlier save that was cut off after it wrote its line in the log is finished from that line.
            let unfinished = changes.flatMap(\.logged)
            var line: LoggedChange?
            var records: UpToDateRecords?
            var recordChanges = RecordChanges()
            var followed: [FollowedRecord] = []
            if made.contains(where: { !$0.moves.isEmpty }) || !unfinished.isEmpty {
                let logs: DeviceLogs
                (logs, records, recordChanges, followed) = try workingOut {
                    let logs = try DeviceLogs(in: self)
                    guard
                        unfinished.contains(where: { !$0.records.isEmpty })
                            || made.contains(where: { $0.moves.contains { !$0.isCategory } })
                    else { return ((logs, nil, RecordChanges(), []), []) }
                    let restricted = restrictedTags(after: logs)
                    var records = UpToDateRecords(try PhotoFolders(in: self), logs.lines, restricted: restricted)
                    var changes = RecordChanges()
                    for (_, photo) in unfinished.flatMap(records.entries) { changes.add(records.changes(of: photo)) }
                    records.followPhotos(restricted, changedBy: unfinished.flatMap(\.records), in: &changes)
                    let followed = try records.followTags(made, restricted, at: time, into: &changes)
                    records.complete(&changes)
                    return ((logs, records, changes, followed), changes.files)
                }
                // What a save that was cut off logged is restricted too, unless a later change took it off, and is not
                // logged again.
                let logged = unfinished.compactMap(\.restrictedTags).flatMap(\.added)
                let paths = made.flatMap(\.moves).compactMap(\.to).map(TagPath.init(names:))
                line = try logAndRestrict(
                    followed.map(\.entry), tagChanges: followed.flatMap(\.tagChanges).distinct, at: time,
                    before: recordChanges.tags + paths + logged, after: logs
                ) { settings, logs, restricted in
                    let logged = logged.filter(TagSet(logs.restrictedTags.restricted).contains)
                    let paths = saved.following(made, restricted: restricted)
                    return (paths.old.without(settings.restrictedTags + logged) + paths.new.without(logged)).distinct
                } didLog: { line in
                    for (change, moves) in made { change.didLog(line, moves: moves) }
                }
            } else {
                try addRestrictedTagsOfSettings()
            }
            try write(saved, over: file)
            for change in changes { change.didWriteTagList() }
            try records?.write(recordChanges, in: self, progress: progress)
            for change in changes { change.didWriteRecords() }
            return TagListSaveReport(
                change: followed.isEmpty ? unfinished.last { !$0.records.isEmpty } : line,
                unreadable: records?.folders.unreadable ?? [])
        }
    }

    /// The names of the templates saved in this library. Reports their folder as unreadable where it is there and
    /// cannot be read.
    public func templateNames() throws -> [String] {
        let templates = try metadataURL(Self.templatesFolder)
        guard FileManager.default.fileExists(atPath: templates.path) else { return [] }
        let files = try Self.parse(Self.templatesFolder) {
            try FileManager.default.contentsOfDirectory(
                at: templates, includingPropertiesForKeys: [.isRegularFileKey])
        }
        return
            files
            .filter { file in
                let isFile = (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                return isFile && file.lastPathComponent.hasSuffix(".json")
            }
            .map { String($0.lastPathComponent.dropLast(".json".count)) }
            .filter(Self.isTemplateName)
            .sorted()
    }

    /// Reads one of the templates saved in this library.
    public func template(named name: String) throws -> Template {
        guard Self.isTemplateName(name), let object = try readTemplateObject(Self.templateFile(name)) else {
            throw LibraryError.noTemplate(named: name)
        }
        return try Self.parse(Self.templateFile(name)) { try Template(name: name, json: object) }
    }

    /// Saves this library's categories, tags, and organizing rules as a template of this library.
    public func saveAsTemplate(named name: String) throws {
        guard Self.isTemplateName(name) else { throw LibraryError.invalidTemplateName(name) }
        let file = Self.templateFile(name)
        try holding(file) {
            var object = JSONObject()
            if let existing = try readTemplateObject(file) {
                _ = try Self.parse(file) { try Template(name: name, json: existing) }
                object = existing
            }
            Template(name: name, tagList: tagList, rules: rules).write(into: &object)
            try write(.object(object), to: file)
        }
    }

    /// Saves a template that was read elsewhere among those of this library, and returns the name that it has here: its
    /// own, or that with a number where it is taken (LIBRARY-41.1).
    public func add(_ template: Template) throws -> String {
        guard Self.isTemplateName(template.name) else { throw LibraryError.invalidTemplateName(template.name) }
        let taken = try templateNames()
        var object = JSONObject()
        template.write(into: &object)
        var number = 0
        while true {
            number += 1
            let name = number == 1 ? template.name : "\(template.name) \(number)"
            guard Self.templateName(like: name, among: taken) == nil else { continue }
            let file = Self.templateFile(name)
            let isAdded = try holding(file) {
                // What has the name is no template, or somebody saved one just now.
                guard isThere(try metadataURL(file)) == false else { return false }
                try write(.object(object), to: file)
                return true
            }
            if isAdded { return name }
        }
    }

    /// Gives a saved template another name, and leaves what its file holds as it is (LIBRARY-42.1).
    public func renameTemplate(_ name: String, to newName: String) throws {
        guard Self.isTemplateName(newName) else { throw LibraryError.invalidTemplateName(newName) }
        try changingTemplate(name) { others in
            if let other = Self.templateName(like: newName, among: others) {
                throw LibraryError.templateNameTaken(by: other)
            }
            let old = try metadataURL(Self.templateFile(name))
            // It refuses where something has come there meanwhile, but not where that is the file itself in another case.
            try write(to: Self.templateFile(newName)) { try FileManager.default.moveItem(at: old, to: $0) }
        }
    }

    /// Deletes a saved template (LIBRARY-42.1).
    public func deleteTemplate(_ name: String) throws {
        try changingTemplate(name) { _ in
            try write(to: Self.templateFile(name)) { try FileManager.default.removeItem(at: $0) }
        }
    }

    /// Runs `body` with the names of the other templates, while nobody else changes the file of this one.
    private func changingTemplate(_ name: String, _ body: (_ others: [String]) throws -> Void) throws {
        guard Self.isTemplateName(name) else { throw LibraryError.noTemplate(named: name) }
        try holding(Self.templateFile(name)) {
            var others = try templateNames()
            guard let place = others.firstIndex(of: name) else { throw LibraryError.noTemplate(named: name) }
            others.remove(at: place)
            try body(others)
        }
    }

    /// Adds the template's categories and tags that the library's tag list lacks, and replaces the organizing rules only
    /// when `replacingRules` is true. A restricted tag that this library does not know yet stays (LIBRARY-27.2). Writes
    /// what it changed.
    public mutating func apply(_ template: Template, replacingRules: Bool) throws {
        try changing(Self.tagListFile) {
            let file = try readTagList()
            var applied = file
            try applied.addMissing(from: template.tagList.forTemplate)
            return ((file, applied), !applied.isWritten(as: file))
        } write: { file, applied in
            if replacingRules {
                let library = self
                try save(template.rules, at: Date()) { settings in
                    // Each rule becomes the template's, also one that only the file has different. A tag that it
                    // restricts is added, also where this library has it, when the settings lack it or a log ended it.
                    let ended = try library.device.map { _ in settings.ended(by: try DeviceLogs(in: library)) } ?? []
                    let missing = template.rules.restrictedTags.without(settings.restrictedTags.without(ended))
                    var old = settings.rules
                    old.restrictedTags = library.rules.restrictedTags.without(missing)
                    return old
                }
            } else {
                try addRestrictedTagsOfSettings()
            }
            do {
                try write(applied, over: file)
            } catch {
                // Of the restricted tags in the settings, those that the template lacks are ones that this library did not
                // know. It still does not, so that the template takes none of them off when it is applied once more.
                if replacingRules { rules.restrictedTags = template.rules.restrictedTags }
                throw error
            }
        }
    }

    // MARK: - Files

    static func templateFile(_ name: String) -> String {
        "\(templatesFolder)/\(name).json"
    }

    private func readTemplateObject(_ file: String) throws -> JSONObject? {
        try readObject(file, nestingLimit: Template.nestingLimit)
    }

    /// Whether a name can be a template's file name.
    private static func isTemplateName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !name.hasPrefix(".") && !name.contains("/")
    }

    /// The one that has the name, also in another case: not every disk takes both for the same file.
    private static func templateName(like name: String, among names: [String]) -> String? {
        names.first { $0.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    /// Whether a folder has settings or a tag list.
    package static func isLibrary(_ folder: URL) -> Bool {
        exists(settingsFile, in: folder) || exists(tagListFile, in: folder)
    }

    /// Whether a folder holds something that only a library has: a folder for the library's own files, or, at any
    /// depth but in no package, a tag file.
    package static func hasPartOfALibrary(_ folder: URL) -> Bool {
        if exists(ownFolder, in: folder) { return true }
        guard
            let files = FileManager.default.enumerator(
                at: folder, includingPropertiesForKeys: [.isPackageKey], options: .skipsHiddenFiles)
        else { return false }
        for case let file as URL in files {
            if file.lastPathComponent == TagFile.name { return true }
            if file.hasDirectoryPath, Package.isPackage(file) { files.skipDescendants() }
        }
        return false
    }

    /// Whether a path in a library is its folder for its own files, or in there.
    package static func isOwnFile(_ path: String) -> Bool {
        path.split(separator: "/").first.map(isOwnFolder) ?? false
    }

    /// The folder whose tag file a path in a library is, or nil for another file.
    package static func folder(ofTagFile path: String) -> String? {
        let file = PhotoPath(path)
        return file.filename == TagFile.name ? file.folder : nil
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

    /// The tag list as its file holds it now: an empty one where there is no file.
    func readTagList() throws -> TagList {
        guard let object = try readObject(Self.tagListFile) else { return TagList() }
        return try Self.parse(Self.tagListFile) { try TagList(json: object) }
    }

    /// Before this library gets the tag list that a file holds: a name that is new to it can be one that another library
    /// gave a restricted tag. Settings that cannot be read add nothing, so a new tag is still saved beside them.
    private mutating func addRestrictedTagsOfSettings() throws {
        do {
            rules.restrictedTags += try Settings(in: self).restrictedTags.without(rules.restrictedTags)
        } catch LibraryError.unreadable {}
    }

    /// Replaces the tag list that `file` was read from, where the two differ. This library then has it.
    mutating func write(_ tagList: TagList, over file: TagList) throws {
        if !tagList.isWritten(as: file) { try write(.object(tagList.json), to: Self.tagListFile) }
        self.tagList = tagList
    }
}

/// Why the core could not read or write a library's own files. Where the system did not let it, the system's own error
/// goes through, such as `CocoaError.fileLocking` for a file that another program did not give back.
public enum LibraryError: Error, Equatable, Sendable {
    /// A file is not valid JSON, holds a value of another kind than expected, or holds a tag list that breaks the
    /// rules for names. `file` is its path inside the library, such as `_photocase/settings.json`.
    /// This also covers a path through a link or a metadata file that is not a regular file.
    case unreadable(file: String)
    /// A library file is not downloaded and reading it failed, with the error that the system gave (LIBRARY-31.2).
    case notDownloaded(file: String, error: NSError? = nil)
    /// Another program changed the same record of a tag file after the core read it, or took the file away. The next
    /// update applies what the log holds of the change (RECORDS-37.1).
    case concurrentChange(file: String)
    /// The settings or the tag list, which the open library had, is no longer there (LIBRARY-35.1). `file` is its path
    /// inside the library. Where the library's folder itself is gone, the error is `CocoaError.fileReadNoSuchFile` with
    /// the folder's path.
    case missing(file: String)
    /// A refresh found no photo and no video, and the last photo list has some (PHOTOLIST-36.1).
    case foundNoPhotos
    /// The folder already has settings or a tag list, so no library is created there from a template.
    case alreadyALibrary
    /// A template's name cannot be empty, be only white space, start with `.`, or contain `/`.
    case invalidTemplateName(String)
    /// The library has no template with this name.
    case noTemplate(named: String)
    /// Another template of the library has the name that one was to get, maybe in another case.
    case templateNameTaken(by: String)
}
