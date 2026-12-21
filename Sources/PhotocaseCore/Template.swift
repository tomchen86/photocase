/// A set of categories, tags, and organizing rules that a library can be created from or that can be applied to one.
public struct Template: Sendable {
    /// The template's name. A saved template's file is named after it.
    public var name: String
    /// The template's categories and tags.
    public var tagList: TagList
    /// The template's organizing rules.
    public var rules: OrganizingRules

    public init(name: String, tagList: TagList, rules: OrganizingRules) {
        self.name = name
        self.tagList = tagList
        self.rules = rules
    }

    /// The templates that come with the core.
    public static var builtIn: [Template] {
        []
    }
}
