import Foundation
import PhotocaseCore
import Testing

/// What a run does with folders that are sets, and what the tool says of them.
@Suite struct SetsInRunsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - A set that a run moves

    /// `匯入/一` and `匯入/二` are sets of two photos each. `匯入/三` and `旅行` hold one and are none.
    private func addSets() throws {
        for (bytes, path) in ["匯入/一/1.png", "匯入/一/2.png", "匯入/二/3.png", "匯入/二/4.png", "匯入/三/5.png", "旅行/6.png"]
            .enumerated()
        {
            try folder.photo(path, bytes: 1000 + bytes)
        }
        try folder.mark(["匯入/一", "匯入/二"], at: at("09:00"), as: iPhone)
    }

    struct Row: Sendable, CustomTestStringConvertible {
        /// Where each photo goes.
        var moves: [String: String]
        /// The folders that become sets, and all that are sets then.
        var new: [String]
        var sets: Set<String>

        var testDescription: String { "\(moves.sorted { $0.key < $1.key }.map { "\($0.key) → \($0.value)" })" }

        var items: [[String: Any]] {
            moves.sorted { $0.key < $1.key }.map { path, place in
                PhotoPath(path).folder == place ? ["path": path, "keywords": "頁"] : ["path": path, "folder": place]
            }
        }
    }

    private static let first = ["匯入/一/1.png", "匯入/一/2.png"]
    private static let second = ["匯入/二/3.png", "匯入/二/4.png"]

    private static func all(_ photos: [String], to place: String) -> [String: String] {
        Dictionary(uniqueKeysWithValues: photos.map { ($0, place) })
    }

    static let rows = [
        Row(moves: all(first, to: "漫畫/一"), new: ["漫畫/一"], sets: ["漫畫/一", "匯入/二"]),
        Row(
            moves: ["匯入/一/1.png": "漫畫/上", "匯入/一/2.png": "漫畫/下"], new: ["漫畫/上", "漫畫/下"],
            sets: ["漫畫/上", "漫畫/下", "匯入/二"]),
        Row(moves: all(first + second, to: "漫畫/全"), new: ["漫畫/全"], sets: ["漫畫/全"]),
        Row(moves: ["匯入/一/1.png": "漫畫/一"], new: [], sets: ["匯入/一", "匯入/二"]),
        Row(moves: all(first + ["匯入/三/5.png"], to: "漫畫/一"), new: [], sets: ["匯入/二"]),
        Row(moves: all(first, to: "旅行"), new: [], sets: ["匯入/二"]),
        Row(moves: all(first, to: "匯入/二"), new: [], sets: ["匯入/二"]),
        Row(moves: all(first, to: "匯入/一"), new: [], sets: ["匯入/一", "匯入/二"]),
    ]

    @Test(arguments: rows)
    func ORGANIZE_38_1_takesASetAlong(row: Row) async throws {
        try addSets()
        try folder.nameBy("{keywords} {original}")

        let preview = try await folder.dryRun(row.items)
        #expect(preview.newSets == row.new)
        #expect(folder.markedFolders == ["匯入/一", "匯入/二"])

        let run = try #require(try await folder.organize(row.items).run)

        #expect(folder.markedFolders == row.sets)
        #expect(try folder.logLines(macBook).count == 1)
        for place in ["匯入/一", "匯入/二"]
        where !folder.contents.contains(where: { $0.hasPrefix(place + "/") && $0.hasSuffix(".png") }) {
            #expect(!folder.contents.contains(place + "/"))
        }
        let other = try folder.copyOfLibrary()
        #expect(try await other.refresh(as: iPhone).list.sets == row.sets)
        #expect(try await folder.refresh().list.sets == row.sets)

        let report = try folder.undo(run.id)

        #expect(report.left == [] && report.leftFolders == [])
        #expect(folder.markedFolders == ["匯入/一", "匯入/二"])
        #expect(folder.photoFolders == ["匯入/", "匯入/一/", "匯入/二/", "匯入/三/", "旅行/"])
        #expect(try await folder.refresh().list.sets == ["匯入/一", "匯入/二"])
    }

    @Test(arguments: [1, 2])
    func ORGANIZE_38_1_leavesASetWhereAPhotoOfItStays(changed: Int) async throws {
        try addSets()
        let photos = Array(Self.first.suffix(changed))
        let meanwhile = Meanwhile(before: { $0 == .log }) { [folder] in
            for photo in photos { try folder.photo(photo, bytes: 4000) }
        }

        let report = try await folder.organize(Self.rows[0].items) { meanwhile.add($0) }

        #expect(meanwhile.happened)
        #expect(report.left.map(\.photo.path) == photos)
        let sets: Set = changed == 1 ? ["匯入/一", "匯入/二", "漫畫/一"] : ["匯入/一", "匯入/二"]
        #expect(folder.markedFolders == sets)
        #expect(try await folder.refresh(as: iPhone).list.sets == sets)

        try folder.photo("漫畫/一/9.png", bytes: 5000)
        #expect(try await folder.refresh(as: iPhone).list.sets == sets)
        #expect(folder.mark(of: "匯入/一")?.isSet == true)
    }

    @Test(arguments: [1, 2])
    func ORGANIZE_38_1_leavesANewSetWhereAnUndoLeavesAPhoto(changed: Int) async throws {
        try addSets()
        let run = try #require(try await folder.organize(Self.rows[0].items).run)
        let photos = Array(["漫畫/一/1.png", "漫畫/一/2.png"].suffix(changed))
        for photo in photos { try folder.photo(photo, bytes: 4000) }

        let report = try folder.undo(run.id)

        #expect(report.left.map(\.path) == photos)
        #expect(report.leftFolders.contains("漫畫/一"))
        let sets: Set = changed == 1 ? ["匯入/一", "匯入/二", "漫畫/一"] : ["匯入/二", "漫畫/一"]
        #expect(folder.markedFolders == sets)
        #expect(try await folder.refresh(as: iPhone).list.sets == sets)
    }

    @Test func ORGANIZE_38_1_takesASetAlongWhereATextFileStays() async throws {
        try addSets()
        try folder.write("共兩頁", to: "匯入/一/說明.txt")
        #expect(try await folder.dryRun(Self.rows[0].items).newSets == ["漫畫/一"])

        let run = try #require(try await folder.organize(Self.rows[0].items).run)

        #expect(folder.contents.contains("匯入/一/說明.txt"))
        #expect(folder.markedFolders == ["漫畫/一", "匯入/二"])
        #expect(try await folder.refresh(as: iPhone).list.sets == ["漫畫/一", "匯入/二"])
        #expect(try folder.undo(run.id).leftFolders == [])
        #expect(folder.markedFolders == ["匯入/一", "匯入/二"])
    }

    // MARK: - The tool

    /// The folders that `list` says are sets.
    private func sets(_ tool: Tool, sourceLocation: SourceLocation = #_sourceLocation) throws -> [String]? {
        let list = try tool.run(["list", "--no-places", "--no-previews"], in: folder)
        #expect(list.status == 0, sourceLocation: sourceLocation)
        return list.json?["sets"] as? [String]
    }

    @Test func ORGANIZE_39_1_makesSetsAndUndoesThat() throws {
        let tool = try Tool()
        try folder.makeEmptyLibrary()
        try folder.image("漫畫/第一話/1.png")
        try folder.image("漫畫/第二話/1.png", .blue)

        let made = try tool.run(["mark-sets", "漫畫/第二話", "漫畫/第一話"], in: folder)
        #expect(made.status == 0 && isChinese(made.output))
        let id = try #require(made.identifier)
        #expect(made.text.contains("photocase undo"))
        #expect(folder.markedFolders == ["漫畫/第一話", "漫畫/第二話"])
        #expect(try sets(tool) == ["漫畫/第一話", "漫畫/第二話"])
        let history = try tool.run(["history"], in: folder)
        #expect(history.status == 0)
        #expect(history.output.contains(id) && history.output.contains("2 個資料夾"))

        #expect(try tool.run(["unmark-sets", "漫畫/第一話"], in: folder).status == 0)
        #expect(try sets(tool) == ["漫畫/第二話"])
        let again = try tool.run(["unmark-sets", "漫畫/第一話"], in: folder)
        #expect(again.status == 0 && again.identifier == nil && isChinese(again.output))

        let undone = try tool.run(["undo", id], in: folder)
        #expect(undone.status == 1)
        #expect(undone.text.contains("漫畫/第一話") && !undone.text.contains("漫畫/第二話"))
        #expect(try sets(tool) == nil)
    }

    /// The log has the change, so it was not refused, and can be undone.
    @Test func ORGANIZE_39_1_saysWhatItDidWhereOneTagFileCannotBeWritten() async throws {
        let tool = try Tool()
        try folder.makeEmptyLibrary()
        try folder.image("漫畫/第一話/1.png")
        try folder.image("漫畫/第二話/1.png", .blue)
        try folder.setWritable("漫畫/第二話", false)
        defer { try? folder.setWritable("漫畫/第二話", true) }

        let made = try tool.run(["mark-sets", "漫畫/第一話", "漫畫/第二話"], in: folder)

        #expect(made.status == 1 && made.text.contains("photocase undo"))
        let id = try #require(made.identifier)
        #expect(made.text.contains("漫畫/第二話") && !made.text.contains("漫畫/第一話"))
        #expect(folder.markedFolders == ["漫畫/第一話"])
        try folder.setWritable("漫畫/第二話", true)
        #expect(try await folder.refresh().list.sets == ["漫畫/第一話", "漫畫/第二話"])
        #expect(try tool.run(["undo", id], in: folder).status == 0)
        #expect(folder.markedFolders == [])
    }

    @Test func ORGANIZE_39_1_refusesWhatCannotBeASet() throws {
        let tool = try Tool()
        try folder.makeEmptyLibrary()
        try folder.image("漫畫/第一話/1.png")
        let before = folder.contents

        let result = try tool.run(["mark-sets", "漫畫/第一話", "漫畫"], in: folder)
        #expect(result.status == 2)
        #expect(result.errors.contains("「漫畫」") && result.output.isEmpty)
        #expect(folder.contents.subtracting(before).allSatisfy { !$0.hasSuffix("_photocase.json") })
        #expect(!folder.hasLogs)
        #expect(try tool.run(["--help"]).output.contains("mark-sets"))
        #expect(try tool.run(["mark-sets"], in: folder).status == 2)
    }

    @Test func ORGANIZE_39_1_saysWhichFoldersBecomeSetsWithARun() throws {
        let tool = try Tool()
        try folder.makeEmptyLibrary()
        try folder.image("匯入/第一話/1.png")
        try folder.image("匯入/第一話/2.png", .blue)
        try folder.mark(["匯入/第一話"], at: at("09:00"))
        let plan = try tool.plan(["1", "2"].map { ["path": "匯入/第一話/\($0).png", "folder": "漫畫/第一話"] })

        for arguments in [["apply", plan, "--dry-run"], ["apply", plan]] {
            let result = try tool.run(arguments, in: folder)
            #expect(result.status == 0)
            #expect(result.output.split(separator: "\n").contains { $0.contains("漫畫/第一話") && $0.contains("套圖") })
        }
        #expect(try sets(tool) == ["漫畫/第一話"])
    }
}
