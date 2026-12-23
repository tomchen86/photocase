import Foundation

extension PhotoFolder {
    /// Puts the new path of each tag in its place, and says what that did to each record. The tags that an earlier line
    /// left in a record are in `earlier`: these follow only what is not logged yet.
    fileprivate func followTags(
        _ changes: [PathChanges], notLogged: [PathChanges], earlier: [PhotoPath: TagSet], at time: Date
    ) throws -> [FollowedRecord] {
        var followed: [FollowedRecord] = []
        for name in tags.names {
            guard let old = tags[name]?.record.values.tags, !old.isEmpty else { continue }
            let done = earlier[photo(name)]
            let paths = old.map { tag in
                let changes = done?.contains(tag) == true ? notLogged : changes
                let to = changes.reduce(tag as TagPath?) { path, change in path.flatMap { change.follow($0) } }
                return (from: tag, to: to)
            }
            let new = paths.compactMap(\.to).distinct
            guard new != old, let entry = try edit(name, at: time, { $0.tags = new }) else { continue }
            let replaced = paths.compactMap { from, to in to.map { LoggedTagChange(from: from, to: $0) } }
            followed.append(FollowedRecord(entry: entry, tagChanges: replaced.filter { $0.from.key != $0.to.key }))
        }
        return followed
    }
}

/// A record that followed the tag list, with the tags that took the place of others in it.
struct FollowedRecord {
    let entry: LoggedRecord
    let tagChanges: [LoggedTagChange]
}

extension PhotoFolders {
    /// Evaluate against replayed values, then stage only records that actually followed this save. `made` is each change
    /// with everything it gives a new path in the tag list as it is now.
    func followTags(_ made: [(change: TagListChange, moves: [PathMove])], history: RecordHistory, at time: Date) throws
        -> [FollowedRecord]
    {
        guard !made.isEmpty else { return [] }
        let ofTags = { (moves: [PathMove]) in PathChanges(moves.filter { !$0.isCategory }) }
        let changes = made.map { ofTags($0.moves) }
        let notLogged = made.map { ofTags($0.change.notLogged(of: $0.moves)) }
        let earlier = Dictionary(
            made.flatMap(\.change.logged).flatMap(\.records).map { ($0.photo, TagSet($0.after.tags)) },
            uniquingKeysWith: { $1 })
        let originals = folders.mapValues(\.tags)
        replay(history)
        var result: [FollowedRecord] = []
        for folder in ordered {
            let followed = try folder.followTags(changes, notLogged: notLogged, earlier: earlier, at: time)
            if var original = originals[folder.path] {
                for name in followed.map(\.entry.photo.filename) { original[name] = folder.tags[name] }
                folder.tags = original
            }
            result += followed
        }
        return result
    }
}

extension [LoggedTagChange] {
    /// Each replacement once, whichever way its tags are written.
    var distinct: [LoggedTagChange] {
        var seen = Set<[[String]]>()
        return filter { seen.insert([$0.from.key, $0.to.key]).inserted }
    }
}
