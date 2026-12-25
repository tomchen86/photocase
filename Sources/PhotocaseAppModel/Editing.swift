import Foundation
import PhotocaseCore

// What a person changes of the open photo (`docs/specs/editing/spec.md`).

/// A field of the details in which a person types.
public enum EditedText: Sendable, CaseIterable {
    case title, description, source
    /// The field for a tag. Its text is in `TagEntry`, and comes with `typeTag`.
    case tag
}

/// The field for a tag, with what is offered for the text in it (EDITING-4.1).
public struct TagEntry: Equatable, Sendable {
    public var text: String
    /// The tags to add, the best one first.
    public var offered: [PlaceRow]
    /// What the line says that adds a tag of this name, or nil where there is none.
    public var new: String?
    /// Why the text cannot be a name.
    public var problem: String?
    /// The categories in which a tag of this name can be made, in the order of `allTags`.
    public var categories: [PlaceRow]

    public init(
        text: String = "", offered: [PlaceRow] = [], new: String? = nil, problem: String? = nil,
        categories: [PlaceRow] = []
    ) {
        self.text = text
        self.offered = offered
        self.new = new
        self.problem = problem
        self.categories = categories
    }
}

extension AppModel {
    /// - Parameter stars: From 0, which is no rating, to 5.
    public func rate(_ stars: Int) {}

    /// Adds a tag that is offered.
    public func add(_ tag: TagPath) {}

    public func takeOff(_ tag: TagPath) {}

    /// Adds the tag that was pressed among `allTags`, or takes it off. Nothing where it is a category.
    /// - Parameter photo: The one for which the tree was opened. Nothing where it is not open any more.
    public func pick(_ tag: TagPath, for photo: PhotoPath) {}

    /// The person is in a field.
    public func beginTyping(_ text: EditedText) {}

    /// The field that the person is in has this text now.
    public func type(_ text: String) {}

    /// The person left the field, or pressed Return in it.
    public func endTyping() {}

    /// The field for a tag has this text now.
    public func typeTag(_ text: String) {}

    /// Return in the field for a tag, or a press on the line for a new one.
    public func addTypedTag() {}

    /// Makes a tag of the name in the field in a category of the tag list, and adds it.
    public func addTypedTag(in category: TagPath) {}

    /// The person quits the app. Once it may, `quits` is true.
    public func quit() {}
}
