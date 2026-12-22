import Foundation

/// Which tags are names of one tag: those that changes in the logs put in each other's place (`tagChanges`), directly
/// or one after another.
struct TagNames {
    /// `to` took the place of `from`, at the time of the line that says so.
    private struct Link {
        let from: TagPath
        let to: TagPath
        let time: Date
    }

    private let links: [Link]
    private let restrictions: [LoggedRestrictedTags]

    init(_ logs: DeviceLogs) {
        links = logs.lines.flatMap { line in
            line.tagChanges.map { Link(from: $0.from, to: $0.to, time: line.time) }
        }
        restrictions = logs.restrictions
    }

    /// The names that are restricted beside these restricted tags (LIBRARY-32.1): from each name that is one of them,
    /// or inside one, to each that is not, in both directions, and on from there. A name that a person took off is left
    /// out (LIBRARY-33.1).
    func restrictedBeside(_ restricted: [TagPath]) -> [TagPath] {
        var known = TagSet(restricted)
        var found: [TagPath] = []
        var isComplete = false
        while !isComplete {
            isComplete = true
            for link in links {
                for (name, other) in [(link.from, link.to), (link.to, link.from)]
                where known.covers(name) && !known.covers(other) && !isOff(other, beside: name) {
                    known.insert(other)
                    found.append(other)
                    isComplete = false
                }
            }
        }
        return found
    }

    /// Whether a person took `name` off after a change put one of the two in the other's place, and left `other`
    /// restricted (LIBRARY-33.1). This ends when a person takes `other` off too, or when a later change puts `name` in
    /// its place.
    private func isOff(_ name: TagPath, beside other: TagPath) -> Bool {
        let one = TagSet([name])
        let two = TagSet([other])
        let between = links.filter {
            one.contains($0.from) && two.contains($0.to) || two.contains($0.from) && one.contains($0.to)
        }
        guard let first = between.map(\.time).min() else { return false }
        var off: Date?
        for change in restrictions {
            let removed = TagSet(change.removed)
            let added = TagSet(change.added)
            if removed.covers(other), !added.covers(other) {
                off = nil
            } else if change.changed > first, removed.covers(name), !added.covers(name), added.covers(other) {
                off = change.changed
            }
        }
        guard let off else { return false }
        return !between.contains { one.contains($0.to) && $0.time >= off }
    }

    /// Those of `staying` that are, or hold, another name of a tag that is taken off, or of a tag inside a category
    /// that is (LIBRARY-22.2).
    func naming(_ removed: [TagPath], among staying: [TagPath]) -> [TagPath] {
        let removed = TagSet(removed)
        let steps = links.map { ($0.from, $0.to) } + links.map { ($0.to, $0.from) }
        let others = steps.map(\.0).distinct.filter(removed.covers).flatMap { reached(from: $0, by: steps) }
        return staying.filter { tag in
            let tag = TagSet([tag])
            return others.contains(where: tag.covers)
        }
    }

    /// The tags that changes since `time` put in the place of a tag, one after another.
    func replacements(of tag: TagPath, since time: Date) -> [TagPath] {
        reached(from: tag, by: links.filter { $0.time >= time }.map { ($0.from, $0.to) })
    }

    private func reached(from tag: TagPath, by steps: [(from: TagPath, to: TagPath)]) -> [TagPath] {
        var known = TagSet([tag])
        var found = [tag]
        var next = 0
        while next < found.count {
            let current = TagSet([found[next]])
            for step in steps where current.contains(step.from) && !known.contains(step.to) {
                known.insert(step.to)
                found.append(step.to)
            }
            next += 1
        }
        return Array(found.dropFirst())
    }
}
