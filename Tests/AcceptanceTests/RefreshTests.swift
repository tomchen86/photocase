import Foundation
import PhotocaseCore
import Testing

/// What a refresh does before it builds the list, and what it says while it runs.
@Suite struct RefreshTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    @Test func PHOTOLIST_26_2_bringsTheLibraryUpToDateBeforeItBuildsTheList() async throws {
        let size = try folder.image("a.jpg")
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [logged("a.jpg", size: size, changed: at("10:00"), after: ["rating": 5])])
            ])
        let moved = try folder.image("清水寺.jpg", .blue, width: 90)
        try folder.writeTagFile([written("舊名.jpg", size: moved, changed: at("09:00"), ["title": "清水寺"])])
        try folder.fixture("tagged.jpg", to: "旅行/c.jpg")

        let list = try await folder.refresh().list

        #expect(list["a.jpg"]?.record == .values(RecordValues(rating: 5)))
        #expect(list["清水寺.jpg"]?.record == .values(RecordValues(title: "清水寺")))
        #expect(list["旅行/c.jpg"]?.record == .values(carriedByTaggedFiles))
    }

    @Test func PHOTOLIST_26_2_reportsWhatCouldNotBeRead() async throws {
        try folder.image("a.jpg")
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")

        let after = try await folder.refresh()

        #expect(after.report.upToDate.unreadable == ["旅行/_photocase.json"])
        #expect(after.list.paths == ["a.jpg"])
    }

    @Test func PHOTOLIST_26_2_hasTheSettingsThatTheFilesHoldNow() async throws {
        try folder.image("a.jpg")
        try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
        var library = try folder.library()
        try folder.write(#"{"folderRule": "{yyyy}/{mm}"}"#, to: settingsFile)

        try await library.refresh()

        #expect(library.rules.folderRule == "{yyyy}/{mm}")
    }

    @Test func PHOTOLIST_29_2_countsTheItemsThatAreDone() async throws {
        try folder.image("a.jpg")
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.image("旅行/b.png")
        try folder.fixture("clip.mkv", to: "旅行/c.mkv")

        for _ in 1...2 {
            let log = ProgressLog()
            var library = try folder.library()
            try await library.refresh { log.add($0) }

            let found = log.steps.prefix { $0.found != nil }
            #expect(found.last == RefreshProgress(done: 0, total: 0, found: 4))
            #expect(Array(log.steps.dropFirst(found.count)) == (0...3).map { RefreshProgress(done: $0, total: 3) })
        }
    }

    /// Who adds a large folder sees that something happens long before the core knows how many photos there are.
    @Test func PHOTOLIST_29_2_countsTheFilesThatItFinds() async throws {
        try folder.image("a.jpg")
        for number in 0..<250 {
            for name in ["甲", "乙"] { try folder.write("", to: "\(name)/\(number).txt") }
        }
        let log = ProgressLog()
        var library = try folder.library()

        try await library.refresh { [folder] step in
            // Whatever is listed first, one of the two folders is not by now.
            if let found = step.found, found >= 100, !log.steps.contains(where: { ($0.found ?? 0) >= 100 }) {
                for name in ["甲", "乙"] { try? folder.write("", to: "\(name)/new.txt") }
            }
            log.add(step)
        }

        let found = log.steps.compactMap(\.found)
        #expect(zip([0] + found, found).allSatisfy { $0 <= $1 && $1 - $0 <= 100 })
        #expect([502, 503].contains(found.last), "\(found)")
        #expect(log.steps.prefix(found.count).allSatisfy { $0.found != nil && $0.done == 0 && $0.total == 0 })
        #expect(Array(log.steps.dropFirst(found.count)) == (0...1).map { RefreshProgress(done: $0, total: 1) })
    }

    @Test func PHOTOLIST_29_2_countsTheItemsBeforeItReadsFirstRecords() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        let tagFile = folder.url.appendingPathComponent("_photocase.json").path
        let (before, after) = (ProgressLog(), ProgressLog())
        var library = try folder.library()

        let list = try await library.refresh { step in
            (FileManager.default.fileExists(atPath: tagFile) ? after : before).add(step)
        }.list

        #expect(list["a.jpg"]?.record == .values(carriedByTaggedFiles))
        #expect(before.steps.last == RefreshProgress(done: 0, total: 1))
        #expect(before.steps.dropLast().allSatisfy { $0.found != nil })
        #expect(after.steps == [RefreshProgress(done: 1, total: 1)])
    }
}
