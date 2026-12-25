import Foundation
import PhotocaseCore

// What a person sees and enters while they work with templates (`docs/specs/templates/spec.md`), as values.

/// A template to choose.
public struct TemplateRow: Identifiable, Equatable, Sendable {
    public enum ID: Hashable, Sendable {
        case builtIn(String)
        case saved(String, in: LibraryEntry.ID)
        /// One that was read from a file while the app asks whether to make a library.
        case file(String)
    }

    public var id: ID
    public var title: String
    /// The library that it is saved in, where that is not the open one.
    public var detail: String?
    /// The names of its top-level categories.
    public var text: String
    /// Whether there is a file of it to share.
    public var canBeShared: Bool

    public init(id: ID, title: String, detail: String? = nil, text: String, canBeShared: Bool) {
        self.id = id
        self.title = title
        self.detail = detail
        self.text = text
        self.canBeShared = canBeShared
    }
}

/// What a person enters to save the library as a template.
public struct TemplateForm: Equatable, Sendable {
    public var title: String
    /// What goes into it.
    public var text: String
    public var name: String
    /// Why it cannot have this name, or that it replaces another one.
    public var note: String?
    /// What the button that saves it says.
    public var agree: String
    public var canSave: Bool

    public init(title: String, text: String, name: String, note: String? = nil, agree: String, canSave: Bool) {
        self.title = title
        self.text = text
        self.name = name
        self.note = note
        self.agree = agree
        self.canSave = canSave
    }
}

/// How to apply a template.
public enum TemplateUse: Equatable, Sendable, CaseIterable {
    case categoriesAndTags, everything
}

/// The app asks whether and how to apply a template.
public struct TemplateQuestion: Equatable, Sendable {
    public var title: String
    public var text: String
    /// What the buttons that agree say.
    public var uses: [SortMenu.Choice<TemplateUse>]

    public init(title: String, text: String, uses: [SortMenu.Choice<TemplateUse>]) {
        self.title = title
        self.text = text
        self.uses = uses
    }
}

extension AppModel {
    /// A person chose the template for the library that is to be made.
    public func chooseTemplate(_ template: TemplateRow.ID) {}

    /// A person chose a file, for the library that is to be made, or else for the open one.
    public func importTemplate(_ file: URL) {}

    /// The field of `templateForm` has this name now.
    public func enterTemplate(name: String) {}

    public func saveTemplateForm() {}

    public func closeTemplateForm() {}

    /// A person chose a template for the open library.
    public func applyTemplate(_ template: TemplateRow.ID) {}

    /// Answers `templateQuestion`. Nil is not to apply it.
    public func answerTemplate(_ use: TemplateUse?) {}

    /// A person wants to give a saved template to somebody.
    public func shareTemplate(_ template: TemplateRow.ID) {}

    /// The system's sharing is closed.
    public func endSharing() {}
}
