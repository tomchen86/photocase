import Foundation
import PhotocaseCore
import Testing

/// Which of the restricted names are one tag.
@Suite struct RestrictedTagNamesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
    }

    /// A library on the MacBook with these tags, which are restricted and which the first photo has, and the second.
    func makeLibrary(_ tags: [TagPath], second: [TagPath] = [], restricted: [TagPath]? = nil) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags), at: at("08:00"))
        try library.restrict(restricted ?? tags, at: at("08:10"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:20")) { $0.tags = tags }
        if !second.isEmpty {
            try library.set("京都/IMG_0002.jpg", at: at("08:20")) { $0.tags = second }
        }
        return library
    }

    @Test func LIBRARY_34_1_followsATagThatWasRenamedTwice() throws {
        var library = try makeLibrary(["分級|限制級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.editTagList(at: at("09:10")) { try $0.rename("分級|R18", to: "成人") }
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級", "分級|R18", "分級|成人"], in: library)
        let files = folder.allFiles
        let old = library.rules.restrictedTags.filter { $0 != "分級|成人" }

        #expect(
            try library.restrictedTagNames() == [
                RestrictedTag(tag: "分級|成人", oldNames: old, isInTagList: true)
            ])
        #expect(folder.allFiles == files)
        // The logs say it to every device.
        #expect(try folder.library(as: iPhone).restrictedTagNames().map(\.tag) == ["分級|成人"])
    }

    @Test func LIBRARY_34_1_takesTheTagsOfAMergeAsOldNames() throws {
        var library = try makeLibrary(["分級|限制級", "分級|輔導級"])
        try library.editTagList(at: at("09:00")) { tags in
            try tags.addTag("成人", in: "分級")
            try tags.merge("分級|限制級", into: "分級|成人")
            try tags.merge("分級|輔導級", into: "分級|成人")
        }
        try folder.expectRestricted(["分級|限制級", "分級|輔導級", "分級|成人"], in: library)

        let entries = try library.restrictedTagNames()

        #expect(
            entries == [
                RestrictedTag(tag: "分級|成人", oldNames: ["分級|限制級", "分級|輔導級"], isInTagList: true)
            ])
    }

    @Test(arguments: [false, true])
    func LIBRARY_34_1_saysThatADeletedTagIsNotInTheTagList(isRenamedFirst: Bool) throws {
        var library = try makeLibrary(["分級|限制級"])
        if isRenamedFirst {
            try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        }
        let name: TagPath = isRenamedFirst ? "分級|R18" : "分級|限制級"
        try library.editTagList(at: at("09:10")) { try $0.delete(name) }

        #expect(
            try library.restrictedTagNames() == [
                RestrictedTag(tag: name, oldNames: isRenamedFirst ? ["分級|限制級"] : [], isInTagList: false)
            ])
    }

    @Test func LIBRARY_34_1_keepsAnOldNameApartThatANewTagHas() throws {
        var library = try makeLibrary(["分級|限制級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.editTagList(at: at("09:10")) { try $0.addTag("限制級", in: "分級") }

        let entries = try library.restrictedTagNames()

        #expect(Set(entries.map(\.tag)) == ["分級|限制級", "分級|R18"])
        #expect(entries.count == 2)
        #expect(entries.allSatisfy { $0.isInTagList && $0.oldNames.isEmpty })
        #expect(entries.map(\.tag) == library.rules.restrictedTags)
    }

    @Test func LIBRARY_34_1_keepsAnOldNameWhoseNewOneIsNotRestricted() throws {
        var library = try makeLibrary(["分級|限制級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.restrict(["分級|限制級"], at: at("09:10"))

        #expect(try library.restrictedTagNames() == [RestrictedTag(tag: "分級|限制級", isInTagList: false)])
    }

    /// `限制級` was one tag until 09:00, and is another one from 10:00 on.
    @Test func LIBRARY_34_1_losesNoNameThatWasUsedAgain() throws {
        var library = try makeLibrary(["分級|限制級", "分級|輔導級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.editTagList(at: at("10:00")) { try $0.rename("分級|輔導級", to: "限制級") }
        try library.editTagList(at: at("10:10")) { try $0.delete("分級|限制級") }
        try folder.expectRestricted(["分級|限制級", "分級|輔導級", "分級|R18"], in: library)

        let entries = try library.restrictedTagNames()

        #expect(entries.count == 2)
        #expect(entries.contains(RestrictedTag(tag: "分級|R18", isInTagList: true)))
        #expect(entries.contains(RestrictedTag(tag: "分級|限制級", oldNames: ["分級|輔導級"], isInTagList: false)))
    }

    @Test func LIBRARY_34_1_doesNotConnectCategories() throws {
        var library = try makeLibrary(["分級|限制級"], restricted: ["分級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級", to: "Rating") }
        try folder.expectRestricted(["分級", "Rating"], in: library)

        let entries = try library.restrictedTagNames()

        #expect(
            entries == [
                RestrictedTag(tag: "分級", isInTagList: false), RestrictedTag(tag: "Rating", isInTagList: true),
            ])
    }

    @Test func LIBRARY_34_1_givesANameOnce() throws {
        try folder.write(#"{"restrictedTags": ["人物|家人", "人物|家人", "分級|限制級"]}"#, to: settingsFile)
        try folder.write(#"{"categories": [{"name": "人物", "tags": ["家人"]}]}"#, to: tagListFile)

        #expect(
            try folder.library(as: nil).restrictedTagNames() == [
                RestrictedTag(tag: "人物|家人", isInTagList: true),
                RestrictedTag(tag: "分級|限制級", isInTagList: false),
            ])
    }
}
