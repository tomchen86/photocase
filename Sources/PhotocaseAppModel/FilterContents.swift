import PhotocaseCore

// What the row above the grid and its panels say (`docs/specs/filter-bar/spec.md`).

extension PhotoFilter {
    /// Whether a person set anything. All of the required tags or any of them is no condition of its own.
    var isSet: Bool {
        var unset = PhotoFilter()
        unset.requirement = requirement
        return self != unset
    }

    /// What is set in a capsule, or nil.
    func text(of facet: FilterFacet) -> String? {
        switch facet {
        case .kind:
            let names =
                PhotoKind.allCases.filter(kinds.contains).map(\.title) + formats.sorted().map { $0.uppercased() }
            return names.isEmpty ? nil : names.joined(separator: text("或"))
        case .rating: return minimumRating > 0 ? Self.text(ofRating: minimumRating) : nil
        case .tags: return textOfTags
        case .other:
            let parts = [favoritesOnly ? text("喜好項目") : nil, untaggedOnly ? text("沒有標籤的") : nil].compactMap(\.self)
            return parts.isEmpty ? nil : parts.joined(separator: "，")
        }
    }

    private var textOfTags: String? {
        let (required, excluded) = (requiredTags.map(\.ownName), excludedTags.map(\.ownName))
        let count = required.count + excluded.count
        if count > 2 { return text("\(count) 個標籤") }
        var parts: [String] = []
        if !required.isEmpty { parts.append(required.joined(separator: requirement == .all ? text("和") : text("或"))) }
        if !excluded.isEmpty { parts.append(text("不含\(excluded.joined(separator: "、"))")) }
        return parts.isEmpty ? nil : parts.joined(separator: "，")
    }

    /// What is set in all capsules, or nil.
    func text(namesTags: Bool = true) -> String? {
        let texts = FilterFacet.allCases.filter { namesTags || $0 != .tags }.compactMap(text(of:))
        return texts.isEmpty ? nil : texts.joined(separator: "；")
    }

    fileprivate static func text(ofRating rating: Int) -> String {
        rating == 5 ? PhotocaseAppModel.text("5 星") : PhotocaseAppModel.text("\(rating) 星以上")
    }

    private func text(_ key: String.LocalizationValue) -> String { PhotocaseAppModel.text(key) }
}

extension PhotoKind {
    fileprivate var title: String {
        switch self {
        case .photo: text("照片")
        case .animated: text("動圖")
        case .video: text("影片")
        case .raw: "RAW"
        }
    }
}

extension TagPath {
    fileprivate var ownName: String { names.last ?? "" }
}

extension FilterFacet {
    fileprivate var title: String {
        switch self {
        case .kind: text("種類")
        case .rating: text("星等")
        case .tags: text("標籤")
        case .other: text("其他")
        }
    }

    fileprivate var help: String {
        switch self {
        case .kind: text("依種類和格式篩選，例如影片，或 JPG、PNG 這些格式")
        case .rating: text("只看幾星以上的")
        case .tags: text("選要有的標籤或分類，也可以選不要有的")
        case .other: text("只看喜好項目或沒有標籤的，或是隱藏私密照片")
        }
    }
}

// MARK: - The row

extension FilterBar {
    /// - Parameter count: How many photos the grid has.
    init(_ narrowing: Narrowing, count: Int) {
        let conditions = narrowing.conditions
        self.init(
            expression: Expression(narrowing.expression),
            capsules: FilterFacet.allCases.map { facet in
                let said = conditions.text(of: facet)
                return Capsule(facet: facet, title: said ?? facet.title, isMarked: said != nil, help: facet.help)
            },
            count: conditions.isSet ? numberOfPhotos(count) : nil)
    }
}

extension FilterBar.Expression {
    /// Nil for a plain one.
    fileprivate init?(_ expression: SearchExpression) {
        guard expression.hasSigns else { return nil }
        let examples = SearchExample.all.map { "\n\($0.text)：\($0.meaning)" }.joined()
        let help = PhotocaseAppModel.text("搜尋列的條件。例如：") + examples
        if let mistake = expression.problems.first(where: { !$0.isUnfinished }) {
            self.init(text: mistake.explanation, state: .mistake, help: help)
        } else if expression.summary.isEmpty {
            self.init(text: expression.problems.first?.explanation ?? "", state: .unfinished, help: help)
        } else {
            self.init(text: expression.summary, state: .marked, help: help)
        }
    }
}

extension SearchExample {
    /// The same in every library, so that they tell nothing of its tags (FILTERBAR-18.1).
    static var all: [SearchExample] {
        [
            SearchExample(text: "京都 夜景", meaning: PhotocaseAppModel.text("有京都，也有夜景")),
            SearchExample(text: "京都 OR 大阪", meaning: PhotocaseAppModel.text("有京都，或有大阪")),
            SearchExample(text: "京都 -人物", meaning: PhotocaseAppModel.text("有京都、沒有人物")),
            SearchExample(text: "(京都 OR 大阪) -人物", meaning: PhotocaseAppModel.text("有京都或大阪、沒有人物")),
        ]
    }
}

// MARK: - The panels

extension FilterPanel {
    /// - Parameter isThere: Whether each of the shown photos is one of the place that the search text finds.
    init(_ facet: FilterFacet, _ narrowing: Narrowing, in shown: ShownPhotos, isThere: [Bool]) {
        let conditions = narrowing.conditions
        func option(_ option: FilterOption, _ title: String, isChosen: Bool) -> Option {
            Option(option: option, title: title, count: shown.counts.count(option, among: isThere), isChosen: isChosen)
        }
        self.init(facet: facet)
        switch facet {
        case .kind:
            let kinds = PhotoKind.allCases.map {
                option(.kind($0), $0.title, isChosen: conditions.kinds.contains($0))
            }
            let formats = conditions.formats.union(shown.counts.knownFormats).sorted().map {
                option(.format($0), $0.uppercased(), isChosen: conditions.formats.contains($0))
            }
            // Those with the same number stay in the order of their names.
            groups = [
                Group(title: text("種類"), options: kinds),
                Group(title: text("格式"), options: formats.sorted { $0.count ?? 0 > $1.count ?? 0 }),
            ].map { group in
                Group(title: group.title, options: group.options.filter { $0.count != 0 || $0.isChosen })
            }.filter { !$0.options.isEmpty }
            footer = text("種類和格式選好幾個，是「或」：例如選「影片」和「PNG」，就是影片或 PNG。")
        case .rating:
            let options = (1...5).map {
                option(.minimumRating($0), PhotoFilter.text(ofRating: $0), isChosen: conditions.minimumRating == $0)
            }
            groups = [Group(title: facet.title, options: options)]
        case .tags:
            tags = TagChoices(narrowing, in: shown, isThere: isThere)
            footer = text(
                "點一下 ✓ 要有，再點一下 ✕ 不要有，第三下取消。分類點名稱是展開或收合，點前面的框才是選（分類裡的任何一個標籤）。右邊的數字是有幾張照片，分類名稱旁邊的是裡面選了幾個。")
        case .other:
            groups = [
                Group(
                    title: facet.title,
                    options: [
                        option(.favorite, text("只看喜好項目"), isChosen: conditions.favoritesOnly),
                        option(.untagged, text("只看沒有標籤的"), isChosen: conditions.untaggedOnly),
                    ])
            ]
            switches = [.hideRestricted]
        }
    }
}

extension TagChoices {
    fileprivate init(_ narrowing: Narrowing, in shown: ShownPhotos, isThere: [Bool]) {
        let conditions = narrowing.conditions
        let (required, excluded) = (TagSet(conditions.requiredTags), TagSet(conditions.excludedTags))
        /// Only those that have a photo there, or are chosen, or have a chosen one inside.
        func chosenOrThere(_ rows: [PlaceRow]) -> [Line] {
            rows.compactMap { row in
                guard case .tag(let tag) = row.place else { return nil }
                let state: State = required.contains(tag) ? .required : excluded.contains(tag) ? .excluded : .off
                let inside = chosenOrThere(row.inside)
                let chosenInside = inside.reduce(0) { $0 + $1.chosenInside + ($1.state == .off ? 0 : 1) }
                let count = shown.counts.count(.tag(tag), among: isThere)
                guard count > 0 || state != .off || chosenInside > 0 else { return nil }
                return Line(
                    tag: tag, title: row.title, count: count, symbol: row.symbol, color: row.color, state: state,
                    stateText: state.text, help: state.help(tag.title, isCategory: !row.inside.isEmpty),
                    chosenInside: chosenInside, isOpen: !inside.isEmpty && narrowing.unfolded.contains(tag.key),
                    inside: inside)
            }
        }
        let tree = chosenOrThere(shown.allTags)
        let typed = narrowing.tagText.trimmingCharacters(in: .whitespaces)
        self.init(
            searchText: narrowing.tagText, requirement: conditions.requirement,
            requirements: [
                SortMenu.Choice(.all, title: text("全部都有")), SortMenu.Choice(.any, title: text("有其中一個")),
            ],
            canChooseRequirement: conditions.requiredTags.count > 1,
            lines: typed.isEmpty ? tree : Self.lines(of: tree, named: ComparedText(typed)))
        if lines.isEmpty { emptyText = typed.isEmpty ? text("這裡的照片還沒有標籤。") : text("找不到「\(typed)」") }
    }

    /// Those whose own name has a text, one after another, by their paths.
    private static func lines(of tree: [Line], named name: ComparedText) -> [Line] {
        tree.flatMap { line in
            var alone = line
            (alone.title, alone.isOpen, alone.inside) = (line.tag.title, false, [])
            return (name.isIn(ComparedText(line.tag.ownName)) ? [alone] : []) + lines(of: line.inside, named: name)
        }
    }

    /// The line of a tag that is listed.
    func line(_ tag: TagPath) -> Line? {
        func find(_ lines: [Line]) -> Line? { lines.lazy.compactMap { $0.tag == tag ? $0 : find($0.inside) }.first }
        return find(lines)
    }
}

extension TagChoices.State {
    var next: TagChoices.State {
        switch self {
        case .off: .required
        case .required: .excluded
        case .excluded: .off
        }
    }

    fileprivate var text: String {
        switch self {
        case .off: PhotocaseAppModel.text("不管")
        case .required: PhotocaseAppModel.text("要有")
        case .excluded: PhotocaseAppModel.text("不要有")
        }
    }

    /// What a press on the box does.
    fileprivate func help(_ tag: String, isCategory: Bool) -> String {
        switch self {
        case .off where isCategory: PhotocaseAppModel.text("點一下：要有「\(tag)」分類裡任何一個標籤")
        case .off: PhotocaseAppModel.text("點一下：要有「\(tag)」")
        case .required: PhotocaseAppModel.text("現在是要有；再點一下：不要有「\(tag)」")
        case .excluded: PhotocaseAppModel.text("現在是不要有；再點一下：取消")
        }
    }
}
