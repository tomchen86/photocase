import Foundation
import Testing

@testable import PhotocaseCore

/// What the app asks of a library that it opened, where files of it are not there.
@Suite struct OpenedInTheAppTests {
    let folder: URL
    let settings: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
        settings = folder.appendingPathComponent(Library.settingsFile)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A library with `旅行/a.png`, which is damaged, and with 私人 restricted in the log and the settings.
    private func makeLibrary() throws -> Library {
        let photo = folder.appendingPathComponent("旅行/a.png")
        try FileManager.default.createDirectory(
            at: photo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a".utf8).write(to: photo)
        let device = Device(id: UUID().uuidString.lowercased(), name: "Mac")
        var library = try Library.open(folder, as: device)
        var tags = library.tagList
        try tags.addTag("私人", in: nil)
        try library.save(tags)
        var rules = library.rules
        rules.restrictedTags = ["私人"]
        try library.save(rules)
        return library
    }

    /// Every file of the library with what it holds.
    private var files: [String: Data] {
        let paths = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
        return Dictionary(
            uniqueKeysWithValues: paths.compactMap { path in
                (try? Data(contentsOf: folder.appendingPathComponent(path))).map { (path, $0) }
            })
    }

    @Test func givesTheListOfARefreshWithoutReadingAPhoto() async throws {
        var library = try makeLibrary()
        let list = try await library.refresh().list
        try Data("another".utf8).write(to: folder.appendingPathComponent("旅行/b.png"))

        let report = try library.bringUpToDateWithList()

        #expect(list.items.map(\.photo) == ["旅行/a.png"])
        #expect(report.list.items.map(\.photo) == ["旅行/a.png", "旅行/b.png"])
        #expect(report.list.items.map(\.contents) == [.damaged, .pending])
        #expect(try library.photoList() == list)
    }

    /// The log has more than the settings, so that there is something to write.
    @Test func bringsNothingUpToDateWhereNoPhotoIsAtItsPlace() async throws {
        var library = try makeLibrary()
        try await library.refresh()
        try Data("{}".utf8).write(to: settings)
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent("旅行"), to: folder.appendingPathComponent("遊記"))
        let before = files

        #expect(throws: LibraryError.foundNoPhotos) { try library.bringUpToDateWithList() }

        #expect(files == before)
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent("遊記"), to: folder.appendingPathComponent("旅行"))
        #expect(try library.bringUpToDateWithList().list.items.count == 1)
        #expect(files != before)
    }

    /// Takes the settings away, and opens the library without them.
    private func goOnWithoutSettings(as device: Device?) throws -> Library {
        try FileManager.default.removeItem(at: settings)
        var library = try Library.open(folder, as: device)
        library.makesNoSettings = true
        try library.bringUpToDate()
        return library
    }

    /// Settings that are gone for good are asked for at each start until a person saves new ones, and these can be right as
    /// they are. What the log restricts is in them at once, with the times of its changes: a device to which they come
    /// before a log takes nothing off for what they know (LIBRARY-38.1).
    @Test(arguments: [["私人"], []] as [[TagPath]]) func makesSettingsThatAPersonSavesAsTheyAre(restricted: [TagPath])
        throws
    {
        var before = try makeLibrary()
        var rules = before.rules
        rules.restrictedTags = restricted
        try before.save(rules)
        let old = try JSONObject(data: Data(contentsOf: settings))
        var library = try goOnWithoutSettings(as: before.device)
        #expect(library.filesNotHad == [Library.settingsFile])

        try library.save(library.rules)

        #expect(library.filesNotHad.isEmpty)
        #expect(try Library.open(folder).rules.restrictedTags == restricted)
        let made = try JSONObject(data: Data(contentsOf: settings))
        #expect(made["restrictedTagsSince"] == old["restrictedTagsSince"])
        #expect((made["restrictedTagsSince"] == nil) == restricted.isEmpty)
        #expect(made["restrictedTagsChanged"] == old["restrictedTagsChanged"])
    }

    /// The log of another device comes while a person has the settings open, and the library is brought up to date, or it
    /// comes before, and only the open settings have heard of it.
    @Test(arguments: [true, false]) func makesSettingsWithWhatIsRestrictedByNow(areOpen: Bool) throws {
        var library = try goOnWithoutSettings(as: makeLibrary().device)
        var opened = library.rules
        var phone = try Library.open(folder, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
        var rules = phone.rules
        rules.restrictedTags = ["分級|限制級"]
        try phone.save(rules)
        // Its settings have not come.
        try FileManager.default.removeItem(at: settings)
        if areOpen {
            try library.bringUpToDate()
        } else {
            var read = library
            try read.readAgain()
            opened = read.rules
        }

        rules = opened
        rules.folderRule = "{yyyy}"
        try library.save(rules, changedFrom: opened)

        let saved = try Library.open(folder).rules
        #expect(saved.folderRule == "{yyyy}" && saved.restrictedTags == ["私人", "分級|限制級"])
    }

    /// The library then has the tag list that the file holds, and still nothing but itself says what is restricted.
    @Test func keepsWhatIsRestrictedWhereATagListIsRefused() throws {
        var library = try goOnWithoutSettings(as: makeLibrary().device)
        var (refused, tags) = (library.tagList, library.tagList)
        try refused.rename("私人", to: "秘密")
        try tags.rename("私人", to: "日記")
        var other = library
        try other.save(tags)

        #expect(throws: TagListError.self) { try library.save(refused) }

        #expect(library.tagList.tags == ["日記"])
        #expect(library.rules.restrictedTags == ["私人"])
        try library.readAgain()
        #expect(library.rules.restrictedTags == ["私人", "日記"])
    }

    /// The new name of a restricted tag is in the log, and the settings are made only where a person saves them.
    @Test func makesNoSettingsWhereATagIsRenamed() throws {
        let device = try #require(try makeLibrary().device)
        try FileManager.default.removeItem(at: settings)
        var library = try Library.open(folder, as: device)
        library.makesNoSettings = true
        #expect(library.filesNotHad == [Library.settingsFile])
        try library.bringUpToDate()
        #expect(library.rules.restrictedTags == ["私人"])
        var tags = library.tagList
        try tags.rename("私人", to: "秘密")

        try library.save(tags)
        try library.bringUpToDate()

        #expect(Set(library.rules.restrictedTags) == ["私人", "秘密"])
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        try library.bringUpToDate()
        #expect(library.filesNotHad.isEmpty)
        let saved = try Library.open(folder).rules
        #expect(saved.folderRule == "{yyyy}" && Set(saved.restrictedTags) == ["私人", "秘密"])
    }

    // MARK: - What happens meanwhile

    enum Call: CaseIterable { case readAgain, saveAsTheyAre, save, update, refresh }

    /// Another device changed the settings since the app read them. Whatever the app asks for next, it then has the rules
    /// that the file holds.
    @Test(arguments: Call.allCases) func hasTheRulesOfTheSettingsAfter(_ call: Call) async throws {
        var library = try makeLibrary()
        var other = try Library.open(folder, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
        var rules = other.rules
        rules.restrictedTags = ["分級|限制級"]
        rules.folderRule = "{yyyy}"
        try other.save(rules)

        switch call {
        case .readAgain: try library.readAgain()
        case .saveAsTheyAre: try library.save(library.rules)
        case .save:
            rules = library.rules
            rules.restrictedTags.append("工作")
            try library.save(rules)
        case .update: _ = try library.bringUpToDateWithList()
        case .refresh: _ = try await library.refresh()
        }

        #expect(library.rules.folderRule == "{yyyy}" && library.rules.restrictedTags.contains("分級|限制級"))
        #expect(library.rules == (try Library.open(folder).rules))
    }

    /// The MacBook's library, in which `旅行/1.jpg` has the restricted tag 分級|限制級, and what the iPhone makes of a copy.
    private func library(_ change: (inout DeviceFolder) throws -> Void) throws -> (
        mac: DeviceFolder, phone: DeviceFolder
    ) {
        var mac = try DeviceFolder(
            folder.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/1.jpg", "旅行/2.jpg"])
        try mac.save(at: 0) { try $0.add("分級|限制級") }
        try mac.restrict(["分級|限制級"], at: 10)
        try mac.library.change(["旅行/1.jpg"], at: at(20)) { $1.tags = ["分級|限制級"] }
        var phone = try mac.copy(to: folder.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try change(&phone)
        return (mac, phone)
    }

    /// The photos of the list that the update of the app gives, but for those that are hidden.
    private func shown(in device: inout DeviceFolder) throws -> [PhotoItem] {
        let list = try device.library.bringUpToDateWithList().list
        return list.items.filter(PhotoFilter(hiddenTags: device.library.rules.restrictedTags).matches)
    }

    private static let tagFile = "旅行/_photocase.json"

    /// Another program changes a record just as the update writes what the iPhone's log gave the photo. The update starts
    /// over once (RECORDS-45.1).
    @Test(arguments: [1, 2]) func startsOverWhereARecordChangesMeanwhile(times: Int) throws {
        var (mac, phone) = try library {
            _ = try $0.library.change(["旅行/2.jpg"], at: at(100)) { $1.rating = 5 }
        }
        let written = try (1...times).map { time in
            let other = try mac.copy(to: folder.appendingPathComponent("\(time)"))
            try other.library.change(["旅行/2.jpg"], at: at(50)) { $1.tags = [TagPath("第\(time)次")] }
            return try other.contents(Self.tagFile)
        }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let file = mac.folder.appendingPathComponent(Self.tagFile)
        mac.drive.whenAsked(for: Self.tagFile) { if $0 <= times { try written[$0 - 1].write(to: file) } }

        if times == 2 {
            #expect(throws: LibraryError.concurrentChange(file: Self.tagFile)) {
                try mac.library.bringUpToDateWithList()
            }
        }
        let shown = try shown(in: &mac)

        #expect(shown.map(\.photo) == ["旅行/2.jpg"])
        #expect(shown.map(\.record) == [.values(RecordValues(tags: [TagPath("第\(times)次")], rating: 5))])
    }

    /// The drive takes the tag file away just as the update writes it, and only that file says that the photo is private.
    /// The update, which starts over, still knows that there was a record.
    @Test func hidesAPhotoWhoseRecordGoesMeanwhile() throws {
        var (mac, phone) = try library {
            _ = try $0.library.change(["旅行/2.jpg"], at: at(100)) { $1.rating = 5 }
        }
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(DeviceFolder.mac.log))
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let file = mac.folder.appendingPathComponent(Self.tagFile)
        mac.drive.whenAsked(for: Self.tagFile) { if $0 == 1 { try FileManager.default.removeItem(at: file) } }

        let shown = try shown(in: &mac)

        #expect(shown.map(\.photo) == ["旅行/2.jpg"])
        #expect(shown.map(\.record) == [.values(RecordValues(rating: 5))])
    }

    /// The iPhone gave the other photo the restricted tag too. Its log comes while the library is brought up to date, and its
    /// tag file comes later.
    @Test func hidesAPhotoThatGetsTheTagMeanwhile() throws {
        var (mac, phone) = try library {
            _ = try $0.library.change(["旅行/2.jpg"], at: at(100)) { $1.tags = ["分級|限制級"] }
        }
        let log = mac.folder.appendingPathComponent(DeviceFolder.phone.log)
        let lines = try phone.contents(DeviceFolder.phone.log)
        try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        mac.drive.whenAsked(for: Self.tagFile) { if $0 == 1 { try lines.write(to: log) } }

        #expect(try shown(in: &mac).isEmpty)
        #expect(try mac.library.record(of: "旅行/2.jpg") == nil)
    }

    /// The iPhone gave the restricted tag another name, and took the old one off. Its log and its settings come while the
    /// library is brought up to date, and its tag file comes later.
    @Test func hidesAPhotoWhoseTagGetsAnotherNameMeanwhile() throws {
        var (mac, phone) = try library {
            try $0.save(at: 100) { try $0.rename("分級|限制級", to: "R18") }
            try $0.restrict(["分級|R18"], at: 110)
        }
        let coming = try [DeviceFolder.phone.log, Library.settingsFile].map {
            (file: mac.folder.appendingPathComponent($0), contents: try phone.contents($0))
        }
        for (file, _) in coming {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        mac.drive.whenAsked(for: Self.tagFile) {
            if $0 == 1 { for (file, contents) in coming { try contents.write(to: file) } }
        }

        #expect(try shown(in: &mac).map(\.photo) == ["旅行/2.jpg"])
        #expect(try mac.library.record(of: "旅行/1.jpg")?.values.tags == ["分級|限制級"])
        #expect(mac.library.rules.restrictedTags.contains("分級|限制級"))
        #expect(try shown(in: &mac).map(\.photo) == ["旅行/2.jpg"])
        #expect(mac.library.rules.restrictedTags == ["分級|R18"])
        #expect(try mac.library.record(of: "旅行/1.jpg")?.values.tags == ["分級|R18"])
    }

    /// An old name hides a photo only where the line with the new one has just come, and the new one is private. Here a
    /// person took the old name of the private tag off, and gave it to a photo. And the iPhone's line, which has just come,
    /// gives another public tag of that photo a new name.
    @Test func showsAPhotoWithOldNamesThatArePublic() throws {
        var (mac, phone) = try library {
            try $0.save(at: 100) { try $0.rename("分級|限制級", to: "R18") }
            try $0.restrict(["分級|R18"], at: 110)
            try $0.save(at: 120) { try $0.add("地點|京都") }
        }
        for file in try phone.files(otherThanIn: mac) { try mac.replace(file, with: phone.contents(file)) }
        try mac.library.bringUpToDate()
        try mac.library.change(["旅行/2.jpg"], at: at(130)) { $1.tags = ["分級|限制級", "地點|京都"] }
        try phone.replace(Self.tagFile, with: mac.contents(Self.tagFile))
        try phone.save(at: 140) { try $0.rename("地點|京都", to: "平安京") }
        let log = mac.folder.appendingPathComponent(DeviceFolder.phone.log)
        let lines = try phone.contents(DeviceFolder.phone.log)
        mac.drive.whenAsked(for: Self.tagFile) { if $0 == 1 { try lines.write(to: log) } }

        #expect(try shown(in: &mac).map(\.photo) == ["旅行/2.jpg"])
        #expect(try mac.library.record(of: "旅行/2.jpg")?.values.tags == ["分級|限制級", "地點|京都"])
        #expect(mac.library.rules.restrictedTags == ["分級|R18"])
    }
}
