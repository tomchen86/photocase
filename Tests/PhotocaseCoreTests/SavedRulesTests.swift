import Foundation
import Testing

@testable import PhotocaseCore

/// Another device changed another rule while it was offline. The drive keeps its settings as another version of those here, and
/// no update has taken them in yet.
@Suite final class SavedRulesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID().uuidString)")
    private let (tag, other): (TagPath, TagPath) = ("分級|限制級", "工作|合約")

    deinit { try? FileManager.default.removeItem(at: root) }

    /// That version still restricts a tag that a person made public here, as an update would find out. So no save restricts it
    /// again: with two names of one tag, taking off the one would bring back the other each time.
    @Test(arguments: [false, true]) func leaveATagPublicThatOnlyAnotherVersionRestricts(hasTwoNames: Bool) throws {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/1.jpg"])
        try mac.save(at: 0) { for tag in [tag, other] { try $0.add(tag) } }
        try mac.restrict([tag], at: 10)
        if hasTwoNames { try mac.save(at: 20) { _ = try $0.rename(tag, to: "R18") } }
        #expect(mac.library.rules.restrictedTags == (hasTwoNames ? [tag, "分級|R18"] : [tag]))
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        var (library, rules) = (phone.library, phone.library.rules)
        rules.folderRule = "{yyyy}"
        try library.save(rules, at: at(30))

        try mac.restrict(hasTwoNames ? ["分級|R18"] : [], at: 40)
        mac.drive.keep(try phone.contents(Library.settingsFile), of: Library.settingsFile)
        let last = hasTwoNames ? [] : [other]
        try mac.restrict(last, at: 50)
        #expect(mac.library.rules.restrictedTags == last)
        try mac.library.bringUpToDate()
        #expect(mac.library.rules.restrictedTags == last)
    }

    /// Nobody could make a tag private until such a version is gone. The next update reports it.
    @Test func goOnWithoutAVersionThatCannotBeRead() throws {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/1.jpg"])
        try mac.save(at: 0) { for tag in [other, tag] { try $0.add(tag) } }
        try mac.restrict([other], at: 5)
        mac.drive.keep(Data("not json".utf8), of: Library.settingsFile)
        try mac.restrict([other, tag], at: 10)
        #expect(try mac.open().rules.restrictedTags == [other, tag])
        #expect(try mac.library.bringUpToDate().unreadable == [Library.settingsFile])
        #expect(mac.library.rules.restrictedTags == [other, tag])
    }
}
