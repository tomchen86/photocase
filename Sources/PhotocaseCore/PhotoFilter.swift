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
    /// Asks for the items that a person has given a heart.
    public var favoritesOnly: Bool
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
        favoritesOnly: Bool = false,
        hiddenTags: [TagPath] = []
    ) {
        self.kinds = kinds
        self.formats = formats
        self.minimumRating = minimumRating
        self.requiredTags = requiredTags
        self.requirement = requirement
        self.excludedTags = excludedTags
        self.untaggedOnly = untaggedOnly
        self.favoritesOnly = favoritesOnly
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
            && (!untaggedOnly || item.isUntagged) && (!favoritesOnly || values.isFavorite)
    }
}

extension PhotoItem {
    /// Whether the item is hidden while these restricted tags are: also for a tag of another of its files, or of a photo
    /// that it looks like, unless a person has said that it is not restricted, and where nobody knows its tags.
    func isHidden(by restrictedTags: [TagPath]) -> Bool {
        if restrictedTags.isEmpty { return false }
        if case .unreadable = record { return true }
        func isRestricted(_ tag: TagPath) -> Bool { restrictedTags.contains { tag.isWithin($0) } }
        return record.values.tags.contains(where: isRestricted) || otherTags.contains(where: isRestricted)
            || !record.values.isNotRestricted && lookAlikes.contains { $0.tags.contains(where: isRestricted) }
    }
}

extension TagPath {
    /// Whether this is a category or a tag, or inside it.
    fileprivate func isWithin(_ other: TagPath) -> Bool {
        names.count >= other.names.count && zip(names, other.names).allSatisfy(ComparedText.areSame)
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
    /// An item with a heart.
    case favorite
}

/// How many of the given items each option of a filter finds, whatever else is chosen, and which.
public struct FilterCounts: Sendable {
    /// Whether each of the given items is counted, which a hidden one is not.
    private var isCounted: [Bool]
    // The places of the items that each option finds.
    private var kinds: [PhotoKind: [Int]] = [:]
    private var formats: [String: [Int]] = [:]
    private var ratings: [Int: [Int]] = [:]
    /// By the keys of the tags and categories.
    private var tags: [[String]: [Int]] = [:]
    private var untagged: [Int] = []
    private var favorites: [Int] = []

    /// - Parameter hiddenTags: The library's restricted tags while restricted items are hidden, which are then not
    ///   counted. Empty while they are shown.
    public init(of items: [PhotoItem], hiddenTags: [TagPath] = []) {
        isCounted = [Bool](repeating: false, count: items.count)
        // Most tags come many times. For each, the places in `lists` of its categories and its own.
        var places: [TagPath: [Int]] = [:]
        var placeOfKey: [[String]: Int] = [:]
        var lists: [[Int]] = []
        func findPlaces(of tag: TagPath) -> [Int] {
            let key = tag.key
            let found = key.indices.map { end in
                let place = placeOfKey[Array(key[...end]), default: lists.count]
                if place == lists.count {
                    placeOfKey[Array(key[...end])] = place
                    lists.append([])
                }
                return place
            }
            places[tag] = found
            return found
        }
        for (index, item) in items.enumerated() where !item.isHidden(by: hiddenTags) {
            let values = item.record.values
            isCounted[index] = true
            kinds[item.kind, default: []].append(index)
            formats[item.format, default: []].append(index)
            ratings[values.rating, default: []].append(index)
            if item.isUntagged { untagged.append(index) }
            if values.isFavorite { favorites.append(index) }
            for tag in values.tags {
                // An item counts once, however many of its tags are in a category.
                for place in places[tag] ?? findPlaces(of: tag) where lists[place].last != index {
                    lists[place].append(index)
                }
            }
        }
        tags = placeOfKey.mapValues { lists[$0] }
    }

    /// The same after these of the given items, by their places, got a heart or lost it.
    package func giving(_ hearts: [Int: Bool]) -> FilterCounts {
        var new = self
        let given = hearts.keys.filter { hearts[$0] == true && isCounted[$0] }
        new.favorites = (favorites.filter { hearts[$0] == nil } + given).sorted()
        return new
    }

    public func count(_ option: FilterOption) -> Int {
        lists(of: option).reduce(0) { $0 + $1.count }
    }

    /// How many an option finds among some of the given items.
    package func count(_ option: FilterOption, among included: [Bool]) -> Int {
        lists(of: option).reduce(0) { $0 + $1.count { included[$0] } }
    }

    /// The places, among the given items, of those that an option finds.
    package func indices(of option: FilterOption) -> [Int] {
        lists(of: option).flatMap(\.self)
    }

    /// The formats of the counted items.
    package var knownFormats: [String] { Array(formats.keys) }

    /// No item is in two of them.
    private func lists(of option: FilterOption) -> [[Int]] {
        switch option {
        case .kind(let kind): [kinds[kind] ?? []]
        case .format(let format): [formats[format] ?? []]
        case .minimumRating(let rating): ratings.filter { $0.key >= rating }.map(\.value)
        case .tag(let tag): [tags[tag.key] ?? []]
        case .untagged: [untagged]
        case .favorite: [favorites]
        }
    }

    /// Whether a filter finds each of the given items as `PhotoFilter.matches` does, but for its `hiddenTags`, which are
    /// those of `init`. It asks no item, so it takes no time that a person notices, also with tens of thousands of them.
    package func isFound(by filter: PhotoFilter) -> [Bool] {
        var isFound = isCounted
        func keep(_ options: [FilterOption]) {
            var isKept = [Bool](repeating: false, count: isFound.count)
            for index in options.flatMap(lists).joined() { isKept[index] = isFound[index] }
            isFound = isKept
        }
        let kinds = filter.kinds.map(FilterOption.kind) + filter.formats.map(FilterOption.format)
        if !kinds.isEmpty { keep(kinds) }
        if filter.minimumRating > 0 { keep([.minimumRating(filter.minimumRating)]) }
        let required = filter.requiredTags.map(FilterOption.tag)
        switch filter.requirement {
        case .all: for tag in required { keep([tag]) }
        case .any: if !required.isEmpty { keep(required) }
        }
        for index in filter.excludedTags.flatMap({ indices(of: .tag($0)) }) { isFound[index] = false }
        if filter.untaggedOnly { keep([.untagged]) }
        if filter.favoritesOnly { keep([.favorite]) }
        return isFound
    }
}
