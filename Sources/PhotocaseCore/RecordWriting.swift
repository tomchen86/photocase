import Synchronization

extension UpToDateRecords {
    /// Makes changes in the tag files, those of one folder at once where that can be. The record that goes from a place is
    /// at its photo's own place first, so a write that fails never takes the only one. `progress` is told how many records
    /// are written, before the first tag file and after each.
    func write(
        _ changes: RecordChanges, in library: Library, progress: (@Sendable (RefreshProgress) -> Void)? = nil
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
        var made: [(place: PhotoPath, before: StoredRecord?, after: StoredRecord?)] = []
        defer { for change in made { library.changesMade.add(change.place, change.before, change.after) } }
        do {
            for (write, changes) in writes.sorted(by: { ($0.key.round, $0.key.folder) < ($1.key.round, $1.key.folder) })
            {
                guard let folder = folders.folders[write.folder] else { continue }
                let changes = changes.inOrder(of: \.place.filename)
                let old = changes.map { (name: $0.place.filename, record: folder.tags[$0.place.filename]) }
                done.append((folder, old))
                for change in changes { folder.tags[change.place.filename] = change.record }
                try folder.tags.writeIfChanged(in: library, folder: folder.path)
                made += zip(changes, old).map { ($0.place, $1.record, $0.record) }
                written.done += changes.count { $0.record != nil }
                progress?(written)
            }
        } catch {
            // Photos that exchanged their places cannot all have their records there first.
            let isExchange = changes.at.values.contains { change in
                first(before: change, in: changes).map { (rounds[$0] ?? 0) > (rounds[change.place] ?? 0) } ?? false
            }
            // What is taken back does not count as made: the next look makes it once more.
            if isExchange { made = [] }
            for (folder, old) in isExchange ? done.dropLast().reversed() : [] {
                for (name, record) in old { folder.tags[name] = record }
                try? folder.tags.writeIfChanged(in: library, folder: folder.path)
            }
            throw error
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

extension PhotoFolders {
    /// Has the records that the tag files would get, without writing them.
    func withhold(_ changes: RecordChanges) {
        for change in changes.at.values {
            guard let folder = folders[change.place.folder] else { continue }
            folder.withheld[change.place.filename] = .some(folder.tags[change.place.filename])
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
/// this.
final class ChangesMade: Sendable {
    /// By what tells a change: its place, and the record from before and after. Kept as they are, the records would take as
    /// much memory as the tag files.
    private let times = Mutex<[Int: Int]>([:])

    private static func number(_ place: PhotoPath, _ before: StoredRecord?, _ after: StoredRecord?) -> Int {
        var hasher = Hasher()
        hasher.combine(place)
        hasher.combine(before?.json.line)
        hasher.combine(after?.json.line)
        return hasher.finalize()
    }

    func add(_ place: PhotoPath, _ before: StoredRecord?, _ after: StoredRecord?) {
        let number = Self.number(place, before, after)
        times.withLock { $0[number, default: 0] += 1 }
    }

    /// Whether there are changes, and each of them was made twice already (RECORDS-43.1).
    func hasTwice(_ changes: RecordChanges, in folders: PhotoFolders) -> Bool {
        let times = times.withLock { $0 }
        return !changes.at.isEmpty
            && changes.at.values.allSatisfy { change in
                let before = folders.folders[change.place.folder]?.tags[change.place.filename]
                return !times.isEmpty && times[Self.number(change.place, before, change.record), default: 0] > 1
            }
    }
}
