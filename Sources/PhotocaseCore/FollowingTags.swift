import Foundation

/// Only unreadable folders need work beyond the save. Keep the ordered edits with the tag list so
/// a different Library value (including one opened after a restart) can finish them.
struct DeferredFollow: Codable {
    let id: UUID
    var file: String
    let time: String
    let moves: [[PathMove]]

    static let key = "pendingRecordChanges"

    static func read(_ object: JSONObject?) throws -> [Self] {
        guard let value = object?[key] else { return [] }
        return try Library.parse(Library.tagListFile) {
            try JSONDecoder().decode([Self].self, from: Data(value.text.utf8))
        }
    }

    static func write(_ pending: [Self], into object: inout JSONObject) throws {
        if pending.isEmpty {
            object[key] = nil
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let data = try encoder.encode(pending)
            object[key] = try JSONValue.parse(String(decoding: data, as: UTF8.self))
        }
    }
}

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
    // A failed listing can hide a whole subtree. A broken tag file hides only its own records.
    var unreadableTargets: [String] {
        unreadable.map { file in
            let folder = PhotoPath(file).folder
            return inaccessibleDirectories.contains(folder) ? folder + "/" : file
        }
    }

    private func expandDirectories(_ pending: [DeferredFollow]) -> [DeferredFollow] {
        guard pending.contains(where: { $0.file.hasSuffix("/") }) else { return pending }
        let targets = unreadableTargets + ordered.map { TagFile.path(in: $0.path) }
        return pending.flatMap { item -> [DeferredFollow] in
            guard item.file.hasSuffix("/") else { return [item] }
            let matches = targets.filter { $0.hasPrefix(item.file) }
            guard !matches.isEmpty else { return [item] }
            return matches.map { target in
                var copy = item
                copy.file = target
                return copy
            }
        }
    }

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

    /// Commit deferred work before removing it from the queue. The receipt and records share one
    /// atomic replacement. If cleanup fails, resume after the last receipt, even for reused names.
    func finish(_ pending: [DeferredFollow], in library: Library, replaying logs: DeviceLogs? = nil) throws
        -> [DeferredFollow]
    {
        guard !pending.isEmpty else { return [] }
        let pending = expandDirectories(pending)
        let grouped = Dictionary(grouping: pending, by: \.file)
        // Sync keeps all replayed changes. A save keeps just the records that followed an edit.
        let originals = logs == nil ? [:] : folders.mapValues(\.tags)
        if let logs {
            let targets = logs.records.map(\.photo).filter { grouped[TagFile.path(in: $0.folder)] != nil }
            replay(logs, only: Set(targets))
        }
        var completed = Set<String>()
        for folder in ordered {
            let file = TagFile.path(in: folder.path)
            guard let work = grouped[file] else { continue }
            let last = work.lastIndex { $0.id.uuidString == folder.tags.lastFollowed }
            var changed = Set<String>()
            for item in work.dropFirst(last.map { $0 + 1 } ?? 0) {
                let time = try JSONValue.string(item.time).date()
                let entries = try folder.followTags(item.moves.map(PathChanges.init), at: time)
                changed.formUnion(entries.map(\.photo.filename))
            }
            if var original = originals[folder.path] {
                for name in changed { original[name] = folder.tags[name] }
                folder.tags = original
            }
            if !changed.isEmpty {
                folder.tags.lastFollowed = work.last?.id.uuidString
                try folder.tags.writeIfChanged(in: library, folder: folder.path)
            }
            completed.insert(file)
        }
        return pending.filter { !completed.contains($0.file) }
    }
}
