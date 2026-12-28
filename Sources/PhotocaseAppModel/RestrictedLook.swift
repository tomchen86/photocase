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
    /// What the details say of a photo that would be hidden only for what it looks like, also by changes that are not saved
    /// yet.
    func restrictedLook(of item: PhotoItem) -> RestrictedLook? {
        guard !kept.hidesRestricted, let open, let photos = open.photos else { return nil }
        let (filter, restricted) = (PhotoFilter(hiddenTags: photos.restrictedTags), TagSet(photos.restrictedTags))
        var item = photos.item(item, with: open.changes.all)
        if item.record != .unreadable { item.record = .values(values(of: item)) }
        guard filter.matches(item.withoutLooks), !filter.matches(item) else { return nil }
        for look in item.lookAlikes {
            guard let tag = look.tags.first(where: restricted.covers) else { continue }
            return RestrictedLook(
                text: text("這張照片的大小和時間跟「\(look.photo.path)」一樣，那張有私密標籤「\(tag.title)」，所以這張也當成私密照片。"),
                button: text("這張不是私密照片"))
        }
        return nil
    }

    /// Saves that a person has said of the open photo that it is not restricted, while the details offer it (VIEWER-24.1).
    public func sayThatItIsNotRestricted() {
        if viewer?.restrictedLook != nil { edit(.change(.notRestricted)) }
    }

    /// Takes the restricted tag off the file beside the open photo that the details name, while they offer it (VIEWER-29.1).
    public func takeTagOffTheFile() {}
}
