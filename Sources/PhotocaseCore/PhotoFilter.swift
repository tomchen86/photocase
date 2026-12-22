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
        false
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
    /// - Parameter hiddenTags: The library's restricted tags while restricted items are hidden, which are then not
    ///   counted. Empty while they are shown.
    public init(of items: [PhotoItem], hiddenTags: [TagPath] = []) {
    }

    public func count(_ option: FilterOption) -> Int {
        0
    }
}
