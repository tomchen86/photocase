import Foundation

/// The settings file as it is at one moment, and what a change makes of it.
struct Settings {
    private(set) var object: JSONObject
    private(set) var rules: OrganizingRules
    /// The time of the last change to the restricted tags. It is a floor for the next one, never a cutoff for the logs.
    private var changed: Date?
    /// The time of the last change that is known of a restricted tag, by the tag's key (LIBRARY-38.1).
    private var since: [[String]: Date] = [:]
    private let file: JSONObject
    /// Whether the library has no file with settings and makes none (`Library.makesNoSettings`).
    private(set) var areInMemoryOnly = false
    private static let timeKey = "restrictedTagsChanged"
    private static let sinceKey = "restrictedTagsSince"

    init(in library: Library) throws {
        let object = try library.readObject(Library.settingsFile)
        self = try Library.parse(Library.settingsFile) { try Settings(json: object ?? JSONObject()) }
        guard object == nil, library.makesNoSettings else { return }
        // Nothing but the library itself keeps then what is restricted until every record has changed (LIBRARY-26.2).
        areInMemoryOnly = true
        state(library.rules.restrictedTags, since: [:], changed: nil)
    }

    init(json: JSONObject) throws {
        (object, file) = (json, json)
        rules = try OrganizingRules(json: json)
        changed = try json[Self.timeKey]?.date()
        let times = try json[Self.sinceKey]?.objectValue().entries.map { (TagPath($0.key).key, try $0.value.date()) }
        since = Dictionary(times ?? [], uniquingKeysWith: max)
    }

    var restrictedTags: [TagPath] { rules.restrictedTags }
    /// Whether these are other settings than the file held, and belong in it.
    var isChanged: Bool { !areInMemoryOnly && object != file }

    /// Changes each rule in which `new` differs from `old`. The restricted tags are not among them.
    mutating func change(from old: OrganizingRules, to new: OrganizingRules) throws {
        new.write(into: &object, changedFrom: old)
        rules = try OrganizingRules(json: object)
    }

    // MARK: - The restricted tags after the logs

    /// The restricted tags that the last of the logged changes that name them stopped restricting. Where the settings
    /// state its time or a later one for a tag, what restricted that one again has not come yet (LIBRARY-23.3).
    func ended(by logs: DeviceLogs) -> [TagPath] {
        let ended = logs.restrictedTags.ended
        return restrictedTags.filter { tag in ended[tag.key].map { $0 > since[tag.key] ?? .distantPast } ?? false }
    }

    /// The restricted tags once the logs are applied to them (LIBRARY-23.3), with their other names (LIBRARY-32.1).
    func restrictedTags(after logs: DeviceLogs) -> [TagPath] {
        let kept = restrictedTags.without(ended(by: logs))
        let applied = kept + logs.restrictedTags.restricted.without(kept)
        return applied + TagNames(logs).restrictedBeside(applied)
    }

    /// The time that a change to the restricted tags gets: later than each one that the settings state, and than each
    /// change to them and to a name that the logs hold (LIBRARY-22.3).
    func nextChange(after logs: DeviceLogs, at time: Date) -> Date {
        let known = [changed, logs.restrictions.last?.changed].compactMap { $0 } + since.values
        return time.following((known + logs.lastChanges.values).max())
    }

    /// What a save of `rules` that restricts `added` and no longer `removed` states in the log (LIBRARY-22.3): with these
    /// also the tags in a category that it takes off which have another name that stays, and, of the names of all that it
    /// takes off, the others that stay (LIBRARY-33.2).
    func change(
        adding added: [TagPath], takingOff removed: [TagPath], in rules: OrganizingRules, _ logs: DeviceLogs,
        at time: Date
    ) -> LoggedRestrictedTags {
        let staying = (restrictedTags + rules.restrictedTags + logs.restrictedTags.restricted).without(removed)
        let names = TagNames(logs)
        let removed = (removed + names.leaving(with: removed, beside: staying)).distinct
        return LoggedRestrictedTags(
            changed: nextChange(after: logs, at: time),
            added: (added + names.naming(removed, among: staying)).distinct, removed: removed)
    }

    // MARK: - Changes to the restricted tags

    /// Replaces the restricted tags. States for each the time of the last change that the logs hold of it, or the one that
    /// is stated already where that is later, so that a device to which these settings come before a log takes nothing off
    /// for what they know (LIBRARY-38.1). One that the logs ended keeps its time: it is there only until no record has it,
    /// and with a new time it would stay for good. Without `logs`, each keeps its time.
    mutating func restrict(_ tags: [TagPath], after logs: DeviceLogs?) {
        state(tags, since: since, changed: nil)
        guard let logs else { return }
        let last = logs.lastChanges
        let known = restrictedTags(after: logs).compactMap { tag in last[tag.key].map { (tag.key, $0) } }
        state(tags, since: since.merging(known, uniquingKeysWith: max), changed: logs.restrictions.last?.changed)
    }

    /// Restricts `own`, and what the logs restrict and these settings lack, where it is, or holds, one of `tags`, which
    /// the tag list or a record is about to get (LIBRARY-26.2).
    mutating func restrict(_ own: [TagPath], before tags: [TagPath], after logs: DeviceLogs) {
        if !own.isEmpty { restrict(restrictedTags + own.without(restrictedTags), after: logs) }
        let missing = restrictedTags(after: logs).without(restrictedTags)
            .filter { tags.contains(where: TagSet([$0]).covers) }
        if !missing.isEmpty { restrict(restrictedTags + missing, after: logs) }
    }

    /// Applies the logs. What they ended stays, since records can still have it, unless `read` ended it as well: the logs
    /// from which every record was brought up to date (LIBRARY-26.2).
    mutating func apply(_ logs: DeviceLogs, afterRecordsOf read: DeviceLogs? = nil) {
        let restricted = restrictedTags(after: logs)
        let staying = restrictedTags.without(read.map { ended(by: $0).without(restricted) } ?? [])
        restrict(staying + restricted.without(staying), after: logs)
    }

    /// Takes in another version of the settings (LIBRARY-19.3), of its fields those that the core does not recognize
    /// (LIBRARY-3.2).
    mutating func merge(_ other: Settings) {
        state(
            restrictedTags + other.restrictedTags.distinct.without(restrictedTags),
            since: since.merging(other.since, uniquingKeysWith: max), changed: other.changed)
        let known = OrganizingRules.defaults.json.keys + [Self.timeKey, Self.sinceKey]
        object.addMissing(from: other.object.removingKeys(Set(known)))
    }

    /// States the restricted tags, of `times` those of these tags, and the time of the last change where it is later.
    private mutating func state(_ tags: [TagPath], since times: [[String]: Date], changed time: Date?) {
        let stated = tags.distinct.compactMap { tag in times[tag.key].map { (tag: tag, time: $0) } }
        let isLater = time.map { $0 > changed ?? .distantPast } ?? false
        // The time of a tag that is not restricted goes with the next change, and is none itself.
        guard tags != restrictedTags || isLater || stated.contains(where: { since[$0.tag.key] != $0.time })
        else { return }
        if tags != restrictedTags {
            rules.restrictedTags = tags
            OrganizingRules.writeRestrictedTags(tags, into: &object)
        }
        let now = Dictionary(uniqueKeysWithValues: stated.map { ($0.tag.key, $0.time) })
        if now != since {
            since = now
            let entries = stated.map { ($0.tag.text, JSONValue.string($0.time.timestamp)) }
            object[Self.sinceKey] = entries.isEmpty ? nil : .object(JSONObject(entries))
        }
        if let time, isLater {
            changed = time
            object[Self.timeKey] = .string(time.timestamp)
        }
    }
}

extension DeviceLogs {
    /// Whether a restriction that only the logs know can hold for one of `tags`: they restrict it, or a category that it is
    /// in, or say that one of the two has another name.
    func canRestrict(_ tags: [TagPath]) -> Bool {
        let named = lines.flatMap(\.tagChanges).flatMap { [$0.from, $0.to] }
        return tags.contains(where: TagSet(restrictedTags.restricted + named).covers)
    }

    /// The tags that the undo of a change gives back and restricts, since the undone change, or a later one, had put a
    /// restricted one in their place (LIBRARY-25.1).
    func restricted(by entries: [LoggedRecord], undoing undone: LoggedChange, _ restricted: TagSet) -> [TagPath] {
        let names = TagNames(self)
        return entries.flatMap(\.after.tags).distinct.filter {
            names.replacements(of: $0, since: undone.time).contains(where: restricted.covers)
        }
    }
}

extension Library {
    /// The restricted tags in all three places: this library, its settings as they are now, and the logs.
    func restrictedTags(in settings: Settings, _ logs: DeviceLogs) -> TagSet {
        TagSet(rules.restrictedTags + settings.restrictedTags + logs.restrictedTags.restricted)
    }

    /// The restricted tags for raws and videos that follow a change of their photo, as this device knows them: settings that
    /// cannot be read now hold up no change. With what the undo of a change, by these entries, is about to restrict.
    func restrictedTags(
        after logs: DeviceLogs, undoing undone: LoggedChange? = nil, _ entries: [LoggedRecord] = []
    ) -> [TagPath] {
        let known = (try? Settings(in: self))?.restrictedTags(after: logs) ?? logs.restrictedTags.restricted
        let tags = rules.restrictedTags + known
        return tags + (undone.map { logs.restricted(by: entries, undoing: $0, TagSet(tags)) } ?? [])
    }

    /// Replaces the settings where these are other ones. Those that are in memory only are written where a person asked for
    /// it, also as they are. This library then has the rules that they hold.
    mutating func write(_ settings: Settings, isAsked: Bool = false) throws {
        if settings.isChanged || settings.areInMemoryOnly && isAsked {
            try write(.object(settings.object), to: Self.settingsFile)
        }
        rules = settings.rules
    }

    /// Restricts in the settings what only the logs restrict of `tags`, which records are about to get (LIBRARY-26.2).
    /// Reads them only where there can be such a tag. Calls `willWrite` just before it writes them.
    func restrict(before tags: [TagPath], after logs: DeviceLogs, willWrite: () -> Void = {}) throws {
        guard logs.canRestrict(tags) else { return }
        try changeSettings({ $0.restrict([], before: tags, after: logs) }, willWrite: willWrite)
    }

    /// Changes the settings as they are now, and holds them only where that changes something. Returns what they hold then.
    /// Calls `willWrite` just before it writes them.
    @discardableResult
    func changeSettings(_ change: (inout Settings) throws -> Void, willWrite: () -> Void = {}) throws -> Settings {
        func changed() throws -> Settings {
            var settings = try Settings(in: self)
            try change(&settings)
            return settings
        }
        let settings = try changed()
        guard settings.isChanged else { return settings }
        return try holding(Self.settingsFile) {
            let settings = try changed()
            if settings.isChanged {
                willWrite()
                try write(.object(settings.object), to: Self.settingsFile)
            }
            return settings
        }
    }

    /// Logs a change, and then restricts in the settings what it restricts itself, which its line states too, and what only
    /// the logs restrict of `tags`, which the tag list or records are about to get (LIBRARY-26.2). `own` tells the former
    /// from the settings and the logs as they are now, and from the restricted tags in all three places.
    mutating func logAndRestrict(
        _ records: [LoggedRecord], moves: [LoggedMove] = [], sets: [LoggedSet] = [], tagChanges: [LoggedTagChange],
        undoing: String? = nil, at time: Date,
        before tags: [TagPath], after logs: DeviceLogs, own: (Settings, DeviceLogs, TagSet) -> [TagPath],
        onStep: (OrganizingStep) -> Void = { _ in },
        didLog: (LoggedChange) -> Void = { _ in }
    ) throws -> LoggedChange? {
        try changing(Self.settingsFile) {
            var logs = try logs.current(in: self)
            var settings = try Settings(in: self)
            let own = own(settings, logs, restrictedTags(in: settings, logs))
            var change: LoggedRestrictedTags?
            if device != nil, !own.isEmpty {
                change = LoggedRestrictedTags(
                    changed: settings.nextChange(after: logs, at: time), added: own, removed: [])
            }
            let line = try line(
                records, moves: moves, sets: sets, tagChanges: tagChanges, restrictions: change, undoing: undoing,
                at: time)
            if let line { logs.append(line) }
            settings.restrict(own, before: tags, after: logs)
            // A saved tag list keeps only the first of the restricted tags with the same names (LIBRARY-17.3).
            if settings.isChanged, undoing == nil { settings.restrict(settings.restrictedTags.distinct, after: logs) }
            return ((line, settings), settings.isChanged)
        } write: { line, settings in
            if let line {
                onStep(.log)
                try log(line)
                didLog(line)
            }
            if settings.isChanged { onStep(.writeSettings) }
            try write(settings)
            return line
        }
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
