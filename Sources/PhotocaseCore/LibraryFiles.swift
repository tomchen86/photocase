/// How the settings, the tag list, and a template are written as JSON.

/// A file holds a value of another kind than expected, or a tag list that breaks the rules for names.
struct UnexpectedContent: Error {}

// MARK: - Organizing rules

extension OrganizingRules {
    private enum Key {
        static let folderRule = "folderRule"
        static let screenshotsFolderRule = "screenshotsFolderRule"
        static let renaming = "renaming"
        static let filenameRule = "filenameRule"
        static let agentInstructions = "agentInstructions"
        static let restrictedTags = "restrictedTags"
    }

    /// The rules a settings object states, with the default for each one it does not.
    init(json object: JSONObject) throws {
        self = .defaults
        func string(_ key: String) throws -> String? {
            switch object[key] {
            case nil: return nil
            case .string(let value): return value
            default: throw UnexpectedContent()
            }
        }
        folderRule = try string(Key.folderRule) ?? folderRule
        screenshotsFolderRule = try string(Key.screenshotsFolderRule) ?? screenshotsFolderRule
        filenameRule = try string(Key.filenameRule) ?? filenameRule
        agentInstructions = try string(Key.agentInstructions) ?? agentInstructions
        switch object[Key.renaming] {
        case nil: break
        case .bool(let value): renaming = value
        default: throw UnexpectedContent()
        }
        switch object[Key.restrictedTags] {
        case nil: break
        case .array(let values): restrictedTags = try values.map { TagPath(try $0.stringValue()) }
        default: throw UnexpectedContent()
        }
    }

    /// Writes each of the six rules into a settings object, keeping its other fields and their order.
    func write(into object: inout JSONObject) {
        write(into: &object, changedFrom: nil)
        Self.writeRestrictedTags(restrictedTags, into: &object)
    }

    /// Writes each rule that differs from `old`, or each one where that is nil. The restricted tags are not among them.
    func write(into object: inout JSONObject, changedFrom old: OrganizingRules?) {
        if folderRule != old?.folderRule { object[Key.folderRule] = .string(folderRule) }
        if screenshotsFolderRule != old?.screenshotsFolderRule {
            object[Key.screenshotsFolderRule] = .string(screenshotsFolderRule)
        }
        if renaming != old?.renaming { object[Key.renaming] = .bool(renaming) }
        if filenameRule != old?.filenameRule { object[Key.filenameRule] = .string(filenameRule) }
        if agentInstructions != old?.agentInstructions { object[Key.agentInstructions] = .string(agentInstructions) }
    }

    static func writeRestrictedTags(_ tags: [TagPath], into object: inout JSONObject) {
        object[Key.restrictedTags] = .tags(tags)
    }

    var json: JSONObject {
        var object = JSONObject()
        write(into: &object)
        return object
    }
}

// MARK: - Tag list

extension TagList {
    private enum Key {
        static let categories = "categories"
        static let tags = "tags"
        static let pinned = "pinned"
        static let name = "name"
        static let color = "color"
        static let icon = "icon"
    }

    /// Whether an object has what only a tag list has at its top.
    static func isStated(by object: JSONObject) -> Bool {
        object[Key.categories] != nil || object[Key.tags] != nil
    }

    /// Reads a tag list object, refusing a value of another kind and a name the tag list would not keep.
    init(json object: JSONObject) throws {
        root = try Self.node(from: object, name: "", isTop: true)
        switch object[Key.pinned] {
        case nil: pinned = nil
        case .array(let values): pinned = try values.map { TagPath(try $0.stringValue()) }
        default: throw UnexpectedContent()
        }
    }

    private static func node(from object: JSONObject, name: String, isTop: Bool) throws -> CategoryNode {
        var node = CategoryNode(name: name)
        if !isTop {
            node.color = try optionalString(object[Key.color])
            node.icon = try optionalString(object[Key.icon])
        }
        switch object[Key.tags] {
        case nil: break
        case .array(let values): node.tags = try values.map { try $0.stringValue() }
        default: throw UnexpectedContent()
        }
        switch object[Key.categories] {
        case nil: break
        case .array(let values):
            node.categories = try values.map { value in
                guard case .object(let category) = value, case .string(let name)? = category[Key.name] else {
                    throw UnexpectedContent()
                }
                return try Self.node(from: category, name: name, isTop: false)
            }
        default: throw UnexpectedContent()
        }
        var keys = Set<String>()
        for name in node.tags + node.categories.map(\.name) {
            guard Names.isKeptAsWritten(name), keys.insert(Names.key(name)).inserted else { throw UnexpectedContent() }
        }
        let known: Set<String> =
            isTop ? [Key.categories, Key.tags, Key.pinned] : [Key.name, Key.color, Key.icon, Key.tags, Key.categories]
        node.extras = object.removingKeys(known)
        return node
    }

    private static func optionalString(_ value: JSONValue?) throws -> String? {
        switch value {
        case nil: return nil
        case .string(let string): return string
        default: throw UnexpectedContent()
        }
    }

    /// The tag list as a file holds it.
    var json: JSONObject {
        var object = JSONObject()
        if !root.categories.isEmpty {
            object[Key.categories] = .array(root.categories.map { .object(Self.json(of: $0)) })
        }
        if !root.tags.isEmpty {
            object[Key.tags] = .array(root.tags.map { .string($0) })
        }
        if let pinned {
            object[Key.pinned] = .tags(pinned)
        }
        for (key, value) in root.extras.entries {
            object[key] = value
        }
        return object
    }

    private static func json(of node: CategoryNode) -> JSONObject {
        var object = JSONObject()
        object[Key.name] = .string(node.name)
        object[Key.color] = node.color.map { .string($0) }
        object[Key.icon] = node.icon.map { .string($0) }
        for (key, value) in node.extras.entries {
            object[key] = value
        }
        if !node.tags.isEmpty {
            object[Key.tags] = .array(node.tags.map { .string($0) })
        }
        if !node.categories.isEmpty {
            object[Key.categories] = .array(node.categories.map { .object(json(of: $0)) })
        }
        return object
    }

    /// Whether a file holds the same for the two.
    func isWritten(as other: TagList) -> Bool { JSONValue.object(json).text == JSONValue.object(other.json).text }

    /// The categories and tags that a template holds, with the colour and the icon of each top-level category, and
    /// nothing else: no pins, no unrecognized fields, and none of the changes that this tag list carries.
    var forTemplate: TagList {
        func bare(_ node: CategoryNode, isTop: Bool) -> CategoryNode {
            CategoryNode(
                name: node.name, color: isTop ? node.color : nil, icon: isTop ? node.icon : nil, tags: node.tags,
                categories: node.categories.map { bare($0, isTop: false) })
        }
        let top = root.categories.map { bare($0, isTop: true) }
        return TagList(root: CategoryNode(name: "", tags: root.tags, categories: top), pinned: nil)
    }
}

// MARK: - Template

extension Template {
    static let tagListKey = "tagList"
    static let rulesKey = "rules"
    /// How many arrays and objects of a template's file can be in each other.
    static let nestingLimit = 200

    /// Reads what somebody gave the person: a template object, or a tag list object, which states no rules.
    init(name: String, fromElsewhere object: JSONObject) throws {
        if object[Self.tagListKey] != nil || object[Self.rulesKey] != nil {
            try self.init(name: name, json: object)
        } else if TagList.isStated(by: object) {
            self.init(name: name, tagList: try TagList(json: object).forTemplate, rules: .defaults)
        } else {
            throw UnexpectedContent()
        }
    }

    /// Reads a template object. A template holds no pins.
    init(name: String, json object: JSONObject) throws {
        let tagList: TagList
        switch object[Self.tagListKey] {
        case nil: tagList = TagList()
        case .object(let value): tagList = try TagList(json: value).forTemplate
        default: throw UnexpectedContent()
        }
        let rules: OrganizingRules
        switch object[Self.rulesKey] {
        case nil: rules = .defaults
        case .object(let value): rules = try OrganizingRules(json: value)
        default: throw UnexpectedContent()
        }
        self.init(name: name, tagList: tagList, rules: rules)
    }

    /// Writes the template's tag list and rules into a template object, keeping the object's other fields.
    func write(into object: inout JSONObject) {
        object[Self.tagListKey] = .object(tagList.forTemplate.json)
        object[Self.rulesKey] = .object(rules.json)
    }
}

extension JSONValue {
    func stringValue() throws -> String {
        guard case .string(let string) = self else { throw UnexpectedContent() }
        return string
    }
}
