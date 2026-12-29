import PhotocaseCore

// Which of the shown photos the search text and the conditions find (`docs/specs/filter-bar/spec.md`).
//
// Only the search text takes long, so what it finds is worked out away from the main actor. All else, the photos that the
// conditions leave and every number in a panel, is taken at each moment from the photos that are shown then: a photo that
// is hidden has no part in it (FILTERBAR-9.1).

/// What a person entered to narrow the photos down, until another library is opened.
struct Narrowing {
    /// The last text of the search field that no input method was at work in. This one is looked for.
    private(set) var sought = ""
    private(set) var expression = SearchExpression("")
    /// Whether an input method is at work in the search field.
    var isUnfinished = false
    private(set) var found = FoundByText()

    var conditions = PhotoFilter()

    /// The panel that is open.
    var facet: FilterFacet?
    /// The categories that are unfolded there, by their keys.
    var unfolded: Set<[String]> = []
    /// What stands in its field for finding a tag.
    var tagText = ""

    mutating func look(for text: String) {
        (sought, expression) = (text, SearchExpression(text))
    }

    /// Takes what was found, if it is still what is looked for.
    mutating func take(_ found: FoundByText) {
        if found.text == sought { self.found = found }
    }

    /// Other photos are shown now. A condition on a tag that they do not have is off for good (FILTERBAR-8.1).
    mutating func follow(_ shown: ShownPhotos) {
        found = found.among(shown)
        dropTags { shown.row(of: .tag($0)) == nil }
    }

    // MARK: Conditions

    mutating func set(_ tag: TagPath, _ state: TagChoices.State) {
        let key = tag.key
        dropTags { $0.key == key }
        switch state {
        case .off: break
        case .required: conditions.requiredTags.append(tag)
        case .excluded: conditions.excludedTags.append(tag)
        }
    }

    private mutating func dropTags(where isDropped: (TagPath) -> Bool) {
        conditions.requiredTags.removeAll(where: isDropped)
        conditions.excludedTags.removeAll(where: isDropped)
    }

    // MARK: Words

    /// Those for which something is suggested: the last one where it has a `-`, or else all without one.
    var suggestingWords: [SearchWord] {
        guard !expression.hasSigns, let last = expression.words.last else { return [] }
        return last.isExcluded ? [last] : expression.words.filter { !$0.isExcluded }
    }

    /// The search text without some of its words, and without the white space after each of them.
    func rest(without words: [SearchWord]) -> String {
        var rest = ""
        var place = sought.startIndex
        for range in words.map(\.range) {
            rest += sought[place..<range.lowerBound]
            place = sought[range.upperBound...].firstIndex { !$0.isWhitespace } ?? sought.endIndex
        }
        if place < sought.endIndex { return rest + sought[place...] }
        while rest.last?.isWhitespace == true { rest.removeLast() }
        return rest
    }

    /// Up to eight tags that shown photos have, and folders that are listed (FILTERBAR-10.4).
    /// - Parameters:
    ///   - folders: Those that are listed, in the order of the sidebar.
    ///   - place: The one that is shown.
    func suggestions(in shown: ShownPhotos, _ folders: [NamedPlace], at place: Place?) -> [SearchSuggestion] {
        let words = suggestingWords
        guard let isExcluded = words.first?.isExcluded else { return [] }
        let typed = words.map(\.text).joined(separator: " ")
        let looked = ComparedText(typed)
        let chosen = TagSet(isExcluded ? conditions.excludedTags : conditions.requiredTags)
        /// Those with exactly the typed name first. Those with the same number stay in the order of their lines.
        func found(in lines: [NamedPlace]) -> [(line: NamedPlace, isWhole: Bool)] {
            lines.filter { $0.names.contains(where: looked.isIn) }.map { (line: $0, isWhole: $0.isNamed(typed)) }
                .sorted { $0.isWhole == $1.isWhole ? $0.line.count > $1.line.count : $0.isWhole }
        }
        let tags = found(in: shown.namedTags).filter { tag in
            tag.line.count > 0 && tag.line.place.tag.map(chosen.contains) == false
        }
        let folders = isExcluded ? [] : found(in: folders).filter { $0.line.place != place }
        let folderCount = min(folders.count, max(3, 8 - tags.count))
        let suggested = [tags.prefix(8 - folderCount), folders.prefix(folderCount)]
        let others = suggested.map { $0.filter { !$0.isWhole } }
        // An iPhone has room for about three. The others are out of sight until the line is scrolled.
        let inTurn = (0..<8).flatMap { turn in others.compactMap { $0.dropFirst(turn).first } }
        return (suggested.joined().filter(\.isWhole) + inTurn).map {
            SearchSuggestion($0.line, isExcluded: isExcluded)
        }
    }

    // MARK: The result

    /// - Parameter byText: Whether the search text narrows the place down too.
    func result(in shown: ShownPhotos, byText: Bool = true) -> Narrowed {
        let found = byText ? found : FoundByText()
        guard conditions.isSet || !found.isBlank else { return Narrowed() }
        var isFound = found.photos?.isFound
        if conditions.isSet {
            let meets = shown.counts.isFound(by: conditions)
            isFound = isFound.map { zip($0, meets).map { $0 && $1 } } ?? meets
        }
        let typed = found.isBlank ? nil : text("搜尋「\(found.text.trimmingCharacters(in: .whitespaces))」")
        let wanted = [typed, found.summary, conditions.text()].compactMap(\.self)
        return Narrowed(isFound: isFound, wanted: wanted.joined(separator: "\n"))
    }
}

/// What the grid of each place has.
struct Narrowed {
    /// Whether each of the shown photos is found. Nil where all are.
    var isFound: [Bool]?
    /// What was looked for, in words. Nil while there is neither a search text nor a condition, and empty while nobody
    /// knows yet what a person looks for.
    var wanted: String?

    /// For `搜尋` until the first word is typed and looked for (FILTERBAR-26.1).
    static func nothingYet(_ shown: ShownPhotos) -> Narrowed {
        Narrowed(isFound: [Bool](repeating: false, count: shown.items.count), wanted: "")
    }
}

/// The photos that a search text finds.
struct FoundByText: Sendable {
    var text = ""
    /// What its capsule says, where that is not the text itself.
    var summary: String?
    /// Among which photos it was looked for, and whether each of their `items` is found. Nil where the text finds every
    /// photo.
    var photos: (among: ShownPhotos, isFound: [Bool])?
    /// Whether it was looked for among others, which were shown before.
    private(set) var isOld = false

    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

    init() {}

    /// - Parameter photos: Nil where the text finds every photo.
    init(_ text: String, _ expression: SearchExpression, _ photos: (among: ShownPhotos, isFound: [Bool])?) {
        (self.text, self.photos) = (text, photos)
        let said = expression.summary
        if expression.hasSigns, !said.isEmpty, said != text { summary = said }
    }

    /// Looks for a text, or returns nil once the task is cancelled.
    @concurrent static func look(
        for text: String, _ expression: SearchExpression, among shown: ShownPhotos
    ) async -> FoundByText? {
        var isFound: [Bool] = []
        isFound.reserveCapacity(shown.items.count)
        for item in shown.items {
            if Task.isCancelled { return nil }
            isFound.append(expression.matches(item))
        }
        return FoundByText(text, expression, (shown, isFound))
    }

    /// The same among other photos: until the text is looked for there, it finds those that it found before.
    func among(_ shown: ShownPhotos) -> FoundByText {
        guard let photos, photos.among !== shown else { return self }
        var isFound = [Bool](repeating: false, count: shown.items.count)
        for (item, wasFound) in zip(photos.among.items, photos.isFound) where wasFound {
            if let index = shown.index(of: item.photo) { isFound[index] = true }
        }
        var new = self
        (new.photos, new.isOld) = ((shown, isFound), true)
        return new
    }
}

/// A category or a tag of All Tags, or a folder of the sidebar, for finding it by its name.
struct NamedPlace: Sendable {
    let place: Place
    /// How many shown photos it has.
    let count: Int
    let symbol: String
    /// Where a text is looked for: in the name of a folder, and in that of a tag and of the categories that it is in.
    let names: [ComparedText]

    /// Those of a line and of the lines inside it, in their order.
    static func all(in row: PlaceRow) -> [NamedPlace] {
        let names = row.place.tag == nil ? row.place.names.suffix(1) : row.place.names
        return [
            NamedPlace(
                place: row.place, count: row.count ?? 0, symbol: row.symbol, names: names.map(ComparedText.init))
        ] + row.inside.flatMap(all)
    }

    func isNamed(_ name: String) -> Bool { TagList.isSameName(place.names.last ?? "", name) }
}

extension SearchSuggestion {
    fileprivate init(_ found: NamedPlace, isExcluded: Bool) {
        let path = TagPath(names: found.place.names).title
        if case .folder = found.place {
            self.init(place: found.place, title: path, symbol: found.symbol, spokenTitle: text("資料夾 \(path)"))
        } else {
            let title = isExcluded ? text("不含 \(path)") : path
            self.init(
                place: found.place, isExcluded: isExcluded, title: title, symbol: isExcluded ? "nosign" : "tag",
                spokenTitle: title)
        }
    }
}
