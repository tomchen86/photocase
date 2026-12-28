import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What the app tells of a change of the categories and tags before it makes it.
@Suite struct TagSceneTests {
    private let locale = Locale(identifier: "zh_Hant_TW")

    /// A library of which photo 0 has the first tags, photo 1 the second ones, and so on.
    private func scene(
        tags: [TagPath] = [], categories: [TagPath] = [], photos: [[TagPath]] = [], others: [Int: [TagPath]] = [:],
        looks: [Int: [TagPath]] = [:], notRestricted: Set<Int> = [], notKnown: Set<Int> = [],
        restricted: [TagPath] = [], hides: Bool = false
    ) throws -> TagScene {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-scene-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try Library.open(folder, as: Device.ofInstall(keptIn: folder, name: "test"))
        let items = photos.enumerated().map { number, tags in
            let values = RecordValues(tags: tags, isNotRestricted: notRestricted.contains(number))
            return PhotoItem(
                photo: PhotoPath("\(number).png"), files: ["\(number).png"], kind: .photo, format: "png", size: 1,
                contents: .read, record: notKnown.contains(number) ? .unreadable : .values(values),
                otherTags: others[number] ?? [],
                lookAlikes: looks[number].map { [LookAlike(photo: "旅行/a.png", tags: $0)] } ?? [])
        }
        var known = KnownPhotos(
            refreshed: SortedPhotos(PhotoList(items: items), locale: locale), Restrictions(in: library, notMoved: []))
        known.saved(restricting: restricted)
        let tagList = try list(tags: tags, categories: categories)
        return try #require(
            TagScene(PhotosToShow(known, [], tagList: tagList, locale: locale), rules: library.rules, hides: hides))
    }

    private func list(tags: [TagPath], categories: [TagPath]) throws -> TagList {
        var list = TagList()
        for (path, isTag) in categories.map({ ($0, false) }) + tags.map({ ($0, true) }) {
            for end in path.names.indices {
                let item = TagPath(names: Array(path.names[...end]))
                guard !(list.categories + list.tags).contains(item) else { continue }
                if isTag, end == path.names.count - 1 {
                    try list.addTag(item.name, in: item.above)
                } else {
                    try list.addCategory(item.name, in: item.above)
                }
            }
        }
        return list
    }

    private func asked(_ answer: TagAnswer) throws -> String {
        guard case .asks(let question, _) = answer else {
            Issue.record("no question: \(answer)")
            return ""
        }
        return question.title + question.text
    }

    private func refused(_ answer: TagAnswer) -> String? {
        if case .refused(let text, _) = answer { text } else { nil }
    }

    private func saved(_ answer: TagAnswer) throws -> TagList {
        guard case .goes(let list, _) = answer else {
            Issue.record("it does not go: \(answer)")
            return TagList()
        }
        return list
    }

    // MARK: - Private photos

    /// Also where only another file of a photo has the tag, and never one of which nobody knows the tags.
    @Test func countsAPhotoByTheTagsOfAllItsFiles() throws {
        let scene = try scene(
            tags: ["分級|限制級", "人物|家人"], photos: [["分級|限制級"], [], ["人物|家人"], [], []],
            others: [1: ["分級|限制級"], 3: ["人物|家人"]], notKnown: [4], restricted: ["分級|限制級", "私人"])

        #expect(try asked(scene.answer(.delete("分級|限制級"))).contains("2 張照片不再是私密照片"))
        #expect(try asked(scene.answer(.rename("人物", to: "私人"))).contains("2 張照片會變成私密照片"))
    }

    /// What looks like a private photo is hidden too, unless a person has said that it is not one.
    @Test func countsAPhotoByWhatItLooksLike() throws {
        let scene = try scene(
            tags: ["分級|限制級", "人物|家人"], photos: [["分級|限制級"], [], [], ["人物|家人"], [], []],
            looks: [1: ["分級|限制級"], 2: ["分級|限制級"], 4: ["人物|家人"], 5: ["人物|家人"]], notRestricted: [2, 5],
            restricted: ["分級|限制級", "私人"])

        #expect(try asked(scene.answer(.delete("分級|限制級"))).contains("2 張照片不再是私密照片"))
        #expect(try asked(scene.answer(.rename("人物", to: "私人"))).contains("2 張照片會變成私密照片"))
    }

    // MARK: Several tags at once

    private func several(_ edits: [TagEdit]) -> TagEdit { .several(SeveralTags(edits)) }

    /// A photo with a private tag that goes and one that stays is still private, and one that gets a tag twice counts once.
    @Test func countsWhatSeveralTagsDoTogether() throws {
        let scene = try scene(
            tags: ["甲|一", "甲|二", "甲|三", "私人|一"], categories: ["乙"],
            photos: [["甲|一", "甲|二"], ["甲|二"], ["甲|二", "私人|一"], ["甲|三"], ["甲|一"]],
            restricted: ["甲|一", "甲|二", "私人"])

        let deleted = try asked(scene.answer(several([.delete("甲|一"), .delete("甲|二"), .delete("甲|三")])))
        #expect(deleted.contains("刪除 3 個標籤") && deleted.contains("5 張照片上拿掉"))
        #expect(deleted.contains("3 張照片不再是私密照片"))

        let closed = try asked(scene.answer(several([.move("甲|三", to: "私人"), .move("甲|一", to: "私人")])))
        #expect(closed.contains("「甲 › 一」會從清單拿掉") && closed.contains("1 張照片會變成私密照片"))
        #expect(closed.contains("「私人 › 三」會變成私密的"))

        // Where nothing becomes private or public, nobody is asked.
        #expect(try saved(scene.answer(several([.move("甲|一", to: "乙"), .move("甲|三", to: "乙")]))).tags.count == 4)
    }

    /// Whichever comes first. A photo that has two of them counts once.
    @Test func tellsOfEachOfSeveralThatIsMergedOrStaysPrivate() throws {
        let scene = try scene(
            tags: ["甲|一", "甲|二", "乙|一", "乙|二", "私人|三", "私人|四"],
            photos: [["甲|一", "甲|二"], ["甲|二"], ["私人|四"]], restricted: ["私人"])

        let merged = try asked(scene.answer(several([.move("甲|一", to: "乙"), .move("甲|二", to: "乙")])))
        #expect(merged.contains("有 2 張照片會跟著改"))

        let stay = try asked(scene.answer(several([.move("私人|三", to: "乙"), .move("私人|四", to: "乙")])))
        #expect(stay.contains("仍然是私密的：「乙 › 三」、「乙 › 四」") && !stay.contains("不再是私密照片"))
    }

    /// One of them can be the reason why nothing is changed, whichever it is.
    @Test func changesNoneOfSeveralWhereOneCannotBeThere() throws {
        let scene = try scene(
            tags: ["甲|一", "甲|二"], categories: ["乙|一"], photos: [["甲|一"]])

        for edits in [["甲|一", "甲|二"], ["甲|二", "甲|一"]] as [[TagPath]] {
            #expect(
                refused(scene.answer(several(edits.map { .move($0, to: "乙") })))?.contains("不能在同一層同名") == true)
        }
        #expect(refused(scene.answer(several([.delete("甲|一"), .delete("甲|沒有")])))?.contains("「沒有」") == true)
        // It was a tag when the person selected it.
        #expect(
            refused(scene.answer(several([.delete("甲|一"), .delete("乙|一")])))?.contains("已經不在") == true)
    }

    /// The private names stay private, so a category can bring its tags to one of them.
    @Test func tellsOfWhatIsInACategoryAndBecomesPrivate() throws {
        let scene = try scene(
            tags: ["分類|限制級", "分類|普遍級"], photos: [["分類|限制級"], ["分類|普遍級"]], restricted: ["分級|限制級"])

        let text = try asked(scene.answer(.rename("分類", to: "分級")))

        #expect(text.contains("1 張照片會變成私密照片") && text.contains("「分級 › 限制級」會變成私密的"))
        #expect(!text.contains("普遍級"))
    }

    /// Where a private tag is merged, the one that it goes into has photos that were not private, or none.
    @Test func tellsOfAMergeWithWhatIsPrivate() throws {
        let scene = try scene(
            tags: ["作品|甲|花", "角色|甲|花", "角色|甲|草"], photos: [["角色|甲|花"]], restricted: ["作品|甲|花"])

        let into = try asked(scene.answer(.merge("作品|甲", into: "角色|甲")))
        #expect(into.contains("1 張照片會變成私密照片") && into.contains("「角色 › 甲 › 花」會變成私密的"))
        let from = try asked(scene.answer(.merge("角色|甲", into: "作品|甲")))
        #expect(from.contains("1 張照片會變成私密照片") && !from.contains("會變成私密的"))
    }

    @Test func tellsOnlyTheCategoryThatBecomesPrivateWithAllInIt() throws {
        let scene = try scene(tags: ["人物|家人", "人物|朋友"], categories: ["私人"], restricted: ["私人"])

        let text = try asked(scene.answer(.move("人物", to: "私人")))

        #expect(text.contains("「私人 › 人物」會變成私密的") && !text.contains("家人") && !text.contains("張照片會變成"))
    }

    @Test func restrictsAfterwardsWhatTheCoreRestricts() throws {
        let scene = try scene(tags: ["私人|日記", "分級|甲"], categories: ["人物"], restricted: ["私人", "分級|甲"])
        func restricted(after edit: TagEdit) throws -> Set<TagPath> {
            guard case .asks(let question, _) = scene.answer(edit) else {
                guard case .goes(_, let tags) = scene.answer(edit) else { return [] }
                return Set(tags)
            }
            guard case .goes(_, let tags) = scene.answer(edit, agreedTo: question) else { return [] }
            return Set(tags)
        }

        #expect(try restricted(after: .move("私人|日記", to: "人物")) == ["私人", "分級|甲", "人物|日記"])
        #expect(try restricted(after: .rename("分級", to: "Rating")) == ["私人", "分級|甲", "Rating|甲"])
        #expect(try restricted(after: .delete("私人")) == ["私人", "分級|甲"])
        #expect(try restricted(after: .add(.tag, "私人", in: "人物")) == ["私人", "分級|甲"])
    }

    // MARK: - What is hidden

    @Test func namesNothingHiddenToMergeInto() throws {
        let scene = try scene(
            tags: ["人物|小明", "朋友|秘密|小明"], photos: [["人物|小明"]], restricted: ["朋友|秘密"], hides: true)

        #expect(scene.categories() == ["人物", "朋友"])
        // `朋友` has something hidden in it, and is only the place that something goes to.
        #expect(try saved(scene.answer(.move("人物|小明", to: "朋友"))).tags.contains("朋友|小明"))
        // To where a category of its name has something hidden in it.
        let text = try #require(refused(scene.answer(.rename("人物", to: "朋友"))))
        #expect(text.contains("「朋友」") && text.contains("隱藏私密照片") && !text.contains("秘密"))
    }

    // MARK: - What only photos have

    @Test func putsIntoTheTagListOnlyWhatTheChangeIsAbout() throws {
        let scene = try scene(
            categories: ["角色"], photos: [["角色|原神|胡桃"], ["角色|原神|雷電"], ["角色|崩壞|琪亞娜"], ["海邊"]])

        let renamed = try saved(scene.answer(.rename("角色|原神", to: "Genshin")))
        #expect(renamed.tags == ["角色|Genshin|胡桃", "角色|Genshin|雷電"])
        #expect(renamed.categories == ["角色", "角色|Genshin"])
        let added = try saved(scene.answer(.add(.tag, "綾華", in: "角色|原神")))
        #expect(added.tags == ["角色|原神|綾華"] && added.categories == ["角色", "角色|原神"])
        #expect(try saved(scene.answer(.pin("海邊"))).pins == ["角色", "海邊"])
    }

    /// Two photos with one tag, of which the other one's name is in it: it is a category in All Tags.
    @Test func takesWhatHoldsSomethingForACategory() throws {
        let scene = try scene(photos: [["地點"], ["地點|京都"]])

        #expect(scene.categories() == ["地點"])
        #expect(try asked(scene.answer(.delete("地點"))).contains("1 個標籤"))
        #expect(refused(scene.answer(.add(.tag, "地點", in: nil))) != nil)
    }

    // MARK: - Questions

    @Test func asksAgainOnlyWhereTheQuestionIsAnother() throws {
        let photos: [[TagPath]] = [["地點|京都"], ["地點|京都"]]
        let (one, two) = (
            try scene(tags: ["地點|京都"], photos: Array(photos.prefix(1))), try scene(tags: ["地點|京都"], photos: photos)
        )
        guard case .asks(let question, _) = one.answer(.delete("地點|京都")) else {
            Issue.record("no question")
            return
        }

        #expect(try saved(one.answer(.delete("地點|京都"), agreedTo: question)).tags.isEmpty)
        #expect(try asked(two.answer(.delete("地點|京都"), agreedTo: question)).contains("2 張"))
        #expect(refused(try scene().answer(.delete("地點|京都"), agreedTo: question)) != nil)
    }

    @Test func leavesTheOtherHalfOfAStyle() throws {
        var list = try list(tags: [], categories: ["地點"])
        try list.setStyle(CategoryStyle(color: "red", icon: "leaf.fill"), of: "地點")
        let photos = PhotosToShow(
            KnownPhotos(last: SortedPhotos(unsorted: []), restrictedTags: []), [], tagList: list, locale: locale)
        let scene = try #require(TagScene(photos, rules: Template.builtIn[0].rules, hides: false))

        let new = try saved(scene.answer(.style("地點", color: "blue", icon: nil)))

        #expect(new.style(of: "地點") == CategoryStyle(color: "blue", icon: "leaf.fill"))
    }
}
