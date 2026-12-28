import PhotocaseCore

/// Why the open photo counts as restricted although its own record has no restricted tag, and what ends that: a photo that it
/// looks like (VIEWER-23.1), or could be after another program changed it (VIEWER-30.1), or a file beside it (VIEWER-28.1).
public struct RestrictedLook: Equatable, Sendable {
    /// Names the tag, and the photo that has it.
    public var text: String
    /// The title of the button for `AppModel.sayThatItIsNotRestricted`, or for `AppModel.takeTagOffTheFile`.
    public var button: String
    /// The title of a second button, for `AppModel.sayThatItIsThatPhoto`, or nil where there is none (VIEWER-30.1).
    public var other: String?

    public init(text: String, button: String, other: String? = nil) {
        (self.text, self.button, self.other) = (text, button, other)
    }
}

extension AppModel {
    /// What the details say of a photo that would be hidden only for what it looks like, also by changes that are not saved
    /// yet.
    func restrictedLook(of item: PhotoItem) -> RestrictedLook? {
        photoThatHides(item).map { look, tag in
            let (photo, tag) = (look.photo.path, tag.title)
            return RestrictedLook(
                text: look.isOnlyByAnEdit
                    ? text("這張照片可能是「\(photo)」改過的樣子，那張有私密標籤「\(tag)」，所以這張也當成私密照片。")
                    : text("這張照片的大小和時間跟「\(photo)」一樣，那張有私密標籤「\(tag)」，所以這張也當成私密照片。"),
                button: text("這張不是私密照片"), other: look.isMissing ? text("這就是那張照片") : nil)
        }
    }

    /// The first photo with a restricted tag that an item looks like, and this tag, where the item would be hidden for
    /// nothing else.
    private func photoThatHides(_ item: PhotoItem) -> (look: LookAlike, tag: TagPath)? {
        guard !kept.hidesRestricted, let open, let photos = open.photos else { return nil }
        let (filter, restricted) = (PhotoFilter(hiddenTags: photos.restrictedTags), TagSet(photos.restrictedTags))
        var item = photos.item(item, with: open.changes.all).without(tagsTakenOffFiles: changes(of: item.photo))
        if item.record != .unreadable { item.record = .values(values(of: item)) }
        guard filter.matches(item.withoutLooks), !filter.matches(item) else { return nil }
        return item.lookAlikes.lazy.compactMap { look in look.tags.first(where: restricted.covers).map { (look, $0) } }
            .first
    }

    /// What the details say of a photo that is hidden for a file beside it, by the changes too that are not saved yet.
    func restrictedFile(of item: PhotoItem) -> RestrictedLook? {
        fileThatHides(item).map { file, tag in
            RestrictedLook(
                text: text("旁邊的「\(file)」有私密標籤「\(tag.title)」，所以這張也當成私密照片。"),
                button: text("拿掉「\(file)」的這個標籤"))
        }
    }

    /// The first other file of an item that has a restricted tag, and its first one, where the photo itself has none
    /// (VIEWER-28.1). Not one that the person takes off the photo: until the shown photos have that change, nobody can tell
    /// whether the file keeps it.
    private func fileThatHides(_ item: PhotoItem) -> (file: String, tag: TagPath)? {
        guard !kept.hidesRestricted, let restricted = open?.photos.map({ TagSet($0.restrictedTags) }),
            item.record != .unreadable, !values(of: item).tags.contains(where: restricted.covers)
        else { return nil }
        let changes = changes(of: item.photo)
        let tags = item.without(tagsTakenOffFiles: changes).tagsOfOthers
        let takenOff = changes.flatMap(\.takenOff)
        // They are in the order of their names.
        return item.files.lazy.compactMap { file in
            tags[file]?.without(takenOff).first(where: restricted.covers).map { (file, $0) }
        }.first
    }

    private func changes(of photo: PhotoPath) -> [PhotoChange] {
        open?.changes.all.filter { $0.photo == photo }.map(\.change) ?? []
    }

    /// Saves that a person has said of the open photo that it is not restricted, while the details offer it (VIEWER-24.1).
    public func sayThatItIsNotRestricted() {
        if viewer?.restrictedLook != nil { edit(.change(.notRestricted)) }
    }

    /// Gives the open photo the record that waits for the missing photo which it looks like, while the details offer it
    /// (VIEWER-30.1).
    public func sayThatItIsThatPhoto() {
        guard let item = viewer.flatMap({ shown?.item($0.photo) }), let look = photoThatHides(item)?.look,
            viewer?.restrictedLook?.other != nil
        else { return }
        edit(.change(.isThatPhoto(look)))
    }

    /// Takes the restricted tag off the file beside the open photo that the details name, while they offer it (VIEWER-29.1).
    public func takeTagOffTheFile() {
        guard let item = viewer.flatMap({ shown?.item($0.photo) }), let (file, tag) = fileThatHides(item),
            viewer?.restrictedFile != nil
        else { return }
        edit(.change(.takeOffFile(tag, file)))
    }
}
