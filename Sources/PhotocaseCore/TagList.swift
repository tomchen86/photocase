import Foundation
import Synchronization

/// A library's categories and tags, and its pins. Changing a tag list changes no file: `Library.save(_:)` writes it,
/// and a tag list carries what was renamed, moved, merged, and deleted in it, which a save applies once.
/// A path given to name a category or a tag finds it however its names are written (`類型|cosplay` finds
/// `類型|Cosplay`).
public struct TagList: Sendable {
    /// The top level, held as a category without a name. Its unrecognized fields are those at the top of the file.
    var root = CategoryNode(name: "")
    /// The list of pins as it was set or read, each as it was written; nil when the library has no list of pins.
    var pinned: [TagPath]?
    /// What was renamed, moved, merged, and deleted in this tag list, in order, since it was read or saved.
    var changes: [TagListChange] = []

    /// An empty tag list.
    public init() {}

    init(root: CategoryNode, pinned: [TagPath]?) {
        self.root = root
        self.pinned = pinned
    }

    // MARK: - Reading

    /// Every category, at every depth, in the tag list's order.
    public var categories: [TagPath] {
        items.compactMap { $0.kind == .category ? $0.path : nil }
    }

    /// Every tag, at every depth, in the tag list's order.
    public var tags: [TagPath] {
        items.compactMap { $0.kind == .tag ? $0.path : nil }
    }

    /// The pinned categories and tags, in order, each by the names it has in the tag list. Without a list of pins,
    /// the top-level categories.
    public var pins: [TagPath] {
        guard let pinned else {
            return root.categories.map { TagPath(names: [$0.name]) }
        }
        var seen = Set<[String]>()
        var result: [TagPath] = []
        for pin in pinned {
            guard let found = find(pin) else { continue }
            let names = self.names(of: found)
            if seen.insert(Names.keys(names)).inserted {
                result.append(TagPath(names: names))
            }
        }
        return result
    }

    /// The colour and the icon of a top-level category. Neither for anything else.
    public func style(of category: TagPath) -> CategoryStyle {
        guard case .category(let index) = find(category), index.count == 1 else {
            return CategoryStyle(color: nil, icon: nil)
        }
        let node = root.categories[index[0]]
        return CategoryStyle(color: node.color, icon: node.icon)
    }

    /// Every group of categories and tags that share a name.
    public var sameNameGroups: [[TagListItem]] {
        var order: [String] = []
        var groups: [String: [TagListItem]] = [:]
        for item in items {
            let key = Names.key(item.path.names.last ?? "")
            if groups[key] == nil {
                order.append(key)
            }
            groups[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let group = groups[key], group.count > 1 else { return nil }
            return group
        }
    }

    /// Whether two names count as the same name.
    public static func isSameName(_ one: String, _ other: String) -> Bool {
        Names.key(one) == Names.key(other)
    }

    // MARK: - Changing

    /// Adds a category to a category, or at the top level when `parent` is nil.
    @discardableResult
    public mutating func addCategory(_ name: String, in parent: TagPath?) throws -> TagListReport {
        try add(.category, name, in: parent)
    }

    /// Adds a tag to a category, or at the top level when `parent` is nil.
    @discardableResult
    public mutating func addTag(_ name: String, in parent: TagPath?) throws -> TagListReport {
        try add(.tag, name, in: parent)
    }

    /// Gives a category or a tag another name.
    @discardableResult
    public mutating func rename(_ item: TagPath, to name: String) throws -> TagListReport {
        let name = try Names.valid(name)
        guard let found = find(item) else { throw TagListError.notInTagList(item) }
        let parentIndex = found.parentIndex
        let parentNames = names(ofCategory: parentIndex)
        let parent = node(at: parentIndex)
        let oldNames = names(of: found)
        try Self.checkFree(
            name, as: found.kind, in: parent, at: parentNames, moving: TagPath(names: oldNames), except: found)
        let newNames = parentNames + [name]
        var moves: [PathMove] = []
        var tagChanges: [TagChange] = []
        switch found {
        case .tag(_, let index):
            update(at: parentIndex) { $0.tags[index] = name }
            moves = [PathMove(from: oldNames, to: newNames)]
            tagChanges = [TagChange(from: TagPath(names: oldNames), to: TagPath(names: newNames))]
        case .category(let index):
            (moves, tagChanges) = Self.subtreeMoves(of: node(at: index), from: oldNames, to: newNames)
            update(at: index) { $0.name = name }
        }
        if oldNames != newNames {
            record(moves)
        } else {
            tagChanges = []
        }
        return TagListReport(
            sameNameElsewhere: sameName(as: name, except: TagListItem(found.kind, TagPath(names: newNames))),
            tagChanges: tagChanges
        )
    }

    /// Moves a category or a tag into a category, or to the top level when `parent` is nil.
    @discardableResult
    public mutating func move(_ item: TagPath, to parent: TagPath?) throws -> TagListReport {
        guard let found = find(item) else { throw TagListError.notInTagList(item) }
        let targetIndex = try categoryIndex(parent)
        if case .category(let index) = found, targetIndex.starts(with: index) {
            throw TagListError.insideItself
        }
        guard found.parentIndex != targetIndex else { return TagListReport() }
        let oldNames = names(of: found)
        let name = oldNames[oldNames.count - 1]
        let targetNames = names(ofCategory: targetIndex)
        try Self.checkFree(
            name, as: found.kind, in: node(at: targetIndex), at: targetNames, moving: TagPath(names: oldNames),
            except: nil)
        let newNames = targetNames + [name]
        var moves: [PathMove]
        var tagChanges: [TagChange]
        switch found {
        case .tag(let parentIndex, let index):
            update(at: parentIndex) { _ = $0.tags.remove(at: index) }
            update(at: targetIndex) { $0.tags.append(name) }
            moves = [PathMove(from: oldNames, to: newNames)]
            tagChanges = [TagChange(from: TagPath(names: oldNames), to: TagPath(names: newNames))]
        case .category(let index):
            var moved = removeCategory(at: index)
            moved.color = nil
            moved.icon = nil
            (moves, tagChanges) = Self.subtreeMoves(of: moved, from: oldNames, to: newNames)
            let newTargetIndex = try categoryIndex(targetNames.isEmpty ? nil : TagPath(names: targetNames))
            update(at: newTargetIndex) { $0.categories.append(moved) }
        }
        record(moves)
        return TagListReport(
            sameNameElsewhere: sameName(as: name, except: TagListItem(found.kind, TagPath(names: newNames))),
            tagChanges: tagChanges
        )
    }

    /// Merges a tag into another tag, or a category and everything in it into another category. The target keeps its
    /// name, colour, and icon.
    @discardableResult
    public mutating func merge(_ item: TagPath, into target: TagPath) throws -> TagListReport {
        guard let source = find(item) else { throw TagListError.notInTagList(item) }
        guard let destination = find(target) else { throw TagListError.notInTagList(target) }
        let sourceNames = names(of: source)
        let destinationNames = names(of: destination)
        switch (source, destination) {
        case (.tag(let parentIndex, let index), .tag):
            guard sourceNames != destinationNames else { return TagListReport() }
            update(at: parentIndex) { _ = $0.tags.remove(at: index) }
            record([PathMove(from: sourceNames, to: destinationNames)])
            return TagListReport(
                tagChanges: [TagChange(from: TagPath(names: sourceNames), to: TagPath(names: destinationNames))]
            )
        case (.category(let sourceIndex), .category(let destinationIndex)):
            if sourceIndex.starts(with: destinationIndex) || destinationIndex.starts(with: sourceIndex) {
                throw TagListError.insideItself
            }
            var changed = self
            let merged = changed.removeCategory(at: sourceIndex)
            let newDestinationIndex = try changed.categoryIndex(TagPath(names: destinationNames))
            var moves = [PathMove(from: sourceNames, to: destinationNames, isCategory: true)]
            var tagChanges: [TagChange] = []
            try changed.update(at: newDestinationIndex) { into in
                try Self.mergeContents(
                    of: merged,
                    at: sourceNames,
                    into: &into,
                    at: destinationNames,
                    moves: &moves,
                    tagChanges: &tagChanges
                )
            }
            self = changed
            record(moves)
            return TagListReport(tagChanges: tagChanges)
        default:
            throw TagListError.differentKinds
        }
    }

    /// Deletes a tag, or a category and everything in it.
    @discardableResult
    public mutating func delete(_ item: TagPath) throws -> TagListReport {
        guard let found = find(item) else { throw TagListError.notInTagList(item) }
        let oldNames = names(of: found)
        let moves: [PathMove]
        let tagChanges: [TagChange]
        switch found {
        case .tag(let parentIndex, let index):
            update(at: parentIndex) { _ = $0.tags.remove(at: index) }
            moves = [PathMove(from: oldNames, to: nil)]
            tagChanges = [TagChange(from: TagPath(names: oldNames), to: nil)]
        case .category(let index):
            let removed = removeCategory(at: index)
            (moves, tagChanges) = Self.subtreeMoves(of: removed, from: oldNames, to: nil)
        }
        record(moves)
        return TagListReport(tagChanges: tagChanges)
    }

    /// Replaces the list of pins. An empty list pins nothing. One that is named twice is pinned once.
    public mutating func setPins(_ pins: [TagPath]) throws {
        var seen = Set<[String]>()
        var result: [TagPath] = []
        for pin in pins {
            guard let found = find(pin) else { throw TagListError.notInTagList(pin) }
            let names = self.names(of: found)
            if seen.insert(Names.keys(names)).inserted {
                result.append(TagPath(names: names))
            }
        }
        pinned = result
    }

    /// Gives a top-level category a colour and an icon.
    public mutating func setStyle(_ style: CategoryStyle, of category: TagPath) throws {
        guard let found = find(category) else { throw TagListError.notInTagList(category) }
        guard case .category(let index) = found, index.count == 1 else {
            throw TagListError.notATopLevelCategory(TagPath(names: names(of: found)))
        }
        root.categories[index[0]].color = style.color
        root.categories[index[0]].icon = style.icon
    }
}

// MARK: - The tree

/// A category, or the top level of a tag list, and what it holds.
struct CategoryNode: Sendable, Equatable {
    var name: String
    var color: String?
    var icon: String?
    var tags: [String] = []
    var categories: [CategoryNode] = []
    /// The fields the core does not recognize, as the file had them.
    var extras = JSONObject()
}

/// Where a category or a tag is in the tree: indices into `categories`, from the top level down.
enum Location {
    case category([Int])
    case tag(parent: [Int], index: Int)

    var kind: TagListItem.Kind {
        switch self {
        case .category: .category
        case .tag: .tag
        }
    }

    var parentIndex: [Int] {
        switch self {
        case .category(let index): Array(index.dropLast())
        case .tag(let parent, _): parent
        }
    }
}

/// One category or tag that a change gave a new path, or none when it was deleted.
struct PathMove: Sendable {
    var from: [String]
    var to: [String]?
    var isCategory = false
}

/// Resolve a batch of moves against its original names. Build the table once for all photos in a save.
struct PathChanges {
    private var table: [[String]: [String]?] = [:]

    init(_ moves: [PathMove]) {
        for move in moves {
            let key = Names.keys(move.from)
            if table[key] == nil { table[key] = move.to }
        }
    }

    func follow(_ paths: [TagPath]) -> (paths: [TagPath], followed: Bool) {
        var followed = false
        var result: [TagPath] = []
        for path in paths {
            if let to = table[path.key] {
                followed = true
                if let to { result.append(TagPath(names: to)) }
            } else {
                result.append(path)
            }
        }
        return followed ? (result.distinct, true) : (paths, false)
    }
}

/// One change to a tag list that the restricted tags follow, at most once, whichever library value saves it.
final class TagListChange: Sendable {
    let moves: [PathMove]
    enum State {
        case pending
        case logged(LoggedChange)
        case applied
    }

    private let state = Mutex<State>(.pending)

    init(moves: [PathMove]) {
        self.moves = moves
    }

    var progress: State { state.withLock { $0 } }

    func didLog(_ change: LoggedChange) {
        state.withLock { $0 = .logged(change) }
    }

    func markApplied() {
        state.withLock { $0 = .applied }
    }
}

extension TagList {
    /// Every category and tag, in the tag list's order: a category's tags, then each of its categories followed by
    /// what that one holds.
    var items: [TagListItem] {
        var result: [TagListItem] = []
        func visit(_ node: CategoryNode, _ path: [String]) {
            for tag in node.tags {
                result.append(TagListItem(.tag, TagPath(names: path + [tag])))
            }
            for category in node.categories {
                let names = path + [category.name]
                result.append(TagListItem(.category, TagPath(names: names)))
                visit(category, names)
            }
        }
        visit(root, [])
        return result
    }

    /// The category or the tag that a path names, however its names are written.
    func find(_ path: TagPath) -> Location? {
        guard !path.names.isEmpty else { return nil }
        var index: [Int] = []
        var node = root
        for (offset, name) in path.names.enumerated() {
            let key = Names.key(name)
            let category = node.categories.firstIndex { Names.key($0.name) == key }
            if offset == path.names.count - 1 {
                if let category {
                    return .category(index + [category])
                }
                if let tag = node.tags.firstIndex(where: { Names.key($0) == key }) {
                    return .tag(parent: index, index: tag)
                }
                return nil
            }
            guard let category else { return nil }
            index.append(category)
            node = node.categories[category]
        }
        return nil
    }

    /// The category a change puts something in: the top level for nil.
    func categoryIndex(_ path: TagPath?) throws -> [Int] {
        guard let path else { return [] }
        switch find(path) {
        case .category(let index): return index
        case .tag(let parent, let index):
            throw TagListError.tagHoldsNothing(
                TagPath(names: names(ofCategory: parent) + [node(at: parent).tags[index]]))
        case nil: throw TagListError.notInTagList(path)
        }
    }

    func node(at index: [Int]) -> CategoryNode {
        var node = root
        for offset in index {
            node = node.categories[offset]
        }
        return node
    }

    mutating func update<Result>(at index: [Int], _ body: (inout CategoryNode) throws -> Result) rethrows -> Result {
        try Self.update(&root, at: index[...], body)
    }

    private static func update<Result>(
        _ node: inout CategoryNode,
        at index: ArraySlice<Int>,
        _ body: (inout CategoryNode) throws -> Result
    ) rethrows -> Result {
        guard let first = index.first else { return try body(&node) }
        return try update(&node.categories[first], at: index.dropFirst(), body)
    }

    mutating func removeCategory(at index: [Int]) -> CategoryNode {
        update(at: Array(index.dropLast())) { $0.categories.remove(at: index[index.count - 1]) }
    }

    /// The names of a category, as the tag list has them.
    func names(ofCategory index: [Int]) -> [String] {
        var names: [String] = []
        var node = root
        for offset in index {
            node = node.categories[offset]
            names.append(node.name)
        }
        return names
    }

    /// The names of a category or a tag, as the tag list has them.
    func names(of location: Location) -> [String] {
        switch location {
        case .category(let index): names(ofCategory: index)
        case .tag(let parent, let index): names(ofCategory: parent) + [node(at: parent).tags[index]]
        }
    }

    /// Every category and tag with this name, except one.
    func sameName(as name: String, except item: TagListItem) -> [TagListItem] {
        let key = Names.key(name)
        return items.filter { $0 != item && Names.key($0.path.names.last ?? "") == key }
    }

    mutating func add(_ kind: TagListItem.Kind, _ name: String, in parent: TagPath?) throws -> TagListReport {
        let name = try Names.valid(name)
        let parentIndex = try categoryIndex(parent)
        let parentNames = names(ofCategory: parentIndex)
        try Self.checkFree(name, as: kind, in: node(at: parentIndex), at: parentNames, moving: nil, except: nil)
        update(at: parentIndex) { node in
            switch kind {
            case .tag: node.tags.append(name)
            case .category: node.categories.append(CategoryNode(name: name))
            }
        }
        return TagListReport(
            sameNameElsewhere: sameName(as: name, except: TagListItem(kind, TagPath(names: parentNames + [name])))
        )
    }

    /// Refuses a name that a category or a tag of `parent` already has, other than the one at `self`.
    static func checkFree(
        _ name: String,
        as kind: TagListItem.Kind,
        in parent: CategoryNode,
        at parentNames: [String],
        moving item: TagPath?,
        except location: Location?
    ) throws {
        let key = Names.key(name)
        var ownCategory: Int?
        var ownTag: Int?
        switch location {
        case .category(let index): ownCategory = index.last
        case .tag(_, let index): ownTag = index
        case nil: break
        }
        for (offset, category) in parent.categories.enumerated() where offset != ownCategory {
            guard Names.key(category.name) == key else { continue }
            let path = TagPath(names: parentNames + [category.name])
            if kind == .category {
                throw TagListError.mergeInstead(item: item, existing: path)
            }
            throw TagListError.nameTaken(by: TagListItem(.category, path))
        }
        for (offset, tag) in parent.tags.enumerated() where offset != ownTag {
            guard Names.key(tag) == key else { continue }
            let path = TagPath(names: parentNames + [tag])
            if kind == .tag {
                throw TagListError.mergeInstead(item: item, existing: path)
            }
            throw TagListError.nameTaken(by: TagListItem(.tag, path))
        }
    }

    /// Where a category and everything in it go: each to the same names under `new`, or nowhere when `new` is nil.
    static func subtreeMoves(
        of node: CategoryNode,
        from old: [String],
        to new: [String]?
    ) -> (moves: [PathMove], tagChanges: [TagChange]) {
        var moves = [PathMove(from: old, to: new, isCategory: true)]
        var tagChanges: [TagChange] = []
        for tag in node.tags {
            let to = new.map { $0 + [tag] }
            moves.append(PathMove(from: old + [tag], to: to))
            tagChanges.append(TagChange(from: TagPath(names: old + [tag]), to: to.map { TagPath(names: $0) }))
        }
        for category in node.categories {
            let inner = subtreeMoves(of: category, from: old + [category.name], to: new.map { $0 + [category.name] })
            moves += inner.moves
            tagChanges += inner.tagChanges
        }
        return (moves, tagChanges)
    }

    /// Puts what `source` holds into `target`, joining each one with one of its name and kind there.
    static func mergeContents(
        of source: CategoryNode,
        at sourceNames: [String],
        into target: inout CategoryNode,
        at targetNames: [String],
        moves: inout [PathMove],
        tagChanges: inout [TagChange]
    ) throws {
        for tag in source.tags {
            let key = Names.key(tag)
            if let category = target.categories.first(where: { Names.key($0.name) == key }) {
                throw TagListError.nameTaken(by: TagListItem(.category, TagPath(names: targetNames + [category.name])))
            }
            let kept = target.tags.first { Names.key($0) == key }
            if kept == nil {
                target.tags.append(tag)
            }
            let to = targetNames + [kept ?? tag]
            moves.append(PathMove(from: sourceNames + [tag], to: to))
            tagChanges.append(TagChange(from: TagPath(names: sourceNames + [tag]), to: TagPath(names: to)))
        }
        for category in source.categories {
            let key = Names.key(category.name)
            if let tag = target.tags.first(where: { Names.key($0) == key }) {
                throw TagListError.nameTaken(by: TagListItem(.tag, TagPath(names: targetNames + [tag])))
            }
            let from = sourceNames + [category.name]
            if let index = target.categories.firstIndex(where: { Names.key($0.name) == key }) {
                let to = targetNames + [target.categories[index].name]
                moves.append(PathMove(from: from, to: to, isCategory: true))
                try mergeContents(
                    of: category,
                    at: from,
                    into: &target.categories[index],
                    at: to,
                    moves: &moves,
                    tagChanges: &tagChanges
                )
            } else {
                var moved = category
                moved.color = nil
                moved.icon = nil
                target.categories.append(moved)
                let inner = subtreeMoves(of: moved, from: from, to: targetNames + [category.name])
                moves += inner.moves
                tagChanges += inner.tagChanges
            }
        }
    }

    /// Keeps a change for the restricted tags to follow, and makes the pins follow it now.
    mutating func record(_ moves: [PathMove]) {
        guard !moves.isEmpty else { return }
        if let pinned {
            self.pinned = Self.follow(pinned, moves).paths
        }
        changes.removeAll {
            if case .applied = $0.progress { return true }
            return false
        }
        changes.append(TagListChange(moves: moves))
    }

    /// Paths after a change: each that names a category or a tag the change moved takes its new path, those of what
    /// was deleted go, and the others stay as written. When one followed, only the earliest of those that name the
    /// same one stays.
    static func follow(_ paths: [TagPath], _ moves: [PathMove]) -> (paths: [TagPath], followed: Bool) {
        PathChanges(moves).follow(paths)
    }

    /// Adds each category and tag of `other` that this tag list lacks, after what its parent holds, in `other`'s
    /// order. Refuses, changing nothing, where one would share a name with one of the other kind.
    mutating func addMissing(from other: TagList) throws {
        var changed = root
        try Self.addMissing(from: other.root, into: &changed, at: [])
        root = changed
    }

    private static func addMissing(from source: CategoryNode, into target: inout CategoryNode, at names: [String])
        throws
    {
        for tag in source.tags {
            let key = Names.key(tag)
            if let category = target.categories.first(where: { Names.key($0.name) == key }) {
                throw TagListError.nameTaken(by: TagListItem(.category, TagPath(names: names + [category.name])))
            }
            if !target.tags.contains(where: { Names.key($0) == key }) {
                target.tags.append(tag)
            }
        }
        for category in source.categories {
            let key = Names.key(category.name)
            if let tag = target.tags.first(where: { Names.key($0) == key }) {
                throw TagListError.nameTaken(by: TagListItem(.tag, TagPath(names: names + [tag])))
            }
            if let index = target.categories.firstIndex(where: { Names.key($0.name) == key }) {
                try addMissing(
                    from: category,
                    into: &target.categories[index],
                    at: names + [target.categories[index].name]
                )
            } else {
                target.categories.append(category)
            }
        }
    }
}

// MARK: - Names

/// The rules for the names of categories and tags.
enum Names {
    private static let cache = KeyCache()

    /// The form two names share when they are the same name: half-width, lower case, Simplified Chinese.
    static func key(_ name: String) -> String {
        if let key = cache.value(for: name) {
            return key
        }
        let key =
            if name.count > 1 {
                // Each character by itself: the system simplifies one by those beside it, such as `髮` in `銀髮`.
                name.map { self.key(String($0)) }.joined()
            } else {
                keyOfCharacter(name)
            }
        cache.store(key, for: name)
        return key
    }

    private static func keyOfCharacter(_ character: String) -> String {
        // As one scalar where there is one: the system changes `が` in two scalars, and not in one.
        let composed = character.precomposedStringWithCanonicalMapping
        let halfWidth = composed.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? composed
        let lowerCase = halfWidth.lowercased()
        return lowerCase.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? lowerCase
    }

    static func keys(_ names: [String]) -> [String] {
        names.map(key)
    }

    /// The name without the white space around it, or `invalidName` when that is empty or has `|`.
    static func valid(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("|") else { throw TagListError.invalidName(name) }
        return trimmed
    }

    /// Whether a name read from a file is one the tag list would keep as it is.
    static func isKeptAsWritten(_ name: String) -> Bool {
        (try? valid(name)) == name
    }
}

private final class KeyCache: Sendable {
    private let keys = Mutex<[String: String]>([:])

    func value(for name: String) -> String? {
        keys.withLock { $0[name] }
    }

    func store(_ key: String, for name: String) {
        keys.withLock { keys in
            if keys.count > 20_000 {
                keys.removeAll()
            }
            keys[name] = key
        }
    }
}

// MARK: - Public types

/// A category or a tag in the tag list.
public struct TagListItem: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case category
        case tag
    }

    public var kind: Kind
    public var path: TagPath

    public init(_ kind: Kind, _ path: TagPath) {
        self.kind = kind
        self.path = path
    }
}

/// The colour and the icon of a top-level category, as the names the app gives them, such as `orange` and
/// `person.2.fill`. Nil where the category has none.
public struct CategoryStyle: Equatable, Sendable {
    public var color: String?
    public var icon: String?

    public init(color: String?, icon: String?) {
        self.color = color
        self.icon = icon
    }
}

/// Where one tag went in a change to the tag list.
public struct TagChange: Hashable, Sendable {
    /// The tag's path before the change.
    public var from: TagPath
    /// The tag's path after the change, or nil when the tag was deleted.
    public var to: TagPath?

    public init(from: TagPath, to: TagPath?) {
        self.from = from
        self.to = to
    }
}

/// What a change to the tag list tells its caller.
public struct TagListReport: Equatable, Sendable {
    /// Every other place in the tag list that has the name just added, renamed, or moved.
    public var sameNameElsewhere: [TagListItem]
    /// Each tag whose path changed, so the photos that carry it can follow.
    public var tagChanges: [TagChange]

    public init(sameNameElsewhere: [TagListItem] = [], tagChanges: [TagChange] = []) {
        self.sameNameElsewhere = sameNameElsewhere
        self.tagChanges = tagChanges
    }
}

/// Why the tag list refused a change. A refused change leaves the tag list as it was.
public enum TagListError: Error, Equatable, Sendable {
    /// The name, as it was given, is empty, is only white space, or contains `|`.
    case invalidName(String)
    /// The tag list has no category or tag with this path, as the change named it.
    case notInTagList(TagPath)
    /// This path is a tag, and a tag holds nothing.
    case tagHoldsNothing(TagPath)
    /// A category and a tag with the same parent cannot share a name, and this one already has it.
    case nameTaken(by: TagListItem)
    /// One of the same kind with the same parent already has the name, so no second one was created. `item` is the
    /// one that was being renamed or moved, to merge into `existing`; it is nil when the name was being added.
    case mergeInstead(item: TagPath?, existing: TagPath)
    /// A category cannot be moved into itself or into a category inside it, or merged with itself, with a category
    /// inside it, or with a category it is inside.
    case insideItself
    /// Only a top-level category has a colour and an icon, and this path is a tag or a category inside another.
    case notATopLevelCategory(TagPath)
    /// A tag merges only into a tag, and a category only into a category.
    case differentKinds
}
