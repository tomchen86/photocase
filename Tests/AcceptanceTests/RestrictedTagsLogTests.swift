import Foundation
import PhotocaseCore
import Testing

/// A device's changes to the restricted tags go to its log, and the logs put back what a drive dropped from the
/// settings.
@Suite struct RestrictedTagsLogTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// Settings written by hand, in a way the core does not write them.
    func writeSettings(restricted: [String], changed: Date? = nil, since: [String: Date]? = nil) throws {
        var settings: [String: Any] = ["folderRule": "{yyyy}", "restrictedTags": restricted, "x-agent": 1]
        if let changed {
            settings["restrictedTagsChanged"] = stamp(changed)
        }
        if let since {
            settings["restrictedTagsSince"] = since.mapValues(stamp)
        }
        try folder.write(looseJSONText(settings), to: settingsFile)
    }

    var writtenRestricted: [String]? {
        folder.json(settingsFile)?["restrictedTags"] as? [String]
    }

    var writtenSince: [String: String]? {
        folder.json(settingsFile)?["restrictedTagsSince"] as? [String: String]
    }

    var writtenTime: String? {
        folder.json(settingsFile)?["restrictedTagsChanged"] as? String
    }

    func restrict(_ tags: [TagPath], through library: inout Library, at time: Date) throws {
        var rules = library.rules
        rules.restrictedTags = tags
        try library.save(rules, at: time)
    }

    // MARK: - A device's change goes to its log

    @Test func LIBRARY_22_3_logsWhichTagsBecameRestrictedAndWhichStoppedBeing() throws {
        try writeSettings(restricted: ["分級|限制級", "人物|家人"])
        var library = try folder.library(as: macBook)

        try restrict(["分級|限制級", "私人"], through: &library, at: at("09:00"))

        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        let line = try #require(lines.first)
        #expect(line["device"] as? String == "MacBook")
        #expect(line["time"] as? String == "2026-12-20T09:00:00.000Z")
        #expect((line["id"] as? String)?.isEmpty == false)
        #expect((line["records"] as? [[String: Any]])?.isEmpty == true)
        let logged = try #require(line["restrictedTags"] as? [String: Any])
        #expect(logged["changed"] as? String == "2026-12-20T09:00:00.000Z")
        #expect(logged["added"] as? [String] == ["私人"])
        #expect(logged["removed"] as? [String] == ["人物|家人"])
        #expect(writtenRestricted == ["分級|限制級", "私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(number(folder.json(settingsFile), "x-agent") == 1)
        let listed = try #require(try library.loggedChanges().first)
        #expect(listed.device == macBook)
        #expect(listed.records.isEmpty)
        #expect(listed.restrictedTags == LoggedRestrictedTags(changed: at("09:00"), added: ["私人"], removed: ["人物|家人"]))
    }

    @Test func LIBRARY_22_3_givesTheRestrictedTagsATimeAfterTheOneTheSettingsState() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("09:05"))
        var library = try folder.library(as: macBook)

        try restrict(["人物|家人", "私人"], through: &library, at: at("09:00"))
        #expect(writtenTime == "2026-12-20T09:05:00.001Z")
        try restrict(["私人"], through: &library, at: at("09:30"))

        #expect(writtenTime == "2026-12-20T09:30:00.000Z")
        let lines = try folder.logLines(macBook)
        #expect(lines.map { $0["time"] as? String } == ["2026-12-20T09:00:00.000Z", "2026-12-20T09:30:00.000Z"])
        let times = lines.map { ($0["restrictedTags"] as? [String: Any])?["changed"] as? String }
        #expect(times == ["2026-12-20T09:05:00.001Z", "2026-12-20T09:30:00.000Z"])
    }

    @Test func LIBRARY_22_3_givesTheChangeATimeAfterTheLatestLoggedChange() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("08:00"))
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("08:50"), [],
                    restrictedTags: loggedRestricted(changed: at("08:50"), added: ["私人"])),
                logLine(
                    id: "p2", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), removed: ["私人"])),
            ]
        )
        var mac = try folder.library(as: macBook)

        try restrict(["人物|家人", "私人"], through: &mac, at: at("08:30"))

        let logged = try #require(try folder.logLines(macBook).last?["restrictedTags"] as? [String: Any])
        #expect(logged["changed"] as? String == "2026-12-20T09:00:00.001Z")

        try mac.bringUpToDate()

        #expect(mac.rules.restrictedTags == ["人物|家人", "私人"])
    }

    @Test func LIBRARY_22_3_logsNothingWhenARuleOtherThanTheRestrictedTagsChanges() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("08:00"))
        var library = try folder.library(as: macBook)
        try restrict(["人物|家人", "私人"], through: &library, at: at("09:00"))
        #expect(try folder.logLines(macBook).count == 1)

        var rules = library.rules
        rules.folderRule = "{yyyy}/{mm}"
        try library.save(rules, at: at("10:00"))

        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}/{mm}")
        #expect(try folder.logLines(macBook).count == 1)
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
    }

    @Test func LIBRARY_22_3_logsARestrictedTagThatFollowsTheTagListInTheLineOfThatSave() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級", "人物|家人"]))
        try restrict(["分級|限制級", "人物|家人"], through: &library, at: at("08:00"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        #expect(try folder.logLines(macBook).count == 2)

        var tags = library.tagList
        try tags.rename("分級|限制級", to: "R18")
        let report = try library.save(tags, at: at("09:00"))

        let lines = try folder.logLines(macBook)
        #expect(lines.count == 3)
        let line = try #require(lines.last)
        #expect((line["records"] as? [[String: Any]])?.count == 1)
        let logged = try #require(line["restrictedTags"] as? [String: Any])
        #expect(logged["changed"] as? String == "2026-12-20T09:00:00.000Z")
        #expect(logged["added"] as? [String] == ["分級|R18"])
        #expect(logged["removed"] as? [String] == [])
        #expect(writtenRestricted == ["分級|限制級", "人物|家人", "分級|R18"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        let change = try #require(report.change)
        #expect(change.restrictedTags == LoggedRestrictedTags(changed: at("09:00"), added: ["分級|R18"], removed: []))
        #expect(change.records.count == 1)
    }

    @Test func LIBRARY_22_3_logsARestrictedTagThatThisLibraryLacksWhenItFollows() throws {
        var first = try folder.library(as: nil)
        try first.save(try makeTagList(tags: ["人物|家人"]))
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try restrict(["人物|家人"], through: &phone, at: at("09:00"))

        try mac.editTagList(at: at("08:30")) { try $0.rename("人物|家人", to: "親人") }

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:00:00.001Z")
        #expect(logged.added == ["人物|親人"])
        #expect(logged.removed == [])
    }

    @Test func LIBRARY_22_3_logsATagThatIsMergedIntoOneTheSettingsHoldAlready() throws {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|R18", "分級|限制級"]))
        try restrict(["分級|R18", "分級|限制級"], through: &library, at: at("08:00"))

        try library.editTagList(at: at("09:00")) { try $0.merge("分級|R18", into: "分級|限制級") }

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:00:00.000Z")
        #expect(logged.added == ["分級|限制級"])
        #expect(logged.removed == [])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        #expect(writtenRestricted == ["分級|R18", "分級|限制級"])
    }

    @Test func LIBRARY_22_3_logsBothNamesOfARestrictedTagThatOnlyThisLibraryHas() throws {
        var first = try folder.library(as: nil)
        try first.save(try makeTagList(tags: ["人物|家人"]))
        try writeSettings(restricted: ["人物|家人"])
        var mac = try folder.library(as: macBook)
        try writeSettings(restricted: [])

        try mac.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }

        // Without 人物|家人 in the log, no device could put it back once a drive replaces the settings again.
        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.added.map { Set($0) } == ["人物|家人", "人物|親人"])
        #expect(logged.added?.count == 2)
        #expect(logged.removed == [])
    }

    @Test func LIBRARY_22_3_logsOnlyWhatDiffersFromTheRulesTheLibraryHad() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("08:00"))
        var mac = try folder.library(as: macBook)
        var phone = try folder.library(as: iPhone)
        try restrict(["人物|家人", "私人"], through: &phone, at: at("09:00"))

        // The MacBook opened the library before the iPhone's change, so its rules have no 私人 to take away.
        try restrict(["人物|家人", "工作"], through: &mac, at: at("08:30"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:00:00.001Z")
        #expect(logged.added == ["工作"])
        #expect(logged.removed == [])
        #expect(writtenTime == "2026-12-20T09:00:00.001Z")
    }

    @Test func LIBRARY_22_3_logsTheTagThatAnUndoRestricts() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級"]))
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        let saved = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        let change = try #require(saved.change)
        try restrict(["分級|R18"], through: &library, at: at("09:30"))

        let report = try library.undo(change.id, at: at("10:00"))

        let line = try #require(try folder.logLines(macBook).last)
        #expect(line["undoes"] as? String == change.id)
        #expect((line["records"] as? [[String: Any]])?.count == 1)
        let logged = try #require(folder.loggedRestrictedTags(line))
        #expect(logged.changed == "2026-12-20T10:00:00.000Z")
        #expect(logged.added == ["分級|限制級"])
        #expect(logged.removed == [])
        #expect(writtenTime == "2026-12-20T10:00:00.000Z")
        let expected = LoggedRestrictedTags(changed: at("10:00"), added: ["分級|限制級"], removed: [])
        #expect(report.undo?.restrictedTags == expected)
    }

    @Test func LIBRARY_22_3_givesAnUndoATimeLaterThanTheLastChangeOfTheRestrictedTags() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級"]))
        try restrict(["分級|限制級"], through: &library, at: at("08:00"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:10")) { $0.tags = ["分級|限制級"] }
        let saved = try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        let change = try #require(saved.change)
        try restrict(["分級|R18"], through: &library, at: at("09:30"))

        // By a clock that is behind. Logged with that time, the change of 09:30 would take the restriction off again.
        try library.undo(change.id, at: at("08:45"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:30:00.001Z")
        try library.bringUpToDate()
        try folder.expectRestricted(["分級|R18", "分級|限制級"], in: library)
    }

    @Test func LIBRARY_22_3_logsTheChangeBeforeItWritesTheSettings() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeSettings(restricted: ["人物|家人"])
        let before = try #require(folder.text(settingsFile))
        var library = try folder.library(as: macBook)
        // The folder of the device's log is there before nothing more can be written in `_photocase`.
        try library.set("旅行/IMG_0001.jpg", at: at("08:00")) { $0.rating = 4 }
        #expect(try folder.logLines(macBook).count == 1)
        let own = folder.url.appendingPathComponent("_photocase").path
        let settings = folder.url.appendingPathComponent(settingsFile).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: own)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: settings)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: own)
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: settings)
        }

        #expect(throws: (any Error).self) {
            try restrict(["人物|家人", "私人"], through: &library, at: at("09:00"))
        }
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect((lines.last?["restrictedTags"] as? [String: Any])?["added"] as? [String] == ["私人"])
        #expect(folder.text(settingsFile) == before)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: own)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: settings)
        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "私人"])
        #expect(try folder.library().rules.restrictedTags == ["人物|家人", "私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
    }

    @Test func LIBRARY_22_3_leavesTheSettingsWhenTheLogCannotBeWritten() throws {
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["人物|家人"]))
        try restrict(["人物|家人"], through: &library, at: at("08:00"))
        let before = try #require(folder.data(settingsFile))

        try folder.withPermissions(0o444, on: folder.logFile(macBook)) {
            try folder.withPermissions(0o555, on: folder.logFolder(macBook)) {
                #expect(throws: (any Error).self) {
                    try library.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }
                }
            }
        }

        #expect(folder.data(settingsFile) == before)
        #expect(try folder.logLines(macBook).count == 1)
    }

    // MARK: - A tag that has another name

    @Test func LIBRARY_22_3_givesTheChangeATimeAfterTheRenamesThatTheLogsHold() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeSettings(restricted: ["分級|限制級", "分級|R18"])
        let entry = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["tags": ["分級|限制級"]],
            after: ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("09:00"), [entry], tagChanges: ["分級|限制級": "分級|R18"])])
        var mac = try folder.library(as: macBook)

        // By a clock that is behind. With that time, taking the old name off would count as earlier than the rename.
        try restrict(["分級|R18"], through: &mac, at: at("08:30"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:00:00.001Z")
        try mac.bringUpToDate()
        try folder.expectRestricted(["分級|R18"], in: mac)
    }

    /// The iPhone's settings have come, and its log, which holds a rename, has not. Then the MacBook's line goes to the iPhone.
    @Test func LIBRARY_22_3_givesTheChangeATimeAfterEachThatTheSettingsState() throws {
        let both = ["分級|限制級", "分級|R18"]
        try writeSettings(restricted: both, since: ["分級|限制級": at("09:00"), "分級|R18": at("09:00")])
        let settings = try #require(folder.text(settingsFile))
        var mac = try folder.library(as: macBook)

        try restrict([], through: &mac, at: at("08:30"))

        let line = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(line.changed == "2026-12-20T09:00:00.001Z")
        #expect(Set(line.removed ?? []) == Set(both))
        try folder.write(settings, to: settingsFile)
        let entry = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["tags": ["分級|限制級"]],
            after: ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone, [logLine(id: "p1", time: at("09:00"), [entry], tagChanges: ["分級|限制級": "分級|R18"])])
        var phone = try folder.library(as: iPhone)
        try phone.bringUpToDate()
        try folder.expectRestricted([], in: phone)
    }

    @Test func LIBRARY_22_3_statesTheNameThatStaysWhenTheOtherIsTakenOff() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級", "人物|家人"]))
        try restrict(["分級|限制級", "人物|家人"], through: &library, at: at("08:00"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }

        try restrict(["人物|家人", "分級|R18"], through: &library, at: at("09:30"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.changed == "2026-12-20T09:30:00.000Z")
        #expect(logged.added == ["分級|R18"])
        #expect(logged.removed == ["分級|限制級"])
        #expect(writtenRestricted == ["人物|家人", "分級|R18"])
    }

    /// The iPhone renamed the tag after the MacBook opened the library. Either its log restricts the new name, or that log
    /// holds the rename alone, and its settings have come as well.
    @Test(arguments: [false, true])
    func LIBRARY_22_3_statesANameThatOnlyTheLogsOrTheSettingsRestrict(settingsCome: Bool) throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try writeSettings(restricted: ["分級|限制級"])
        var mac = try folder.library(as: macBook)
        try mac.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        let entry = logged(
            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["tags": ["分級|限制級"]],
            after: ["tags": ["分級|R18"]])
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [entry],
                    restrictedTags: settingsCome ? nil : loggedRestricted(changed: at("09:00"), added: ["分級|R18"]),
                    tagChanges: ["分級|限制級": "分級|R18"])
            ])
        if settingsCome { try writeSettings(restricted: ["分級|限制級", "分級|R18"]) }

        try restrict([], through: &mac, at: at("10:00"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.added == ["分級|R18"])
        #expect(logged.removed == ["分級|限制級"])
        #expect(writtenRestricted == ["分級|R18"])
        try mac.bringUpToDate()
        try folder.expectRestricted(["分級|R18"], in: mac)
    }

    @Test func LIBRARY_22_3_statesTheCategoryThatHoldsANameThatStays() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|限制級"], categories: ["私人"]))
        try restrict(["分級|限制級", "私人"], through: &library, at: at("08:00"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|限制級"] }
        try library.editTagList(at: at("09:00")) { try $0.move("分級|限制級", to: "私人") }
        #expect(writtenRestricted == ["分級|限制級", "私人", "私人|限制級"])

        try restrict(["私人"], through: &library, at: at("09:30"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.added == ["私人"])
        #expect(logged.removed.map { Set($0) } == ["分級|限制級", "私人|限制級"])
        #expect(logged.removed?.count == 2)
    }

    @Test func LIBRARY_22_3_statesTheTagsInACategoryThatIsTakenOffAndThatHaveAnotherName() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.save(try makeTagList(tags: ["分級|甲"], categories: ["私人"]))
        try restrict(["分級", "私人"], through: &library, at: at("08:00"))
        try library.set("旅行/IMG_0001.jpg", at: at("08:30")) { $0.tags = ["分級|甲"] }
        try library.editTagList(at: at("09:00")) { try $0.move("分級|甲", to: "私人") }

        try restrict(["分級"], through: &library, at: at("09:30"))

        let logged = try #require(folder.loggedRestrictedTags(try folder.logLines(macBook).last))
        #expect(logged.added == ["分級"])
        #expect(logged.removed.map { Set($0) } == ["私人", "私人|甲"])
        #expect(logged.removed?.count == 2)
        // Until then the settings keep the name that a record can still have (LIBRARY-39.1).
        try library.bringUpToDate()
        #expect(writtenRestricted == ["分級"])
    }

    @Test func LIBRARY_22_3_logsNothingForALibraryOpenedWithoutADevice() throws {
        var mac = try folder.library(as: macBook)
        try restrict(["人物|家人"], through: &mac, at: at("09:00"))
        let logs = folder.files(under: "_photocase/logs")
        #expect(logs.count == 1)
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        var library = try folder.library(as: nil)

        try restrict(["人物|家人", "私人"], through: &library, at: at("10:00"))

        #expect(writtenRestricted == ["人物|家人", "私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        #expect(folder.files(under: "_photocase/logs") == logs)
    }

    // MARK: - When each tag was restricted

    /// The iPhone took `私人` off at 10:00, and the MacBook, which has heard of that, restricted it again at 11:00. At 11:20
    /// one that has not heard of that restricts `工作`: the iPhone, whose log then comes to the MacBook, or an iPad that has
    /// the MacBook's settings and no log. Settings with both tags come to the iPhone, and the MacBook's log does not.
    @Test(arguments: [false, true], [false, true])
    func LIBRARY_38_1_keepsATagRestrictedAgainWhoseLogHasNotCome(byAThirdDevice: Bool, comes: Bool) throws {
        func bring(_ path: String, from: TestFolder, to: TestFolder) throws {
            try to.write(try #require(from.text(path)), to: path)
        }
        let (mac, pad) = (try TestFolder(), try TestFolder())
        var phoneLibrary = try folder.library(as: iPhone)
        try restrict(["私人"], through: &phoneLibrary, at: at("09:00"))
        try restrict([], through: &phoneLibrary, at: at("10:00"))
        for path in [settingsFile, folder.logFile(iPhone)] { try bring(path, from: folder, to: mac) }
        var macLibrary = try mac.library(as: macBook)
        try macLibrary.bringUpToDate()
        try restrict(["私人"], through: &macLibrary, at: at("11:00"))
        if byAThirdDevice {
            let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
            try bring(settingsFile, from: mac, to: pad)
            var padLibrary = try pad.library(as: iPad)
            try restrict(["私人", "工作"], through: &padLibrary, at: at("11:20"))
            for path in [settingsFile, pad.logFile(iPad)] { try bring(path, from: pad, to: folder) }
        } else {
            try restrict(["工作"], through: &phoneLibrary, at: at("11:20"))
            try bring(folder.logFile(iPhone), from: folder, to: mac)
            try macLibrary.bringUpToDate()
            try bring(settingsFile, from: mac, to: folder)
        }

        phoneLibrary = try folder.library(as: iPhone)
        for _ in 1...2 {
            try phoneLibrary.bringUpToDate()
            #expect(phoneLibrary.rules.restrictedTags == ["私人", "工作"])
            #expect(writtenRestricted == ["私人", "工作"])
            #expect(writtenSince == ["私人": stamp(at("11:00")), "工作": stamp(at("11:20"))])
        }

        if comes {
            try bring(mac.logFile(macBook), from: mac, to: folder)
            try phoneLibrary.bringUpToDate()
            #expect(phoneLibrary.rules.restrictedTags == ["私人", "工作"])
        }
        try restrict(["工作"], through: &phoneLibrary, at: at("12:00"))
        try phoneLibrary.bringUpToDate()
        #expect(phoneLibrary.rules.restrictedTags == ["工作"])
        #expect(writtenRestricted == ["工作"])
        #expect(writtenSince == ["工作": stamp(at("11:20"))])
    }

    // MARK: - The changes in the logs

    @Test func LIBRARY_23_3_putsBackARestrictedTagThatAnotherDevicesUploadDropped() throws {
        // The iPhone restricted 分級|限制級 at 09:00; then the MacBook's older settings replaced the file.
        try writeSettings(restricted: ["人物|家人"], changed: at("08:00"))
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["分級|限制級", "人物|家人"]))
            ]
        )
        let logs = folder.files(under: "_photocase/logs")
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "分級|限制級"])
        #expect(library.rules.folderRule == "{yyyy}")
        #expect(try folder.library().rules.restrictedTags == ["人物|家人", "分級|限制級"])
        #expect(writtenRestricted == ["人物|家人", "分級|限制級"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        #expect(number(folder.json(settingsFile), "x-agent") == 1)
        #expect(folder.files(under: "_photocase/logs") == logs)

        let files = folder.allFiles
        let numbers = folder.fileNumbers
        try library.bringUpToDate()
        #expect(folder.allFiles == files)
        #expect(folder.fileNumbers == numbers)
    }

    @Test func LIBRARY_23_3_appliesAChangeThatIsEarlierThanTheTimeTheSettingsState() throws {
        // The MacBook's settings, written at 10:00, replaced the iPhone's: its restriction of 09:00 is only in its log.
        try writeSettings(restricted: ["人物|家人", "工作"], changed: at("10:00"))
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), added: ["工作"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "工作", "私人"])
        #expect(writtenRestricted == ["人物|家人", "工作", "私人"])
        #expect(writtenTime == "2026-12-20T10:00:00.000Z")
        #expect(number(folder.json(settingsFile), "x-agent") == 1)

        let files = folder.allFiles
        let numbers = folder.fileNumbers
        try library.bringUpToDate()
        #expect(folder.allFiles == files)
        #expect(folder.fileNumbers == numbers)
    }

    @Test func LIBRARY_23_3_keepsTheTimeOfTheSettingsWhenItIsLaterThanEveryLoggedChange() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("11:00"))
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "私人"])
        #expect(writtenRestricted == ["人物|家人", "私人"])
        #expect(writtenTime == "2026-12-20T11:00:00.000Z")
    }

    /// The MacBook restricted a tag at 11:00, and its settings have come before its log. Where that was not `私人`, it had
    /// not heard yet that the iPhone took that off.
    @Test(arguments: ["私人", "工作"], [false, true])
    func LIBRARY_23_3_takesNothingOffThatWasRestrictedAgainLater(later: TagPath, isRefresh: Bool) async throws {
        let isAgain = later == "私人"
        try writeSettings(
            restricted: ["人物|家人", "私人"] + (isAgain ? [] : [later.text]), changed: at("11:00"),
            since: ["私人": at(isAgain ? "11:00" : "09:00")].merging([later.text: at("11:00")]) { $1 })
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"])),
                logLine(
                    id: "p2", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), removed: ["私人"])),
            ])
        let settings = folder.data(settingsFile)
        var library = try folder.library(as: macBook)

        if isRefresh { _ = try await library.refresh() } else { try library.bringUpToDate() }

        #expect(library.rules.restrictedTags == ["人物|家人", later])
        #expect(writtenRestricted == ["人物|家人", later.text])
        if isAgain { #expect(folder.data(settingsFile) == settings) }

        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("11:00"), [],
                    restrictedTags: loggedRestricted(changed: at("11:00"), added: [later.text]))
            ])
        if isRefresh { _ = try await library.refresh() } else { try library.bringUpToDate() }

        #expect(library.rules.restrictedTags == ["人物|家人", later])
        #expect(writtenRestricted == ["人物|家人", later.text])
    }

    @Test func LIBRARY_23_3_statesATimeThatTheSettingsLack() throws {
        try writeSettings(restricted: ["私人"], changed: at("09:00"))
        let restricted = loggedRestricted(changed: at("09:00"), added: ["私人"])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("09:00"), [], restrictedTags: restricted)])
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(writtenSince == ["私人": "2026-12-20T09:00:00.000Z"])
        #expect(writtenRestricted == ["私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
        #expect(folder.json(settingsFile)?["folderRule"] as? String == "{yyyy}")
        #expect(number(folder.json(settingsFile), "x-agent") == 1)
        let files = folder.allFiles
        try library.bringUpToDate()
        #expect(folder.allFiles == files)
    }

    @Test func LIBRARY_23_3_leavesEachTagAsTheLastChangeThatNamesItLeftIt() throws {
        try writeSettings(restricted: ["人物|家人", "分級|限制級"], changed: at("08:00"))
        try folder.writeLog(
            iPhone,
            [
                // Earlier than the settings' time, and applied all the same.
                logLine(
                    id: "p0", time: at("07:00"), [],
                    restrictedTags: loggedRestricted(changed: at("07:00"), added: ["舊的"])),
                logLine(
                    id: "p1", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), added: ["私人"], removed: ["工作"])),
                logLine(
                    id: "p2", time: at("12:00"), [],
                    restrictedTags: loggedRestricted(changed: at("12:00"), added: ["晚的"])),
            ]
        )
        try folder.writeLog(
            macBook,
            [
                // Written another way than the settings write it (TAGS-5.1).
                logLine(
                    id: "m1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["工作"], removed: ["分級|限制级"])),
                logLine(
                    id: "m2", time: at("11:00"), [],
                    restrictedTags: loggedRestricted(changed: at("11:00"), added: ["工作"])),
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "舊的", "私人", "工作", "晚的"])
        #expect(writtenRestricted == ["人物|家人", "舊的", "私人", "工作", "晚的"])
        #expect(writtenTime == "2026-12-20T12:00:00.000Z")

        // A second time, 工作 is not taken out and added again after 晚的.
        let files = folder.allFiles
        let numbers = folder.fileNumbers
        try library.bringUpToDate()
        #expect(folder.allFiles == files)
        #expect(folder.fileNumbers == numbers)
    }

    @Test func LIBRARY_23_3_takesTheDeviceWhoseIdentifierComesFirstBeforeTheOtherOfTheSameTime() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("08:00"))
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"], removed: ["工作"]))
            ]
        )
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["工作", "相簿"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        // The iPhone's identifier comes first, so the MacBook's change is the last to name 工作. Both changes are
        // applied: 相簿 and 私人 are restricted.
        #expect(library.rules.restrictedTags == ["人物|家人", "相簿", "私人"])
        #expect(writtenRestricted == ["人物|家人", "相簿", "私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
    }

    @Test func LIBRARY_23_3_ordersTheChangesByTheTimeTheyGaveNotByTheTimeOfTheirLines() throws {
        try writeSettings(restricted: ["人物|家人"], changed: at("09:02"))
        try folder.writeLog(
            iPhone,
            [
                // Made with a clock that is behind: the line is of 09:00, the change got a time after the settings'.
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:05:00.001"), added: ["私人"], removed: ["工作"]))
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:03"), [],
                    restrictedTags: loggedRestricted(changed: at("09:03"), added: ["工作"], removed: ["私人"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["人物|家人", "私人"])
        #expect(writtenRestricted == ["人物|家人", "私人"])
        #expect(writtenTime == "2026-12-20T09:05:00.001Z")
    }

    @Test func LIBRARY_23_3_writesSettingsForALibraryThatHasNone() throws {
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
            ]
        )
        var library = try folder.library(as: macBook)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["私人"])
        #expect(writtenRestricted == ["私人"])
        #expect(writtenTime == "2026-12-20T09:00:00.000Z")
    }
}
