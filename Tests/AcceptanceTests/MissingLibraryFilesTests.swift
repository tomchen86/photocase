import Foundation
import PhotocaseCore
import Testing

/// A library that is open and whose own files, or whose folder, are no longer there.
@Suite struct MissingLibraryFilesTests {
    let folder: TestFolder
    /// Where things go that are moved away.
    let elsewhere: TestFolder

    init() throws {
        folder = try TestFolder()
        elsewhere = try TestFolder()
    }

    // MARK: - Moved away while the library is open

    @Test(arguments: LibraryRequest.allCases)
    func LIBRARY_35_1_refusesWithoutTheLibrarysOwnFolder(request: LibraryRequest) async throws {
        var held = try await HeldLibrary.make(in: folder)
        // Opened with its files, and nothing done since.
        held.library = try folder.library()
        try folder.move("_photocase", away: elsewhere)
        try elsewhere.writeLog(iPhone, [HeldLibrary.iPhoneLog])
        let (contents, files) = (folder.contents, folder.allFiles)

        let error = await #expect(throws: (any Error).self) { try await held.ask(for: request) }

        expectMissing(error, settingsFile, tagListFile)
        #expect(folder.contents == contents)
        #expect(folder.allFiles == files)
        held.expectWhatItHad()

        if folder.has("_photocase") { try folder.remove("_photocase") }
        try elsewhere.move("_photocase", away: folder)
        try await held.ask(for: request)
        #expect(try HeldLibrary.isDone(request, in: folder))
    }

    @Test(arguments: [settingsFile, tagListFile], LibraryRequest.allCases)
    func LIBRARY_35_1_refusesWithoutOneOfTheTwoFiles(file: String, request: LibraryRequest) async throws {
        var held = try await HeldLibrary.make(in: folder)
        try folder.writeLog(iPhone, [HeldLibrary.iPhoneLog])
        try folder.remove(file)
        let (contents, files) = (folder.contents, folder.allFiles)

        let error = await #expect(throws: (any Error).self) { try await held.ask(for: request) }

        expectMissing(error, file)
        #expect(folder.contents == contents)
        #expect(folder.allFiles == files)
        held.expectWhatItHad()
    }

    /// Also where the library has neither of the two files, so that only its folder can be missing.
    @Test(arguments: LibraryRequest.allCases, [true, false])
    func LIBRARY_35_1_refusesWithoutTheLibrarysFolder(request: LibraryRequest, hasTheTwoFiles: Bool) async throws {
        var held = try await HeldLibrary.make(in: folder)
        if !hasTheTwoFiles {
            for file in [settingsFile, tagListFile] { try folder.remove(file) }
            held.library = try folder.library()
        }
        let (rules, tags) = (held.library.rules, held.library.tagList.tags)
        let place = elsewhere.url.appendingPathComponent("照片")
        try FileManager.default.moveItem(at: folder.url, to: place)
        let files = elsewhere.allFiles

        let error = await #expect(throws: (any Error).self) { try await held.ask(for: request) }
        let refusal = #expect(throws: (any Error).self) { try folder.library() }

        expectMissing(error, folder: folder.url)
        expectMissing(refusal, folder: folder.url)
        #expect(!folder.has(""))
        #expect(elsewhere.allFiles == files)
        #expect(held.library.rules == rules)
        #expect(held.library.tagList.tags == tags)
    }

    // MARK: - Moved away during a change

    @Test func LIBRARY_35_1_makesNothingAnewWhereItGoesDuringAChange() async throws {
        let held = try await HeldLibrary.make(in: folder)
        let files = folder.allFiles

        let error = #expect(throws: (any Error).self) {
            try held.library.change(["a.png"], at: at("10:00")) { _, values in
                values.rating = 5
                try folder.move("_photocase", away: elsewhere)
            }
        }

        expectMissing(error, settingsFile, tagListFile)
        #expect(!folder.has("_photocase"))
        try elsewhere.move("_photocase", away: folder)
        #expect(folder.allFiles == files)
    }

    // MARK: - Moved away before or while photos are organized

    /// Moves `_photocase`, one of the two files in it, or, where the path is empty, the library's folder away, or back.
    func move(_ path: String, back: Bool = false) throws {
        let own = path.isEmpty ? folder.url : folder.url.appendingPathComponent(path)
        let away = elsewhere.url.appendingPathComponent("照片")
        try FileManager.default.moveItem(at: back ? away : own, to: back ? own : away)
    }

    /// Expects an error that names what `move` has moved away, and that nothing is in its place.
    func expectGone(_ path: String, _ error: (any Error)?, sourceLocation: SourceLocation = #_sourceLocation) {
        switch path {
        case "": expectMissing(error, folder: folder.url, sourceLocation: sourceLocation)
        case "_photocase": expectMissing(error, settingsFile, tagListFile, sourceLocation: sourceLocation)
        default: expectMissing(error, path, sourceLocation: sourceLocation)
        }
        #expect(!folder.has(path), sourceLocation: sourceLocation)
    }

    /// Gives the library settings and a tag list.
    func addOwnFiles() throws {
        var library = try folder.library()
        try library.save(makeTagList(tags: HeldLibrary.tags))
        try library.restrict(HeldLibrary.restricted, at: at("08:10"))
    }

    @Test(arguments: ["_photocase", settingsFile, tagListFile, ""])
    func LIBRARY_35_1_organizesNothingWithoutTheLibrarysOwnFiles(path: String) async throws {
        let cache = try TestFolder()
        try addOwnFiles()
        try folder.image("京都/a.png")
        let run = try #require(try await folder.organize([["path": "京都/a.png", "folder": "大阪"]]).run)
        let next = plan([["path": "大阪/a.png", "folder": "奈良"]])
        var library = try folder.library()
        try move(path)
        let (contents, files, away) = (folder.contents, folder.state, elsewhere.state)

        for action in ["list", "dry run", "run", "undo"] {
            let error = await #expect(throws: (any Error).self, "\(action)") {
                switch action {
                case "list": _ = try await library.list(.path(""), previews: false, cache: cache.url)
                case "dry run": _ = try await library.dryRun(of: next)
                case "run": try await library.organize(by: next, at: at("10:30"))
                default: try library.undo(run.id, at: at("11:00"), onStep: nil)
                }
            }
            expectGone(path, error)
        }
        #expect(folder.contents == contents)
        #expect(folder.state == files)
        #expect(elsewhere.state == away)
    }

    /// Each photo goes to a new folder, and back to one that is new again: a core that makes the folders above its files
    /// where they are missing makes the library anew there.
    @Test(arguments: ["_photocase", ""], [false, true])
    func LIBRARY_35_1_movesNoMorePhotosOnceItIsGone(path: String, duringTheUndo: Bool) async throws {
        try addOwnFiles()
        let old: [PhotoPath] = ["一/a.jpg", "二/b.jpg", "三/c.jpg"]
        let new: [PhotoPath] = ["甲/a.jpg", "乙/b.jpg", "丙/c.jpg"]
        for (index, photo) in old.enumerated() { try folder.photo(photo.path, bytes: 1200 + index) }
        try folder.library().change(old, at: at("09:00")) { photo, values in values.title = photo.filename }
        let (files, values) = (folder.photoFiles, try folder.allValues())
        let items = zip(old, new).map { ["path": $0.path, "folder": $1.folder, "rating": 5] as [String: Any] }
        var id = duringTheUndo ? try await folder.organize(items).run?.id : nil
        // The second of three is the same one in either order.
        let second = duringTheUndo ? new[1] : old[1]
        let gone = Meanwhile(before: { $0.moves(second) }) { try move(path) }

        let error = await #expect(throws: (any Error).self) {
            if duringTheUndo {
                try folder.undo(try #require(id), onStep: { gone.add($0) })
            } else {
                try await folder.organize(items, onStep: { gone.add($0) })
            }
        }

        try #require(gone.happened)
        expectGone(path, error)
        try move(path, back: true)
        let there = Set(folder.photoFiles.keys)
        #expect(there.count == 3)
        // Of the other two, the first is moved, and the third is not.
        #expect([0, 2].map { there.contains(new[$0].path) }.filter { $0 }.count == 1)
        try folder.bringUpToDate()
        var expected: [String: RecordValues] = [:]
        for (old, new) in zip(old, new) {
            let photo = there.contains(new.path) ? new : old
            expected[photo.path] = RecordValues(title: old.filename, rating: duringTheUndo ? 0 : 5)
        }
        #expect(try folder.allValues() == expected)

        if id == nil { id = try folder.logLines(macBook).last?["id"] as? String }
        #expect(try folder.undo(try #require(id), at: at("12:00")).left == [])

        #expect(folder.photoFiles == files)
        #expect(try folder.allValues() == values)
    }

    /// Nothing comes after the only photo where the core would find that the library is gone.
    @Test(arguments: [false, true])
    func LIBRARY_35_1_leavesNoPhotoWhereItGoesBeforeTheLastMove(duringTheUndo: Bool) async throws {
        try addOwnFiles()
        try folder.photo("一/a.jpg", bytes: 1200)
        let items: [[String: Any]] = [["path": "一/a.jpg", "folder": "甲", "rating": 5]]
        let id = duringTheUndo ? try await folder.organize(items).run?.id : nil
        let place: PhotoPath = duringTheUndo ? "甲/a.jpg" : "一/a.jpg"
        let gone = Meanwhile(before: { $0.moves(place) }) { try move("") }

        let error = await #expect(throws: (any Error).self) {
            if duringTheUndo {
                try folder.undo(try #require(id), onStep: { gone.add($0) })
            } else {
                try await folder.organize(items, onStep: { gone.add($0) })
            }
        }

        try #require(gone.happened)
        expectGone("", error)
    }

    // MARK: - Moved away during a refresh

    /// Each photo gets a thumbnail in the cache, and the list is written after the last one: a core that makes the
    /// folders above its files where they are missing makes the library anew there.
    @Test(arguments: [0, 1, 12], ["_photocase", ""])
    func LIBRARY_35_1_makesNothingAnewWhereItGoesDuringARefresh(after done: Int, path: String) async throws {
        for number in 1...11 { try folder.image("\(number).png", width: 800, height: 600) }
        try folder.fixture("tagged.jpg", to: "旅行/12.jpg")
        var library = try folder.library()
        try library.save(makeTagList(tags: HeldLibrary.tags))
        try library.restrict(HeldLibrary.restricted, at: at("08:10"))
        let from = path.isEmpty ? folder.url : folder.url.appendingPathComponent(path)
        let to = elsewhere.url.appendingPathComponent("照片")

        let error = await #expect(throws: (any Error).self) {
            try await library.refresh { step in
                guard step.done == done else { return }
                do { try FileManager.default.moveItem(at: from, to: to) } catch { Issue.record(error) }
            }
        }

        if path.isEmpty {
            expectMissing(error, folder: folder.url)
        } else {
            expectMissing(error, settingsFile, tagListFile)
        }
        #expect(!folder.has(path))
        #expect(library.rules.restrictedTags == HeldLibrary.restricted)
        // First records are written after the items are found, and before the first of them is done.
        if done == 0 { #expect(folder.tagFiles.union(elsewhere.tagFiles).isEmpty) }
    }

    @Test func LIBRARY_35_1_makesNothingAnewWhereItGoesWhileWatched() async throws {
        let held = try await HeldLibrary.make(in: folder)
        let log = WatchLog(held.library)
        try #require(try await log.wait { !$0.refreshes.isEmpty })

        try otherProgram(in: folder.url, #"mv _photocase "$1""#, [elsewhere.url.path])
        try #require(
            try await log.wait(seconds: 20) { log in
                log.results.contains { if case .failure = $0 { true } else { false } }
            }, "watching did not say that anything is missing")

        guard case .failure(let error)? = log.results.last else {
            Issue.record("the library was refreshed without its own files")
            return
        }
        expectMissing(error, settingsFile, tagListFile)
        #expect(!folder.has("_photocase"))

        let count = log.refreshes.count
        try otherProgram(in: folder.url, #"mv "$1/_photocase" ."#, [elsewhere.url.path])
        #expect(try await log.wait { $0.refreshes.count > count })
        #expect(log.refreshes.last?.library.rules.restrictedTags == HeldLibrary.restricted)
    }

    // MARK: - What a person means

    @Test func LIBRARY_35_1_beginsAnewOnceTheFolderIsOpenedAgain() async throws {
        var held = try await HeldLibrary.make(in: folder)
        try folder.remove("_photocase")
        let contents = folder.contents

        let error = await #expect(throws: (any Error).self) { try await held.ask(for: .saveRules) }
        expectMissing(error, settingsFile, tagListFile)
        #expect(folder.contents == contents)

        held.library = try folder.library()
        #expect(held.library.rules == defaultRules)
        #expect(held.library.tagList.tags.isEmpty)
        try await held.ask(for: .saveRules)
        #expect(folder.contents == contents.union(["_photocase/", settingsFile]))
        #expect(try folder.library().rules.folderRule == "{yyyy}")
    }

    @Test(arguments: [true, false])
    func LIBRARY_35_1_countsTheSettingsThatCameAfterItWasOpened(fromAnotherDevice: Bool) throws {
        try folder.image("a.png")
        var library = try folder.library()
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        if fromAnotherDevice {
            var other = try folder.library(as: iPhone)
            try other.save(rules)
            try library.bringUpToDate()
        } else {
            try library.save(rules)
        }
        try #require(library.rules.folderRule == "{yyyy}")
        try folder.remove("_photocase")

        rules.folderRule = "{yyyy}/{mm}"
        let error = #expect(throws: (any Error).self) { try library.save(rules) }

        expectMissing(error, settingsFile)
        #expect(folder.contents == ["a.png"])
        #expect(library.rules.folderRule == "{yyyy}")
    }
}
