import PhotocaseCore

/// The tag with which `設為私密` makes photos private (EDITING-16.1). It says nothing else of a photo.
enum PrivateTag {
    /// The same in every language, since it is in the library's files.
    static let plain: TagPath = "私密"

    private static func numbered(_ number: Int) -> TagPath {
        number == 1 ? plain : TagPath(names: ["\(plain.name) \(number)"])
    }

    /// 2 for `私密 2`, and nil for a tag that is called something else.
    private static func number(of tag: TagPath) -> Int? {
        let number = tag.name.split(separator: " ").last.flatMap { Int($0) } ?? 1
        return number > 0 && numbered(number).key == tag.key ? number : nil
    }

    /// The one of these restricted tags, under the name with which it was made.
    static func made(among restricted: [TagPath], besides categories: [TagPath] = []) -> TagPath? {
        restricted.without(categories).compactMap { tag in number(of: tag).map { (tag, $0) } }.min { $0.1 < $1.1 }?.0
    }

    /// The restricted one as the library has it now, and then the names that it had before. None where there is none.
    /// It takes a while where the tag list does not have it any more: the logs tell what took its place (LIBRARY-34.1).
    static func names(in library: Library) throws -> [TagPath] {
        let tagList = library.tagList
        guard let made = made(among: library.rules.restrictedTags, besides: tagList.categories) else { return [] }
        let tags = TagSet(tagList.tags)
        if tags.contains(made) { return [made] }
        let now = try library.restrictedTagNames().first {
            tags.contains($0.tag) && TagSet($0.oldNames).contains(made)
        }
        return now.map { [$0.tag] + $0.oldNames } ?? [made]
    }

    /// A name for a new one, so that no other photo becomes private by it.
    /// - Parameter isUsed: Whether a photo has a tag of this name, or one inside a category of this name.
    static func new(besides categories: [TagPath], isUsed: (TagPath) throws -> Bool) rethrows -> TagPath {
        let categories = TagSet(categories)
        var number = 1
        while try categories.contains(numbered(number)) || isUsed(numbered(number)) { number += 1 }
        return numbered(number)
    }
}
