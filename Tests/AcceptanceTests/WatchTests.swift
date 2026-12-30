import Foundation
import PhotocaseCore
import Synchronization
import Testing

/// Noticing changes on a Mac. Every change that has to be noticed is made by another program (`otherProgram`).
@Suite struct WatchTests {
    let folder: TestFolder
    /// Files that a test makes beforehand, for another program to copy into the library.
    let outside: TestFolder

    init() throws {
        folder = try TestFolder()
        outside = try TestFolder()
    }

    /// Watches the library, and waits for the refresh at the start.
    func watch(progress: (@Sendable (RefreshProgress) -> Void)? = nil) async throws -> WatchLog {
        let log = WatchLog(try folder.library(), progress: progress)
        try #require(try await log.wait { !$0.refreshes.isEmpty }, "watching did not refresh the library at the start")
        return log
    }

    // MARK: - What is noticed

    @Test func PHOTOLIST_30_3_refreshesOnceAtTheStart() async throws {
        try folder.image("a.png")

        let log = try await watch()

        #expect(log.refreshes.first?.report.list.paths == ["a.png"])
    }

    @Test(arguments: [
        (#"cp "$1/new.png" 旅行/new.png"#, ["a.png", "旅行/b.png", "旅行/new.png"]),
        ("rm a.png", ["旅行/b.png"]),
        ("mv a.png 旅行/a.png", ["旅行/a.png", "旅行/b.png"]),
        ("mv 旅行 京都", ["a.png", "京都/b.png"]),
    ])
    func PHOTOLIST_30_3_noticesFilesThatComeGoAndMove(script: String, paths: [String]) async throws {
        try folder.image("a.png")
        try folder.image("旅行/b.png")
        try outside.image("new.png", .blue)
        let log = try await watch()

        try otherProgram(in: folder.url, script, [outside.url.path])

        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == paths.sorted() })
    }

    @Test func PHOTOLIST_30_3_noticesAPhotoThatWasReplaced() async throws {
        try folder.image("a.png", .red, modified: utc("2026-03-05T20:15:30.000Z"))
        try outside.image("a.png", .blue, width: 60, height: 80)
        let log = try await watch()

        try otherProgram(in: folder.url, #"cp "$1/a.png" a.png"#, [outside.url.path])

        #expect(try await log.wait { $0.refreshes.last?.report.list["a.png"]?.height == 80 })
        let last = try #require(log.refreshes.last)
        #expect(Refreshed(library: last.library, report: last.report).thumbnail("a.png")?.color == .blue)
    }

    @Test(arguments: ["xmp", "aae", "srt"])
    func PHOTOLIST_30_3_noticesAFileThatBelongsToAPhoto(ending: String) async throws {
        try folder.fixture("plain.jpg", to: "a.jpg")
        try outside.write(lightroomXMP(Carried(rating: "3")), to: "a.\(ending)")
        let log = try await watch()

        try otherProgram(in: folder.url, #"cp "$1/a.$2" ."#, [outside.url.path, ending])

        let record = ending == "xmp" ? ItemRecord.values(RecordValues(rating: 3)) : .none
        #expect(
            try await log.wait {
                guard let item = $0.refreshes.last?.report.list["a.jpg"] else { return false }
                return Set(item.files) == ["a.jpg", "a.\(ending)"] && item.record == record
            })
    }

    @Test func PHOTOLIST_30_3_noticesAChangeOfATagFileThatTheCoreWrote() async throws {
        try folder.fixture("tagged.jpg", to: "旅行/a.jpg")
        try outside.writeTagFile([written("a.jpg", changed: at("09:00"), ["rating": 2])])
        let log = try await watch()
        #expect(folder.tagFiles == ["旅行/_photocase.json"])

        try otherProgram(in: folder.url, #"cp "$1/_photocase.json" 旅行/_photocase.json"#, [outside.url.path])

        #expect(
            try await log.wait {
                $0.refreshes.last?.report.list["旅行/a.jpg"]?.record == .values(RecordValues(rating: 2))
            })
    }

    @Test func PHOTOLIST_30_3_noticesARecordThatAnotherDeviceWrote() async throws {
        try folder.image("旅行/a.png")
        try outside.writeTagFile([written("a.png", changed: at("09:00"), ["rating": 4])])
        let log = try await watch()

        try otherProgram(in: folder.url, #"cp "$1/_photocase.json" 旅行/_photocase.json"#, [outside.url.path])

        #expect(
            try await log.wait {
                $0.refreshes.last?.report.list["旅行/a.png"]?.record == .values(RecordValues(rating: 4))
            })
    }

    @Test func PHOTOLIST_30_3_noticesALogThatAnotherDeviceWrote() async throws {
        let size = try folder.image("旅行/a.png")
        try outside.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [logged("旅行/a.png", size: size, changed: at("10:00"), after: ["rating": 5])])
            ])
        let log = try await watch()

        try otherProgram(
            in: folder.url, #"mkdir -p _photocase; cp -R "$1/_photocase/logs" _photocase/"#, [outside.url.path])

        #expect(
            try await log.wait {
                $0.refreshes.last?.report.list["旅行/a.png"]?.record == .values(RecordValues(rating: 5))
            })
    }

    @Test func PHOTOLIST_30_3_noticesSettingsAndATagListThatAnotherDeviceWrote() async throws {
        try folder.image("a.png")
        try outside.write(#"{"folderRule": "{yyyy}"}"#, to: "settings.json")
        try outside.write(#"{"tags": ["待整理"]}"#, to: "tag-list.json")
        let log = try await watch()

        try otherProgram(
            in: folder.url, #"mkdir -p _photocase; cp "$1/settings.json" _photocase/"#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.library.rules.folderRule == "{yyyy}" })

        try otherProgram(in: folder.url, #"cp "$1/tag-list.json" _photocase/"#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.library.tagList.tags == ["待整理"] })
    }

    @Test func PHOTOLIST_30_3_noticesAChangeMadeDuringARefresh() async throws {
        try folder.image("a.png")
        try outside.image("晚到.png", .blue)
        // At the last item of the first refresh the files were listed already, so only another refresh finds the
        // one that comes now.
        let (library, photo) = (folder.url, outside.url.appendingPathComponent("晚到.png").path)
        let first = ProgressLog()
        let log = try await watch { step in
            guard step.done == step.total, first.steps.isEmpty else { return }
            first.add(step)
            try? otherProgram(in: library, #"cp "$1" ."#, [photo])
        }
        #expect(log.refreshes.first?.report.list.paths == ["a.png"])

        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == ["a.png", "晚到.png"] })
    }

    @Test func PHOTOLIST_30_3_goesOnAfterARefreshThatFailed() async throws {
        try folder.image("a.png")
        try outside.write(#"{"folderRule": "{yyyy}"}"#, to: "settings.json")
        let log = try await watch()

        try otherProgram(in: folder.url, #"mkdir -p _photocase; printf '{"folderRule": ' > _photocase/settings.json"#)
        #expect(
            try await log.wait { log in
                log.results.contains { result in
                    guard case .failure(let error) = result else { return false }
                    return error as? LibraryError == .unreadable(file: settingsFile)
                }
            })

        try otherProgram(in: folder.url, #"cp "$1/settings.json" _photocase/settings.json"#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.library.rules.folderRule == "{yyyy}" })
    }

    /// The system does not tell the core that the file comes, since this program brings it. Up to three libraries are
    /// watched one after another, so that a machine that is slow for a moment does not fail it.
    @Test(arguments: [
        settingsFile, tagListFile, "旅行/_photocase.json", "_photocase/logs/\(iPhone.id)/2026-12-20.jsonl",
    ])
    func PHOTOLIST_30_3_refreshesOnceAFileHasComeThatCouldNotBeFetched(file: String) async throws {
        var best = Int.max
        for _ in 1...3 where best >= 100 {
            let folder = try TestFolder()
            try folder.image("旅行/a.png")
            try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
            try folder.write(#"{"tags": ["待整理"]}"#, to: tagListFile)
            try folder.writeTagFile(in: "旅行", [written("a.png", ["rating": 4])])
            try folder.writeLog(iPhone, [HeldLibrary.iPhoneLog])
            let drive = TestCloudDrive(folder)
            let library = try folder.library(in: drive)
            drive.setNotDownloaded([file])
            try folder.setReadable(file, false)
            let log = WatchLog(library)
            try #require(try await log.wait { !$0.results.isEmpty })
            guard case .failure(let error)? = log.results.first,
                case .notDownloaded(file, _)? = error as? LibraryError
            else {
                Issue.record("not reported as not downloaded: \(log.results)")
                return
            }

            try folder.setReadable(file, true)
            drive.setNotDownloaded([])
            let turns = try await log.turns(seconds: 20) { !$0.refreshes.isEmpty }
            best = min(best, try #require(turns, "the core did not refresh again"))

            #expect(log.refreshes.last?.library.rules.restrictedTags == ["私人"])
            #expect(log.refreshes.last?.report.list["旅行/a.png"]?.record == .values(RecordValues(rating: 4)))
        }

        #expect(best < 100)
    }

    /// The refresh at the start takes longer than the five seconds before it fails, and the file comes right after it. Up to
    /// three libraries are watched, as above.
    @Test func PHOTOLIST_30_3_doesNotRestAfterARefreshThatFailedForWantOfAFile() async throws {
        var best = Duration.seconds(60)
        for _ in 1...3 where best >= .seconds(5) {
            let folder = try TestFolder()
            try folder.image("a.png")
            try folder.write(#"{"folderRule": "{yyyy}"}"#, to: settingsFile)
            let drive = TestCloudDrive(folder)
            let library = try folder.library(in: drive)
            drive.setNotDownloaded([settingsFile])
            try folder.setReadable(settingsFile, false)
            let timesAsked = Mutex(0)
            drive.whenAskedFor = { file in
                guard file == settingsFile else { return }
                let isFirst = timesAsked.withLock { times in
                    times += 1
                    return times == 1
                }
                if isFirst { Thread.sleep(forTimeInterval: 6) }
            }
            let log = WatchLog(library)
            try #require(try await log.wait { !$0.results.isEmpty })
            #expect(log.refreshes.isEmpty)
            let end = ContinuousClock.now

            try folder.setReadable(settingsFile, true)
            drive.setNotDownloaded([])
            try #require(try await log.wait { !$0.refreshes.isEmpty })
            best = min(best, .now - end)
        }

        #expect(best < .seconds(5))
    }

    /// A Mac that has only heard of a newer photo list goes by its own meanwhile. The system does not tell the core that the
    /// other one comes. Up to three libraries are watched, as above.
    @Test func PHOTOLIST_32_3_refreshesOnceTheNewerListHasCome() async throws {
        var best = Int.max
        for _ in 1...3 where best >= 100 {
            let (folder, install) = (try TestFolder(), try TestFolder())
            try folder.image("a.png")
            let drive = TestCloudDrive(folder)
            var library = try Library.open(folder.url, as: macBook, cloudDrive: drive, keptIn: install.url)
            try await library.refresh()
            try folder.image("b.png", .blue)
            var phone = try folder.library(as: iPhone)
            try await phone.refresh()
            let list = try folder.photoListFile()
            drive.setNotDownloaded([list])
            try folder.setReadable(list, false)
            library = try Library.open(folder.url, as: macBook, cloudDrive: drive, keptIn: install.url)
            let log = WatchLog(library)
            try #require(try await log.wait { !$0.results.isEmpty })
            let first = try #require(log.refreshes.first, "the refresh at the start failed").report.list
            #expect(first.items.map(\.record) == [.unreadable, .unreadable])

            try folder.setReadable(list, true)
            drive.setNotDownloaded([])
            let turns = try await log.turns(seconds: 20) { $0.refreshes.count > 1 }
            best = min(best, try #require(turns, "the core did not refresh again"))

            #expect(log.refreshes.last?.report.list.items.map(\.record) == [ItemRecord.none, .none])
        }

        #expect(best < 100)
    }

    // MARK: - How soon, and how often

    /// The best of five tries counts, so that a machine that is slow for a moment does not fail it. A core needs one
    /// second of quiet and the time of a small refresh. One that waits longer, or looks at the files on a slow beat,
    /// is late every time: each photo comes right after the refresh for the one before.
    @Test func PHOTOLIST_30_3_refreshesWithinFiveSeconds() async throws {
        try folder.image("a.png")
        try outside.image("new.png", .blue)
        let log = try await watch()

        var best = Int.max
        for round in 1...5 where best >= 100 {
            try otherProgram(in: folder.url, #"cp "$1/new.png" "$2.png""#, [outside.url.path, "\(round)"])
            let turns = try await log.turns { $0.refreshes.last?.report.list.items.count == 1 + round }
            best = min(best, try #require(turns))
        }

        #expect(best < 100)
    }

    /// The refresh at the start is held up at its beginning, for longer than the five seconds after a change, and the core
    /// rests for as long after it, also where another change comes meanwhile. Up to three libraries are watched one after
    /// another, so that a machine that is slow for a moment does not fail it.
    @Test func PHOTOLIST_30_3_restsAfterARefreshForAsLongAsThatTook() async throws {
        try outside.image("new.png", .blue)
        let photo = outside.url.appendingPathComponent("new.png").path

        var best = Duration.seconds(60)
        for _ in 1...3 where best >= .seconds(5) {
            let folder = try TestFolder()
            try folder.image("a.png")
            let steps = ProgressLog()
            let log = WatchLog(try folder.library()) { [url = folder.url] step in
                steps.add(step)
                guard steps.steps.count == 1 else { return }
                try? otherProgram(in: url, #"cp "$1" 晚到.png; sleep 6"#, [photo])
            }

            try #require(try await log.wait { !$0.refreshes.isEmpty })
            try otherProgram(in: folder.url, #"cp "$1" 更晚.png"#, [photo])
            try #require(try await log.wait { $0.refreshes.count > 1 })
            #expect(log.refreshes[0].report.list.paths == ["a.png"])
            #expect(log.refreshes[1].report.list.paths == ["a.png", "晚到.png", "更晚.png"])
            // The first refresh ends after its last step, and the second starts before its first one.
            try #require(steps.steps.prefix(3).map(\.done) == [0, 1, 0])
            let rest = steps.times[2] - steps.times[1] - (steps.times[1] - steps.times[0])
            #expect(rest >= .zero)
            best = min(best, rest)
        }

        #expect(best < .seconds(5))
    }

    /// The refresh at the start takes longer than the five seconds, and the photo comes right after it. Up to three libraries
    /// are watched, as above.
    @Test func PHOTOLIST_30_3_doesNotRestWhereNothingCameDuringTheRefresh() async throws {
        try outside.image("new.png", .blue)

        var best = Duration.seconds(60)
        for _ in 1...3 where best >= .seconds(5) {
            let folder = try TestFolder()
            try folder.image("a.png")
            let steps = ProgressLog()
            let log = WatchLog(try folder.library()) { step in
                steps.add(step)
                if steps.steps.count == 1 { Thread.sleep(forTimeInterval: 6) }
            }
            try #require(try await log.wait { !$0.refreshes.isEmpty })
            try #require(steps.times[1] - steps.times[0] >= .seconds(6))

            try otherProgram(in: folder.url, #"cp "$1/new.png" ."#, [outside.url.path])
            let change = ContinuousClock.now
            try #require(try await log.wait { $0.refreshes.count > 1 })
            best = min(best, .now - change)
        }

        #expect(best < .seconds(5))
    }

    /// The copying takes longer than the five seconds in which a refresh has to start, so a core that looks at the
    /// files on a beat refreshes in the middle of it. A slow machine can hold up the copying, or this program, for
    /// more than a second, and then two refreshes are right. So the photos are copied up to five times: a core that
    /// refreshes for each photo, on a beat, or once more afterwards never does it once.
    @Test func PHOTOLIST_31_2_refreshesOnceForPhotosThatComeTogether() async throws {
        try folder.image("a.png")
        try outside.image("new.png", .blue)
        let log = try await watch()

        var refreshes: [Int] = []
        for round in 1...5 where !refreshes.contains(1) {
            let before = log.results.count
            try otherProgram(
                in: folder.url,
                #"mkdir "$2"; i=0; while [ $i -lt 28 ]; do cp "$1/new.png" "$2/$i.png"; i=$((i+1)); sleep 0.2; done"#,
                [outside.url.path, "\(round)"])
            let all = 1 + round * 28
            try #require(try await log.wait { $0.refreshes.last?.report.list.items.count == all })
            // A refresh too many would come now.
            _ = try await log.wait(seconds: 3) { _ in false }
            refreshes.append(log.results.count - before)
        }

        #expect(refreshes.contains(1), "refreshes for each time that 28 photos were copied: \(refreshes)")
    }

    @Test func PHOTOLIST_31_2_doesNotRefreshForWhatTheCoreWrites() async throws {
        // The first refresh writes the photo list, a thumbnail, and the first record.
        try folder.fixture("tagged.jpg", to: "旅行/a.jpg")
        try outside.image("new.png", .blue)
        let log = try await watch()
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
        try #require(log.refreshes.last).library.set("旅行/a.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }

        // Waits for what must not come: five seconds is the time in which the core has to notice a change.
        let refreshedAgain = try await log.wait(seconds: 7) { $0.results.count > 1 }
        #expect(!refreshedAgain)

        try otherProgram(in: folder.url, #"cp "$1/new.png" ."#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == ["new.png", "旅行/a.jpg"] })
    }

    @Test func PHOTOLIST_31_2_doesNotRefreshForAChangeOfTheCache() async throws {
        try folder.image("a.png")
        try outside.image("new.png", .blue)
        let log = try await watch()

        try otherProgram(in: folder.url, #"rm -r "$1"; printf '{}' > "$2""#, [thumbnailsFolder, otherFormatList])

        // Waits for what must not come, as above.
        let refreshedAgain = try await log.wait(seconds: 7) { $0.results.count > 1 }
        #expect(!refreshedAgain)

        try otherProgram(in: folder.url, #"cp "$1/new.png" ."#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == ["a.png", "new.png"] })
    }

    @Test func PHOTOLIST_31_2_doesNotRefreshForAChangeInAPackage() async throws {
        try folder.image("a.png")
        try folder.write("x", to: "相片圖庫.photoslibrary/database/Photos.sqlite")
        try folder.write("x", to: "旅行/手稿.rtfd/TXT.rtf")
        try outside.image("new.png", .blue)
        let log = try await watch()

        try otherProgram(
            in: folder.url,
            #"printf y > "$2/database/Photos.sqlite"; mkdir "$2/originals"; cp "$1/new.png" "$2/originals/1.png""#
                + #"; cp "$1/new.png" "$3/2.png""#,
            [outside.url.path, "相片圖庫.photoslibrary", "旅行/手稿.rtfd"])

        // Waits for what must not come, as above.
        let refreshedAgain = try await log.wait(seconds: 7) { $0.results.count > 1 }
        #expect(!refreshedAgain)

        try otherProgram(in: folder.url, #"cp "$1/new.png" ."#, [outside.url.path])
        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == ["a.png", "new.png"] })
    }

    /// Without the right to read it, reading the list fails, as it does without a connection.
    @Test func PHOTOLIST_31_2_refreshesOnceTheListHasComeThatCouldNotBeFetched() async throws {
        try folder.image("a.png")
        try await folder.refresh()
        let list = try folder.photoListFile()
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded([list])
        try folder.setReadable(list, false)
        let log = WatchLog(try folder.library(in: drive))
        try #require(try await log.wait { !$0.results.isEmpty })
        #expect(log.refreshes.isEmpty)

        drive.setNotDownloaded([])
        try otherProgram(in: folder.url, #"chmod 644 "$1"; cp -p "$1" "$1.x"; mv "$1.x" "$1""#, [list])

        #expect(try await log.wait { $0.refreshes.last?.report.list.paths == ["a.png"] })
    }
}
