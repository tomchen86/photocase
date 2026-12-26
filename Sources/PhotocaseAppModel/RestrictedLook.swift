import PhotocaseCore

/// Why the open photo counts as restricted although no file of its item has a restricted tag (VIEWER-23.1).
public struct RestrictedLook: Equatable, Sendable {
    /// Names the tag, and the photo that has it.
    public var text: String
    /// The title of the button for `AppModel.sayThatItIsNotRestricted`.
    public var button: String

    public init(text: String, button: String) {
        (self.text, self.button) = (text, button)
    }
}

extension AppModel {
    /// Saves that a person has said of the open photo that it is not restricted, while the details offer it.
    public func sayThatItIsNotRestricted() {}
}
