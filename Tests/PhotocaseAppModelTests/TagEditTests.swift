import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// Where a change takes the categories and tags.
@Suite struct TagEditTests {
    @Test(
        arguments: [
            (.rename("地點", to: "Places"), "地點|京都", "Places|京都"), (.rename("地點", to: "Places"), "地點", "Places"),
            (.rename("地點|京都", to: "Kyoto"), "地點|京都府", "地點|京都府"), (.move("地點|關西", to: nil), "地點|關西|京都", "關西|京都"),
            (.move("地點|京都", to: "日本|關西"), "地點|京都", "日本|關西|京都"),
            (.merge("人物|小明", into: "朋友|阿明"), "人物|小明", "朋友|阿明"), (.delete("地點"), "地點|京都", nil),
            (.add(.tag, "京都", in: "地點"), "地點|京都", "地點|京都"), (.pin("地點"), "地點|京都", "地點|京都"),
        ] as [(TagEdit, TagPath, TagPath?)])
    func followsAChange(edit: TagEdit, old: TagPath, new: TagPath?) {
        #expect(edit.follow(old) == new)
    }

    @Test func changesOfPhotosFollowInOrder() {
        let edits = [TagEdit.rename("地點|京都", to: "Kyoto"), .move("地點|Kyoto", to: "日本")]
        #expect(PhotoChange.add("地點|京都").following(edits, of: []) == .add("日本|Kyoto"))
        #expect(PhotoChange.addNew("地點|京都").following(edits, of: []) == .addNew("日本|Kyoto"))
        #expect(PhotoChange.takeOff("地點|京都").following(edits, of: []) == .takeOff("日本|Kyoto"))
        #expect(PhotoChange.rating(3).following(edits, of: []) == .rating(3))
        #expect(PhotoChange.add("地點|京都").following(edits + [.delete("日本")], of: []) == nil)
        // Never what a person typed.
        #expect(PhotoChange.text(.title, "京都").following(edits, of: []) == .text(.title, "京都"))
    }

    /// As if the one had been taken off before the two became one.
    /// Each of several tags goes its own way, and all others stay.
    @Test func followsEachOfSeveralTags() {
        let moved = TagEdit.several(SeveralTags([.move("甲|一", to: "乙"), .merge("甲|二", into: "乙|二")]))
        let deleted = TagEdit.several(SeveralTags([.delete("甲|一"), .delete("甲|二")]))

        #expect((["甲|一", "甲|二", "甲|三", "甲"] as [TagPath]).map(moved.follow) == ["乙|一", "乙|二", "甲|三", "甲"])
        #expect((["甲|一", "甲|二", "甲|三"] as [TagPath]).map(deleted.follow) == [nil, nil, "甲|三"])
        #expect(moved.isOfPhotos && deleted.isOfPhotos)
    }

    @Test func keepsATagIntoWhichAnotherWasMergedThatIsTakenOff() {
        let (edits, off) = ([TagEdit.merge("人物|小明", into: "朋友|小明")], PhotoChange.takeOff("人物|小明"))
        #expect(off.following(edits, of: ["人物|小明", "朋友|小明"]) == nil)
        #expect(off.following(edits, of: ["人物|小明", "地點|京都"]) == .takeOff("朋友|小明"))
        #expect(PhotoChange.takeOff("朋友|小明").following(edits, of: ["地點|京都"]) == .takeOff("朋友|小明"))
    }

    @Test(arguments: TemplateUse.allCases) func leavesEachTagWhereItIsUnderATemplate(use: TemplateUse) throws {
        var tagList = TagList()
        try tagList.addCategory("人物", in: nil)
        try tagList.addTag("小明", in: "人物")
        let template = Template(name: "旅行", tagList: tagList, rules: Template.builtIn[0].rules)
        let edits = [TagEdit.apply(TemplateToApply(template: template), use)]
        for change in [PhotoChange.add("人物|小明"), .addNew("人物|小明"), .takeOff("人物|小明"), .takeOff("地點|京都")] {
            #expect(change.following(edits, of: ["人物|小明", "朋友|小明", "地點|京都"]) == change)
        }
    }

    private func items(_ tags: TagPath...) -> [TagListItem] { tags.map { TagListItem(.tag, $0) } }

    @Test func knowsWhereALineIsNow() {
        var fates = TagFates()
        fates.note(.rename("地點|京都", to: "Kyoto"), of: items("地點|京都", "地點|大阪"))
        fates.note(.move("地點|Kyoto", to: nil), of: items("地點|Kyoto", "地點|大阪"))
        #expect(fates.now("地點|京都") == "Kyoto" && fates.now("地點|Kyoto") == "Kyoto")
        #expect(fates.now("地點|大阪") == "地點|大阪")
        fates.note(.delete("Kyoto"), of: items("Kyoto", "地點|大阪"))
        #expect(fates.now("地點|京都") == nil && fates.now("Kyoto") == nil)
    }

    @Test func tellsOnceWhatIsThereAgain() {
        var fates = TagFates()
        fates.note(.rename("人物|家人", to: "親人"), of: items("人物|家人", "人物|朋友"))
        let (old, both) = (items("人物|親人", "人物|朋友"), items("人物|親人", "人物|朋友", "人物|家人"))
        #expect(fates.comeBack(among: old) == [])
        #expect(fates.comeBack(among: both) == ["人物|家人"] && fates.comeBack(among: both) == [])
        #expect(fates.comeBack(among: old) == [] && fates.comeBack(among: both) == ["人物|家人"])
    }

    /// Written another way it is the same one, and one that the person made is no surprise.
    @Test func tellsNothingOfWhatThePersonMade() {
        var fates = TagFates()
        fates.note(.rename("类型|cosplay", to: "Cosplay"), of: items("类型|cosplay"))
        fates.note(.rename("人物|家人", to: "親人"), of: items("人物|家人"))
        fates.note(.rename("人物|親人", to: "家人"), of: items("人物|親人"))
        fates.note(.delete("地點|京都"), of: items("地點|京都"))
        fates.note(.add(.tag, "京都", in: "地點"), of: [])
        fates.note(.delete("海邊"), of: items("海邊"))
        fates.noteAdded("海邊")
        #expect(fates.comeBack(among: items("类型|Cosplay", "人物|家人", "地點|京都", "海邊")) == [])
    }
}
