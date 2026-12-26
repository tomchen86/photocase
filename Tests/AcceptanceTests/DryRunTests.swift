import Foundation
import PhotocaseCore
import Testing

/// What a dry run says, and that it leaves everything as it is.
@Suite struct DryRunTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// `匯入` with a photo that states its date, and `旅行` with a photo that has the name the first would get.
    func addPhotos() throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.setTags(["地點|京都", "人物|家人"])
        try folder.image("a.jpg", stating: Stated(original: "2026:08:14 23:30:05"))
        try folder.move("a.jpg", to: "匯入/IMG_0001.HEIC")
        try folder.photo("匯入/IMG_0001.MOV", bytes: 900)
        try folder.photo("旅行/2026-08-14 海邊 IMG_0001.jpg", bytes: 700)
        try folder.library().set("匯入/IMG_0001.HEIC", at: at("08:00")) { $0.tags = ["地點|京都", "人物|家人"] }
    }

    let items: [[String: Any]] = [
        ["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "tags": ["地點|京都", "場景|沙灘"]]
    ]

    @Test func ORGANIZE_3_1_saysWhatARunWouldDo() async throws {
        try addPhotos()

        let preview = try await folder.dryRun(items)

        #expect(preview.items.count == 1)
        let item = try #require(preview.items.first)
        #expect(
            item.files == [
                PlannedFile(from: "匯入/IMG_0001.HEIC", to: "旅行/2026-08-14 海邊 IMG_0001 (2).HEIC"),
                PlannedFile(from: "匯入/IMG_0001.MOV", to: "旅行/2026-08-14 海邊 IMG_0001 (2).MOV"),
            ])
        #expect(item.before == RecordValues(tags: ["地點|京都", "人物|家人"]))
        #expect(item.after == RecordValues(tags: ["地點|京都", "場景|沙灘"]))
        #expect(item.newTags == ["場景|沙灘"])
        #expect(preview.removedFolders == ["匯入"])
    }

    @Test func ORGANIZE_19_1_saysOfARestrictedPhotoOnlyWhereItWouldGo() async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        let (secret, other) = (RecordValues(tags: ["分級|限制級"], title: "秘密"), RecordValues(title: "海邊"))
        try folder.library().set("a.jpg", at: at("08:00")) { $0 = secret }
        try folder.library().set("b.jpg", at: at("08:00")) { $0 = other }
        let moves = ["a.jpg", "b.jpg"].map { ["path": $0, "folder": "旅行"] }

        let preview = try await folder.dryRun(moves)
        let all = try await folder.dryRun(moves, restricted: .everything)

        for items in [preview.items, all.items] {
            #expect(items.flatMap(\.files).map(\.to) == ["旅行/a.jpg", "旅行/b.jpg"])
            #expect(items.map(\.isRestricted) == [true, false])
        }
        #expect(preview.items.map(\.before) == [nil, other] && preview.items.map(\.after) == [nil, other])
        #expect(all.items.map(\.before) == [secret, other] && all.items.map(\.after) == [secret, other])
    }

    /// The settings lack the tag that the photo has until the library is brought up to date: the iPhone restricted it, or
    /// gave this name to a tag that they restrict.
    @Test(arguments: [false, true])
    func ORGANIZE_19_1_goesByARestrictionThatOnlyALogHolds(byAnotherName: Bool) async throws {
        try folder.setRules { $0.restrictedTags = [byAnotherName ? "分級|限制級" : "私人"] }
        try folder.photo("a.jpg", bytes: 1200)
        try folder.library().set("a.jpg", at: at("08:00")) { $0 = RecordValues(tags: ["分級|R18"], title: "秘密") }
        try folder.writeLog(
            iPhone,
            [
                byAnotherName
                    ? logLine(id: "p1", time: at("07:00"), [], tagChanges: ["分級|限制級": "分級|R18"])
                    : logLine(
                        id: "p1", time: at("07:00"), [],
                        restrictedTags: loggedRestricted(changed: at("07:00"), added: ["分級|R18"]))
            ])
        let state = folder.state

        let preview = try await folder.dryRun([["path": "a.jpg", "folder": "旅行"]])
        let error = await #expect(throws: PlanError.self) {
            try await folder.dryRun([["path": "a.jpg", "title": "夜景"]])
        }

        #expect(preview.items.flatMap(\.files).map(\.to) == ["旅行/a.jpg"])
        #expect(preview.items.map(\.isRestricted) == [true])
        #expect(preview.items.map(\.before) == [nil] && preview.items.map(\.after) == [nil])
        #expect(error?.mistakes.map(\.field) == ["title"])
        #expect(folder.state == state)
    }

    @Test func ORGANIZE_3_1_refusesWhatARunRefuses() async throws {
        try addPhotos()

        let error = await #expect(throws: PlanError.self) {
            try await folder.dryRun([
                ["path": "匯入/IMG_0001.HEIC", "rating": 6, "tags": ["場景|沙灘", "地點"]], ["path": "匯入/IMG_0009.jpg"],
            ])
        }

        #expect(error?.mistakes.map(\.item) == [0, 0, 1])
        #expect(Set(error?.mistakes.prefix(2).map(\.field) ?? []) == ["rating", "tags"])
        #expect(error?.mistakes.last?.field == "path")
        // The run refuses the new tag as well.
        let refusal = await #expect(throws: PlanError.self) { try await folder.organize(items) }
        #expect(refusal?.mistakes.map(\.field) == ["tags"])
    }

    @Test func ORGANIZE_3_1_changesNothing() async throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.fixture("tagged.jpg", to: "匯入/tagged.jpg")
        try folder.setModified("匯入/tagged.jpg", utc("2026-08-14T03:00:00.000Z"))
        try folder.photo("匯入/IMG_0002.jpg", bytes: 800)
        // The log holds a change that the tag file lacks.
        try folder.library().set("匯入/IMG_0002.jpg", at: at("09:00")) { $0.rating = 3 }
        try folder.remove("匯入/_photocase.json")
        let (contents, state) = (folder.contents, folder.state)

        let preview = try await folder.dryRun([
            ["path": "匯入/tagged.jpg", "folder": "旅行", "keywords": "海邊", "rating": 5],
            ["path": "匯入/IMG_0002.jpg", "folder": "新的/資料夾", "title": "清水寺"],
        ])

        // The cache too: there was none.
        #expect(folder.contents == contents)
        #expect(folder.state == state)
        try #require(preview.items.count == 2)
        #expect(preview.items[0].before == carriedByTaggedFiles)
        var after = carriedByTaggedFiles
        after.rating = 5
        #expect(preview.items[0].after == after)
        #expect(preview.items[1].before == RecordValues(rating: 3))
        #expect(preview.items[1].after == RecordValues(title: "清水寺", rating: 3))
        #expect(preview.removedFolders == ["匯入"])
    }

    @Test func ORGANIZE_3_1_leavesTheCacheAsItIs() async throws {
        try addPhotos()
        try await folder.refresh()
        try folder.photo("匯入/IMG_0002.jpg", bytes: 800)
        let (cache, contents, state) = (folder.cacheState, folder.contents, folder.state)

        let preview = try await folder.dryRun([["path": "匯入/IMG_0002.jpg", "folder": "旅行"]])

        #expect(preview.items.first?.files == [PlannedFile(from: "匯入/IMG_0002.jpg", to: "旅行/IMG_0002.jpg")])
        #expect(folder.cacheState == cache)
        #expect(folder.contents == contents)
        #expect(folder.state == state)
    }

    @Test func ORGANIZE_3_1_saysWhatTheRunThenDoes() async throws {
        try addPhotos()
        try folder.photo("匯入/IMG_0002.jpg", bytes: 800)
        try folder.photo("封面.png", bytes: 600)
        let items =
            items + [
                ["path": "匯入/IMG_0002.jpg", "folder": "旅行/京都", "rating": 4], ["path": "封面.png", "title": "封面"],
            ]
        let preview = try await folder.dryRun(items)
        var library = try folder.library()
        try library.editTagList(at: at("08:30")) { try $0.addTags(["場景|沙灘"]) }

        let report = try await folder.organize(items)

        try #require(preview.items.count == 3)
        #expect(Set(folder.photoFiles.keys).isSuperset(of: preview.items.flatMap(\.files).map(\.to.path)))
        #expect(folder.photoFiles.count == 5)
        let moves = preview.items.flatMap(\.files).filter { $0.from != $0.to }
        #expect(report.run?.moves.map { PlannedFile(from: $0.from, to: $0.to) } == moves)
        for item in preview.items {
            let main = try #require(item.files.first)
            #expect(try folder.library().values(of: main.to) == item.after)
        }
        #expect(preview.removedFolders == ["匯入"])
        #expect(folder.photoFolders == ["旅行/", "旅行/京都/"])
    }
}
