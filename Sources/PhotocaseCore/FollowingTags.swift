import Foundation

extension PhotoFolder {
    /// Puts the new path of each tag in its place, and says what that did to each record.
    fileprivate func followTags(_ changes: [PathChanges], at time: Date) throws -> [FollowedRecord] {
        var followed: [FollowedRecord] = []
        for name in tags.names {
            guard let old = tags[name]?.record.values.tags, !old.isEmpty else { continue }
            let paths = old.map { tag in
                (from: tag, to: changes.reduce(tag as TagPath?) { path, change in path.flatMap { change.follow($0) } })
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
    /// Evaluate against replayed values, then stage only records that actually followed this save.
    func followTags(_ changes: [[PathMove]], history: RecordHistory, at time: Date) throws -> [FollowedRecord] {
        guard !changes.isEmpty else { return [] }
        let changes = changes.map(PathChanges.init)
        let originals = folders.mapValues(\.tags)
        replay(history)
        var result: [FollowedRecord] = []
        for folder in ordered {
            let followed = try folder.followTags(changes, at: time)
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
