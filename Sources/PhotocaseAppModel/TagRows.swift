import Foundation
import PhotocaseCore

/// The lines of the categories and the tags (BROWSE-8.2), and the pages of All Tags (TAGMANAGER-1.1).
struct TagRows {
    /// All of them, as a tree.
    private(set) var rows: [PlaceRow] = []
    private(set) var pins: [PlaceRow] = []
    private(set) var tags: [PlaceRow] = []
    private(set) var categories: [PlaceRow] = []
    /// Each line of the tree, one after another.
    private(set) var items: [TagListItem] = []
    /// The same by what tells a category or a tag (`TagPath.key`).
    private(set) var itemsByKey: [[String]: TagListItem] = [:]
    /// Those with one name, by the last part of that.
    private(set) var itemsByName: [String: [TagListItem]] = [:]
    /// All Tags is that of no name.
    private(set) var pages: [[String]: TagPage] = [:]
    private(set) var sameNames = SameNames(title: Place.sameNames.title, text: "", groups: [])

    init(tagList: TagList, hidden: TagSet, items: [PhotoItem], counts: FilterCounts, locale: Locale) {
        // Those of the tag list, categories first, and then those that only photos have.
        var known = Set<[String]>()
        var inside: [[String]: [TagPath]] = [:]
        func add(_ tag: TagPath) {
            guard !hidden.covers(tag), known.insert(tag.key).inserted else { return }
            inside[tag.key.dropLast(), default: []].append(tag)
        }
        let (listed, listedTags) = (TagSet(tagList.categories), TagSet(tagList.tags))
        (tagList.categories + tagList.tags).forEach(add)
        // In the order of the photos, so that of two spellings always the same one is taken.
        var seen = Set<TagPath>()
        let ofPhotos = items.flatMap(\.record.values.tags).filter { seen.insert($0).inserted }
        let withAbove = ofPhotos.flatMap { tag in tag.names.indices.map { TagPath(names: Array(tag.names[...$0])) } }
        let others = withAbove.distinct.filter { !known.contains($0.key) }
        others.inFinderOrder(locale) { $0.name }.forEach(add)

        /// What only photos have is a category where something is in it.
        func isCategory(_ tag: TagPath) -> Bool {
            listed.contains(tag) || inside[tag.key] != nil && !listedTags.contains(tag)
        }
        let styles = tagList.styles
        func row(_ tag: TagPath, detail: String? = nil, withInside: Bool = true) -> PlaceRow {
            let top = tag.key.first.flatMap { styles[$0] }
            let icon = tag.names.count == 1 ? top?.icon : nil
            let count = counts.count(.tag(tag))
            return PlaceRow(
                place: .tag(tag), title: tag.shownName, detail: detail, count: count,
                symbol: icon ?? (isCategory(tag) ? "square.stack" : "tag"), color: top?.color ?? "gray",
                help: text("顯示有「\(tag.title)」的照片"), cover: counts.indices(of: .tag(tag)).first.map { items[$0] },
                inside: withInside ? (inside[tag.key] ?? []).map { row($0) } : [])
        }
        rows = (inside[[]] ?? []).map { row($0) }
        func flat(_ rows: [PlaceRow]) -> [PlaceRow] { rows.flatMap { [$0.alone] + flat($0.inside) } }
        let flatRows = flat(rows)
        let isTag = TagSet(tagList.tags + ofPhotos)
        for row in flatRows {
            guard let tag = row.place.tag else { continue }
            let item = TagListItem(isCategory(tag) ? .category : .tag, tag)
            let key = tag.key
            self.items.append(item)
            itemsByKey[key] = item
            if let name = key.last { itemsByName[name, default: []].append(item) }
            if listed.contains(tag) { categories.append(row) } else if isTag.contains(tag) { tags.append(row) }
        }
        let pinned = tagList.pins.filter { !hidden.covers($0) }
        let pinsByName = Dictionary(grouping: pinned) { $0.key.last }
        pins = pinned.map { pin in
            let hasNamesake = (pinsByName[pin.key.last]?.count ?? 0) > 1
            return row(pin, detail: hasNamesake ? pin.above?.title : nil, withInside: false)
        }
        sameNames = Self.sameNames(of: flatRows, itemsByKey)
        addPage(nil)
    }

    // MARK: - All Tags

    /// Makes the page of a category, or that of all, and those of the categories in it. Gives the line that opens it.
    @discardableResult private mutating func addPage(_ row: PlaceRow?) -> PlaceRow? {
        var (categories, tags): ([PlaceRow], [PlaceRow]) = ([], [])
        for row in row?.inside ?? rows {
            if row.place.tag.flatMap({ itemsByKey[$0.key] })?.kind == .category {
                addPage(row).map { categories.append($0) }
            } else {
                var line = row.alone(detail: nil)
                line.namesakes = row.place.tag.flatMap(namesakes)
                tags.append(line)
            }
        }
        let isEmpty = categories.isEmpty && tags.isEmpty
        guard let row, let tag = row.place.tag else {
            let count = sameNames.groups.count
            pages[[]] = TagPage(
                title: Place.allTags.title, categories: .init(title: text("分類"), rows: categories),
                tags: .init(title: text("不在分類裡的標籤"), rows: tags),
                sameNames: count == 0
                    ? nil
                    : PlaceRow(
                        place: .sameNames, title: Place.sameNames.title, count: count, symbol: "square.on.square",
                        help: text("看有哪些名稱用了不只一次")),
                emptyText: isEmpty
                    ? text("還沒有標籤") + "\n"
                        + text("用標籤可以一次找出散在不同資料夾的照片，例如同一個人或同一個地方的。範本只是開始，加進來以後都能改，不用範本也可以。")
                    : nil)
            return nil
        }
        var numbers = [row.place.pathAbove, text("\(tags.count) 個標籤")].compactMap(\.self)
        if !categories.isEmpty { numbers.append(text("\(categories.count) 個子分類")) }
        numbers.append(text("\(row.count ?? 0) 張照片"))
        pages[tag.key] = TagPage(
            title: row.title, path: row.place.pathAbove, numbers: numbers.joined(separator: " · "),
            photos: PlaceRow(
                place: row.place, title: text("看照片"), count: row.count, symbol: "photo.on.rectangle", help: row.help),
            categories: .init(title: text("子分類"), rows: categories), tags: .init(title: text("標籤"), rows: tags),
            emptyText: isEmpty ? text("這個分類還沒有標籤。") : nil)
        return row.opening(tag, with: categories)
    }

    /// Where else the name of a tag is used (TAGMANAGER-19.1).
    private func namesakes(of tag: TagPath) -> String? {
        let others = itemsByName.namesakes(of: tag)
        if others.isEmpty { return nil }
        return text("其他地方也有「\(tag.shownName)」：\(others.prefix(3).map(\.path.title).joined(separator: text("、")))")
    }

    /// Those of which the name is used more than once (TAGMANAGER-14.1).
    private static func sameNames(of rows: [PlaceRow], _ items: [[String]: TagListItem]) -> SameNames {
        var (order, groups): ([String], [String: [PlaceRow]]) = ([], [:])
        for row in rows {
            guard let tag = row.place.tag, let name = tag.key.last else { continue }
            if groups[name] == nil { order.append(name) }
            let kind = items[tag.key]?.kind ?? .tag
            var line = kind == .category ? row.opening(tag, with: []) : row
            (line.title, line.detail) = (tag.title, kind.title)
            groups[name, default: []].append(line)
        }
        let found = order.compactMap { groups[$0] }.filter { $0.count > 1 }.map(SameNames.Group.init)
        return SameNames(
            title: Place.sameNames.title,
            text: text(
                "名稱一樣的分類和標籤，大小寫、全形半形、簡體繁體不同也算。同一個東西放在兩個地方的話，可以合併成一個；刻意分開的，不用改。"),
            groups: found, emptyText: found.isEmpty ? text("沒有同名的分類或標籤") : nil)
    }
}

extension [String: [TagListItem]] {
    /// The others with the name of a category or a tag, where these are `TagRows.itemsByName`.
    func namesakes(of tag: TagPath) -> [TagListItem] {
        let key = tag.key
        return key.last.flatMap { self[$0] }?.filter { $0.path.key != key } ?? []
    }
}

extension TagListItem.Kind {
    var title: String {
        switch self {
        case .category: text("分類")
        case .tag: text("標籤")
        }
    }
}

extension PlaceRow {
    /// The line without what is inside it, for a place where the tree is not.
    var alone: PlaceRow { alone(detail: place.pathAbove) }

    fileprivate func alone(detail: String?) -> PlaceRow {
        var row = self
        (row.detail, row.cover, row.inside) = (detail, nil, [])
        return row
    }

    /// The line that opens a category in All Tags, instead of the one that shows its photos.
    fileprivate func opening(_ category: TagPath, with inside: [PlaceRow]) -> PlaceRow {
        var row = alone(detail: nil)
        (row.place, row.help, row.inside) = (.category(category), text("打開分類「\(category.title)」"), inside)
        return row
    }
}
