import Foundation
import PhotocaseCore
import Testing

/// What a save of the rules, or a refresh, hides at once and not only with the next update. A library that is watched
/// starts none for what the app itself writes, so until then private photos would show.
@Suite struct RestrictedAtOnceTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/a.png"

    init() throws {
        folder = try TestFolder()
        try folder.image(photo.path)
    }

    /// A library on the MacBook with these tags, restricted tags, and tags of the photo.
    func makeLibrary(
        tags: [TagPath], restricted: [TagPath] = [], photo tagsOfPhoto: [TagPath], in drive: TestCloudDrive? = nil
    ) throws -> Library {
        var library = try folder.library(as: macBook, in: drive)
        try library.save(try makeTagList(tags: tags), at: at("07:50"))
        if !restricted.isEmpty { try library.restrict(restricted, at: at("08:00")) }
        try library.set(photo, at: at("08:30")) { $0.tags = tagsOfPhoto }
        return library
    }

    /// A line of the iPhone's log that gives the photo one tag in the place of another. It is a rename where the line says so.
    func replaced(_ old: String, by new: String, at time: String, isRename: Bool = false, restricts: [String] = [])
        throws -> String
    {
        let size = try #require(folder.data(photo.path)).count
        let change = logged(
            photo, size: size, changed: at(time), before: ["tags": [old]], after: ["tags": [new]])
        return logLine(
            id: "p-\(time)", time: at(time), [change],
            restrictedTags: restricts.isEmpty ? nil : loggedRestricted(changed: at(time), added: restricts),
            tagChanges: isRename ? [old: new] : nil)
    }

    /// A line of the iPhone's log that changes the restricted tags alone.
    func restricted(at time: String, added: [String] = [], removed: [String] = []) -> String {
        let change = loggedRestricted(changed: at(time), added: added, removed: removed)
        return logLine(id: "p-\(time)", time: at(time), [], restrictedTags: change)
    }

    /// Expects that the last line of the MacBook's log states these changes to the restricted tags. Its file is that of
    /// the day on which the test runs where a template was applied.
    func expectLogged(
        added: [String] = [], removed: [String] = [], sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let last = try #require(folder.files(under: folder.logFolder(macBook)).keys.max())
        let day = URL(fileURLWithPath: last).deletingPathExtension().lastPathComponent
        let change = folder.loggedRestrictedTags(try folder.logLines(macBook, day: day).last)
        #expect(change?.added == added, sourceLocation: sourceLocation)
        #expect(change?.removed == removed, sourceLocation: sourceLocation)
    }

    // MARK: - A save of the rules

    /// The new name is restricted by a person, or by the rules of a template.
    @Test(arguments: [false, true])
    func LIBRARY_39_1_restrictsTheOlderNameThatAPhotoHas(byATemplate: Bool) throws {
        var library = try makeLibrary(tags: ["分級|限制級"], photo: ["分級|限制級"])
        let renamed = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.undo(try #require(renamed.change).id, at: at("09:10"))

        if byATemplate {
            var rules = library.rules
            rules.restrictedTags = ["分級|R18"]
            let template = Template(name: "分級", tagList: library.tagList, rules: rules)
            try library.apply(template, replacingRules: true)
        } else {
            try library.restrict(["分級|R18"], at: at("09:30"))
        }

        #expect(try library.values(of: photo)?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
        try expectLogged(added: ["分級|R18"])
        let files = folder.allFiles
        try library.bringUpToDate()
        #expect(folder.allFiles == files)
    }

    @Test func LIBRARY_39_1_restrictsWhatOnlyALogRestricts() throws {
        var library = try makeLibrary(tags: ["私人", "工作"], photo: ["私人"])
        try folder.writeLog(iPhone, [restricted(at: "09:00", added: ["私人"])])

        try library.restrict(["工作"], at: at("10:00"))

        try folder.expectRestricted(["私人", "工作"], in: library)
        try expectLogged(added: ["工作"])
    }

    /// The iPhone's log says that the tag is private by itself, or another version of the settings does.
    @Test(arguments: [false, true])
    func LIBRARY_39_1_keepsATagPrivateWhoseCategoryIsTakenOff(byAnotherVersion: Bool) throws {
        _ = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級"], photo: ["分級|限制級"])
        let drive = TestCloudDrive(folder)
        var library = try folder.library(in: drive)
        if byAnotherVersion {
            drive.keep(#"{"restrictedTags": ["分級|限制級"]}"#, asVersion: "v1", of: settingsFile)
        } else {
            try folder.writeLog(iPhone, [restricted(at: "09:00", added: ["分級|限制級"])])
        }

        try library.restrict([], at: at("10:00"))

        try folder.expectRestricted(["分級|限制級"], in: library)
        try expectLogged(removed: ["分級"])
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級"], in: library)
    }

    /// The iPhone moved the tag into another category, and only its log says so: the photo still has the old name, which is
    /// in the category that the person takes off.
    @Test func LIBRARY_39_1_keepsTheOldNamePrivateWhoseCategoryIsTakenOff() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級"], photo: ["分級|限制級"])
        let moved = try replaced(
            "分級|限制級", by: "朋友|限制級", at: "09:00", isRename: true, restricts: ["朋友|限制級"])
        try folder.writeLog(iPhone, [moved])

        try library.restrict([], at: at("10:00"))

        #expect(try library.values(of: photo)?.tags == ["分級|限制級"])
        try folder.expectRestricted(["朋友|限制級", "分級|限制級"], in: library)
        try library.bringUpToDate()
        #expect(try library.values(of: photo)?.tags == ["朋友|限制級"])
        try folder.expectRestricted(["朋友|限制級"], in: library)
    }

    /// The name that lies between the two is known from the iPhone's log alone. The line has to say that it stays, or the
    /// name that the person takes off comes back through it.
    @Test func LIBRARY_39_1_leavesANameOffWhoseNextNameOnlyALogTells() throws {
        _ = try makeLibrary(tags: ["分級|限制級", "分級|大人"], photo: ["分級|限制級"])
        try folder.write(#"{"restrictedTags": ["分級|限制級", "分級|大人"]}"#, to: settingsFile)
        var library = try folder.library()
        try folder.writeLog(
            iPhone,
            [
                try replaced("分級|限制級", by: "分級|成人", at: "09:00", isRename: true),
                try replaced("分級|成人", by: "分級|大人", at: "09:10", isRename: true),
            ])

        try library.restrict(["分級|大人"], at: at("10:00"))

        try folder.expectRestricted(["分級|大人", "分級|成人"], in: library)
        try library.bringUpToDate()
        #expect(try library.values(of: photo)?.tags == ["分級|大人"])
        try folder.expectRestricted(["分級|大人", "分級|成人"], in: library)
    }

    @Test func LIBRARY_39_1_leavesItToAnUpdateToTakeATagOff() throws {
        var library = try makeLibrary(
            tags: ["朋友|阿明", "私人", "工作"], restricted: ["朋友|阿明"], photo: ["朋友|阿明"])
        try folder.writeLog(
            iPhone,
            [
                try replaced("朋友|阿明", by: "私人", at: "09:00", restricts: ["私人"]),
                restricted(at: "09:10", removed: ["朋友|阿明"]),
            ])

        try library.restrict(["朋友|阿明", "工作"], at: at("10:00"))

        #expect(try library.values(of: photo)?.tags == ["朋友|阿明"])
        try folder.expectRestricted(["朋友|阿明", "私人", "工作"], in: library)
        try library.bringUpToDate()
        #expect(try library.values(of: photo)?.tags == ["私人"])
        try folder.expectRestricted(["私人", "工作"], in: library)
    }

    // MARK: - A refresh

    /// The iPhone gave the photo another private tag and then made the first one public. Its log comes once the refresh has
    /// brought the library up to date, with its settings or before them.
    @Test(arguments: [false, true])
    func PHOTOLIST_6_4_hasTheTagThatALogGivesDuringTheRefresh(withTheSettings: Bool) async throws {
        var library = try makeLibrary(tags: ["朋友|阿明", "私人"], restricted: ["朋友|阿明"], photo: ["朋友|阿明"])
        let lines = [
            try replaced("朋友|阿明", by: "私人", at: "10:00", restricts: ["私人"]),
            restricted(at: "10:05", removed: ["朋友|阿明"]),
        ]
        let time = stamp(at("10:05"))
        let settings = #"{"restrictedTags": ["私人"], "restrictedTagsChanged": "\#(time)"}"#

        try await expectHidden(tags: ["私人"], in: &library) { folder in
            try folder.writeLog(iPhone, lines)
            if withTheSettings { try folder.write(settings, to: settingsFile) }
        }
        try await library.refresh()
        try folder.expectRestricted(["私人"], in: library)
    }

    /// The iPhone gives the photo its first tag, or gives it to the raw beside the photo. Neither file has a record.
    @Test(arguments: [false, true])
    func PHOTOLIST_6_4_hasTheFirstTagThatALogGivesDuringTheRefresh(toTheRaw: Bool) async throws {
        let raw: PhotoPath = "旅行/a.CR2"
        try folder.photo(raw.path, bytes: 900)
        var library = try folder.library()
        let file = toTheRaw ? raw : photo
        let size = try #require(folder.data(file.path)).count
        let line = logLine(
            id: "p1", time: at("10:00"), [logged(file, size: size, changed: at("10:00"), after: ["tags": ["私人"]])],
            restrictedTags: loggedRestricted(changed: at("10:00"), added: ["私人"]))

        try await expectHidden(tags: toTheRaw ? [] : ["私人"], others: toTheRaw ? ["私人"] : [], in: &library) {
            try $0.writeLog(iPhone, [line])
        }
    }

    /// The tag file from before the tag comes back. The MacBook's log has the tag, or else the iPhone gave it, whose log is
    /// not there, and the drive keeps the tag file that has it as another version.
    @Test(arguments: [false, true])
    func PHOTOLIST_6_4_hasTheTagThatAnOlderTagFileLacks(isKept: Bool) async throws {
        let (drive, tagFile) = (TestCloudDrive(folder), "旅行/_photocase.json")
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: [], in: drive)
        try library.set(photo, at: at("08:40")) { $0.rating = 3 }
        let before = try #require(folder.text(tagFile))
        let app = isKept ? try folder.library(as: iPhone) : library
        try app.set(photo, at: at("09:00")) { $0.tags = ["分級|限制級"] }
        let given = try #require(folder.text(tagFile))
        if isKept {
            try FileManager.default.removeItem(at: folder.url.appendingPathComponent(folder.logFolder(iPhone)))
        }

        try await expectHidden(tags: ["分級|限制級"], rating: 3, in: &library) { folder in
            if isKept { drive.keep(given, asVersion: "1", of: tagFile) }
            try folder.write(before, to: tagFile)
        }
    }

    /// Refreshes the library, and `comes` runs once the photo was read. The list has the photo with these tags, and with
    /// those of the item's other files, one of which the library restricts, and the next refresh has it so too.
    private func expectHidden(
        tags: [TagPath], rating: Int = 0, others: [TagPath] = [], in library: inout Library,
        _ comes: @escaping (TestFolder) throws -> Void
    ) async throws {
        nonisolated(unsafe) let (folder, comes) = (folder, comes)
        var list = try await library.refresh { step in
            guard step.done == 1 else { return }
            do { try comes(folder) } catch { Issue.record(error) }
        }.list
        for isNext in [false, true] {
            if isNext { list = try await library.refresh().list }
            let item = try #require(list[photo.path])
            #expect(item.record == (tags.isEmpty ? .none : .values(RecordValues(tags: tags, rating: rating))))
            #expect(item.otherTags == others)
            #expect(!PhotoFilter(hiddenTags: library.rules.restrictedTags).matches(item))
        }
    }
}
