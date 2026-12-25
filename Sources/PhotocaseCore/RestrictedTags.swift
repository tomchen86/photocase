import Foundation

/// The settings file as it is at one moment, and what a change makes of it.
struct Settings {
    private(set) var object: JSONObject
    private(set) var rules: OrganizingRules
    /// The time of the last change to the restricted tags. It is a floor for the next one, never a cutoff for the logs.
    private var changed: Date?
    /// Whether there was a file.
    private(set) var wereThere = true
    private static let timeKey = "restrictedTagsChanged"

    init(in library: Library) throws {
        let object = try library.readObject(Library.settingsFile)
        self = try Library.parse(Library.settingsFile) { try Settings(json: object ?? JSONObject()) }
        wereThere = object != nil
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
    /// later change took it off, and does not log it again.
    mutating func follow(
        _ paths: (old: [TagPath], new: [TagPath]), finishing: [LoggedChange], _ logs: DeviceLogs, at time: Date?
    ) -> LoggedRestrictedTags? {
        let restricted = TagSet(logs.restrictedTags.restricted)
        var logged: [TagPath] = []
        for change in finishing.compactMap(\.restrictedTags) {
            logged += change.added.filter(restricted.contains)
            restrict(restrictedTags + logged.without(restrictedTags), changed: change.changed)
        }
        let added = (paths.old.without(restrictedTags) + paths.new.without(logged)).distinct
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

    /// Applies the logs to the restricted tags. Of those that they ended, only the ones in `ended` leave.
    mutating func apply(_ logs: DeviceLogs, takingOff ended: [TagPath]) {
        let staying = restrictedTags.without(logs.restrictedTags.ended.filter(TagSet(ended).contains))
        restrict(
            staying + rules.restrictedTags(after: logs).without(staying), changed: logs.restrictions.last?.changed)
    }
}

extension OrganizingRules {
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

    /// Replaces the settings. This library then has the rules that they hold, also where it makes no new ones
    /// (`makesNoSettings`) and a person did not ask for them.
    mutating func write(_ settings: Settings, isAsked: Bool = false) throws {
        if settings.wereThere || isAsked || !makesNoSettings {
            try write(.object(settings.object), to: Self.settingsFile)
        }
        rules = settings.rules
    }
}

extension TagList {
    /// What a save restricts in which `changes` were made to this tag list, each with everything it gave a new path:
    /// each path from before a change that is one of the restricted tags, as `old` (LIBRARY-24.1), and, as `new`, the
    /// path that a category or a tag has now, where it had such a path before, or was inside a restricted category and
    /// no longer is (LIBRARY-17.3).
    ///
    /// A save that was cut off has restricted some names already. For a change that it logged, these do not count: the
    /// name that it gave to a restricted tag can be the one that another tag had before.
    func following(_ changes: [(change: TagListChange, moves: [PathMove])], restricted: TagSet)
        -> (old: [TagPath], new: [TagPath])
    {
        var old: [TagPath] = []
        // Whether each category and tag was restricted, and whether inside a category that was, by the path it has now.
        // A change moves all that it moves at once.
        var earlier: [[String]: (wasRestricted: Bool, wasInside: Bool)] = [:]
        for (change, moves) in changes {
            var before = restricted
            for tag in change.logged.compactMap(\.restrictedTags).flatMap(\.added) { before.remove(tag) }
            let last = earlier
            for move in moves { earlier[Names.keys(move.from)] = nil }
            for move in moves {
                let from = TagPath(names: move.from)
                if before.contains(from) { old.append(from) }
                guard let to = move.to.map(Names.keys) else { continue }
                for was in [last[from.key], (before.contains(from), before.holds(from))].compactMap({ $0 }) {
                    let now = earlier[to] ?? (false, false)
                    earlier[to] = (now.wasRestricted || was.wasRestricted, now.wasInside || was.wasInside)
                }
            }
        }
        var new: [TagPath] = []
        var known = restricted
        // A category comes before what it holds, so what leaves with it is inside it.
        for item in items {
            guard let (wasRestricted, wasInside) = earlier[item.path.key] else { continue }
            if wasRestricted || wasInside && !known.holds(item.path) {
                new.append(item.path)
                known.insert(item.path)
            }
        }
        return (old, new)
    }
}
