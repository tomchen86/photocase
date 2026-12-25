import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The screen for a library's organizing rules. A save that fails is in `HeldLibraryTests`.
@Suite @MainActor struct LibrarySettingsTests {
    let app: TestApp
    let folder: TestFolder

    init() throws {
        app = try TestApp()
        folder = try TestFolder(named: "旅遊")
    }

    // MARK: - The rules

    @Test func BROWSE_30_1_savesEachRule() async throws {
        try folder.makeLibrary(tags: ["人物|家人"], restricted: ["人物|家人"])
        try await app.add(folder)
        let rules = try folder.library().rules
        try await app.openSettings()
        #expect(app.model.settings?.rules == rules)
        #expect(
            app.model.settings?.folderRules.map(\.value) == [
                "{yyyy}/{yyyy}-{mm} {event}", "{yyyy}/{yyyy}-{mm}/{event}", "{yyyy}/{yyyy}-{mm}-{dd} {event}",
                "{place}/{yyyy}-{mm} {event}", "{yyyy}/{event}", "收藏/{類型}/{作者}",
            ])
        #expect(
            app.model.settings?.folderRules.map(\.title) == [
                "年／年-月 事件（預設）", "年／年-月／事件（三層）", "年／年-月-日 事件", "地點／年-月 事件", "年／事件",
                "收藏／類型／作者（插畫收藏）",
            ])

        #expect(
            app.model.settings?.help
                == SettingsScreen.Help(
                    folderRule: "{yyyy} 年、{mm} 月、{dd} 日、{event} 事件、{place} 地點。"
                        + "也可以用分類的名稱，例如 {類型}、{作者}、{作品}，會換成照片在那個分類裡的標籤。",
                    screenshotsFolderRule: "留空就不分開",
                    filenameRule: "{date} 拍攝日期、{keywords} 關鍵字、{original} 原檔名"))
        #expect(app.model.settings?.canSave == true)

        let entered = OrganizingRules(
            folderRule: "{yyyy}/{event}", screenshotsFolderRule: "截圖", renaming: true, filenameRule: "{original}",
            agentInstructions: "不要移動截圖。", restrictedTags: ["人物|家人"])
        app.model.enterSettings { $0 = entered }
        #expect(app.model.settings?.rules == entered)
        #expect(try folder.library().rules == rules)
        await app.saveSettings()

        #expect(app.model.settings == nil)
        #expect(try folder.library().rules == entered)
    }

    @Test func BROWSE_30_1_changesNothingWithoutSaving() async throws {
        try folder.makeLibrary()
        try await app.add(folder)
        let files = folder.allFiles
        try await app.openSettings()
        let rules = app.model.settings?.rules
        app.model.enterSettings { $0.folderRule = "{yyyy}" }

        app.model.closeSettings()
        await app.model.finishWork()

        #expect(app.model.settings == nil)
        #expect(folder.allFiles == files)
        try await app.openSettings()
        #expect(app.model.settings?.rules == rules)
    }

    @Test(arguments: [false, true])
    func BROWSE_30_1_keepsWhatAnotherDeviceChangedMeanwhile(isEnteredBefore: Bool) async throws {
        try folder.makeLibrary(tags: ["人物|家人"])
        try await app.add(folder)
        try await app.openSettings()
        if isEnteredBefore { app.model.enterSettings { $0.folderRule = "{yyyy}" } }

        var library = try folder.library()
        var rules = library.rules
        rules.filenameRule = "{original}"
        rules.restrictedTags = ["人物|家人"]
        try library.save(rules, at: at("09:00"))
        await app.refresh()
        if !isEnteredBefore { app.model.enterSettings { $0.folderRule = "{yyyy}" } }
        await app.saveSettings()

        rules.folderRule = "{yyyy}"
        #expect(app.model.settings == nil)
        #expect(try folder.library().rules == rules)
    }

    @Test func BROWSE_30_1_hasNoSettingsWithoutALibrary() async throws {
        app.model.start()
        await app.perform(.settings)

        #expect(app.model.settings == nil)
        #expect(!app.model.state(of: .settings).isEnabled)
        try folder.makeLibrary()
        try await app.add(folder)
        #expect(app.model.state(of: .settings).isEnabled)
    }

    // MARK: - Restricted tags

    @Test func BROWSE_31_1_restrictsATagThatIsPicked() async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "地點|京都"], photos: ["a.png": ["海邊"], "b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        try await app.openSettings()
        #expect(app.model.settings?.restrictedTags == [])
        #expect(
            app.model.settings.map { outline($0.tagsToRestrict) } == [
                "分級 1", "  限制級 1", "地點 0", "  京都 0", "海邊 1",
            ])

        app.model.restrict("分級|限制級")
        app.model.restrict("分級|限制級")
        let rows = try #require(app.model.settings?.restrictedTags)
        #expect(rows.map(\.title) == ["分級 › 限制級"])
        #expect(rows.map(\.detail) == [nil])
        #expect(app.model.settings?.photosToShow == nil)
        #expect(Set(app.photos) == ["a.png", "b.png"])
        await app.saveSettings()

        #expect(app.photos == ["a.png"])
        #expect(try folder.library().rules.restrictedTags == ["分級|限制級"])
        // The settings name what is hidden.
        try await app.openSettings()
        #expect(app.model.settings?.restrictedTags.map(\.title) == ["分級 › 限制級"])
        #expect(app.model.settings.map { outline($0.tagsToRestrict) }?.contains("  限制級 1") == true)
    }

    @Test func BROWSE_31_1_takesATagOffWithItsOldNames() async throws {
        for name in ["a.png", "b.png", "c.png"] { try folder.image(name) }
        try folder.makeLibrary(
            tags: ["分級|限制級"], restricted: ["分級|限制級"],
            photos: ["b.png": ["分級|限制級"], "c.png": ["分級|限制級"]])
        var library = try folder.library()
        try library.editTagList(at: at("09:00")) { try $0.rename("分級|限制級", to: "R18") }
        try await app.add(folder)
        await app.perform(.hideRestricted)
        #expect(app.photos == ["a.png"])
        try await app.openSettings()
        let row = try #require(app.model.settings?.restrictedTags.first)
        #expect(app.model.settings?.restrictedTags.count == 1)
        #expect(row.tag == "分級|R18")
        #expect(row.title == "分級 › R18")
        #expect(row.detail?.contains("分級 › 限制級") == true)

        app.model.takeOffRestriction(of: row.tag)
        #expect(app.model.settings?.restrictedTags == [])
        #expect(app.model.settings?.photosToShow?.contains("2 張") == true)
        #expect(app.photos == ["a.png"])
        await app.saveSettings()

        #expect(try folder.library().rules.restrictedTags == [])
        #expect(Set(app.photos) == ["a.png", "b.png", "c.png"])
    }

    @Test func BROWSE_31_1_marksANameThatTheTagListLacks() async throws {
        try folder.image("a.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        var library = try folder.library()
        try library.editTagList(at: at("09:00")) { try $0.delete("分級|限制級") }
        try await app.add(folder)
        try await app.openSettings()
        let row = try #require(app.model.settings?.restrictedTags.first)
        #expect(row.title == "分級 › 限制級")
        #expect(row.detail?.contains("已不在標籤清單裡") == true)

        app.model.takeOffRestriction(of: row.tag)
        #expect(app.model.settings?.photosToShow == nil)
        await app.saveSettings()

        #expect(try folder.library().rules.restrictedTags == [])
    }

    /// Without all logs nobody knows which names are one tag.
    @Test func BROWSE_31_1_opensNoSettingsWhereALogIsNotDownloaded() async throws {
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        #expect(app.model.main == .photos && app.model.notice == nil)
        try folder.writeLog(iPhone, [logLine(id: "1", time: at("09:00"), [])])
        // As a drive has it that cannot be reached.
        try folder.setReadable(folder.logFile(iPhone), false)
        defer { try? folder.setReadable(folder.logFile(iPhone), true) }
        app.drive.setNotDownloaded([folder.logFile(iPhone)])

        await app.perform(.settings)

        #expect(app.model.settings == nil)
        #expect(app.model.notice?.text.contains("還沒下載") == true)

        let moved = try TestFolder(moving: folder, to: "別處")
        await app.refresh()

        #expect(app.model.main != .photos)
        #expect(app.model.notice == nil)
        try moved.setReadable(moved.logFile(iPhone), true)
    }

    @Test func BROWSE_31_1_countsOnlyPhotosThatNoOtherTagRestricts() async throws {
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人"],
            photos: ["b.png": ["分級|限制級", "人物|家人"]])
        try await app.add(folder)
        try await app.openSettings()

        app.model.takeOffRestriction(of: "分級|限制級")
        #expect(app.model.settings?.restrictedTags.map(\.tag) == ["人物|家人"])
        #expect(app.model.settings?.photosToShow == nil)
        app.model.takeOffRestriction(of: "人物|家人")
        #expect(app.model.settings?.photosToShow?.contains("1 張") == true)
        app.model.restrict("分級|限制級")
        #expect(app.model.settings?.photosToShow == nil)
    }

    /// Another device takes one of two tags off while the settings are open.
    @Test func BROWSE_31_1_countsPhotosByWhatRestrictsThemNow() async throws {
        try folder.image("b.png")
        try folder.makeLibrary(
            tags: ["分級|限制級", "人物|家人"], restricted: ["分級|限制級", "人物|家人"],
            photos: ["b.png": ["分級|限制級", "人物|家人"]])
        try await app.add(folder)
        try await app.openSettings()
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "1", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), removed: ["分級|限制級"]))
            ])
        await app.refresh()

        app.model.takeOffRestriction(of: "人物|家人")

        #expect(app.model.settings?.photosToShow?.contains("1 張") == true)
    }

    @Test func BROWSE_28_2_givesNoPhotoToTheMenuOfTheSettings() async throws {
        try folder.image("b.png")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"], photos: ["b.png": ["分級|限制級"]])
        try await app.add(folder)
        await app.perform(.hideRestricted)
        try await app.openSettings()

        let menu = try #require(app.model.settings?.tagsToRestrict)
        #expect(menu.contains { $0.title == "分級" })
        #expect(!"\(menu)".contains("b.png"))
    }
}
