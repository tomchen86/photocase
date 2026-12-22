import Foundation

/// The settings file as it is at one moment, and what a change makes of it.
struct Settings {
    private(set) var object: JSONObject
    private(set) var rules: OrganizingRules
    /// The time of the last change to the restricted tags. It is a floor for the next one, never a cutoff for the logs.
    private var changed: Date?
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

    var restrictedTags: [TagPath] { rules.restrictedTags }

    /// Changes each rule in which `new` differs from `old`. The restricted tags are not among them.
    mutating func change(from old: OrganizingRules, to new: OrganizingRules) throws {
        new.write(into: &object, changedFrom: old)
        rules = try OrganizingRules(json: object)
    }

    /// Replaces the restricted tags, and states their time where it is later than the one stated.
    mutating func restrict(_ tags: [TagPath], changed time: Date?) {
        if tags != restrictedTags {
            rules.restrictedTags = tags
            OrganizingRules.writeRestrictedTags(tags, into: &object)
        }
        if let time, changed.map({ time > $0 }) ?? true {
            changed = time
            object[Self.timeKey] = .string(time.timestamp)
        }
    }

    /// Restricts what a saved tag list does (`TagList.following`), and returns the change for the log. `time` is nil
    /// where no device logs it. What a save that was cut off logged is `finishing`: it restricts that too, unless a
    /// later change took it off.
    mutating func follow(
        _ paths: (old: [TagPath], new: [TagPath]), finishing: [LoggedChange], _ logs: DeviceLogs, at time: Date?
    ) -> LoggedRestrictedTags? {
        let restricted = TagSet(logs.restrictedTags.restricted)
        for change in finishing.compactMap(\.restrictedTags) {
            let added = change.added.filter(restricted.contains).without(restrictedTags)
            restrict(restrictedTags + added, changed: change.changed)
        }
        let added = (paths.old.without(restrictedTags) + paths.new).distinct
        guard !added.isEmpty else { return nil }
        let changed = time.map { nextChange(after: logs, at: $0) }
        restrict((restrictedTags + added).distinct, changed: changed)
        return changed.map { LoggedRestrictedTags(changed: $0, added: added, removed: []) }
    }

    /// The time that a change to the restricted tags gets: later than each one before it, and than each change of a
    /// name that the logs hold (LIBRARY-22.2).
    func nextChange(after logs: DeviceLogs, at time: Date) -> Date {
        let renames = logs.lines.filter { !$0.tagChanges.isEmpty }.map(\.time)
        return time.following((logs.restrictions.map(\.changed) + renames + [changed].compactMap { $0 }).max())
    }

    /// The restricted tags once the logs are applied to them (LIBRARY-23.2), with their other names (LIBRARY-32.1).
    func restrictedTags(after logs: DeviceLogs) -> [TagPath] {
        let last = logs.restrictedTags
        let kept = restrictedTags.without(last.ended)
        let applied = kept + last.restricted.without(kept)
        return applied + TagNames(logs).restrictedBeside(applied)
    }
}

extension Library {
    /// The restricted tags in all three places: this library, its settings as they are now, and the logs.
    func restrictedTags(in settings: Settings, _ logs: DeviceLogs) -> TagSet {
        TagSet(rules.restrictedTags + settings.restrictedTags + logs.restrictedTags.restricted)
    }

    /// Replaces the settings. This library then has the rules that they hold.
    mutating func write(_ settings: Settings) throws {
        try write(.object(settings.object), to: Self.settingsFile)
        rules = settings.rules
    }
}

extension TagList {
    /// What a save restricts in which `changes` were made to this tag list, each with everything it gave a new path:
    /// each path from before a change that is one of the restricted tags, as `old` (LIBRARY-24.1), and, as `new`, the
    /// path that a category or a tag has now, where it had such a path before, or was inside a restricted category and
    /// no longer is (LIBRARY-17.3).
    func following(_ changes: [[PathMove]], restricted: TagSet) -> (old: [TagPath], new: [TagPath]) {
        var old: [TagPath] = []
        // The paths that each category and tag had, by the one it has. A change moves all that it moves at once.
        var earlier: [[String]: [TagPath]] = [:]
        for moves in changes {
            let before = earlier
            for move in moves { earlier[Names.keys(move.from)] = nil }
            for move in moves {
                let from = TagPath(names: move.from)
                if restricted.contains(from) { old.append(from) }
                guard let to = move.to else { continue }
                earlier[Names.keys(to), default: []] += (before[from.key] ?? []) + [from]
            }
        }
        var new: [TagPath] = []
        var known = restricted
        // A category comes before what it holds, so what leaves with it is inside it.
        for item in items {
            guard let paths = earlier[item.path.key] else { continue }
            let wasRestricted = paths.contains(where: restricted.contains)
            let leftACategory = paths.contains(where: restricted.holds) && !known.holds(item.path)
            if wasRestricted || leftACategory {
                new.append(item.path)
                known.insert(item.path)
            }
        }
        return (old, new)
    }
}
