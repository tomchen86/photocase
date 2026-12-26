import Foundation
import PhotocaseCore
import Testing

/// Where a run puts the files of an item, under which name, and what becomes of their records.
@Suite struct RunMovesTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - An item moves as a whole

    @Test func ORGANIZE_4_1_movesEveryFileOfAnItemAndNoOther() async throws {
        let moved = ["IMG_0001.HEIC", "IMG_0001.MOV", "IMG_0001.AAE", "IMG_0002.CR2", "IMG_0002.jpg", "IMG_0002.xmp"]
        let others = ["IMG_0001", "IMG_0001.edit.jpg", "筆記.txt"]
        for (index, name) in (moved + others).enumerated() {
            try folder.photo(name, bytes: 1000 + index)
        }
        let before = folder.photoFiles

        try await folder.organize([
            ["path": "IMG_0001.HEIC", "folder": "2026/2026-08 海邊"],
            ["path": "IMG_0002.jpg", "folder": "2026/2026-08 海邊"],
        ])

        var expected = before.filter { others.contains($0.key) }
        for name in moved { expected["2026/2026-08 海邊/" + name] = before[name] }
        #expect(folder.photoFiles == expected)
    }

    @Test func ORGANIZE_4_1_leavesASecondPhotoOfTheSameName() async throws {
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.photo("IMG_0001.JPG", bytes: 1100)
        try folder.photo("IMG_0001.MOV", bytes: 900)

        try await folder.organize([["path": "IMG_0001.HEIC", "folder": "旅行"]])

        #expect(Set(folder.photoFiles.keys) == ["旅行/IMG_0001.HEIC", "旅行/IMG_0001.MOV", "IMG_0001.JPG"])
    }

    @Test func ORGANIZE_4_1_movesAVideoWithTheOneThatItWasMadeFrom() async throws {
        try folder.fixture("clip.mkv", to: "影片.mkv")
        try folder.fixture("nodate.mp4", to: "影片.mp4")

        let preview = try await folder.dryRun([["path": "影片.mp4", "folder": "旅行"]])
        try await folder.organize([["path": "影片.mp4", "folder": "旅行"]])

        #expect(preview.items.first?.files.map(\.to.path) == ["旅行/影片.mp4", "旅行/影片.mkv"])
        #expect(Set(folder.photoFiles.keys) == ["旅行/影片.mp4", "旅行/影片.mkv"])
    }

    /// What the photo was before has its name and an ending of its own, so it goes along as any other file of the item.
    @Test func ORGANIZE_4_1_movesWhatExiftoolLeftOfAPhoto() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: utc("2026-08-14T15:30:05.000Z"))
        try folder.library().set("匯入/IMG_0001.jpg", at: at("08:00")) { $0.tags = ["地點|京都"] }
        try folder.move("匯入/IMG_0001.jpg", to: "匯入/IMG_0001.jpg_original")
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1300, modified: utc("2026-09-01T08:00:00.000Z"))
        let before = folder.photoFiles
        let items = [["path": "匯入/IMG_0001.jpg", "folder": "旅行", "keywords": "海邊"]]
        /// Expects that only this photo has a record, now and once the library is up to date.
        func expectTag(_ photo: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            for _ in 1...2 {
                let records = try folder.allRecords().mapValues(\.values)
                #expect(records == [photo: RecordValues(tags: ["地點|京都"])], sourceLocation: sourceLocation)
                try folder.bringUpToDate()
            }
        }

        let preview = try await folder.dryRun(items)
        let run = try #require(try await folder.organize(items).run)

        #expect(preview.items.flatMap(\.files).map(\.to) == ["旅行/海邊.jpg", "旅行/海邊.jpg_original"])
        #expect(preview.items.map(\.before) == [RecordValues(tags: ["地點|京都"])])
        #expect(folder.photoFiles.count == 2)
        #expect(folder.photoFiles["旅行/海邊.jpg"] == before["匯入/IMG_0001.jpg"])
        #expect(folder.photoFiles["旅行/海邊.jpg_original"] == before["匯入/IMG_0001.jpg_original"])
        try expectTag("旅行/海邊.jpg")

        #expect(try folder.undo(run.id).left == [])

        #expect(folder.photoFiles == before)
        try expectTag("匯入/IMG_0001.jpg")
    }

    @Test func ORGANIZE_4_1_movesAnItemToTheLibrarysFolder() async throws {
        try folder.photo("旅行/京都/IMG_0001.jpg", bytes: 1200)
        let before = folder.photoFiles

        try await folder.organize([["path": "旅行/京都/IMG_0001.jpg", "folder": ""]])

        #expect(folder.photoFiles == ["IMG_0001.jpg": try #require(before["旅行/京都/IMG_0001.jpg"])])
    }

    @Test func ORGANIZE_4_1_takesAFolderThatIsWrittenAnotherWay() async throws {
        let (decomposed, composed) = ("ホ\u{309A}スター", "ポスター")
        try #require(Array(decomposed.unicodeScalars) != Array(composed.unicodeScalars) && decomposed == composed)
        for path in ["Kyoto/a.jpg", decomposed + "/b.jpg", "c.jpg", "d.jpg"] {
            try folder.photo(path, bytes: 1200)
        }

        let report = try await folder.organize([
            ["path": "c.jpg", "folder": "kyoto", "rating": 3], ["path": "d.jpg", "folder": composed, "rating": 4],
        ])

        #expect(folder.photoFolders.count == 2)
        #expect(folder.contents.isSuperset(of: ["Kyoto/a.jpg", "Kyoto/c.jpg"]))
        #expect(folder.contents.isSuperset(of: [decomposed + "/b.jpg", decomposed + "/d.jpg"]))
        #expect(try folder.library().record(of: "Kyoto/c.jpg")?.values.rating == 3)
        #expect(try folder.library().record(of: PhotoPath(folder: decomposed, filename: "d.jpg"))?.values.rating == 4)
        let run = try #require(report.run)
        #expect(run.moves.map(\.to.folder) == ["Kyoto", decomposed])
        #expect(run.moves.last.map { Array($0.to.folder.unicodeScalars) } == Array(decomposed.unicodeScalars))
        #expect(run.records.map(\.photo.folder) == ["Kyoto", decomposed])
    }

    @Test func ORGANIZE_4_1_takesAFolderInAFolderThatIsWrittenAnotherWay() async throws {
        try folder.photo("旅行/Kyoto/a.jpg", bytes: 700)
        try folder.photo("c.jpg", bytes: 1200)

        try await folder.organize([["path": "c.jpg", "folder": "旅行/kyoto", "rating": 5]])

        #expect(folder.photoFolders == ["旅行/", "旅行/Kyoto/"])
        #expect(moves(try folder.logLines(macBook).last).map { $0["toFolder"] as? String } == ["旅行/Kyoto"])
        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/Kyoto/c.jpg": RecordValues(rating: 5)])
            try folder.bringUpToDate()
        }
    }

    // MARK: - Records

    @Test func ORGANIZE_5_1_takesTheWholeRecordAlong() async throws {
        try folder.nameBy("{date} {keywords} {original}")
        try folder.photo("IMG_0001.HEIC", bytes: 1200)
        try folder.writeTagFile([
            written(
                "IMG_0001.HEIC", size: 1200, changed: at("08:00"),
                ["tags": ["地點|京都"], "title": "清水寺", "x-agent": ["run": 3]])
        ])

        try await folder.organize([
            ["path": "IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "date": "2026-08-14", "rating": 5]
        ])

        let name = "2026-08-14 海邊 IMG_0001.HEIC"
        let expected = Record(
            filename: name, size: 1200, values: RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 5),
            changed: at("10:00"))
        #expect(try folder.allRecords() == ["旅行/" + name: expected])
        #expect(number(folder.writtenRecord(PhotoPath("旅行/" + name))?["x-agent"], "run") == 3)
        #expect(folder.writtenRecords().isEmpty)
        #expect(folder.photoFiles.keys.sorted() == ["旅行/" + name])
    }

    @Test func ORGANIZE_5_1_keepsTheTimeOfARecordThatOnlyMoves() async throws {
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        try folder.photo("c.jpg", bytes: 700)
        try folder.writeTagFile([
            written("a.jpg", size: 1200, changed: at("08:00"), ["rating": 4]),
            written("b.jpg", size: 800, ["rating": 3]),
        ])

        try await folder.organize(["a.jpg", "b.jpg", "c.jpg"].map { ["path": $0, "folder": "旅行"] })

        #expect(
            try folder.allRecords() == [
                "旅行/a.jpg": Record(
                    filename: "a.jpg", size: 1200, values: RecordValues(rating: 4), changed: at("08:00")),
                "旅行/b.jpg": Record(filename: "b.jpg", size: 800, values: RecordValues(rating: 3), changed: nil),
            ])
        #expect(folder.writtenRecord("旅行/b.jpg")?["changed"] == nil)
        #expect(folder.contents.contains("旅行/c.jpg"))
    }

    /// The record has its time from a device whose clock is ahead of the one that runs the plan and undoes the run.
    @Test func ORGANIZE_5_1_countsOnADeviceWhoseClockIsBehind() async throws {
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        try folder.library(as: iPhone).set("IMG_0001.jpg", at: at("10:05")) { $0.rating = 3 }
        let plan = [["path": "IMG_0001.jpg", "folder": "旅行", "rating": 5] as [String: Any]]

        let run = try #require(try await folder.organize(plan, at: at("10:00")).run)

        for _ in 1...2 {
            #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": RecordValues(rating: 5)])
            try folder.bringUpToDate()
        }
        try folder.undo(run.id, at: at("10:01"))
        for _ in 1...2 {
            #expect(try folder.allValues() == ["IMG_0001.jpg": RecordValues(rating: 3)])
            try folder.bringUpToDate()
        }
    }

    @Test func ORGANIZE_5_1_takesTheRecordsOfTheOtherFilesAlong() async throws {
        try folder.photo("IMG_0002.CR2", bytes: 2000)
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile([
            written("IMG_0002.jpg", size: 800, changed: at("08:00"), ["rating": 4]),
            written("IMG_0002.CR2", size: 2000, changed: at("08:30"), ["tags": ["分級|限制級"]]),
        ])

        try await folder.organize([["path": "IMG_0002.jpg", "folder": "旅行", "rating": 5]])

        #expect(
            try folder.allRecords() == [
                "旅行/IMG_0002.jpg": Record(
                    filename: "IMG_0002.jpg", size: 800, values: RecordValues(rating: 5), changed: at("10:00")),
                "旅行/IMG_0002.CR2": Record(
                    filename: "IMG_0002.CR2", size: 2000, values: RecordValues(tags: ["分級|限制級"]),
                    changed: at("08:30")),
            ])
    }

    // MARK: - Names that are taken

    /// A row of the table: what `旅行` holds, what a plan moves, and what the files become.
    struct Row: Sendable, CustomTestStringConvertible {
        /// What `旅行` holds: files, and folders with a `/` at the end.
        var holds: [String]
        /// Whether `旅行` has a record of `IMG_0001.jpg`, whose file is missing.
        var missing = false
        /// The other files of the library, those that the plan moves.
        var files: [String]
        /// The paths of the items, and the folder that the plan gives each.
        var plan: [(path: String, folder: String)]
        /// Where each file that moves is afterwards.
        var become: [String: String]

        var testDescription: String {
            (holds + files).joined(separator: ", ") + (missing ? ", a record without a file" : "")
        }
    }

    @Test(arguments: [
        Row(
            holds: ["IMG_0001.jpg"], files: ["IMG_0001.HEIC", "IMG_0001.MOV"], plan: [("IMG_0001.HEIC", "旅行")],
            become: ["IMG_0001.HEIC": "旅行/IMG_0001 (2).HEIC", "IMG_0001.MOV": "旅行/IMG_0001 (2).MOV"]),
        Row(
            holds: ["IMG_0001.jpg", "IMG_0001 (2).png"], files: ["IMG_0001.jpg"], plan: [("IMG_0001.jpg", "旅行")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (3).jpg"]),
        Row(
            holds: ["IMG_0001.jpg", "IMG_0001 (3).jpg"], files: ["IMG_0001.jpg"], plan: [("IMG_0001.jpg", "旅行")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (2).jpg"]),
        Row(
            holds: ["img_0001.txt"], files: ["IMG_0001.jpg"], plan: [("IMG_0001.jpg", "旅行")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (2).jpg"]),
        Row(
            holds: ["IMG_0001.jpg/"], files: ["IMG_0001.jpg"], plan: [("IMG_0001.jpg", "旅行")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (2).jpg"]),
        Row(
            holds: ["b.jpg"], missing: true, files: ["IMG_0001.jpg"], plan: [("IMG_0001.jpg", "旅行")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (2).jpg"]),
        Row(
            holds: [], files: ["IMG_0001.jpg", "相機/IMG_0001.jpg", "手機/IMG_0001.png"],
            plan: [("IMG_0001.jpg", "旅行"), ("相機/IMG_0001.jpg", "旅行"), ("手機/IMG_0001.png", "旅行")],
            become: [
                "IMG_0001.jpg": "旅行/IMG_0001.jpg", "相機/IMG_0001.jpg": "旅行/IMG_0001 (2).jpg",
                "手機/IMG_0001.png": "旅行/IMG_0001 (3).png",
            ]),
        Row(
            holds: [], files: ["IMG_0001.HEIC", "IMG_0001.JPG"],
            plan: [("IMG_0001.HEIC", "旅行"), ("IMG_0001.JPG", "旅行")],
            become: ["IMG_0001.HEIC": "旅行/IMG_0001.HEIC", "IMG_0001.JPG": "旅行/IMG_0001 (2).JPG"]),
        Row(
            holds: ["IMG_0001.jpg"], files: ["IMG_0001.jpg"],
            plan: [("IMG_0001.jpg", "旅行"), ("旅行/IMG_0001.jpg", "京都")],
            become: ["IMG_0001.jpg": "旅行/IMG_0001 (2).jpg", "旅行/IMG_0001.jpg": "京都/IMG_0001.jpg"]),
    ])
    func ORGANIZE_6_1_givesATakenNameANumber(row: Row) async throws {
        // Every file has a size of its own, and every item a record that names it.
        var size = 1000
        for path in row.files + row.holds.map({ "旅行/" + $0 }) {
            size += 1
            if path.hasSuffix("/") {
                try folder.photo(path + "a.png", bytes: size)
            } else {
                try folder.photo(path, bytes: size)
            }
        }
        if row.missing {
            try folder.writeTagFile(
                in: "旅行", [written("IMG_0001.jpg", size: 4321, changed: at("08:00"), ["rating": 1])])
        }
        for (path, _) in row.plan {
            try folder.library().set(PhotoPath(path), at: at("09:00")) { $0.title = path }
        }
        let before = folder.photoFiles
        let items: [[String: Any]] = row.plan.map { ["path": $0.path, "folder": $0.folder] }

        let preview = try await folder.dryRun(items)
        try await folder.organize(items)

        var expected = before.filter { row.become[$0.key] == nil }
        for (old, new) in row.become { expected[new] = before[old] }
        #expect(folder.photoFiles == expected)
        let planned = preview.items.flatMap(\.files).map { ($0.from.path, $0.to.path) }
        #expect(Dictionary(planned, uniquingKeysWith: { first, _ in first }) == row.become)
        var values = Dictionary(
            uniqueKeysWithValues: row.plan.map { (row.become[$0.path] ?? "", RecordValues(title: $0.path)) })
        if row.missing { values["旅行/IMG_0001.jpg"] = RecordValues(rating: 1) }
        #expect(try folder.allValues() == values)
    }

    @Test func ORGANIZE_6_1_givesNoFileTheNameOfTheTagFile() async throws {
        try folder.nameBy("{keywords}")
        try folder.photo("IMG_0001.jpg", bytes: 1200)
        // As good as a tag file, so that the photo's record could be written into it.
        try folder.write(#"{"records": []}"#, to: "IMG_0001.json")

        try await folder.organize([
            ["path": "IMG_0001.jpg", "folder": "旅行", "keywords": "_Photocase", "rating": 5]
        ])

        #expect(folder.text("旅行/_Photocase (2).json") == #"{"records": []}"#)
        #expect(folder.contents.contains("旅行/_Photocase (2).jpg"))
        #expect(folder.writtenRecords(in: "旅行").map { $0["filename"] as? String } == ["_Photocase (2).jpg"])
    }

    // MARK: - Photos stay what they are

    @Test func ORGANIZE_14_1_movesPhotosThatCanOnlyBeRead() async throws {
        try folder.nameBy("{keywords} {original}")
        let names = ["IMG_0001.HEIC", "IMG_0001.MOV", "IMG_0002.jpg"]
        for (index, name) in names.enumerated() {
            try folder.photo("匯入/" + name, bytes: 1000 + index)
            try folder.setRights(0o444, of: "匯入/" + name)
        }
        let before = folder.photoFiles

        let report = try await folder.organize([
            ["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "rating": 5],
            ["path": "匯入/IMG_0002.jpg", "folder": "旅行", "tags": [String](), "title": "清水寺"],
        ])

        let after = ["海邊 IMG_0001.HEIC", "海邊 IMG_0001.MOV", "IMG_0002.jpg"]
        #expect(folder.photoFiles == expectedFiles(after, in: "旅行/", from: names.map { before["匯入/" + $0] }))
        #expect(rights(in: "旅行") == [0o444])
        let run = try #require(report.run)

        try folder.undo(run.id)

        #expect(folder.photoFiles == before)
        #expect(rights(in: "匯入") == [0o444])
    }

    private func expectedFiles(_ names: [String], in folder: String, from facts: [FileFacts?]) -> [String: FileFacts] {
        Dictionary(
            uniqueKeysWithValues: zip(names, facts).compactMap { name, facts in facts.map { (folder + name, $0) } })
    }

    /// The rights that the photos in a folder have, each once.
    private func rights(in path: String) -> Set<Int> {
        Set(
            folder.photoFiles.keys.filter { $0.hasPrefix(path + "/") }.compactMap {
                let attributes = try? FileManager.default.attributesOfItem(
                    atPath: folder.url.appendingPathComponent($0).path)
                return (attributes?[.posixPermissions] as? NSNumber)?.intValue
            })
    }
}
