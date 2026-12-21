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
        object[Key.folderRule] = .string(folderRule)
        object[Key.screenshotsFolderRule] = .string(screenshotsFolderRule)
        object[Key.renaming] = .bool(renaming)
        object[Key.filenameRule] = .string(filenameRule)
        object[Key.agentInstructions] = .string(agentInstructions)
        object[Key.restrictedTags] = .array(restrictedTags.map { .string($0.text) })
    }

    static func writeRestrictedTags(_ tags: [TagPath], into object: inout JSONObject) {
        object[Key.restrictedTags] = .array(tags.map { .string($0.text) })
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

    /// The tag list as the library's file holds it. A template's copy has no pins, keeps the colour and the icon
    /// only of a top-level category, and keeps no unrecognized field.
    func json(forTemplate: Bool) -> JSONObject {
        var object = JSONObject()
        if !root.categories.isEmpty {
            object[Key.categories] = .array(
                root.categories.map { .object(Self.json(of: $0, isTop: true, forTemplate: forTemplate)) })
        }
        if !root.tags.isEmpty {
            object[Key.tags] = .array(root.tags.map { .string($0) })
        }
        if !forTemplate {
            if let pinned {
                object[Key.pinned] = .array(pinned.map { .string($0.text) })
            }
            for (key, value) in root.extras.entries {
                object[key] = value
            }
        }
        return object
    }

    private static func json(of node: CategoryNode, isTop: Bool, forTemplate: Bool) -> JSONObject {
        var object = JSONObject()
        object[Key.name] = .string(node.name)
        if isTop || !forTemplate {
            object[Key.color] = node.color.map { .string($0) }
            object[Key.icon] = node.icon.map { .string($0) }
        }
        if !forTemplate {
            for (key, value) in node.extras.entries {
                object[key] = value
            }
        }
        if !node.tags.isEmpty {
            object[Key.tags] = .array(node.tags.map { .string($0) })
        }
        if !node.categories.isEmpty {
            object[Key.categories] = .array(
                node.categories.map { .object(json(of: $0, isTop: false, forTemplate: forTemplate)) })
        }
        return object
    }

    /// The same tag list without pins and without the changes it carries, as a template holds it.
    var forTemplate: TagList {
        TagList(root: root, pinned: nil)
    }
}

// MARK: - Template

extension Template {
    static let tagListKey = "tagList"
    static let rulesKey = "rules"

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
        object[Self.tagListKey] = .object(tagList.json(forTemplate: true))
        object[Self.rulesKey] = .object(rules.json)
    }
}

extension JSONValue {
    func stringValue() throws -> String {
        guard case .string(let string) = self else { throw UnexpectedContent() }
        return string
    }
}
