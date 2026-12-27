import Foundation
import PhotocaseCore
import Testing

/// What a run or an undo leaves that is cut off before one of its changes, and what it does beside an app that has the
/// library open.
@Suite struct InterruptedRunTests {
    let folder: TestFolder

    /// A file of the library, where it is before the run and after it, and what is recorded for it then.
    struct Photo {
        var from: String
        var to: String
        var bytes: Int
        var before: RecordValues?
        var after: RecordValues?
        /// When each of the two records last changed.
        var times = (before: at("08:00"), after: at("08:00"))
    }

    let photos = [
        Photo(
            from: "匯入/IMG_0001.HEIC", to: "旅行/海邊 IMG_0001.HEIC", bytes: 1200,
            before: RecordValues(tags: ["地點|京都"]), after: RecordValues(tags: ["地點|京都"], rating: 5),
            times: (at("08:00"), at("10:00"))),
        Photo(from: "匯入/IMG_0001.MOV", to: "旅行/海邊 IMG_0001.MOV", bytes: 900),
        Photo(
            from: "匯入/IMG_0002.jpg", to: "旅行/清水寺 IMG_0002.jpg", bytes: 800, before: RecordValues(rating: 4),
            after: RecordValues(rating: 4)),
        Photo(
            from: "匯入/IMG_0002.CR2", to: "旅行/清水寺 IMG_0002.CR2", bytes: 2000,
            before: RecordValues(tags: ["分級|限制級"]), after: RecordValues(tags: ["分級|限制級"])),
        Photo(from: "匯入/IMG_0002.xmp", to: "旅行/清水寺 IMG_0002.xmp", bytes: 60),
        Photo(from: "匯入/IMG_0003.jpg", to: "旅行/IMG_0003 (2).jpg", bytes: 700),
        Photo(
            from: "IMG_0004.jpg", to: "京都/清水寺/IMG_0004.jpg", bytes: 600, after: RecordValues(title: "鳥居"),
            times: (at("08:00"), at("10:00"))),
        Photo(
            from: "封面.png", to: "封面.png", bytes: 500, after: RecordValues(rating: 3),
            times: (at("08:00"), at("10:00"))),
        Photo(
            from: "旅行/IMG_0003.jpg", to: "旅行/IMG_0003.jpg", bytes: 400, before: RecordValues(title: "夜景"),
            after: RecordValues(title: "夜景")),
    ]

    let items: [[String: Any]] = [
        ["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "keywords": "海邊", "rating": 5],
        ["path": "匯入/IMG_0002.jpg", "folder": "旅行", "keywords": "清水寺"],
        ["path": "匯入/IMG_0003.jpg", "folder": "旅行"],
        ["path": "IMG_0004.jpg", "folder": "京都/清水寺", "title": "鳥居"], ["path": "封面.png", "rating": 3],
    ]

    init() throws {
        folder = try TestFolder()
        try folder.nameBy("{keywords} {original}")
        for photo in photos {
            try folder.photo(photo.from, bytes: photo.bytes, modified: utc("2026-08-14T15:30:05.250Z"))
        }
        for path in Set(photos.map { PhotoPath($0.from).folder }) {
            let records = photos.filter { PhotoPath($0.from).folder == path }.compactMap { photo in
                photo.before.map { values in
                    var record = written(PhotoPath(photo.from).filename, size: photo.bytes, changed: photo.times.before)
                    record["tags"] = values.tags.map(\.text)
                    record["title"] = values.title
                    record["rating"] = values.rating
                    record["x-agent"] = ["run": photo.bytes]
                    return record
                }
            }
            if !records.isEmpty { try folder.writeTagFile(in: path, records) }
        }
    }

    /// Runs the plan, and returns the run with every moment of it.
    func organizeStepByStep() async throws -> (run: LoggedChange, moments: [StepLog.Moment]) {
        let log = StepLog(folder)
        let report = try await folder.organize(items, onStep: { log.add($0) })
        #expect(report.left == [])
        return (try #require(report.run), log.moments)
    }

    /// Expects that every photo is at one of its two places, whole, and that the library has no other.
    func expectEveryPhotoOnce(in library: TestFolder, at step: String, sourceLocation: SourceLocation) {
        let files = library.photoFiles
        for photo in photos {
            let places = Set([photo.from, photo.to]).filter { files[$0] != nil }
            #expect(places.count == 1, "\(photo.from) \(step)", sourceLocation: sourceLocation)
            #expect(
                places.allSatisfy { files[$0]?.bytes == Data(repeating: UInt8(ascii: "x"), count: photo.bytes) },
                "\(photo.from) \(step)", sourceLocation: sourceLocation)
        }
        #expect(files.count == photos.count, "\(step)", sourceLocation: sourceLocation)
    }

    /// Expects that every photo has, where it is, the record from before the run, or that of the run once it is logged,
    /// but for a tag that was renamed at 11:00.
    func expectOwnRecords(
        in library: TestFolder, hasRun: Bool, renamed: (from: TagPath, to: TagPath)? = nil, at step: String,
        sourceLocation: SourceLocation
    ) throws {
        let files = library.photoFiles
        var expected: [String: Record] = [:]
        for photo in photos {
            let path = files[photo.to] == nil ? photo.from : photo.to
            guard var values = hasRun ? photo.after : photo.before else { continue }
            var changed = hasRun ? photo.times.after : photo.times.before
            if let renamed, let index = values.tags.firstIndex(of: renamed.from) {
                values.tags[index] = renamed.to
                changed = at("11:00")
            }
            expected[path] = Record(
                filename: PhotoPath(path).filename, size: photo.bytes, values: values, changed: changed)
        }
        let records = try library.allRecords()
        // A record that states only the name from before is no other photo's: its file has to be there.
        let withValues = records.filter { $0.value.values != RecordValues() || $0.value.changed != nil }
        #expect(withValues == expected, "\(step)", sourceLocation: sourceLocation)
        #expect(Set(records.keys).isSubset(of: files.keys), "\(step)", sourceLocation: sourceLocation)
        for photo in photos where photo.before != nil {
            let path = files[photo.to] == nil ? photo.from : photo.to
            #expect(
                number(library.writtenRecord(PhotoPath(path))?["x-agent"], "run") == photo.bytes, "\(path) \(step)",
                sourceLocation: sourceLocation)
        }
    }

    /// Expects the library from before the run: every file and folder, and every value.
    func expectAsBefore(
        _ library: TestFolder, _ before: (folders: Set<String>, values: [String: RecordValues]), at step: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        expectEveryPhotoOnce(in: library, at: step, sourceLocation: sourceLocation)
        #expect(Set(library.photoFiles.keys) == Set(photos.map(\.from)), "\(step)", sourceLocation: sourceLocation)
        #expect(library.photoFolders == before.folders, "\(step)", sourceLocation: sourceLocation)
        #expect(try library.allValues() == before.values, "\(step)", sourceLocation: sourceLocation)
        let named = library.tagFiles.filter { library.text($0)?.contains("originalFilename") == true }
        #expect(named == [], "\(step)", sourceLocation: sourceLocation)
    }

    // MARK: - A run that is cut off

    @Test func ORGANIZE_11_1_tellsEveryChangeOfARun() async throws {
        let before = folder.state
        let (_, moments) = try await organizeStepByStep()

        try #require(moments.first?.step == .log)
        #expect(moments.first?.state == before)
        #expect(moments.count > photos.count)
        for (moment, next) in zip(moments, moments.dropFirst().map(\.state) + [folder.state]) {
            expectOnly(moment.step, from: moment.state, to: next)
        }
    }

    @Test func ORGANIZE_11_1_losesNothingWhereverARunIsCutOff() async throws {
        let before = folder.state
        let (run, moments) = try await organizeStepByStep()

        #expect(!moments.isEmpty)
        for (index, moment) in moments.enumerated() {
            let step = "cut off before change \(index), \(moment.step)"
            let library = moment.copy
            expectEveryPhotoOnce(in: library, at: step, sourceLocation: #_sourceLocation)
            let hasRun = moment.state != before
            #expect(try library.logLines(macBook).compactMap { $0["id"] as? String } == (hasRun ? [run.id] : []))

            try library.bringUpToDate(as: iPhone)

            expectEveryPhotoOnce(in: library, at: step, sourceLocation: #_sourceLocation)
            try expectOwnRecords(in: library, hasRun: hasRun, at: step, sourceLocation: #_sourceLocation)
            let (files, numbers) = (library.allFiles, library.fileNumbers)
            try library.bringUpToDate(as: macBook)
            #expect(library.allFiles == files && library.fileNumbers == numbers, "\(step)")
        }
    }

    /// The record of the JPEG does not say that its raw is private. That of the video does say it of the Live Photo.
    @Test func PHOTOLIST_38_2_hidesWhatARunThatIsCutOffHasLeftApart() async throws {
        let restricted: [TagPath] = ["地點|京都", "分級|限制級"]
        var library = try folder.library()
        try library.restrict(restricted, at: at("09:00"))
        let log = StepLog(folder)
        let report = try await folder.organize(items, restricted: .everything, onStep: { log.add($0) })
        let run = try #require(report.run)

        var apart: Set<String> = []
        for (index, moment) in log.moments.enumerated() {
            let step = "cut off before change \(index), \(moment.step)"
            let list = try await moment.copy.refresh(as: iPhone).list
            let shown = list.items.filter(PhotoFilter(hiddenTags: restricted).matches).map(\.photo.path)
            #expect(!shown.contains { $0.contains("IMG_0001") || $0.contains("IMG_0002") }, "\(step): \(shown)")
            let unknown = list.items.filter { $0.record == .unreadable }.map(\.photo.path)
            guard !unknown.isEmpty else { continue }
            apart.formUnion(unknown)

            #expect(try moment.copy.undo(run.id, as: iPhone).left == [], "\(step)")

            let items = try await moment.copy.refresh(as: iPhone).list
            #expect(items["匯入/IMG_0001.HEIC"]?.record == .values(RecordValues(tags: ["地點|京都"])), "\(step)")
            #expect(items["匯入/IMG_0002.jpg"]?.otherTags == ["分級|限制級"], "\(step)")
            #expect(!items.items.contains { $0.record == .unreadable }, "\(step)")
        }
        #expect(apart == ["旅行/清水寺 IMG_0002.jpg"])
    }

    /// The run itself gives the tag, so the video has no record that says it.
    @Test func PHOTOLIST_38_2_hidesAVideoWhereTheRunItselfGivesTheTag() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.setRules { $0.restrictedTags = [restricted] }
        try folder.setTags([restricted])
        let log = StepLog(folder)
        try await folder.organize(
            [["path": "匯入/IMG_0001.HEIC", "folder": "旅行", "tags": [restricted.text]]], restricted: .everything,
            onStep: { log.add($0) })

        var apart: Set<String> = []
        for (index, moment) in log.moments.enumerated().dropFirst() {
            let list = try await moment.copy.refresh(as: iPhone).list
            let shown = list.items.filter(PhotoFilter(hiddenTags: [restricted]).matches).map(\.photo.path)
            #expect(
                !shown.contains { $0.contains("IMG_0001") }, "cut off before change \(index), \(moment.step): \(shown)")
            apart.formUnion(list.items.filter { $0.record == .unreadable }.map(\.photo.path))
        }
        #expect(apart == ["匯入/IMG_0001.MOV"])
    }

    /// The video is where the run found it, but beside another photo now, and is private with that one (RECORDS-56.1).
    @Test func PHOTOLIST_38_2_knowsAPhotoWhoseVideoIsBesideAPrivateOne() async throws {
        let restricted: TagPath = "分級|限制級"
        try folder.setRules { $0.restrictedTags = [restricted] }
        try await folder.organize([["path": "匯入/IMG_0001.HEIC", "folder": "旅行"]])
        try folder.move("旅行/IMG_0001.MOV", to: "匯入/IMG_0001.MOV")
        try folder.photo("匯入/IMG_0001.HEIC", bytes: 1300)
        try folder.library().set("匯入/IMG_0001.HEIC", at: at("11:00")) { $0.tags = [restricted] }

        let list = try await folder.refresh().list

        #expect(try folder.library().values(of: "匯入/IMG_0001.MOV") == RecordValues(tags: [restricted]))
        #expect(list["旅行/IMG_0001.HEIC"]?.record == .values(RecordValues(tags: ["地點|京都"])))
        let shown = list.items.filter(PhotoFilter(hiddenTags: [restricted]).matches).map(\.photo.path)
        #expect(shown.contains("旅行/IMG_0001.HEIC") && !shown.contains("匯入/IMG_0001.HEIC"))
    }

    @Test(arguments: [true, false])
    func ORGANIZE_11_1_putsBackWhateverACutOffRunHasDone(broughtUpToDateBefore: Bool) async throws {
        let before = (folders: folder.photoFolders, values: try folder.allValues())
        let (run, moments) = try await organizeStepByStep()

        #expect(moments.count > 1)
        for (index, moment) in moments.enumerated().dropFirst() {
            let step = "cut off before change \(index), \(moment.step)"
            if broughtUpToDateBefore {
                try moment.copy.bringUpToDate(as: iPhone)
            }

            let report = try moment.copy.undo(run.id, as: broughtUpToDateBefore ? iPhone : macBook)

            #expect(report.left == [], "\(step)")
            try expectAsBefore(moment.copy, before, at: step)
            // Nothing in the logs brings the run back.
            try moment.copy.bringUpToDate(as: iPhone)
            try expectAsBefore(moment.copy, before, at: step)
        }
    }

    @Test func ORGANIZE_11_1_followsATagThatIsRenamedOnceARunWasCutOff() async throws {
        try folder.setTags(["地點|京都"])
        let before = folder.state
        let (_, moments) = try await organizeStepByStep()

        #expect(!moments.isEmpty)
        for (index, moment) in moments.enumerated() {
            let step = "cut off before change \(index), \(moment.step)"
            var app = try moment.copy.library(as: iPhone)

            try app.editTagList(at: at("11:00")) { try $0.rename("地點|京都", to: "洛中") }
            try app.bringUpToDate()

            expectEveryPhotoOnce(in: moment.copy, at: step, sourceLocation: #_sourceLocation)
            try expectOwnRecords(
                in: moment.copy, hasRun: moment.state != before, renamed: ("地點|京都", "地點|洛中"), at: step,
                sourceLocation: #_sourceLocation)
        }
    }

    // MARK: - An undo that is cut off

    @Test func ORGANIZE_11_1_finishesAnUndoThatWasCutOff() async throws {
        let before = (folders: folder.photoFolders, values: try folder.allValues())
        let run = try #require(try await folder.organize(items).run)
        let log = StepLog(folder)

        let report = try folder.undo(run.id, onStep: { log.add($0) })

        #expect(report.left == [])
        try expectAsBefore(folder, before, at: "not cut off")
        #expect(log.steps.first == .log)
        #expect(log.moments.count > photos.count)
        for (moment, next) in zip(log.moments, log.moments.dropFirst().map(\.state) + [folder.state]) {
            expectOnly(moment.step, from: moment.state, to: next)
        }
        for (index, moment) in log.moments.enumerated() {
            let step = "cut off before change \(index), \(moment.step)"
            expectEveryPhotoOnce(in: moment.copy, at: step, sourceLocation: #_sourceLocation)

            let again = try moment.copy.undo(run.id, at: at("12:00"))

            #expect(again.left == [], "\(step)")
            try expectAsBefore(moment.copy, before, at: step)
            try moment.copy.bringUpToDate(as: iPhone)
            try expectAsBefore(moment.copy, before, at: step)
        }
    }

    // MARK: - Beside the app

    @Test func ORGANIZE_11_1_doesNotMindAnAppThatBringsTheLibraryUpToDate() async throws {
        let (folder, alone) = (folder, try folder.copyOfLibrary())
        try await alone.organize(items)

        let report = try await folder.organize(items) { _ in
            do {
                try folder.bringUpToDate(as: iPhone)
            } catch {
                Issue.record(error, "the app cannot bring the library up to date")
            }
        }

        #expect(report.left == [])
        try expectOwnRecords(in: folder, hasRun: true, at: "beside the app", sourceLocation: #_sourceLocation)
        #expect(Set(folder.photoFiles.keys) == Set(photos.map(\.to)))
        #expect(folder.photoFolders == alone.photoFolders)
        #expect(try folder.allRecords() == alone.allRecords())
        #expect(folder.originalFilename("旅行/海邊 IMG_0001.HEIC") == "IMG_0001.HEIC")
    }

    @Test func ORGANIZE_11_1_keepsAValueThatTheAppGivesInTheMiddleOfARun() async throws {
        let folder = folder
        let app = Meanwhile(before: { _ in folder.contents.contains("旅行/海邊 IMG_0001.HEIC") }) {
            try folder.library(as: iPhone).set("旅行/海邊 IMG_0001.HEIC", at: at("10:00:30")) { $0.title = "夜景" }
        }

        let report = try await folder.organize(items, onStep: { app.add($0) })

        #expect(app.happened)
        #expect(report.left == [])
        #expect(Set(folder.photoFiles.keys) == Set(photos.map(\.to)))
        for _ in 1...2 {
            #expect(
                try folder.library().record(of: "旅行/海邊 IMG_0001.HEIC")
                    == Record(
                        filename: "海邊 IMG_0001.HEIC", size: 1200,
                        values: RecordValues(tags: ["地點|京都"], title: "夜景", rating: 5), changed: at("10:00:30")))
            #expect(number(folder.writtenRecord("旅行/海邊 IMG_0001.HEIC")?["x-agent"], "run") == 1200)
            try folder.bringUpToDate()
        }
    }

    /// The run has checked its plan, which names the tag as it was called then.
    @Test(arguments: [true, false])
    func ORGANIZE_11_1_showsNoPhotoWhoseRestrictedTagTheAppRenamesMeanwhile(beforeItsTurn: Bool) async throws {
        let folder = try TestFolder()
        try folder.setTags(["分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.photo("a.jpg", bytes: 1200)
        try folder.photo("b.jpg", bytes: 800)
        let app = Meanwhile(
            before: { beforeItsTurn ? folder.contents.contains("旅行/a.jpg") : $0.moves("b.jpg") },
            {
                var library = try folder.library(as: iPhone)
                try library.editTagList(at: at("10:00:30")) { try $0.rename("分級|限制級", to: "R18") }
            })
        let items = ["a.jpg", "b.jpg"].map {
            ["path": $0, "folder": "旅行", "tags": ["分級|限制級"]] as [String: Any]
        }

        let report = try await folder.organize(items, onStep: { app.add($0) })

        #expect(app.happened)
        let second = report.left.isEmpty ? "旅行/b.jpg" : "b.jpg"
        if beforeItsTurn { #expect(report.left.map(\.photo) == ["b.jpg"]) }
        for _ in 1...2 {
            let values = try folder.allValues()
            #expect(values == ["旅行/a.jpg": RecordValues(tags: ["分級|R18"]), second: RecordValues(tags: ["分級|R18"])])
            #expect(Set(folder.photoFiles.keys) == ["旅行/a.jpg", second])
            #expect(Set(try folder.library().rules.restrictedTags) == ["分級|限制級", "分級|R18"])
            try folder.bringUpToDate()
        }
    }

    // MARK: - No log, no run

    @Test func ORGANIZE_11_1_refusesARunThatItCannotLog() async throws {
        try folder.library().set("封面.png", at: at("08:00")) { $0.rating = 1 }
        try folder.setRights(0o555, of: folder.logFolder(macBook))
        try folder.setRights(0o555, of: "_photocase/logs")
        defer {
            try? folder.setRights(0o755, of: "_photocase/logs")
            try? folder.setRights(0o755, of: folder.logFolder(macBook))
        }
        let before = folder.state

        await #expect(throws: (any Error).self) {
            try await folder.organize(items, at: utc("2026-12-21T10:00:00.000Z"))
        }

        #expect(folder.state == before)
    }

    @Test func ORGANIZE_11_1_refusesARunWithoutADevice() async throws {
        let before = folder.state

        await #expect(throws: RecordsError.noDevice) { try await folder.organize(items, as: nil) }

        #expect(folder.state == before)
    }
}
