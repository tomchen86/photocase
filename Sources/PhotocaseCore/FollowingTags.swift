import Foundation

/// A record that followed the tag list, with the tags that took the place of others in it.
struct FollowedRecord {
    let entry: LoggedRecord
    let tagChanges: [LoggedTagChange]
}

extension UpToDateRecords {
    /// Puts the new path of each tag in its place in every record as it is once the library is up to date. Adds to
    /// `changes` what this changes in the tag files, and only for the photos whose records followed. `made` is each
    /// change with everything it gives a new path in the tag list as it is now.
    ///
    /// Raws and videos follow their photos first. Where one of the `restricted` tags that they have from these changes, they
    /// change as their photos do, and are not among what this returns, and so in no log (RECORDS-60.1).
    mutating func followTags(
        _ made: [(change: TagListChange, moves: [PathMove])], _ restricted: [TagPath], at time: Date,
        into changes: inout RecordChanges
    ) throws -> [FollowedRecord] {
        guard !made.isEmpty else { return [] }
        let ofTags = { (moves: [PathMove]) in PathChanges(moves.filter { !$0.isCategory }) }
        let all = made.map { ofTags($0.moves) }
        let notLogged = made.map { ofTags($0.change.notLogged(of: $0.moves)) }
        // The tags that an earlier line left in a record follow only what is not logged yet.
        var earlier: [Int: TagSet] = [:]
        for line in made.flatMap(\.change.logged) {
            for (entry, photo) in entries(of: line) { earlier[photo] = TagSet(entry.after.tags) }
        }

        var upToDate = changesOfAll()
        let parts = followPhotos(restricted, in: &upToDate)
        let photosOf = Dictionary(grouping: parts, by: \.place).mapValues { $0.map(\.photo) }
        let (before, restricted) = (upToDate, TagSet(restricted))
        var followed: [FollowedRecord] = []
        var changed = parts.filter(\.isChanged).flatMap { [$0.place, $0.photo] }
        for place in places(after: upToDate) {
            guard var record = record(at: place, after: upToDate), !record.record.values.tags.isEmpty else { continue }
            let (old, photos) = (record.record.values.tags, photosOf[place] ?? [])
            let done = ([place] + photos).compactMap(photo).lazy.compactMap { earlier[$0] }.first
            let paths = old.map { tag in
                let changes = done?.contains(tag) == true ? notLogged : all
                let to = changes.reduce(tag as TagPath?) { path, change in path.flatMap { change.follow($0) } }
                return (from: tag, to: to)
            }
            let new = paths.compactMap(\.to).distinct
            guard new != old else { continue }
            changed.append(place)
            let leaders = photos.compactMap { self.record(at: $0, after: before)?.record }
            let ofPhotos = TagSet(leaders.flatMap(\.values.tags).filter(restricted.covers))
            if paths.allSatisfy({ $0.to == $0.from || ofPhotos.contains($0.from) }) {
                let last = time.following(leaders.compactMap(\.changed).max())
                record.record.values.tags = new
                record.record.changed = max(record.record.changed ?? last, last)
                put(record, at: place, in: &upToDate)
            } else if let entry = try edit(place, at: time, in: &upToDate, { $0.tags = new }) {
                let replaced = paths.compactMap { from, to in to.map { LoggedTagChange(from: from, to: $0) } }
                followed.append(FollowedRecord(entry: entry, tagChanges: replaced.filter { $0.from.key != $0.to.key }))
            }
        }
        for photo in changed.compactMap(photo) { changes.add(self.changes(of: photo)) }
        changes.add(changed.compactMap { upToDate.at[$0] })
        return followed
    }

    /// The entries of a line that the logs hold, each with the photo that it is about.
    func entries(of line: LoggedChange) -> [(LoggedRecord, photo: Int)] {
        guard let index = which.stated.lines.firstIndex(where: { $0.id == line.id }) else { return [] }
        return zip(which.stated.lines[index].records, which.stated.photos(ofEntriesIn: index)).map { ($0, $1) }
    }

    /// The places that have a record, by folder, each folder's in the order of its tag file, with those that get their
    /// first one at the end.
    private func places(after changes: RecordChanges) -> [PhotoPath] {
        let new = Dictionary(grouping: changes.at.values.filter { $0.record != nil }.map(\.place), by: \.folder)
        return folders.ordered.flatMap { folder in
            let names = (new[folder.path] ?? []).map(\.filename).filter { folder.tags[$0] == nil }
            return (folder.tags.names + names.inOrder).map(folder.photo)
        }
    }
}

extension [LoggedTagChange] {
    /// Each replacement once, whichever way its tags are written.
    var distinct: [LoggedTagChange] {
        var seen = Set<[[String]]>()
        return filter { seen.insert([$0.from.key, $0.to.key]).inserted }
    }
}
