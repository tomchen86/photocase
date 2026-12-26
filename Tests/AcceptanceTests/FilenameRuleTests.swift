import Foundation
import PhotocaseCore
import Testing

/// The names that the filename rule gives.
@Suite struct FilenameRuleTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    /// A row of the table: a filename rule, what the photo and the plan say, and the name that the photo gets.
    struct Row: Sendable, CustomTestStringConvertible {
        var rule: String
        var states: String?
        var keywords: String?
        var date: String?
        var renaming = true
        var name: String

        init(
            _ rule: String, states: String? = "2026:08:14 23:30:05", _ keywords: String?, date: String? = nil,
            renaming: Bool = true, name: String
        ) {
            self.rule = rule
            self.states = states
            self.keywords = keywords
            self.date = date
            self.renaming = renaming
            self.name = name
        }

        // A report cannot hold a control character, so the keywords are written with escapes.
        var testDescription: String { "\(rule), \(keywords.debugDescription), \(date ?? "no date"): \(name)" }
    }

    /// Runs a plan with one item, and expects the name of the row.
    func expectName(_ row: Row, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try folder.setRules {
            $0.renaming = row.renaming
            $0.filenameRule = row.rule
        }
        try folder.image(
            "旅行/IMG_0001.jpg", stating: Stated(original: row.states), modified: utc("2026-03-05T20:15:30.000Z"))
        var item: [String: Any] = ["path": "旅行/IMG_0001.jpg", "rating": 5]
        item["keywords"] = row.keywords
        item["date"] = row.date

        try await folder.organize([item])

        #expect(folder.photoFiles.keys.sorted() == ["旅行/" + row.name], sourceLocation: sourceLocation)
        // The run was made, also where the name stays.
        #expect(
            try folder.allValues() == ["旅行/" + row.name: RecordValues(rating: 5)], sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        Row("{date} {keywords} {original}", "海邊 夕陽", name: "2026-08-14 海邊 夕陽 IMG_0001.jpg"),
        Row(
            "{date} {keywords} {original}", states: "2026:08:14 00:30:05", "海邊", name: "2026-08-14 海邊 IMG_0001.jpg"),
        Row("{date} {keywords} {original}", "海邊", date: "2019-05-01", name: "2019-05-01 海邊 IMG_0001.jpg"),
        Row("{date} {keywords} {original}", "", name: "2026-08-14 IMG_0001.jpg"),
        Row("{date} {keywords} {original}", states: nil, "海邊", name: "海邊 IMG_0001.jpg"),
        Row(
            "{date} {keywords} {original}", states: nil, "海邊", date: "2019-05-01", name: "2019-05-01 海邊 IMG_0001.jpg"),
        Row("{keywords} {date} {original}", states: nil, "海邊", name: "海邊 IMG_0001.jpg"),
        Row("{original}_{keywords}", "海邊", name: "IMG_0001_海邊.jpg"),
        Row("{event} {original}", "海邊", name: "{event} IMG_0001.jpg"),
        Row("{date} {keywords} {original}", nil, name: "IMG_0001.jpg"),
        Row("{date} {keywords} {original}", "海邊", renaming: false, name: "IMG_0001.jpg"),
    ])
    func ORGANIZE_7_1_namesAPhotoByTheRule(row: Row) async throws {
        try await expectName(row)
    }

    @Test func ORGANIZE_7_1_takesTheFirstNameWhenAPhotoIsOrganizedAgain() async throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try await folder.organize([["path": "IMG_0001.HEIC", "keywords": "海邊", "date": "2026-08-14"]])
        try #require(Set(folder.photoFiles.keys) == ["2026-08-14 海邊 IMG_0001.HEIC"])
        try folder.move("2026-08-14 海邊 IMG_0001.HEIC", to: "旅行/2026-08-14 海邊 IMG_0001.HEIC")
        try folder.bringUpToDate()

        try await folder.organize(
            [["path": "旅行/2026-08-14 海邊 IMG_0001.HEIC", "keywords": "夕陽", "date": "2026-08-14"]], at: at("11:00"))

        #expect(Set(folder.photoFiles.keys) == ["旅行/2026-08-14 夕陽 IMG_0001.HEIC"])
    }

    @Test func ORGANIZE_7_1_takesTheFirstNameOfARawForTheJPEGThatWasMadeFromIt() async throws {
        try folder.nameBy("{keywords} {original}")
        try folder.photo("IMG_0002.CR2", bytes: 2000)
        try await folder.organize([["path": "IMG_0002.CR2", "keywords": "海邊"]])
        try folder.photo("海邊 IMG_0002.jpg", bytes: 800)

        let report = try await folder.organize([["path": "海邊 IMG_0002.jpg", "keywords": "夕陽"]], at: at("11:00"))

        #expect(report.left == [])
        #expect(Set(folder.photoFiles.keys) == ["夕陽 IMG_0002.jpg", "夕陽 IMG_0002.CR2"])
    }

    @Test func ORGANIZE_7_1_keepsANameThatTheItemHasAlready() async throws {
        try folder.nameBy("{keywords} {original}")
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0001.jpg", bytes: 1100)
        try await folder.organize([
            ["path": "旅行/IMG_0001.jpg", "keywords": "海邊"],
            ["path": "京都/IMG_0001.jpg", "folder": "旅行", "keywords": "海邊"],
        ])
        let before = folder.photoFiles
        #expect(Set(before.keys) == ["旅行/海邊 IMG_0001.jpg", "旅行/海邊 IMG_0001 (2).jpg"])
        try #require(before.count == 2 && before["旅行/海邊 IMG_0001 (2).jpg"] != nil)

        let again = try await folder.organize([["path": "旅行/海邊 IMG_0001 (2).jpg", "keywords": "海邊"]], at: at("11:00"))

        #expect(again.run == nil)
        #expect(folder.photoFiles == before)
    }

    @Test func ORGANIZE_7_1_changesOnlyTheCapitalLetters() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("旅行/img_0001.jpg", bytes: 1200)

        try await folder.organize([["path": "旅行/img_0001.jpg", "keywords": "IMG_0001", "rating": 5]])

        #expect(folder.photoFiles.keys.sorted() == ["旅行/IMG_0001.jpg"])
        #expect(try folder.allRecords().mapValues(\.filename) == ["旅行/IMG_0001.jpg": "IMG_0001.jpg"])
    }

    // MARK: - Characters and lengths

    @Test(arguments: [
        Row("{keywords} {original}", #"AC/DC: "現場" <2026>?*"#, name: "AC DC 現場 2026 IMG_0001.jpg"),
        Row("{keywords} {original}", #"一\二|三"# + "\u{7}四", name: "一 二 三 四 IMG_0001.jpg"),
        Row("{keywords} {original}", "   海邊\u{3000}\t夕陽", name: "海邊 夕陽 IMG_0001.jpg"),
        Row("{keywords} {original}", "..隱藏", name: "隱藏 IMG_0001.jpg"),
        Row(
            "{keywords} {original}", String(repeating: "海", count: 70),
            name: String(repeating: "海", count: 70) + " IMG_0001.jpg"),
        Row(
            "{keywords} {original}", String(repeating: "海", count: 199),
            name: String(repeating: "海", count: 199) + ".jpg"),
        Row(
            "{keywords} {original}", String(repeating: "海", count: 250),
            name: String(repeating: "海", count: 200) + ".jpg"),
        Row("{keywords}", "???", name: "IMG_0001.jpg"),
        Row(
            "{keywords} " + String(repeating: "{original}", count: 30), "海邊",
            name: String(("海邊 " + String(repeating: "IMG_0001", count: 30)).prefix(200)) + ".jpg"),
        // One character that a file's name counts as eleven.
        Row(
            "{keywords} {original}", String(repeating: "👨‍👩‍👧‍👦", count: 60),
            name: String(repeating: "👨‍👩‍👧‍👦", count: 18) + ".jpg"),
    ])
    func ORGANIZE_8_1_makesANameThatAFileCanHave(row: Row) async throws {
        try await expectName(row)
    }
}
