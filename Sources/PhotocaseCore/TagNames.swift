import Foundation

/// Which tags are names of one tag: those that changes in the logs put in each other's place (`tagChanges`), directly
/// or one after another.
struct TagNames {
    /// A tag beside another one: a change put it in the place of that one, or that one in its place.
    private struct Neighbor {
        let tag: TagPath
        let tookThePlace: Bool
        let time: Date
    }

    /// A change to the restricted tags, with all that the logs restrict after it.
    private struct Restriction {
        let time: Date
        let added: TagSet
        let removed: TagSet
        let all: TagSet

        /// Whether it left a tag unrestricted that it, or a category that the tag is in, stopped restricting.
        func tookOff(_ tag: TagPath) -> Bool {
            removed.covers(tag) && !all.covers(tag)
        }
    }

    private var neighbors: [[String]: [Neighbor]] = [:]
    /// The tags that have neighbors, each once.
    private var tags: [TagPath] = []
    private var restrictions: [Restriction] = []

    init(_ logs: DeviceLogs) {
        for line in logs.lines {
            for change in line.tagChanges {
                add(Neighbor(tag: change.to, tookThePlace: true, time: line.time), beside: change.from)
                add(Neighbor(tag: change.from, tookThePlace: false, time: line.time), beside: change.to)
            }
        }
        var all = TagSet([])
        for change in logs.restrictions {
            for tag in change.removed { all.remove(tag) }
            for tag in change.added { all.insert(tag) }
            restrictions.append(
                Restriction(
                    time: change.changed, added: TagSet(change.added), removed: TagSet(change.removed), all: all))
        }
    }

    private mutating func add(_ neighbor: Neighbor, beside tag: TagPath) {
        if neighbors[tag.key] == nil { tags.append(tag) }
        neighbors[tag.key, default: []].append(neighbor)
    }

    /// The names that are restricted beside these restricted tags (LIBRARY-32.1): from each name that is one of them,
    /// or inside one, to each that is not, in both directions, and on from there. A name that a person took off is left
    /// out (LIBRARY-33.2).
    func restrictedBeside(_ restricted: [TagPath]) -> [TagPath] {
        var known = TagSet(restricted)
        var found: [TagPath] = []
        var isComplete = false
        while !isComplete {
            isComplete = true
            for name in tags where known.covers(name) {
                for other in neighbors[name.key, default: []].map(\.tag)
                where !known.covers(other) && !isOff(other, beside: name) {
                    known.insert(other)
                    found.append(other)
                    isComplete = false
                }
            }
        }
        return found
    }

    /// Whether a person took `name` off, itself and not only a category that holds it, after a change put one of the two
    /// in the other's place, and left `other` restricted (LIBRARY-33.2). This ends when a person takes `other` off too,
    /// or when a later change puts `name` in its place. Of two changes at the same time, neither keeps a name off.
    private func isOff(_ name: TagPath, beside other: TagPath) -> Bool {
        let key = name.key
        let changes = neighbors[other.key, default: []].filter { $0.tag.key == key }
        guard let first = changes.map(\.time).min() else { return false }
        var off: Date?
        for restriction in restrictions where restriction.time > first {
            if restriction.tookOff(other) {
                off = nil
            } else if restriction.removed.contains(name), restriction.tookOff(name), restriction.added.covers(other) {
                off = restriction.time
            }
        }
        guard let off else { return false }
        return !changes.contains { $0.tookThePlace && $0.time >= off }
    }

    /// The tags inside a category among `removed` that none of `staying` restricts, and of which one of these restricts
    /// another name (LIBRARY-22.3). Another device can have put more tags there: those are not taken off.
    func leaving(with removed: [TagPath], beside staying: [TagPath]) -> [TagPath] {
        let (removed, staying) = (TagSet(removed), TagSet(staying))
        return tags.filter { tag in
            removed.holds(tag) && !staying.covers(tag)
                && reached(from: tag) { _ in true }.contains(where: staying.covers)
        }
    }

    /// Those of `staying` that are, or hold, another name of one of the tags that are taken off (LIBRARY-22.3).
    func naming(_ removed: [TagPath], among staying: [TagPath]) -> [TagPath] {
        let others = removed.flatMap { reached(from: $0) { _ in true } }.distinct
        return staying.filter { others.contains(where: TagSet([$0]).covers) }
    }

    /// The tags that changes since `time` put in the place of a tag, one after another.
    func replacements(of tag: TagPath, since time: Date = .distantPast) -> [TagPath] {
        reached(from: tag) { $0.tookThePlace && $0.time >= time }
    }

    private func reached(from tag: TagPath, by leads: (Neighbor) -> Bool) -> [TagPath] {
        var known = TagSet([tag])
        var found = [tag]
        var next = 0
        while next < found.count {
            for neighbor in neighbors[found[next].key, default: []]
            where leads(neighbor) && !known.contains(neighbor.tag) {
                known.insert(neighbor.tag)
                found.append(neighbor.tag)
            }
            next += 1
        }
        return Array(found.dropFirst())
    }
}
