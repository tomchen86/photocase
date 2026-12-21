import Foundation
import PhotocaseCore
import Testing

/// The organizing rules in a library's settings, and their defaults.
@Suite struct OrganizingRulesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    @Test func LIBRARY_5_1_keepsAllSixRulesInTheSettings() throws {
        let rules = OrganizingRules(
            folderRule: "{yyyy}/{mm}",
            screenshotsFolderRule: "截圖/{yyyy}",
            renaming: true,
            filenameRule: "{date} {original}",
            agentInstructions: "同一趟旅行放在一起。",
            restrictedTags: ["分級|限制級", "人物|家人"]
        )
        var library = try Library.open(folder.url)

        try library.save(rules)

        #expect(library.rules == rules)
        #expect(folder.contents == ["_photocase/", "_photocase/settings.json"])
        #expect(try Library.open(folder.url).rules == rules)
        #expect(folder.json(settingsFile)?["restrictedTags"] as? [String] == ["分級|限制級", "人物|家人"])
    }

    @Test func LIBRARY_5_1_readsRulesWrittenByHand() throws {
        try folder.write(
            """
            {
              "folderRule": "{yyyy}",
              "screenshotsFolderRule": "截圖",
              "renaming": true,
              "filenameRule": "{original}",
              "agentInstructions": "不要動舊照片。",
              "restrictedTags": ["分級|限制級"]
            }
            """,
            to: settingsFile
        )

        let rules = try Library.open(folder.url).rules

        #expect(rules.folderRule == "{yyyy}")
        #expect(rules.screenshotsFolderRule == "截圖")
        #expect(rules.renaming == true)
        #expect(rules.filenameRule == "{original}")
        #expect(rules.agentInstructions == "不要動舊照片。")
        #expect(rules.restrictedTags.map(\.names) == [["分級", "限制級"]])
    }

    @Test func LIBRARY_6_1_usesTheDefaultsWithoutSettings() throws {
        let rules = try Library.open(folder.url).rules

        #expect(rules.folderRule == "{yyyy}/{yyyy}-{mm} {event}")
        #expect(rules.screenshotsFolderRule == "截圖與文件/{yyyy}")
        #expect(rules.filenameRule == "{date} {keywords} {original}")
        #expect(rules.agentInstructions == "時間和地點相近的照片放在同一個事件；跨月的旅行或活動整組放在開始的那個月；看不出事件就省略 {event}。")
        #expect(rules.restrictedTags.isEmpty)
    }

    @Test func LIBRARY_6_1_usesTheDefaultForEachRuleTheSettingsDoNotState() throws {
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)

        let rules = try Library.open(folder.url).rules

        var expected = defaultRules
        expected.folderRule = "{yyyy}"
        #expect(rules == expected)
    }

    @Test func LIBRARY_7_1_renamingIsOffUntilTheSettingsTurnItOn() throws {
        #expect(try Library.open(folder.url).rules.renaming == false)

        try folder.write(#"{"filenameRule": "{date} {original}"}"#, to: settingsFile)
        #expect(try Library.open(folder.url).rules.renaming == false)

        try folder.write(#"{"renaming": true}"#, to: settingsFile)
        #expect(try Library.open(folder.url).rules.renaming == true)
    }

    @Test func LIBRARY_7_1_renamingIsOffWhenTheSettingsSayItIsOff() throws {
        try folder.write(#"{"renaming": false, "folderRule": "{yyyy}"}"#, to: settingsFile)

        let rules = try Library.open(folder.url).rules

        #expect(rules.renaming == false)
        #expect(rules.folderRule == "{yyyy}")
    }
}
