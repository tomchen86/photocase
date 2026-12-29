import Foundation

/// A restricted category or tag, with the other restricted names that it had.
public struct RestrictedTag: Equatable, Sendable {
    /// Its name now or, where the tag list has it no more, the last one.
    public var tag: TagPath
    /// The names that it had before, in the order of the restricted tags.
    public var oldNames: [TagPath]
    /// Whether the tag list has `tag`.
    public var isInTagList: Bool

    public init(tag: TagPath, oldNames: [TagPath] = [], isInTagList: Bool) {
        self.tag = tag
        self.oldNames = oldNames
        self.isInTagList = isInTagList
    }
}

extension Library {
    /// The other names of a category or a tag, which are restricted once it is (LIBRARY-32.1). Reads the logs, and writes
    /// nothing.
    package func otherNames(of tag: TagPath) throws -> [TagPath] {
        TagNames(try DeviceLogs(in: self)).restrictedBeside([tag])
    }

    /// The restricted tags of this library, one entry for each category or tag, with its old names (LIBRARY-34.1).
    /// Reads the logs, which say which tag took the place of which, and writes nothing.
    public func restrictedTagNames() throws -> [RestrictedTag] {
        let names = rules.restrictedTags.distinct
        let listed = TagSet(tagList.categories + tagList.tags)
        // Also where the tag list has every name: a log that cannot be read could say otherwise.
        let changes = try DeviceLogs(in: self).lines.flatMap { line in
            line.tagChanges.map { (time: line.time, from: $0.from.key, to: $0.to) }
        }
        /// The name that took the place of one, or of the one that did, and so on.
        func last(from name: TagPath) -> TagPath {
            var (last, time) = (name, Date.distantPast)
            var seen = TagSet([name])
            while !listed.contains(last) {
                let later = changes.filter { $0.from == last.key && $0.time >= time && !seen.contains($0.to) }
                guard let latest = later.map(\.time).max(), let change = later.last(where: { $0.time == latest })
                else { break }
                (last, time) = (change.to, latest)
                seen.insert(last)
            }
            return last
        }

        let restricted = TagSet(names)
        /// The names that lead to another restricted one, by the key of that one.
        var leading: [[String]: [TagPath]] = [:]
        for name in names where !listed.contains(name) {
            let last = last(from: name)
            if last.key != name.key, restricted.contains(last) { leading[last.key, default: []].append(name) }
        }
        // One that another name leads to is an entry, wherever it leads itself.
        let old = TagSet(leading.values.joined().filter { leading[$0.key] == nil })
        return names.filter { !old.contains($0) }.map { name in
            RestrictedTag(
                tag: name, oldNames: (leading[name.key] ?? []).filter(old.contains),
                isInTagList: listed.contains(name))
        }
    }
}
