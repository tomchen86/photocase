import Foundation
import PhotocaseCore
import Testing

/// Two versions of one of the library's own files, as a cloud drive keeps them when two devices changed it.
@Suite struct LibraryVersionsTests {
    let folder: TestFolder
    let drive: TestCloudDrive
    let templateFile = "_photocase/templates/旅行.json"

    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
    }

    /// The category of this name at the top of the tag list file.
    func writtenCategory(_ name: String) -> [String: Any]? {
        let categories = folder.json(tagListFile)?["categories"] as? [[String: Any]]
        return categories?.first { $0["name"] as? String == name }
    }

    // MARK: - The tag list

    @Test func LIBRARY_18_1_addsWhatTheOtherVersionOfTheTagListHas() throws {
        try folder.write(#"{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}]}"#, to: tagListFile)
        drive.keep(
            """
            {"categories": [{"name": "人物", "tags": ["家人", "同事"]},
              {"name": "地點", "color": "red", "icon": "mappin.and.ellipse", "tags": ["京都"]}]}
            """,
            asVersion: "v1",
            of: tagListFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        for tagList in [library.tagList, try folder.library().tagList] {
            #expect(tagList.tags == ["人物|家人", "人物|朋友", "人物|同事", "地點|京都"])
            #expect(topLevelCategories(of: tagList) == ["人物", "地點"])
            #expect(tagList.style(of: "地點") == CategoryStyle(color: "red", icon: "mappin.and.ellipse"))
        }
        #expect(drive.versions(of: tagListFile).isEmpty)
        let removal = try #require(drive.removals.first)
        #expect(drive.removals.count == 1)
        #expect(removal.file == tagListFile)
        #expect(removal.ids == ["v1"])
        #expect(removal.fileThen?.contains("同事") == true)
        #expect(removal.fileThen?.contains("京都") == true)
    }

    @Test func LIBRARY_18_1_keepsWhatTheTagListHasAsItIs() throws {
        try folder.write(
            """
            {"x-note": "手動整理過", "categories": [
              {"name": "人物", "color": "orange", "x-sort": "manual", "tags": ["家人"]}, {"name": "地點"}],
             "pinned": ["人物|家人"]}
            """,
            to: tagListFile
        )
        drive.keep(
            """
            {"x-note": "另一台", "categories": [
              {"name": "地點", "color": "red"}, {"name": "人物", "color": "blue", "tags": ["朋友"]}],
             "pinned": ["地點"]}
            """,
            asVersion: "v1",
            of: tagListFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(library.tagList.tags == ["人物|家人", "人物|朋友"])
        #expect(topLevelCategories(of: library.tagList) == ["人物", "地點"])
        #expect(library.tagList.style(of: "人物") == CategoryStyle(color: "orange", icon: nil))
        #expect(library.tagList.style(of: "地點") == noStyle)
        #expect(library.tagList.pins == ["人物|家人"])
        #expect(folder.json(tagListFile)?["x-note"] as? String == "手動整理過")
        #expect(writtenCategory("人物")?["x-sort"] as? String == "manual")
        #expect(writtenCategory("人物")?["tags"] as? [String] == ["家人", "朋友"])
    }

    @Test func LIBRARY_18_1_keepsTheUnrecognizedFieldsOfACategoryThatItAdds() throws {
        try folder.write(#"{"categories": [{"name": "人物"}]}"#, to: tagListFile)
        drive.keep(
            #"{"categories": [{"name": "人物"}, {"name": "地點", "x-sort": "manual", "tags": ["京都"]}]}"#,
            asVersion: "v1",
            of: tagListFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(writtenCategory("地點")?["x-sort"] as? String == "manual")
        #expect(writtenCategory("地點")?["tags"] as? [String] == ["京都"])
    }

    @Test func LIBRARY_18_1_bringsBackTheOldNameOfATagOneDeviceRenamed() throws {
        try folder.write(#"{"categories": [{"name": "人物", "tags": ["親人"]}]}"#, to: tagListFile)
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}]}"#, asVersion: "v1", of: tagListFile)
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(library.tagList.tags == ["人物|親人", "人物|家人", "人物|朋友"])
    }

    @Test func LIBRARY_18_1_keepsAndReportsAVersionThatCannotBeAdded() throws {
        let text = #"{"categories": [{"name": "角色", "tags": ["原神"]}]}"#
        try folder.write(text, to: tagListFile)
        drive.keep(
            """
            {"categories": [{"name": "作品", "tags": ["原神"]},
              {"name": "角色", "categories": [{"name": "原神", "tags": ["胡桃"]}]}]}
            """,
            asVersion: "v1",
            of: tagListFile
        )
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(report.tagListCollisions == [TagListItem(.tag, "角色|原神")])
        #expect(report.unreadable.isEmpty)
        #expect(folder.text(tagListFile) == text)
        #expect(library.tagList.tags == ["角色|原神"])
        #expect(drive.versions(of: tagListFile) == ["v1"])
        #expect(drive.removals.isEmpty)
    }

    @Test func LIBRARY_18_1_stillAddsTheOtherVersionsWhenOneCannotBeAdded() throws {
        try folder.write(#"{"categories": [{"name": "角色", "tags": ["原神"]}]}"#, to: tagListFile)
        drive.keep(
            #"{"categories": [{"name": "角色", "categories": [{"name": "原神", "tags": ["胡桃"]}]}]}"#,
            asVersion: "v1",
            of: tagListFile
        )
        drive.keep(#"{"categories": [{"name": "角色", "tags": ["原神", "鍾離"]}]}"#, asVersion: "v2", of: tagListFile)
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(report.tagListCollisions == [TagListItem(.tag, "角色|原神")])
        #expect(report.unreadable.isEmpty)
        #expect(library.tagList.tags == ["角色|原神", "角色|鍾離"])
        #expect(try folder.library().tagList.tags == ["角色|原神", "角色|鍾離"])
        #expect(drive.versions(of: tagListFile) == ["v1"])
        #expect(drive.removals.map(\.ids) == [["v2"]])
    }

    @Test func LIBRARY_18_1_addsWhatTwoOtherVersionsHave() throws {
        try folder.write(#"{"categories": [{"name": "人物", "tags": ["家人"]}]}"#, to: tagListFile)
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}]}"#, asVersion: "v1", of: tagListFile)
        drive.keep(
            #"{"categories": [{"name": "人物", "tags": ["家人"]}, {"name": "地點", "tags": ["京都"]}]}"#,
            asVersion: "v2",
            of: tagListFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(library.tagList.tags == ["人物|家人", "人物|朋友", "地點|京都"])
        #expect(try folder.library().tagList.tags == ["人物|家人", "人物|朋友", "地點|京都"])
        #expect(drive.versions(of: tagListFile).isEmpty)
    }

    @Test func LIBRARY_18_1_doesNotWriteTheTagListWhenNothingIsAdded() throws {
        let text = #"{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}],   "pinned": []}"#
        try folder.write(text, to: tagListFile)
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["朋友"]}]}"#, asVersion: "v1", of: tagListFile)
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(folder.text(tagListFile) == text)
        #expect(drive.versions(of: tagListFile).isEmpty)
        #expect(drive.removals.map(\.ids) == [["v1"]])
    }

    // MARK: - The settings

    @Test func LIBRARY_19_2_addsTheRestrictedTagsOfTheOtherVersionOfTheSettings() throws {
        try folder.write(
            #"{"folderRule": "{yyyy}", "restrictedTags": ["分級|限制級"], "x-agent": 1}"#, to: settingsFile)
        drive.keep(
            """
            {"folderRule": "{yyyy}/{mm}", "renaming": true,
             "restrictedTags": ["人物|家人", "分級|限制级", "私人"], "x-agent": 2}
            """,
            asVersion: "v1",
            of: settingsFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        for rules in [library.rules, try folder.library().rules] {
            #expect(rules.folderRule == "{yyyy}")
            #expect(rules.renaming == false)
            #expect(rules.restrictedTags == ["分級|限制級", "人物|家人", "私人"])
        }
        #expect(number(folder.json(settingsFile), "x-agent") == 1)
        #expect(folder.json(settingsFile)?["restrictedTags"] as? [String] == ["分級|限制級", "人物|家人", "私人"])
        #expect(drive.versions(of: settingsFile).isEmpty)
        let removal = try #require(drive.removals.first)
        #expect(removal.file == settingsFile)
        #expect(removal.fileThen?.contains("人物|家人") == true)
    }

    @Test func LIBRARY_19_2_doesNotWriteTheSettingsWhenNoRestrictedTagIsAdded() throws {
        let text = #"{"restrictedTags": ["分級|限制級"],   "folderRule": "{yyyy}"}"#
        try folder.write(text, to: settingsFile)
        drive.keep(
            #"{"folderRule": "{yyyy}/{mm}", "restrictedTags": ["分級|限制級"]}"#, asVersion: "v1", of: settingsFile)
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(folder.text(settingsFile) == text)
        #expect(library.rules.folderRule == "{yyyy}")
        #expect(drive.versions(of: settingsFile).isEmpty)
        #expect(drive.removals.map(\.ids) == [["v1"]])
    }

    /// The MacBook restricted `私人` again at 11:00. Its settings have come, as the other version, and its log has not.
    @Test(arguments: [["人物|家人"], ["人物|家人", "私人"], ["人物|家人", "工作"]])
    func LIBRARY_19_2_keepsATagRestrictedThatTheOtherVersionRestrictedAgain(here: [String]) throws {
        // The iPhone, which has not heard of that, can have restricted 工作 later.
        let restrictsWork = here.contains("工作")
        func settings(_ tags: [String], _ time: String, _ since: [String: String]) -> String {
            let times = since.mapValues { stamp(at($0)) }
            return jsonText([
                "restrictedTags": tags, "restrictedTagsChanged": stamp(at(time)), "restrictedTagsSince": times,
            ])
        }
        let work = restrictsWork ? ["工作": "11:20"] : [:]
        try folder.write(settings(here, restrictsWork ? "11:20" : "10:00", work), to: settingsFile)
        let other = settings(["人物|家人", "私人"], "11:00", ["私人": "11:00"])
        drive.keep(other, asVersion: "v1", of: settingsFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"])),
                logLine(
                    id: "p2", time: at("10:00"), [],
                    restrictedTags: loggedRestricted(changed: at("10:00"), removed: ["私人"])),
            ]
                + (restrictsWork
                    ? [
                        logLine(
                            id: "p3", time: at("11:20"), [],
                            restrictedTags: loggedRestricted(changed: at("11:20"), added: ["工作"]))
                    ] : []))
        var library = try folder.library(as: iPhone, in: drive)

        try library.bringUpToDate()

        let restricted: Set<TagPath> = restrictsWork ? ["人物|家人", "工作", "私人"] : ["人物|家人", "私人"]
        #expect(Set(library.rules.restrictedTags) == restricted)
        #expect(Set(try folder.library().rules.restrictedTags) == restricted)
        let written = folder.json(settingsFile)
        #expect(written?["restrictedTagsChanged"] as? String == stamp(at(restrictsWork ? "11:20" : "11:00")))
        let since = work.merging(["私人": "11:00"]) { $1 }.mapValues { stamp(at($0)) }
        #expect(written?["restrictedTagsSince"] as? [String: String] == since)
        #expect(drive.versions(of: settingsFile).isEmpty)

        let before = folder.contents
        try library.bringUpToDate()
        #expect(folder.contents == before)
    }

    @Test func LIBRARY_19_2_takesTheTimeOfATagThatTheOtherVersionWritesAnotherWay() throws {
        func settings(_ tag: String, _ time: String) -> String {
            let time = stamp(at(time))
            return jsonText([
                "restrictedTags": [tag], "restrictedTagsChanged": time, "restrictedTagsSince": [tag: time],
            ])
        }
        try folder.write(settings("分級|限制级", "09:00"), to: settingsFile)
        drive.keep(settings("分級|限制級", "11:00"), asVersion: "v1", of: settingsFile)
        let off = loggedRestricted(changed: at("10:00"), removed: ["分級|限制級"])
        try folder.writeLog(iPhone, [logLine(id: "p1", time: at("10:00"), [], restrictedTags: off)])
        var library = try folder.library(as: iPhone, in: drive)

        try library.bringUpToDate()

        #expect(library.rules.restrictedTags == ["分級|限制级"])
        let since = folder.json(settingsFile)?["restrictedTagsSince"] as? [String: String]
        #expect(since == ["分級|限制级": stamp(at("11:00"))])
    }

    // MARK: - A template

    @Test func LIBRARY_20_1_keepsTheTemplateAndRemovesItsOtherVersion() throws {
        let text = #"{"tagList": {"categories": [{"name": "地點", "tags": ["京都"]}]}, "rules": {}}"#
        try folder.write(text, to: templateFile)
        drive.keep(
            #"{"tagList": {"categories": [{"name": "地點", "tags": ["奈良"]}]}, "rules": {}}"#,
            asVersion: "v1",
            of: templateFile
        )
        var library = try folder.library(in: drive)

        try library.bringUpToDate()

        #expect(folder.text(templateFile) == text)
        #expect(try library.template(named: "旅行").tagList.tags == ["地點|京都"])
        #expect(drive.versions(of: templateFile).isEmpty)
        #expect(drive.removals.map(\.ids) == [["v1"]])
    }

    // MARK: - A version that cannot be read

    @Test(arguments: [#"{"categories": ["#, #"{"categories": 5}"#])
    func LIBRARY_21_1_keepsAndReportsAVersionOfTheTagListThatCannotBeRead(version: String) throws {
        try folder.write(#"{"categories": [{"name": "人物", "tags": ["家人"]}]}"#, to: tagListFile)
        drive.keep(version, asVersion: "v1", of: tagListFile)
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}]}"#, asVersion: "v2", of: tagListFile)
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(report.unreadable == [tagListFile])
        #expect(library.tagList.tags == ["人物|家人", "人物|朋友"])
        #expect(drive.versions(of: tagListFile) == ["v1"])
    }

    @Test func LIBRARY_21_1_keepsAndReportsVersionsOfTheSettingsAndOfATemplateThatCannotBeRead() throws {
        let settings = #"{"folderRule": "{yyyy}"}"#
        let template = #"{"tagList": {"tags": ["京都"]}, "rules": {}}"#
        try folder.write(settings, to: settingsFile)
        try folder.write(template, to: templateFile)
        drive.keep(#"{"renaming": "yes"}"#, asVersion: "s1", of: settingsFile)
        drive.keep(#"{"tagList": 5, "rules": {}}"#, asVersion: "t1", of: templateFile)
        var library = try folder.library(in: drive)

        let report = try library.bringUpToDate()

        #expect(Set(report.unreadable) == [settingsFile, templateFile])
        #expect(report.unreadable.count == 2)
        #expect(folder.text(settingsFile) == settings)
        #expect(folder.text(templateFile) == template)
        #expect(drive.versions(of: settingsFile) == ["s1"])
        #expect(drive.versions(of: templateFile) == ["t1"])
        #expect(drive.removals.isEmpty)
    }
}
