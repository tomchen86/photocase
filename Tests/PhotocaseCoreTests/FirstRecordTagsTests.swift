import Foundation
import Testing

@testable import PhotocaseCore

/// The tags of a first record where a file carries only the last name of one.
@Suite final class FirstRecordTagsTests {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
    let device = Device(id: UUID().uuidString.lowercased(), name: "Mac")

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    /// Adds `a.CR2` with this name in the `.xmp` file beside it, and gives the tags of its first record.
    private func tags(of name: String, in library: inout Library) throws -> [TagPath]? {
        try Data("a".utf8).write(to: folder.appendingPathComponent("a.CR2"))
        let xmp = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
            <rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:subject><rdf:Bag><rdf:li>\(name)</rdf:li>\
            </rdf:Bag></dc:subject></rdf:Description></rdf:RDF></x:xmpmeta>
            """
        try Data(xmp.utf8).write(to: folder.appendingPathComponent("a.xmp"))
        try library.bringUpToDate()
        return try library.record(of: "a.CR2")?.values.tags
    }

    /// An app keeps a library open for days, and the tag of another device can arrive together with the photo.
    @Test func takesTheNamesThatTheTagListHasByNow() throws {
        var open = try Library.open(folder, as: device)
        var other = try Library.open(folder, as: device)
        var list = other.tagList
        try list.addCategory("類型", in: nil)
        try list.addTag("泳裝", in: "類型")
        try other.save(list)

        #expect(try tags(of: "泳裝", in: &open) == ["類型|泳裝"])
    }

    /// Every name of a renamed tag stays restricted, and the tag list has only the newest one.
    @Test func takesTheNewerNameOfARestrictedTag() throws {
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        try list.addCategory("分級", in: nil)
        try list.addTag("限制級", in: "分級")
        try library.save(list)
        try restrict(["分級|限制級"], in: &library)
        for (path, name) in [("分級", "Rating"), ("Rating|限制級", "R18")] as [(TagPath, String)] {
            list = library.tagList
            try list.rename(path, to: name)
            try library.save(list)
        }

        #expect(try tags(of: "限制級", in: &library) == ["Rating|限制級"])
        #expect(library.rules.restrictedTags.contains("Rating|限制級"))
    }

    /// Until the end of an update, the settings also have what another device no longer restricts. With the name of that
    /// tag, a photo that can have the private one would show. Where none stays, it is still the tag that the photo has.
    @Test(arguments: [["分級|限制級"], []] as [[TagPath]]) func takesTheTagThatStaysRestricted(staying: [TagPath]) throws {
        var library = try Library.open(folder, as: device)
        try restrict(["分級|限制級", "舊的|限制級"], in: &library)
        let settings = folder.appendingPathComponent(Library.settingsFile)
        let before = try Data(contentsOf: settings)
        var other = try Library.open(folder, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
        try restrict(staying, in: &other)
        // Its log is here, and its settings are not yet.
        try before.write(to: settings)

        #expect(try tags(of: "限制級", in: &library) == [staying.last ?? "舊的|限制級"])
        #expect(library.rules.restrictedTags == staying)
    }

    /// Nobody can tell which of the two the photo has. Where both are private, by themselves or by their category, it is.
    @Test(arguments: [["分級|限制級", "舊的"], ["分級|限制級"]] as [[TagPath]]) func takesOneOfTwoPrivateTags(restricted: [TagPath])
        throws
    {
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        for category in ["分級", "舊的"] {
            try list.addCategory(category, in: nil)
            try list.addTag("限制級", in: TagPath(category))
        }
        try library.save(list)
        try restrict(restricted, in: &library)

        #expect(try tags(of: "限制級", in: &library) == [restricted.count == 2 ? "分級|限制級" : "限制級"])
    }

    /// The iPhone took one of the two off, and only its log is here. The photo can have that one.
    @Test func keepsTheNameWhereOneOfTwoPrivateTagsIsTakenOff() throws {
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        for tag in ["分級|限制級", "舊的|限制級"] as [TagPath] { try list.add(tag) }
        try library.save(list, at: at(0))
        try restrict(["分級|限制級", "舊的|限制級"], in: &library, at: at(10))
        let settings = folder.appendingPathComponent(Library.settingsFile)
        let before = try Data(contentsOf: settings)
        var other = try Library.open(folder, as: DeviceFolder.phone)
        try restrict(["分級|限制級"], in: &other, at: at(20))
        try before.write(to: settings)

        #expect(try tags(of: "限制級", in: &library) == ["限制級"])
    }

    /// The iPhone took one of the two off and restricted it again. Of its log only the first line is here, and its settings
    /// state the time of the second change (LIBRARY-38.1). So the photo has one of two that stay private.
    @Test func takesOneOfTwoPrivateTagsWhereTheSettingsKnowMoreThanTheLog() throws {
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        for tag in ["分級|限制級", "舊的|限制級"] as [TagPath] { try list.add(tag) }
        try library.save(list, at: at(0))
        try restrict(["分級|限制級", "舊的|限制級"], in: &library, at: at(10))
        var other = try Library.open(folder, as: DeviceFolder.phone)
        try restrict(["分級|限制級"], in: &other, at: at(20))
        let log = folder.appendingPathComponent(DeviceFolder.phone.log)
        let first = try Data(contentsOf: log)
        try restrict(["分級|限制級", "舊的|限制級"], in: &other, at: at(30))
        try first.write(to: log)

        #expect(try tags(of: "限制級", in: &library) == ["分級|限制級"])
        #expect(library.rules.restrictedTags == ["分級|限制級", "舊的|限制級"])
    }

    /// The iPhone took both off and had not heard that one of them had got another name. That one is restricted again beside
    /// its new name (LIBRARY-32.1), and with the other a photo that can have it would show.
    @Test func takesTheTagThatItsOtherNameKeepsRestricted() throws {
        var library = try Library.open(folder, as: device)
        var list = library.tagList
        try list.add("分級|限制級")
        try library.save(list, at: at(0))
        try restrict(["分級|限制級", "舊的|限制級"], in: &library, at: at(10))
        try Data("b".utf8).write(to: folder.appendingPathComponent("b.jpg"))
        try library.change(["b.jpg"], at: at(20)) { $1.tags = ["分級|限制級"] }
        let settings = folder.appendingPathComponent(Library.settingsFile)
        let before = try Data(contentsOf: settings)
        var other = try Library.open(folder, as: DeviceFolder.phone)
        try restrict([], in: &other, at: at(40))
        let log = folder.appendingPathComponent(DeviceFolder.phone.log)
        let line = try Data(contentsOf: log)
        // Its log comes after the rename, and its settings do not come.
        try FileManager.default.removeItem(at: log)
        try before.write(to: settings)
        list = library.tagList
        try list.rename("分級|限制級", to: "R18")
        try library.save(list, at: at(30))
        #expect(library.rules.restrictedTags == ["分級|限制級", "舊的|限制級", "分級|R18"])
        try line.write(to: log)

        #expect(try tags(of: "限制級", in: &library) == ["分級|限制級"])
        #expect(library.rules.restrictedTags == ["分級|限制級", "分級|R18"])
    }

    private func restrict(_ tags: [TagPath], in library: inout Library, at time: Date = Date()) throws {
        var rules = library.rules
        rules.restrictedTags = tags
        try library.save(rules, at: time)
    }
}
