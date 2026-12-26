import Foundation
import PhotocaseCore
import Testing

/// A tag is restricted before a record or the tag list has it, so nothing that is hidden in the end shows meanwhile: not
/// where the core is cut off, and not to a program that reads the library at any moment.
@Suite struct RestrictedFirstTests {
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"
    let otherPhoto: PhotoPath = "京都/IMG_0002.jpg"

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
    }

    /// A library on the MacBook with these tags and categories, restricted tags, and tags of the two photos.
    func makeLibrary(
        tags: [TagPath], categories: [TagPath] = [], restricted: [TagPath], photo tagsOfPhoto: [TagPath],
        otherPhoto tagsOfOther: [TagPath] = []
    ) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories), at: at("07:50"))
        if !restricted.isEmpty { try library.restrict(restricted, at: at("08:00")) }
        try library.set(photo, at: at("08:30")) { $0.tags = tagsOfPhoto }
        if !tagsOfOther.isEmpty { try library.set(otherPhoto, at: at("08:40")) { $0.tags = tagsOfOther } }
        return library
    }

    var restrictedInTheSettings: [String] { folder.json(settingsFile)?["restrictedTags"] as? [String] ?? [] }

    // MARK: - An update

    /// What says that `分級|R18` is restricted, which the settings do not say yet.
    enum Source: CaseIterable { case log, anotherVersion, rename }

    /// On the iPhone, a person renamed the restricted tag, which both photos have, to `R18`. The drive keeps the iPhone's
    /// tag list beside that of the MacBook, on which nobody has heard of it.
    func renameOnTheIPhone(_ source: Source) throws -> TestCloudDrive {
        _ = try makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"], otherPhoto: ["分級|限制級"])
        let (old, new) = (["tags": ["分級|限制級"]], ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(photo, size: 1200, changed: at("10:00"), before: old, after: new),
                        logged(otherPhoto, size: 800, changed: at("10:00"), before: old, after: new),
                    ],
                    restrictedTags: source == .log ? loggedRestricted(changed: at("10:00"), added: ["分級|R18"]) : nil,
                    tagChanges: source == .rename ? ["分級|限制級": "分級|R18"] : nil)
            ])
        let drive = TestCloudDrive(folder)
        drive.keep(#"{"categories": [{"name": "分級", "tags": ["R18"]}]}"#, asVersion: "v1", of: tagListFile)
        if source == .anotherVersion {
            drive.keep(#"{"restrictedTags": ["分級|限制級", "分級|R18"]}"#, asVersion: "v2", of: settingsFile)
        }
        return drive
    }

    /// Whether the tag list or a record has the new name while the settings do not restrict it.
    var showsTheNewName: Bool {
        let files = [tagListFile, folder.tagFile(in: "旅行"), folder.tagFile(in: "京都")]
        return files.contains { folder.text($0)?.contains("R18") == true }
            && !restrictedInTheSettings.contains("分級|R18")
    }

    @Test(arguments: [settingsFile, tagListFile, "旅行/_photocase.json", "京都/_photocase.json"], Source.allCases)
    func LIBRARY_26_2_showsNothingWhereAnUpdateIsCutOff(file: String, source: Source) throws {
        var library = try folder.library(in: try renameOnTheIPhone(source))

        try folder.withAFileThatCannotBeReplaced(file) {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            #expect(!showsTheNewName)
        }
        try library.bringUpToDate()

        let renamed = RecordValues(tags: ["分級|R18"])
        #expect(try folder.allValues() == [photo.path: renamed, otherPhoto.path: renamed])
        #expect(Set(library.tagList.tags) == ["分級|限制級", "分級|R18"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test(arguments: Source.allCases)
    func LIBRARY_26_2_showsNothingToAProgramThatReadsDuringAnUpdate(source: Source) throws {
        let drive = try renameOnTheIPhone(source)
        var library = try folder.library(in: drive)
        var moments: [String: Bool] = [:]
        drive.whenRemoving = { moments[$0] = showsTheNewName }

        try library.bringUpToDate()

        #expect(
            moments == (source == .anotherVersion ? [tagListFile: false, settingsFile: false] : [tagListFile: false]))
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    /// The drive brings the tag file of a device that sees something else each time, until the MacBook leaves it so. Then the
    /// iPhone's log says that the old name is no longer restricted.
    @Test func LIBRARY_26_2_keepsATagRestrictedWhileTheCoreLeavesARecordWithIt() throws {
        var library = try makeLibrary(
            tags: ["朋友|阿明", "私人"], restricted: ["朋友|阿明", "私人"], photo: ["朋友|阿明"])
        let theirs = try #require(folder.text(folder.tagFile(in: "旅行")))
        let merged = logged(
            photo, size: 1200, changed: at("10:00"), before: ["tags": ["朋友|阿明"]], after: ["tags": ["私人"]])
        let line = logLine(id: "p1", time: at("10:00"), [merged])
        try folder.writeLog(iPhone, [line])
        for time in 1...3 {
            try folder.write(theirs, to: folder.tagFile(in: "旅行"))
            try library.bringUpToDate()
            try #require((folder.text(folder.tagFile(in: "旅行")) == theirs) == (time > 2))
        }
        let takenOff = loggedRestricted(changed: at("10:05"), added: ["私人"], removed: ["朋友|阿明"])
        try folder.writeLog(iPhone, [line, logLine(id: "p2", time: at("10:05"), [], restrictedTags: takenOff)])

        try library.bringUpToDate()

        #expect(folder.text(folder.tagFile(in: "旅行")) == theirs)
        try folder.expectRestricted(["朋友|阿明", "私人"], in: library)

        library = try folder.library()
        try library.bringUpToDate()
        #expect(try library.values(of: photo)?.tags == ["私人"])
        try folder.expectRestricted(["私人"], in: library)
    }

    // MARK: - A change to a record, an undo, and a saved tag list

    /// Renames the tag of the photo to `R18`, restricts that name alone, and undoes the rename while the settings cannot be
    /// replaced. The log then has the undo, and nothing else does. Or restricts the tag, and renames it while they cannot be.
    func cutOff(anUndo isUndo: Bool) throws -> (library: Library, renamed: LoggedChange?) {
        var library = try makeLibrary(
            tags: ["分級|限制級"], restricted: isUndo ? [] : ["分級|限制級"], photo: ["分級|限制級"])
        var renamed: LoggedChange?
        if isUndo {
            renamed = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }.change
            // The first of the two restricts the older name as well (LIBRARY-39.1), and the second takes it off.
            for time in ["09:30", "09:40"] { try library.restrict(["分級|R18"], at: at(time)) }
        }
        try folder.withAFileThatCannotBeReplaced(settingsFile) {
            #expect(throws: (any Error).self) {
                if let renamed {
                    try library.undo(renamed.id, at: at("10:00"))
                } else {
                    try library.editTagList(at: at("10:00")) { try $0.rename("分級|限制級", to: "R18") }
                }
            }
        }
        return (library, renamed)
    }

    @Test(arguments: [true, false])
    func LIBRARY_26_2_restrictsATagThatARecordGetsFromALogWithARating(afterAnUndo: Bool) throws {
        var library = try cutOff(anUndo: afterAnUndo).library
        let (old, new): (TagPath, TagPath) = afterAnUndo ? ("分級|R18", "分級|限制級") : ("分級|限制級", "分級|R18")
        try #require(try library.values(of: photo)?.tags == [old])
        let files = folder.allFiles

        try folder.withAFileThatCannotBeReplaced(settingsFile) {
            #expect(throws: (any Error).self) { try library.set(photo, at: at("10:10")) { $0.rating = 4 } }
            #expect(folder.allFiles == files)
        }
        library = try folder.library()
        try library.set(photo, at: at("10:10")) { $0.rating = 4 }

        #expect(try library.values(of: photo) == RecordValues(tags: [new], rating: 4))
        #expect(restrictedInTheSettings == [old.text, new.text])
        // For a device to which the settings come before that line.
        let since = folder.json(settingsFile)?["restrictedTagsSince"] as? [String: String]
        #expect(since?[new.text] == stamp(at("10:00")))
    }

    @Test func LIBRARY_26_2_restrictsATagThatAnUndoGivesBackWhenItIsMadeAgain() throws {
        var (library, renamed) = try cutOff(anUndo: true)
        let id = try #require(renamed).id

        try library.undo(id, at: at("10:10"))

        #expect(try library.values(of: photo)?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    /// The iPhone's library did not have the restriction, so its line says only that it renamed the tag (LIBRARY-32.1).
    @Test(arguments: [true, false])
    func LIBRARY_26_2_restrictsTheNewNameThatOnlyARenameInALogTells(savesATagList: Bool) throws {
        var library = try makeLibrary(
            tags: ["私人|日記", "地點|京都"], restricted: ["私人|日記"], photo: ["私人|日記", "地點|京都"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("08:50"),
                    [
                        logged(
                            photo, size: 1200, changed: at("08:50"), before: ["tags": ["私人|日記", "地點|京都"]],
                            after: ["tags": ["地點|日記", "地點|京都"]])
                    ],
                    tagChanges: ["私人|日記": "地點|日記"])
            ])

        if savesATagList {
            try library.editTagList(at: at("09:00")) { try $0.rename("地點|京都", to: "Kyoto") }
        } else {
            try library.set(photo, at: at("09:00")) { $0.rating = 4 }
        }

        let other: TagPath = savesATagList ? "地點|Kyoto" : "地點|京都"
        #expect(try library.values(of: photo) == RecordValues(tags: ["地點|日記", other], rating: savesATagList ? 0 : 4))
        #expect(restrictedInTheSettings == ["私人|日記", "地點|日記"])
    }

    /// What makes the newest name private is the iPhone's rename and this one together (LIBRARY-32.1).
    @Test func LIBRARY_26_2_restrictsTheNameThatATagGetsAfterARenameInALog() throws {
        var library = try makeLibrary(tags: ["地點|日記"], restricted: ["私人|日記"], photo: ["私人|日記"])
        let renamed = logged(
            photo, size: 1200, changed: at("08:50"), before: ["tags": ["私人|日記"]], after: ["tags": ["地點|日記"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("08:50"), [renamed], tagChanges: ["私人|日記": "地點|日記"])])

        try library.editTagList(at: at("09:00")) { try $0.rename("地點|日記", to: "手記") }

        #expect(try library.values(of: photo)?.tags == ["地點|手記"])
        #expect(restrictedInTheSettings.contains("地點|手記"))
        try library.bringUpToDate()
        #expect(Set(restrictedInTheSettings) == ["私人|日記", "地點|日記", "地點|手記"])
    }

    /// Inside a restricted category the tag was hidden before as well. Outside, the person moves it to where it is. The
    /// tag list alone tells its name, too.
    @Test(arguments: [["人物"], []] as [[TagPath]], [true, false])
    func LIBRARY_26_2_restrictsACategoryThatATagMovesTo(restricted: [TagPath], isInARecord: Bool) throws {
        var library = try makeLibrary(
            tags: ["人物|小明"], categories: ["私人"], restricted: restricted, photo: isInARecord ? ["人物|小明"] : [])
        let late = loggedRestricted(changed: at("08:50"), added: ["私人"])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("08:50"), [], restrictedTags: late)])

        try library.editTagList(at: at("09:00")) { try $0.move("人物|小明", to: "私人") }

        #expect(library.tagList.tags == ["私人|小明"])
        #expect(try library.values(of: photo)?.tags ?? [] == (isInARecord ? ["私人|小明"] : []))
        #expect(restrictedInTheSettings == restricted.map(\.text) + ["私人"])
        #expect(library.rules.restrictedTags == restricted + ["私人"])
    }

    @Test func LIBRARY_26_2_refusesARatingThatWouldShowATagWhereTheSettingsCannotBeRead() throws {
        let library = try makeLibrary(
            tags: ["分級|限制級", "地點|京都"], restricted: ["分級|限制級"], photo: [], otherPhoto: ["地點|京都"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [logged(photo, size: 1200, changed: at("09:00"), after: ["tags": ["分級|R18"]])]),
                logLine(
                    id: "p2", time: at("09:05"), [],
                    restrictedTags: loggedRestricted(changed: at("09:05"), added: ["分級|R18"])),
            ])
        try folder.write("not json", to: settingsFile)
        let files = folder.allFiles

        #expect(throws: LibraryError.unreadable(file: settingsFile)) {
            try library.set(photo, at: at("10:00")) { $0.rating = 4 }
        }

        #expect(folder.allFiles == files)
        try library.set(otherPhoto, at: at("10:00")) { $0.rating = 5 }
        #expect(try library.values(of: otherPhoto) == RecordValues(tags: ["地點|京都"], rating: 5))
    }
}
