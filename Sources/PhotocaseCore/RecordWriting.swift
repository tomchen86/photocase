import Foundation
import Synchronization

extension UpToDateRecords {
    /// Makes changes in the tag files, those of one folder at once where that can be. The record that goes from a place is
    /// at its photo's own place first, so a write that fails never takes the only one. `willWrite` is called before each
    /// write with the folder. `progress` is told how many records are written, before the first tag file and after each.
    func write(
        _ changes: RecordChanges, in library: Library, willWrite: (String) -> Void = { _ in },
        progress: (@Sendable (RefreshProgress) -> Void)? = nil
    ) throws {
        struct Write: Hashable {
            var round: Int
            var folder: String
        }
        let rounds = rounds(of: changes)
        let writes = Dictionary(grouping: changes.at.values.filter { folders.folders[$0.place.folder] != nil }) {
            Write(round: rounds[$0.place] ?? 0, folder: $0.place.folder)
        }
        var written = RefreshProgress(done: 0, total: writes.values.joined().count { $0.record != nil })
        let progress = written.total > 0 ? progress : nil
        progress?(written)
        var done: [(folder: PhotoFolder, old: [(name: String, record: StoredRecord?)])] = []
        // The names of each folder whose turn has not come.
        var later = Dictionary(grouping: changes.at.keys, by: \.folder).mapValues { Set($0.map(\.filename)) }
        var made: [TagFileChange] = []
        defer { library.changesMade.add(made) }
        do {
            for (write, changes) in writes.sorted(by: { ($0.key.round, $0.key.folder) < ($1.key.round, $1.key.folder) })
            {
                guard let folder = folders.folders[write.folder] else { continue }
                let changes = changes.inOrder(of: \.place.filename)
                let old = changes.map { (name: $0.place.filename, record: folder.tags[$0.place.filename]) }
                done.append((folder, old))
                for change in changes { folder.tags[change.place.filename] = change.record }
                later[folder.path]?.subtract(changes.map(\.place.filename))
                willWrite(folder.path)
                try folder.tags.writeIfChanged(
                    in: library, folder: folder.path, before: later[folder.path] ?? [])
                made += zip(changes, old).map { ($0.place, $1.record?.json, $0.record?.json) }
                written.done += changes.count { $0.record != nil }
                progress?(written)
            }
        } catch {
            // Photos that exchanged their places cannot all have their records there first.
            let isExchange = changes.at.values.contains { change in
                first(before: change, in: changes).map { (rounds[$0] ?? 0) > (rounds[change.place] ?? 0) } ?? false
            }
            // What is taken back does not count as made: the next look makes it once more.
            if isExchange {
                made = []
                putBack(done.dropLast().map { ($0.folder.path, $0.old) }, of: changes, in: library)
            }
            throw error
        }
    }

    /// Puts back what tag files held before some changes were written, the last of these first, but for the records that
    /// another program has changed since (RECORDS-53.1).
    private func putBack(
        _ writes: [(folder: String, old: [(name: String, record: StoredRecord?)])], of changes: RecordChanges,
        in library: Library
    ) {
        for (folder, old) in writes.reversed() {
            try? library.write(to: TagFile.path(in: folder)) { target in
                var file = try TagFile(json: JSONObject(data: Data(contentsOf: target)))
                for (name, record) in old {
                    let written = changes.at[PhotoPath(folder: folder, filename: name)]?.record
                    if file[name] == written { file[name] = record }
                }
                if file.isChanged { try file.write(to: target) }
            }
        }
    }

    /// The place that has to get its record before a change is made, or nil.
    private func first(before change: RecordChange, in changes: RecordChanges) -> PhotoPath? {
        guard let place = change.last.flatMap(place(of:)), place != change.place, changes.at[place]?.record != nil
        else { return nil }
        return place
    }

    /// How many other writes come before that of each change.
    private func rounds(of changes: RecordChanges) -> [PhotoPath: Int] {
        var rounds: [PhotoPath: Int] = [:]
        for change in changes.at.values.inOrder(of: \.place.path) {
            var chain: [(place: PhotoPath, first: PhotoPath?)] = []
            var next: RecordChange? = change
            // A place that is reached again is in a circle of photos that exchanged their places.
            while let change = next, rounds[change.place] == nil {
                rounds[change.place] = 0
                chain.append((change.place, first(before: change, in: changes)))
                next = chain.last?.first.flatMap { changes.at[$0] }
            }
            for (place, first) in chain.reversed() {
                guard let first else { continue }
                rounds[place] = (rounds[first] ?? 0) + (first.folder == place.folder ? 0 : 1)
            }
        }
        return rounds
    }
}

/// A place in a tag file, and what is there before and after a change.
typealias TagFileChange = (place: PhotoPath, before: JSONValue?, after: JSONValue?)

extension PhotoFolder {
    /// What its other versions change in the tag file.
    var changesOfVersions: [TagFileChange] {
        versions.isEmpty ? [] : tags.changes(from: beforeVersions).map { (photo($0.name), $0.before, $0.after) }
    }
}

extension PhotoFolders {
    /// Has the records that the tag files would get, those of their other versions too, without writing them.
    func withhold(_ changes: RecordChanges) {
        for folder in folders.values {
            for change in folder.changesOfVersions {
                folder.withheld[change.place.filename] = .some(folder.beforeVersions[change.place.filename])
            }
        }
        for change in changes.at.values {
            guard let folder = folders[change.place.folder] else { continue }
            folder.withheld[change.place.filename] = .some(folder.beforeVersions[change.place.filename])
            folder.tags[change.place.filename] = change.record
        }
    }
}

extension TagFile {
    /// Has the records that a folder withheld from this tag file, where it still has those from before.
    mutating func takeWithheld(of folder: PhotoFolder?) {
        for (name, old) in folder?.withheld ?? [:] where self[name] == old { self[name] = folder?.tags[name] }
    }
}

/// How often the core has made each change to a tag file since it opened the library. All copies of the library value share
/// this, but for one that writes nothing, which goes on counting for itself.
final class ChangesMade: Sendable {
    /// By what tells a change: its place, and the record from before and after. Kept as they are, the records would take as
    /// much memory as the tag files.
    private let times: Mutex<[Int: Int]>

    init(_ other: ChangesMade? = nil) { times = Mutex(other?.times.withLock { $0 } ?? [:]) }

    private static func number(_ change: TagFileChange) -> Int {
        var hasher = Hasher()
        hasher.combine(change.place)
        hasher.combine(change.before?.line)
        hasher.combine(change.after?.line)
        return hasher.finalize()
    }

    func add(_ changes: [TagFileChange]) {
        let numbers = changes.map(Self.number)
        times.withLock { times in for number in numbers { times[number, default: 0] += 1 } }
    }

    /// Whether there are changes, with those of the other versions, and each of them was made twice already (RECORDS-43.2).
    func hasTwice(_ changes: RecordChanges, in folders: PhotoFolders) -> Bool {
        let times = times.withLock { $0 }
        guard !times.isEmpty else { return false }
        func isTwice(_ change: TagFileChange) -> Bool { times[Self.number(change), default: 0] > 1 }
        let ofVersions = folders.folders.values.lazy.map(\.changesOfVersions).filter { !$0.isEmpty }
        return !(changes.folders.isEmpty && ofVersions.isEmpty) && ofVersions.allSatisfy { $0.allSatisfy(isTwice) }
            && changes.marks.allSatisfy { path, mark in
                let folder = folders.folders[path]
                return isTwice(
                    (
                        PhotoPath(folder: path, filename: TagFile.name),
                        folder?.tags.mark.map { .object($0.json) }, .object(mark.json)
                    ))
            }
            && changes.at.values.allSatisfy { change in
                let before = folders.folders[change.place.folder]?.tags[change.place.filename]
                return isTwice((change.place, before?.json, change.record?.json))
            }
    }
}
