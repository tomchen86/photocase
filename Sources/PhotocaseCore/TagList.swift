import Foundation
import Synchronization

/// A library's categories and tags, and its pins. Changing a tag list changes no file: it carries what was done to it,
/// and `Library.save(_:)` does that once in the tag list as the file has it then.
/// A path given to name a category or a tag finds it however its names are written (`類型|cosplay` finds
/// `類型|Cosplay`).
public struct TagList: Sendable {
    /// The top level, held as a category without a name. Its unrecognized fields are those at the top of the file.
    var root = CategoryNode(name: "")
    /// The list of pins as it was set or read, each as it was written; nil when the library has no list of pins.
    var pinned: [TagPath]?
    /// What was done to this tag list, in order, since it was read or saved.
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

    /// Those of all top-level categories, by the only part of a category's key. To look for each by itself takes as long as
    /// the square of how many there are.
    package var styles: [String: CategoryStyle] {
        Dictionary(
            root.categories.map { (Names.key($0.name), CategoryStyle(color: $0.color, icon: $0.icon)) },
            uniquingKeysWith: { first, _ in first })
    }

    /// Whether a file with the other one would say the same.
    package func isSame(as other: TagList) -> Bool {
        json == other.json
    }

    /// Whether a save that did not end has written something of what was done to this tag list. The next save of it, or an
    /// update of the library, then goes on from there.
    package var hasBegunToBeSaved: Bool {
        changes.contains { !$0.logged.isEmpty || $0.isInTagList }
    }

    /// Whether the library's tag list has all that was done to this one, so that an update writes what the records lack.
    package var isInLibrary: Bool {
        changes.allSatisfy(\.isInTagList)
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
            record(.rename(TagListItem(found.kind, item), to: name), moves)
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
        record(.move(TagListItem(found.kind, item), to: parent), moves)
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
            record(
                .merge(TagListItem(.tag, item), into: target), [PathMove(from: sourceNames, to: destinationNames)])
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
            record(.merge(TagListItem(.category, item), into: target), moves)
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
        var held: CategoryNode?
        switch found {
        case .tag(let parentIndex, let index):
            update(at: parentIndex) { _ = $0.tags.remove(at: index) }
            moves = [PathMove(from: oldNames, to: nil)]
            tagChanges = [TagChange(from: TagPath(names: oldNames), to: nil)]
        case .category(let index):
            let removed = removeCategory(at: index)
            (moves, tagChanges) = Self.subtreeMoves(of: removed, from: oldNames, to: nil)
            held = removed
        }
        record(.delete(TagListItem(found.kind, item), holding: held), moves)
        return TagListReport(tagChanges: tagChanges)
    }

    /// Replaces the list of pins. An empty list pins nothing. One that is named twice is pinned once.
    public mutating func setPins(_ pins: [TagPath]) throws {
        var seen = Set<[String]>()
        var result: [TagPath] = []
        var items: [TagListItem] = []
        for pin in pins {
            guard let found = find(pin) else { throw TagListError.notInTagList(pin) }
            let names = self.names(of: found)
            items.append(TagListItem(found.kind, pin))
            if seen.insert(Names.keys(names)).inserted {
                result.append(TagPath(names: names))
            }
        }
        pinned = result
        record(.setPins(items))
    }

    /// Gives a top-level category a colour and an icon.
    public mutating func setStyle(_ style: CategoryStyle, of category: TagPath) throws {
        guard let found = find(category) else { throw TagListError.notInTagList(category) }
        guard case .category(let index) = found, index.count == 1 else {
            throw TagListError.notATopLevelCategory(TagPath(names: names(of: found)))
        }
        root.categories[index[0]].color = style.color
        root.categories[index[0]].icon = style.icon
        record(.setStyle(style, of: category))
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

    /// The first category or tag in this one, at any depth, that `known` lacks, with its names from this category down.
    func firstItem(notIn known: CategoryNode) -> TagListItem? {
        for tag in tags where !known.tags.contains(where: { TagList.isSameName($0, tag) }) {
            return TagListItem(.tag, TagPath(names: [tag]))
        }
        for category in categories {
            guard let same = known.categories.first(where: { TagList.isSameName($0.name, category.name) }) else {
                return TagListItem(.category, TagPath(names: [category.name]))
            }
            if let inner = category.firstItem(notIn: same) {
                return TagListItem(inner.kind, TagPath(names: [category.name] + inner.path.names))
            }
        }
        return nil
    }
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

    /// Where a path goes: to its new path when it names a category or a tag that moved, nowhere when that was
    /// deleted. Any other stays as it is written.
    func follow(_ path: TagPath) -> TagPath? {
        guard let to = table[path.key] else { return path }
        return to.map { TagPath(names: $0) }
    }

    /// Where paths go. When one of them moved, only the earliest of those that then name the same one stays.
    func follow(_ paths: [TagPath]) -> [TagPath] {
        guard paths.contains(where: { table[$0.key] != nil }) else { return paths }
        return paths.compactMap { follow($0) }.distinct
    }
}

/// One thing that was done to a tag list, with the paths as they were given.
enum TagListEdit: Sendable {
    case add(TagListItem.Kind, String, in: TagPath?)
    case rename(TagListItem, to: String)
    case move(TagListItem, to: TagPath?)
    case merge(TagListItem, into: TagPath)
    /// Of a category, with what it held then.
    case delete(TagListItem, holding: CategoryNode?)
    case setPins([TagListItem])
    case setStyle(CategoryStyle, of: TagPath)
}

/// One change to a tag list, which is saved at most once, whichever library value saves it: copies share it.
final class TagListChange: Sendable {
    let edit: TagListEdit
    /// What it gave a new path in the tag list that it was made in.
    let moves: [PathMove]
    /// How far a save got with it. One that was cut off goes on from the lines that it wrote in the log. `moves` are
    /// those in the tag list of the last of these.
    private enum State {
        case pending
        case logged([LoggedChange], moves: [PathMove], inTagList: Bool)
        case applied
    }

    private let state = Mutex<State>(.pending)

    init(_ edit: TagListEdit, moves: [PathMove]) {
        self.edit = edit
        self.moves = moves
    }

    var isApplied: Bool {
        state.withLock { if case .applied = $0 { true } else { false } }
    }

    /// The lines that saves wrote for it before they were cut off.
    var logged: [LoggedChange] {
        state.withLock { if case .logged(let lines, _, _) = $0 { lines } else { [] } }
    }

    var isInTagList: Bool {
        state.withLock {
            switch $0 {
            case .pending: false
            case .logged(_, _, let inTagList): inTagList
            case .applied: true
            }
        }
    }

    /// Those of its moves that the lines in the log do not hold: of what came into the tag list after them.
    func notLogged(of moves: [PathMove]) -> [PathMove] {
        state.withLock {
            guard case .logged(_, let logged, _) = $0 else { return moves }
            let known = Set(logged.map { Names.keys($0.from) })
            return moves.filter { !known.contains(Names.keys($0.from)) }
        }
    }

    func didLog(_ line: LoggedChange, moves: [PathMove]) {
        state.withLock { state in
            switch state {
            case .pending: state = .logged([line], moves: moves, inTagList: false)
            case .logged(let lines, _, let inTagList):
                state = .logged(lines + [line], moves: moves, inTagList: inTagList)
            case .applied: break
            }
        }
    }

    /// Without a line in the log, no record follows, and nothing is left to do.
    func didWriteTagList() {
        state.withLock { state in
            switch state {
            case .pending: state = .applied
            case .logged(let lines, let moves, _): state = .logged(lines, moves: moves, inTagList: true)
            case .applied: break
            }
        }
    }

    func didWriteRecords() {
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
        record(.add(kind, name, in: parent))
        return TagListReport(
            sameNameElsewhere: sameName(as: name, except: TagListItem(kind, TagPath(names: parentNames + [name])))
        )
    }

    /// Refuses a name that a category or a tag of `parent` already has, other than the one at `location`.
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

    /// Keeps a change for a save, and makes the pins follow it now.
    private mutating func record(_ edit: TagListEdit, _ moves: [PathMove] = []) {
        if let pinned, !moves.isEmpty {
            self.pinned = PathChanges(moves).follow(pinned)
        }
        if changes.first?.isApplied == true {
            changes.removeAll(where: \.isApplied)
        }
        changes.append(TagListChange(edit, moves: moves))
    }

    /// Makes a change that was made in another copy of this tag list, and returns what it gives a new path here.
    /// Refuses one that names a category or a tag that is not here, or deletes a category that holds more than it did
    /// there (LIBRARY-28.1).
    mutating func redo(_ edit: TagListEdit) throws -> [PathMove] {
        let made = changes.count
        switch edit {
        case .add(let kind, let name, let parent):
            try require(.category, parent)
            _ = try add(kind, name, in: parent)
        case .rename(let item, let name):
            try require(item.kind, item.path)
            try rename(item.path, to: name)
        case .move(let item, let parent):
            try require(item.kind, item.path)
            try require(.category, parent)
            try move(item.path, to: parent)
        case .merge(let item, let target):
            try require(item.kind, item.path)
            try require(item.kind, target)
            try merge(item.path, into: target)
        case .delete(let item, let held):
            let found = try require(item.kind, item.path)
            if let held, case .category(let index) = found, let unknown = node(at: index).firstItem(notIn: held) {
                throw TagListError.holdsUnknown(
                    TagListItem(unknown.kind, TagPath(names: names(ofCategory: index) + unknown.path.names)))
            }
            try delete(item.path)
        case .setPins(let items):
            for item in items { try require(item.kind, item.path) }
            try setPins(items.map(\.path))
        case .setStyle(let style, let category):
            try require(.category, category)
            try setStyle(style, of: category)
        }
        return changes.dropFirst(made).flatMap(\.moves)
    }

    /// Where a category or a tag is. One of the other kind that has its path now is not it.
    @discardableResult
    private func require(_ kind: TagListItem.Kind, _ path: TagPath?) throws -> Location? {
        guard let path else { return nil }
        guard let found = find(path), found.kind == kind else { throw TagListError.notInTagList(path) }
        return found
    }

    /// Adds each category and tag of `other` that this tag list lacks, after what its parent holds, in `other`'s
    /// order, and each field that the core does not recognize and its place here lacks (LIBRARY-3.2): a template has none.
    /// Refuses, changing nothing, where one would share a name with one of the other kind.
    package mutating func addMissing(from other: TagList) throws {
        var changed = root
        try Self.addMissing(from: other.root, into: &changed, at: [])
        root = changed
    }

    private static func addMissing(from source: CategoryNode, into target: inout CategoryNode, at names: [String])
        throws
    {
        target.extras.addMissing(from: source.extras)
        // Neither of the two has a name twice.
        let categories = Dictionary(
            target.categories.enumerated().map { (Names.key($1.name), $0) }, uniquingKeysWith: { first, _ in first })
        var tags = Dictionary(target.tags.map { (Names.key($0), $0) }, uniquingKeysWith: { first, _ in first })
        for tag in source.tags {
            let key = Names.key(tag)
            if let index = categories[key] {
                let category = target.categories[index].name
                throw TagListError.nameTaken(by: TagListItem(.category, TagPath(names: names + [category])))
            }
            if tags[key] == nil {
                tags[key] = tag
                target.tags.append(tag)
            }
        }
        for category in source.categories {
            let key = Names.key(category.name)
            if let tag = tags[key] {
                throw TagListError.nameTaken(by: TagListItem(.tag, TagPath(names: names + [tag])))
            }
            if let index = categories[key] {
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
        guard !trimmed.isEmpty, !trimmed.unicodeScalars.contains("|") else { throw TagListError.invalidName(name) }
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
    /// The category that a saved change deletes holds this category or tag, which it did not hold where the change was
    /// made.
    case holdsUnknown(TagListItem)
}
