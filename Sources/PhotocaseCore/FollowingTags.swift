import Foundation

extension PhotoFolder {
    func followTags(_ moves: [PathChanges], at time: Date) throws -> [LoggedRecord] {
        var entries: [LoggedRecord] = []
        for name in tags.names {
            guard let old = tags[name]?.record.values.tags, !old.isEmpty else { continue }
            let new = moves.reduce(old) { $1.follow($0).paths }
            guard new != old else { continue }
            if let entry = try edit(name, at: time, { $0.tags = new }) { entries.append(entry) }
        }
        return entries
    }
}

extension PhotoFolders {
    /// Evaluate against replayed values, then stage only records that actually followed this save.
    func followTags(_ changes: [[PathMove]], logs: DeviceLogs, at time: Date) throws -> [LoggedRecord] {
        guard !changes.isEmpty else { return [] }
        let moves = changes.map(PathChanges.init)
        let originals = folders.mapValues(\.tags)
        replay(logs)
        var result: [LoggedRecord] = []
        for folder in ordered {
            let entries = try folder.followTags(moves, at: time)
            if var original = originals[folder.path] {
                for entry in entries { original[entry.photo.filename] = folder.tags[entry.photo.filename] }
                folder.tags = original
            }
            result += entries
        }
        return result
    }
}
