// Filters, and the number of items beside each of their options (`docs/specs/search/spec.md`).

/// What a person chose to narrow down a list. Every condition that is set has to hold.
public struct PhotoFilter: Equatable, Sendable {
    /// Whether an item needs all of the required tags or any of them.
    public enum TagRequirement: String, Sendable, CaseIterable {
        case all, any
    }

    /// The chosen kinds. With `formats`, an item needs one of either.
    public var kinds: Set<PhotoKind>
    /// The chosen formats, named as `PhotoItem.format` names them, such as `jpg`.
    public var formats: Set<String>
    /// The lowest rating, from 1 to 5. 0 asks for none.
    public var minimumRating: Int
    /// Tags that an item needs. A category stands for any tag inside it.
    public var requiredTags: [TagPath]
    public var requirement: TagRequirement
    /// Tags that an item must not have. A category stands for any tag inside it.
    public var excludedTags: [TagPath]
    public var untaggedOnly: Bool
    /// The library's restricted tags (`OrganizingRules.restrictedTags`) while restricted items are hidden. Empty while
    /// they are shown.
    public var hiddenTags: [TagPath]

    public init(
        kinds: Set<PhotoKind> = [],
        formats: Set<String> = [],
        minimumRating: Int = 0,
        requiredTags: [TagPath] = [],
        requirement: TagRequirement = .all,
        excludedTags: [TagPath] = [],
        untaggedOnly: Bool = false,
        hiddenTags: [TagPath] = []
    ) {
        self.kinds = kinds
        self.formats = formats
        self.minimumRating = minimumRating
        self.requiredTags = requiredTags
        self.requirement = requirement
        self.excludedTags = excludedTags
        self.untaggedOnly = untaggedOnly
        self.hiddenTags = hiddenTags
    }

    public func matches(_ item: PhotoItem) -> Bool {
        if item.isHidden(by: hiddenTags) { return false }
        let values = item.record.values
        func has(_ tag: TagPath) -> Bool { values.tags.contains { $0.isWithin(tag) } }
        return (kinds.isEmpty && formats.isEmpty || kinds.contains(item.kind) || formats.contains(item.format))
            && values.rating >= minimumRating
            && (requiredTags.isEmpty
                || (requirement == .all ? requiredTags.allSatisfy(has) : requiredTags.contains(where: has)))
            && !excludedTags.contains(where: has)
            && (!untaggedOnly || item.isUntagged)
    }
}

extension PhotoItem {
    /// Whether the item is hidden while these restricted tags are: also for a tag of another of its files, and where
    /// nobody knows its tags.
    fileprivate func isHidden(by restrictedTags: [TagPath]) -> Bool {
        if restrictedTags.isEmpty { return false }
        if case .unreadable = record { return true }
        func isRestricted(_ tag: TagPath) -> Bool { restrictedTags.contains { tag.isWithin($0) } }
        return record.values.tags.contains(where: isRestricted) || otherTags.contains(where: isRestricted)
    }
}

extension TagPath {
    /// Whether this is a category or a tag, or inside it.
    fileprivate func isWithin(_ other: TagPath) -> Bool {
        names.count >= other.names.count && zip(names, other.names).allSatisfy(TagList.isSameName)
    }
}

/// One thing that a person can choose in a filter.
public enum FilterOption: Hashable, Sendable {
    case kind(PhotoKind)
    case format(String)
    /// This rating or a higher one, from 1 to 5.
    case minimumRating(Int)
    /// A tag, or a category for any tag inside it.
    case tag(TagPath)
    case untagged
}

/// How many of the given items each option of a filter finds, whatever else is chosen.
public struct FilterCounts: Sendable {
    private var kinds: [PhotoKind: Int] = [:]
    private var formats: [String: Int] = [:]
    private var ratings: [Int: Int] = [:]
    /// By the key of each tag and each category.
    private var tags: [[String]: Int] = [:]
    private var untagged = 0

    /// - Parameter hiddenTags: The library's restricted tags while restricted items are hidden, which are then not
    ///   counted. Empty while they are shown.
    public init(of items: [PhotoItem], hiddenTags: [TagPath] = []) {
        for item in items where !item.isHidden(by: hiddenTags) {
            let values = item.record.values
            kinds[item.kind, default: 0] += 1
            formats[item.format, default: 0] += 1
            ratings[values.rating, default: 0] += 1
            if item.isUntagged { untagged += 1 }
            // An item counts once in a category, however many of its tags are in it.
            let keys = values.tags.map(\.key).flatMap { key in key.indices.map { Array(key[...$0]) } }
            for key in Set(keys) { tags[key, default: 0] += 1 }
        }
    }

    public func count(_ option: FilterOption) -> Int {
        switch option {
        case .kind(let kind): kinds[kind] ?? 0
        case .format(let format): formats[format] ?? 0
        case .minimumRating(let rating): ratings.reduce(0) { $1.key >= rating ? $0 + $1.value : $0 }
        case .tag(let tag): tags[tag.key] ?? 0
        case .untagged: untagged
        }
    }
}
