import Foundation
import PhotocaseCore
import Testing

/// The old path of a restricted tag stays restricted until a person takes it off, and a tag is restricted before the
/// records change.
@Suite struct OldPathsStayRestrictedTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
    }

    /// A library on the MacBook with these tags and categories, restricted tags, and tags of `旅行/IMG_0001.jpg`.
    func makeLibrary(
        tags: [TagPath],
        categories: [TagPath] = [],
        restricted: [TagPath],
        photo: [TagPath] = []
    ) throws -> Library {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: tags, categories: categories))
        if !restricted.isEmpty {
            try library.restrict(restricted, at: at("08:00"))
        }
        if !photo.isEmpty {
            try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = photo }
        }
        return library
    }

    // MARK: - Deleted, or given to another tag

    @Test func LIBRARY_24_1_keepsADeletedCategoryAndWhatWasInIt() throws {
        var library = try makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人", "分級"], photo: ["分級|限制級"])
        let settings = try #require(folder.data(settingsFile))
        let number = try #require(folder.fileNumber(settingsFile))

        try library.editTagList(at: at("09:00")) { try $0.delete("分級") }

        #expect(library.tagList.tags == ["人物|家人"])
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == [])
        #expect(folder.data(settingsFile) == settings)
        #expect(folder.fileNumber(settingsFile) == number)
        try folder.expectRestricted(["分級|限制級", "人物|家人", "分級"], in: library)
        // The log does not take them away either.
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級", "人物|家人", "分級"], in: library)
    }

    @Test func LIBRARY_24_1_keepsATagThatIsDeletedAndAddedAgainInOneSave() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人"])

        try library.editTagList(at: at("09:00")) { tags in
            try tags.delete("分級|限制級")
            try tags.addTag("限制級", in: "分級")
        }

        #expect(library.tagList.tags == ["分級|限制級", "人物|家人"])
        try folder.expectRestricted(["分級|限制級", "人物|家人"], in: library)
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級", "人物|家人"], in: library)
    }

    @Test func LIBRARY_24_1_keepsANameThatAnotherTagTakesInTheSameSave() throws {
        var library = try makeLibrary(tags: ["人物|家人", "人物|朋友"], restricted: ["人物|家人"], photo: ["人物|家人"])
        try library.set("京都/IMG_0002.jpg", at: at("08:40")) { $0.tags = ["人物|朋友"] }

        try library.editTagList(at: at("09:00")) { tags in
            try tags.rename("人物|家人", to: "親人")
            try tags.rename("人物|朋友", to: "家人")
        }

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["人物|親人"])
        #expect(try library.values(of: "京都/IMG_0002.jpg")?.tags == ["人物|家人"])
        try folder.expectRestricted(["人物|家人", "人物|親人"], in: library)
        // The restricted 人物|家人 took the place of 人物|朋友, so the two are names of one tag (LIBRARY-32.1).
        try library.bringUpToDate()
        try folder.expectRestricted(["人物|家人", "人物|親人", "人物|朋友"], in: library)
    }

    // MARK: - A photo that has the old name after the rename

    @Test func LIBRARY_24_1_keepsTheOldNameWhenATagFileCannotBeRead() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        let whole = try #require(folder.text("旅行/_photocase.json"))
        try folder.write("not json", to: "旅行/_photocase.json")

        let report = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }

        #expect(report.unreadable == ["旅行/_photocase.json"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)

        // The file is repaired: its record was never renamed, and must not show.
        try folder.write(whole, to: "旅行/_photocase.json")
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test func LIBRARY_24_1_keepsTheOldNameForAnotherDevicesChangeThatArrivesLater() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("08:50"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("08:50"), after: ["tags": ["分級|限制級"]])
                    ])
            ]
        )

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    // MARK: - Until a person takes it off

    @Test func LIBRARY_24_1_keepsTheOldNameUntilAPersonTakesItOff() throws {
        var library = try makeLibrary(tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級"])
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try library.editTagList(at: at("09:10")) { try $0.addTag("限制級", in: "分級") }
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)

        try library.restrict(["分級|R18"], at: at("09:20"))
        try folder.expectRestricted(["分級|R18"], in: library)
        try library.editTagList(at: at("09:30")) { try $0.addTag("朋友", in: "人物") }
        try library.bringUpToDate()

        try folder.expectRestricted(["分級|R18"], in: library)
    }

    @Test func LIBRARY_24_1_doesNotPutBackAnOldNameThatAnotherDeviceTookOff() throws {
        var mac = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try mac.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: mac)
        var phone = try folder.library(as: iPhone)
        try phone.restrict(["分級|R18"], at: at("09:10"))

        // The MacBook's library still has the old name, which this rename does not touch.
        try mac.editTagList(at: at("09:20")) { try $0.rename("分級|R18", to: "成人") }

        try folder.expectRestricted(["分級|R18", "分級|成人"], in: mac)
        try mac.bringUpToDate()
        try folder.expectRestricted(["分級|R18", "分級|成人"], in: mac)
    }

    // MARK: - An old path that the settings lack

    @Test(arguments: [false, true])
    func LIBRARY_24_1_addsAnOldPathThatOnlyALogRestricts(deleted: Bool) throws {
        _ = try makeLibrary(tags: ["人物|家人", "朋友|阿明"], restricted: [])
        // The iPhone restricted 人物|家人 at 09:00; then older settings replaced the file.
        try folder.write(
            #"{"restrictedTags": ["朋友|阿明", "私人"], "restrictedTagsChanged": "2026-12-20T08:00:00.000Z"}"#,
            to: settingsFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["人物|家人"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.editTagList(at: at("10:00")) { tags in
            if deleted {
                try tags.delete("人物|家人")
            } else {
                try tags.merge("人物|家人", into: "朋友|阿明")
            }
        }

        #expect(library.rules.restrictedTags == ["朋友|阿明", "私人", "人物|家人"])
        #expect(try folder.library().rules.restrictedTags == ["朋友|阿明", "私人", "人物|家人"])
        try library.bringUpToDate()
        #expect(library.rules.restrictedTags == ["朋友|阿明", "私人", "人物|家人"])
    }

    @Test func LIBRARY_24_1_addsAnOldPathThatOnlyThisLibraryRestricts() throws {
        // Without a device, so that no log holds the restriction.
        var library = try folder.library(as: nil)
        try library.save(try makeTagList(tags: ["人物|家人"]))
        try library.restrict(["人物|家人"], at: at("08:00"))
        try folder.write(#"{"restrictedTags": ["私人"]}"#, to: settingsFile)

        try library.editTagList(at: at("09:00")) { try $0.delete("人物|家人") }

        #expect(library.rules.restrictedTags == ["私人", "人物|家人"])
        #expect(try folder.library().rules.restrictedTags == ["私人", "人物|家人"])
    }

    // MARK: - The order in which the files are written

    @Test func LIBRARY_26_1_restrictsTheNewNameBeforeARecordHasIt() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) {
                try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
            }
            #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
            try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    /// Where the iPhone did not have the restriction, only the rename connects the two names (LIBRARY-32.1).
    @Test(arguments: [true, false])
    func LIBRARY_26_1_restrictsAnotherDevicesNewNameBeforeARecordHasIt(restrictedByThePhone: Bool) throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["tags": ["分級|限制級"]],
                            after: ["tags": ["分級|R18"]])
                    ],
                    restrictedTags: restrictedByThePhone
                        ? loggedRestricted(changed: at("10:00"), added: ["分級|R18"]) : nil,
                    tagChanges: restrictedByThePhone ? nil : ["分級|限制級": "分級|R18"])
            ]
        )

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["分級|限制級"])
            let restricted = try folder.library().rules.restrictedTags
            #expect(restricted == ["分級|限制級", "分級|R18"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test func LIBRARY_26_1_restrictsATagBeforeARecordOfAnotherVersionHasIt() throws {
        _ = try makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photo: ["分級|限制級"])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), added: ["分級|R18"]))
            ]
        )
        let drive = TestCloudDrive(folder)
        let record = written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["tags": ["分級|R18"]])
        drive.keep(jsonText(["records": [record]]), asVersion: "v1", of: "旅行/_photocase.json")
        var library = try folder.library(in: drive)

        try folder.withLibraryFilesThatCannotBeWritten {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["分級|限制級"])
            #expect(drive.versions(of: "旅行/_photocase.json") == ["v1"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|R18"])
        try folder.expectRestricted(["分級|限制級", "分級|R18"], in: library)
    }

    @Test func LIBRARY_26_1_keepsATagThatAnotherDeviceTookOffUntilNoRecordHasIt() throws {
        var library = try makeLibrary(tags: ["朋友|阿明", "私人"], restricted: ["朋友|阿明", "私人"], photo: ["朋友|阿明"])
        // On the iPhone, a person merged 朋友|阿明 into 私人, and then took 朋友|阿明 off and left 私人.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["tags": ["朋友|阿明"]],
                            after: ["tags": ["私人"]])
                    ]),
                logLine(
                    id: "p2", time: at("10:05"), [],
                    restrictedTags: loggedRestricted(changed: at("10:05"), added: ["私人"], removed: ["朋友|阿明"])),
            ]
        )

        try folder.withPermissions(0o555, on: "旅行") {
            #expect(throws: (any Error).self) { try library.bringUpToDate() }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["朋友|阿明"])
            let restricted = try folder.library().rules.restrictedTags
            #expect(restricted == ["朋友|阿明", "私人"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["私人"])
        try folder.expectRestricted(["私人"], in: library)
    }

    @Test func LIBRARY_26_1_restrictsTheTagThatAnUndoGivesBackBeforeTheRecordGetsIt() throws {
        var library = try makeLibrary(tags: ["分級|限制級"], restricted: [], photo: ["分級|限制級"])
        let saved = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        let change = try #require(saved.change)
        try library.restrict(["分級|R18"], at: at("09:30"))

        try folder.withLibraryFilesThatCannotBeWritten {
            #expect(throws: (any Error).self) { try library.undo(change.id, at: at("10:00")) }
            let tags = try library.values(of: "旅行/IMG_0001.jpg")?.tags
            #expect(tags == ["分級|R18"])
        }
        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg")?.tags == ["分級|限制級"])
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }
}
