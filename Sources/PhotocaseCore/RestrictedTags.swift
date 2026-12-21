import Foundation

/// A fresh settings file, including the time used to advance this device's next change.
struct Settings {
    var object: JSONObject
    let rules: OrganizingRules
    let changed: Date?
    private static let timeKey = "restrictedTagsChanged"

    init(in library: Library) throws {
        let object = try library.readObject(Library.settingsFile) ?? JSONObject()
        self = try Library.parse(Library.settingsFile) { try Settings(json: object) }
    }

    init(json: JSONObject) throws {
        object = json
        rules = try OrganizingRules(json: json)
        changed = try json[Self.timeKey]?.date()
    }

    /// The difference is relative to what the caller saw. Only the clock comes from the current files.
    mutating func change(from old: [TagPath], to new: [TagPath], logs: DeviceLogs, at time: Date)
        -> LoggedRestrictedTags?
    {
        let oldKeys = Set(old.map(\.key))
        let newKeys = Set(new.map(\.key))
        guard oldKeys != newKeys else { return nil }
        let latest = logs.lines.compactMap { $0.restrictedTags?.changed }.max()
        let next = time.following([changed, latest].compactMap { $0 }.max())
        object[Self.timeKey] = .string(next.timestamp)
        return LoggedRestrictedTags(
            changed: next,
            added: new.distinct.filter { !oldKeys.contains($0.key) },
            removed: old.distinct.filter { !newKeys.contains($0.key) })
    }

    /// The file's time is a floor for future writes, never a cutoff for replay. Walking backwards finds
    /// the last decision for each tag. Surviving settings keep their places even after remove-then-add.
    mutating func replay(_ changes: [LoggedRestrictedTags]) -> Bool {
        guard let latest = changes.last?.changed else { return false }
        var seen = Set<[String]>()
        var removed = Set<[String]>()
        var added: [TagPath] = []
        let existing = Set(rules.restrictedTags.map(\.key))
        for change in changes.reversed() {
            for tag in change.added.reversed() where seen.insert(tag.key).inserted && !existing.contains(tag.key) {
                added.append(tag)
            }
            for tag in change.removed where seen.insert(tag.key).inserted {
                removed.insert(tag.key)
            }
        }
        let result = rules.restrictedTags.filter { !removed.contains($0.key) } + added.reversed()
        if result != rules.restrictedTags {
            OrganizingRules.writeRestrictedTags(result, into: &object)
        }
        if changed.map({ latest > $0 }) ?? true {
            object[Self.timeKey] = .string(latest.timestamp)
            return true
        }
        return result != rules.restrictedTags
    }
}

extension PhotoFolders {
    func followTags(_ changes: [[PathMove]], at time: Date) throws -> [LoggedRecord] {
        let moves = changes.map(PathChanges.init)
        var entries: [LoggedRecord] = []
        for folder in ordered {
            for name in folder.tags.names {
                guard let old = folder.tags[name]?.record.values.tags, !old.isEmpty else { continue }
                let new = moves.reduce(old) { $1.follow($0).paths }
                guard new != old else { continue }
                if let entry = try folder.edit(name, at: time, { $0.tags = new }) {
                    entries.append(entry)
                }
            }
        }
        return entries
    }
}
