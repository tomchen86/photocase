import Foundation
import PhotocaseCore
import Testing

/// What a device remembers of the library's own files, for when they are not downloaded and the drive cannot fetch them.
@Suite struct RememberedFilesTests {
    static let photo: PhotoPath = "旅行/IMG_0001.jpg"
    static let otherPhoto: PhotoPath = "京都/IMG_0002.jpg"
    static let tagFile = "旅行/_photocase.json"
    static let phoneLog = "_photocase/logs/\(iPhoneID)/2026-12-20.jsonl"
    static let sizes = [photo: 1200, otherPhoto: 800]

    let folder: TestFolder
    let drive: TestCloudDrive
    /// Where the app of the MacBook keeps its own data.
    let install: TestFolder

    /// A library whose private photo is in `旅行`. All that is known of it comes from the iPhone, and its log has it too.
    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
        install = try TestFolder()
        for (photo, size) in Self.sizes { try folder.photo(photo.path, bytes: size) }
        var phone = try folder.library(as: iPhone)
        try phone.save(try makeTagList(tags: ["私人|日記", "地點|京都"]), at: at("07:50"))
        try phone.restrict(["私人"], at: at("08:00"))
        try phone.set(Self.photo, at: at("08:10")) { $0.tags = ["私人|日記"] }
        try phone.set(Self.otherPhoto, at: at("08:20")) { $0.tags = ["地點|京都"] }
    }

    func open() throws -> Library {
        try Library.open(folder.url, as: macBook, cloudDrive: drive, keptIn: install.url)
    }

    /// Runs `body` while these files are not downloaded and the drive cannot fetch them.
    func without(
        _ files: Set<String>, in folder: TestFolder? = nil, _ body: () async throws -> Void
    ) async throws {
        let folder = folder ?? self.folder
        let permissions = try files.map { file in
            let path = folder.url.appendingPathComponent(file).path
            return (path, try #require(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions]))
        }
        for (path, _) in permissions {
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        }
        drive.setNotDownloaded(files)
        defer {
            drive.setNotDownloaded([])
            for (path, before) in permissions {
                try? FileManager.default.setAttributes([.posixPermissions: before], ofItemAtPath: path)
            }
        }
        try await body()
    }

    /// Whether `body` ends with the report that this file is not downloaded.
    func reports(_ file: String, _ body: () async throws -> Void) async throws -> Bool {
        do {
            try await body()
            return false
        } catch LibraryError.notDownloaded(let reported, _) {
            return reported == file
        }
    }

    // MARK: - A file that did not change

    /// A phone without a network, on which the system has thrown out every file of the library that is not in use. The
    /// last thing that the app did was to write some of them. A drive can give the files that come from it other times.
    @Test(arguments: [false, true], [0, 2])
    func LIBRARY_36_1_takesAFileThatIsNotDownloadedToHoldWhatItHeld(isRefresh: Bool, seconds: Int) async throws {
        var library = try open()
        try library.set(Self.photo, at: at("08:30")) { $0.rating = 4 }
        let list = try await library.refresh().list
        try library.set(Self.otherPhoto, at: at("08:40")) { $0.tags = ["私人|日記"] }
        let own = folder.allFiles.keys.filter { $0.hasPrefix("_photocase/") || $0.hasSuffix("_photocase.json") }
            .filter { !$0.contains("/thumbnails/") }
        #expect(own.count == 7)
        for file in own {
            let path = folder.url.appendingPathComponent(file).path
            let time = try #require(FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
            try folder.setModified(file, time.addingTimeInterval(Double(seconds)))
        }
        let files = folder.allFiles

        try await without(Set(own)) {
            library = try open()
            #expect(library.rules.restrictedTags == ["私人"])
            #expect(Set(library.tagList.tags) == ["私人|日記", "地點|京都"])
            #expect(try library.photoList() == list)
            #expect(try library.bringUpToDate() == UpToDateReport())
            #expect(library.rules.restrictedTags == ["私人"])
            #expect(try library.values(of: Self.photo) == RecordValues(tags: ["私人|日記"], rating: 4))
            #expect(try library.values(of: Self.otherPhoto)?.tags == ["私人|日記"])
            #expect(try library.loggedChanges().count == 5)
            guard isRefresh else { return }
            let report = try await library.refresh()
            #expect(report.upToDate == UpToDateReport())
            #expect(report.list[Self.photo.path] == list[Self.photo.path])
            #expect(report.list[Self.otherPhoto.path]?.record == .values(RecordValues(tags: ["私人|日記"])))
        }
        #expect(folder.allFiles == files)
    }

    /// Why the core cannot know what a file holds.
    enum Unknown: CaseIterable {
        case neverRead, longer, later, inAnotherFolder, readByAnotherInstall, forgotten, damaged
    }

    @Test(arguments: Unknown.allCases, [settingsFile, RememberedFilesTests.phoneLog, RememberedFilesTests.tagFile])
    func LIBRARY_36_1_reportsAFileOfWhichItDoesNotKnowWhatItHolds(why: Unknown, file: String) async throws {
        var (folder, install) = (folder, install)
        if why != .neverRead {
            var library = try open()
            try library.bringUpToDate()
        }
        switch why {
        case .neverRead: break
        case .longer: try folder.write(try #require(folder.text(file)) + "\n", to: file)
        case .later: try folder.setModified(file, Date(timeIntervalSinceNow: 60))
        case .inAnotherFolder: folder = try folder.copyOfLibrary()
        case .readByAnotherInstall: install = try TestFolder()
        case .forgotten, .damaged:
            let kept = install.contents.filter { !$0.hasSuffix("/") }
            try #require(!kept.isEmpty)
            for path in kept {
                let url = install.url.appendingPathComponent(path)
                if why == .forgotten { try FileManager.default.removeItem(at: url) } else { try Self.cutInHalf(url) }
            }
        }
        let files = folder.allFiles
        let drive = why == .inAnotherFolder ? TestCloudDrive(folder) : drive
        drive.setNotDownloaded([file])
        func bringUpToDate() throws {
            var library = try Library.open(folder.url, as: macBook, cloudDrive: drive, keptIn: install.url)
            try library.bringUpToDate()
        }

        try folder.withPermissions(0o000, on: file) {
            do {
                try bringUpToDate()
                Issue.record("reported nothing")
            } catch LibraryError.notDownloaded(let reported, _) {
                #expect(reported == file)
            }
        }

        #expect(folder.allFiles == files)
        // Once it is there, it is read, and then the core knows it.
        drive.setNotDownloaded([])
        try bringUpToDate()
        drive.setNotDownloaded([file])
        try folder.withPermissions(0o000, on: file) { try bringUpToDate() }
    }

    static func cutInHalf(_ file: URL) throws {
        let data = try Data(contentsOf: file)
        try data.prefix(data.count / 2).write(to: file)
    }

    @Test func LIBRARY_36_1_readsAFileThatIsDownloaded() throws {
        var library = try open()
        try library.bringUpToDate()
        let path = folder.url.appendingPathComponent(Self.tagFile).path
        let time = try #require(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
        let text = try #require(folder.text(Self.tagFile))

        // As long as before, and with the same time.
        try folder.write(text.replacingOccurrences(of: "日記", with: "週記"), to: Self.tagFile)
        try folder.setModified(Self.tagFile, time)

        #expect(try open().values(of: Self.photo)?.tags == ["私人|週記"])
    }

    /// On a real drive, whoever asks for a file in order to write it has the drive fetch it.
    @Test func LIBRARY_36_1_asksForNoFileThatItDoesNotChange() throws {
        var library = try open()
        try library.bringUpToDate()
        let watchers = [settingsFile, tagListFile, Self.tagFile].map {
            WriteWatcher(folder.url.appendingPathComponent($0))
        }
        defer { for watcher in watchers { NSFileCoordinator.removeFilePresenter(watcher) } }
        for watcher in watchers { NSFileCoordinator.addFilePresenter(watcher) }

        library = try open()
        try library.bringUpToDate()

        #expect(watchers.map(\.isAsked) == [false, false, false])
        try library.restrict(["私人", "工作"], at: at("09:00"))
        #expect(watchers.map(\.isAsked) == [true, false, false])
    }

    /// A device that throws files out is one that is full.
    @Test func LIBRARY_36_1_goesOnWhereItCannotKeepAnything() async throws {
        let path = install.url.path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }

        var library = try open()
        let report = try await library.refresh()

        #expect(report.upToDate == UpToDateReport())
        #expect(report.list[Self.photo.path]?.record == .values(RecordValues(tags: ["私人|日記"])))
        #expect(library.rules.restrictedTags == ["私人"])
        #expect(install.contents.isEmpty)
    }

    @Test func LIBRARY_36_1_keepsThatWithTheInstallAndOutOfBackups() throws {
        let contents = folder.contents
        var library = try open()
        try library.bringUpToDate()

        #expect(folder.contents == contents)
        let kept = try FileManager.default.contentsOfDirectory(
            at: install.url, includingPropertiesForKeys: [.isExcludedFromBackupKey])
        #expect(kept.map(\.lastPathComponent) == ["library-files"])
        for item in kept {
            #expect(try item.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        }
    }

    // MARK: - What the photo list does not say

    enum ListGoes: CaseIterable {
        case removed, writtenWithoutTheFolder, writtenWithACopy, writtenForAnotherFile, writtenAfterAMove
        case removedWithTheCache, writtenAnew
    }

    /// Only the tag file says that this photo is private, and it is away. Another device, or a drive, has the list.
    @Test(arguments: ListGoes.allCases, [false, true])
    func PHOTOLIST_37_3_knowsWhichRecordsItsOwnLastRefreshHad(what: ListGoes, isRefreshedBetween: Bool) async throws {
        let photo = "大阪/IMG_0004.jpg", moved = "京都/IMG_0004.jpg", cache = "_photocase/cache"
        for path in [photo] + (what == .writtenWithACopy ? ["備份/IMG_0004.jpg"] : []) {
            try folder.photo(path, bytes: 600)
            try folder.setModified(path, at("06:00"))
        }
        try folder.writeTagFile(
            in: "大阪", [written("IMG_0004.jpg", size: 600, changed: at("08:45"), ["tags": ["私人"]])])
        var library = try open()
        try #require(try await library.refresh().list[photo]?.record == .values(RecordValues(tags: ["私人"])))
        try folder.remove("大阪/_photocase.json")
        if isRefreshedBetween { try await library.refresh() }
        let list = try folder.photoListFile()

        switch what {
        case .removed: try folder.remove(list)
        case .removedWithTheCache: try folder.remove(cache)
        case .writtenWithoutTheFolder, .writtenWithACopy, .writtenForAnotherFile, .writtenAfterAMove, .writtenAnew:
            let other = try folder.copyOfLibrary()
            try other.remove(what == .writtenAnew || what == .writtenForAnotherFile ? cache : "大阪")
            if what == .writtenForAnotherFile { try other.photo(photo, bytes: 700) }
            var phone = try other.library(as: iPhone)
            try await phone.refresh()
            if what == .writtenAfterAMove {
                try folder.move(photo, to: moved)
                try other.photo(moved, bytes: 600)
                try other.setModified(moved, at("06:00"))
                try await phone.refresh()
            }
            try folder.write(try #require(other.text(list)), to: list)
        }

        let isKnown = what != .removedWithTheCache && what != .writtenAnew
        let place = what == .writtenAfterAMove ? moved : photo
        library = try open()
        for _ in 1...2 {
            #expect(try await library.refresh().list[place]?.record == (isKnown ? .unreadable : ItemRecord.none))
        }
    }

    // MARK: - What is gone

    @Test func LIBRARY_37_1_deletesWhatItKeptOfAFileThatIsGone() async throws {
        let values: [String: Any] = ["tags": ["地點|京都"], "title": "清水寺"]
        try folder.writeTagFile(in: "京都", [written("IMG_0002.jpg", size: 800, changed: at("08:45"), values)])
        var library = try open()
        try library.bringUpToDate()
        try #require(try library.values(of: Self.otherPhoto)?.title == "清水寺")

        try folder.remove("京都")
        try library.bringUpToDate()

        for (file, data) in install.allFiles {
            #expect(data.range(of: Data("清水寺".utf8)) == nil, "\(file)")
        }
        try await without([settingsFile, tagListFile, Self.tagFile, Self.phoneLog]) {
            library = try open()
            #expect(try library.bringUpToDate() == UpToDateReport())
        }
    }

    /// Only a photo list names a photo without a record.
    @Test func LIBRARY_37_1_deletesTheListOfItsLastRefreshWithTheCache() async throws {
        try folder.photo("大阪/IMG_0004.jpg", bytes: 600)
        var library = try open()
        try await library.refresh()
        func isNamed() -> Bool {
            install.allFiles.contains { $0.value.range(of: Data("IMG_0004.jpg".utf8)) != nil }
        }
        try #require(isNamed())

        try folder.remove("_photocase/cache")
        try library.bringUpToDate()

        #expect(!isNamed())
    }

    @Test(arguments: [false, true])
    func LIBRARY_37_1_forgetsALibrary(isMovedAway: Bool) async throws {
        _ = try Device.ofInstall(keptIn: install.url, name: "MacBook Air")
        let first = install.allFiles
        let other = try folder.copyOfLibrary(), otherDrive = TestCloudDrive(other)
        func openOther() throws -> Library {
            try Library.open(other.url, as: macBook, cloudDrive: otherDrive, keptIn: install.url)
        }
        for open in [open, openOther] {
            var library = try open()
            try await library.refresh()
        }
        let files = folder.allFiles
        let away = folder.url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)

        if isMovedAway { try FileManager.default.moveItem(at: folder.url, to: away) }
        try Library.forget(folder.url, keptIn: install.url)
        if isMovedAway { try FileManager.default.moveItem(at: away, to: folder.url) }

        #expect(folder.allFiles == files)
        try await without([settingsFile]) {
            let isReported = try await reports(settingsFile) { _ = try open() }
            #expect(isReported)
        }
        otherDrive.setNotDownloaded([settingsFile])
        try other.withPermissions(0o000, on: settingsFile) {
            let library = try openOther()
            #expect(library.rules.restrictedTags == ["私人"])
        }

        for library in [folder, other] { try Library.forget(library.url, keptIn: install.url) }
        #expect(install.allFiles == first)
    }

    /// Each file that is read is kept, and a person can remove the library before the last one.
    @Test func LIBRARY_37_1_forgetsALibraryThatIsStillRead() async throws {
        for number in 0..<600 {
            let record = written("IMG_1.jpg", size: 5, changed: at("08:45"), ["tags": ["私人|日記"]])
            try folder.writeTagFile(in: "\(number)", [record])
        }
        let reading = Task.detached { [folder = folder.url, install = install.url] in
            var library = try Library.open(folder, as: macBook, keptIn: install)
            try library.bringUpToDate()
        }
        var (turns, copies) = (0, 0)
        while copies < 100, turns < 10_000 {
            try await Task.sleep(for: .milliseconds(1))
            (turns, copies) = (turns + 1, install.contents.count)
        }
        try #require(copies >= 100, "the library is not read")

        try Library.forget(folder.url, keptIn: install.url)

        try await reading.value
        #expect(install.allFiles.isEmpty)
    }

    // MARK: - A file that has to change

    @Test func PHOTOLIST_32_3_givesTheListThatItCannotWrite() async throws {
        try folder.image("a.png", .red)
        try folder.image("b.png", .red)
        var library = try open()
        try await library.refresh()
        let photos = Self.sizes.keys.map(\.path)
        let file = try folder.photoListFile()
        let list = try #require(folder.text(file))
        try folder.remove("b.png")
        try folder.image("c.png", .blue)

        func expectNewList(_ given: PhotoList?, of library: Library) throws {
            let given = try #require(given)
            #expect(given.paths == (["a.png", "c.png"] + photos).sorted())
            #expect(Thumbnail(library.thumbnail(of: try #require(given["a.png"])))?.color == .red)
            #expect(Thumbnail(library.thumbnail(of: try #require(given["c.png"])))?.color == .blue)
        }
        try await without([file]) {
            library = try open()
            try expectNewList(try await library.refresh().list, of: library)
            library = try open()
            try expectNewList(try library.photoList(), of: library)
        }
        #expect(folder.text(file) == list)

        try expectNewList(try await library.refresh().list, of: library)
        library = try open()
        try expectNewList(try library.photoList(), of: library)
    }

    /// Only the tag file says that this photo is private, and it comes and goes while the drive cannot fetch the list.
    @Test(arguments: [false, true])
    func PHOTOLIST_32_3_goesByTheListThatItCouldNotWrite(isOpenedAgain: Bool) async throws {
        let photo = "大阪/IMG_0004.jpg"
        try folder.photo(photo, bytes: 600)
        var library = try open()
        try #require(try await library.refresh().list[photo]?.record == ItemRecord.none)

        try await without([try folder.photoListFile()]) {
            try folder.writeTagFile(
                in: "大阪", [written("IMG_0004.jpg", size: 600, changed: at("08:45"), ["tags": ["私人"]])])
            #expect(try await library.refresh().list[photo]?.record == .values(RecordValues(tags: ["私人"])))
            try folder.remove("大阪/_photocase.json")
            if isOpenedAgain { library = try open() }
            #expect(try await library.refresh().list[photo]?.record == .unreadable)
        }
        #expect(try await library.refresh().list[photo]?.record == .unreadable)
        var phone = try folder.library(as: iPhone)
        #expect(try await phone.refresh().list[photo]?.record == .unreadable)
    }

    /// A device without a network, which has only heard that another one wrote the photo list since.
    @Test func PHOTOLIST_32_3_goesByItsOwnListWhereItDoesNotKnowANewerOne() async throws {
        try folder.image("a.png", .red)
        let size = try folder.image("b.png", .red, bytes: 4000)
        try folder.image("c.png", .red, bytes: 5000)
        try folder.writeTagFile([
            written("b.png", size: size, changed: at("08:50"), ["rating": 3]),
            written("c.png", size: 5000, ["rating": 4]),
        ])
        let change = try #require(try folder.library().set("a.png", at: at("08:00")) { $0.rating = 1 })
        try folder.undo(change.id, at: at("08:10"))
        var library = try open()
        try await library.refresh()
        try folder.image("d.png", .blue, bytes: 6000)
        try folder.image("f.png", .blue, bytes: 8000)
        var phone = try folder.library(as: iPhone)
        try await phone.refresh()
        let file = try folder.photoListFile()
        let text = folder.text(file)
        let thumbnails = folder.contents.filter { $0.contains("/thumbnails/") }
        // Of this one the drive has only brought the thumbnail.
        try folder.remove("f.png")
        try folder.image("e.png", .blue, bytes: 7000)

        func expectList(_ given: PhotoList?, isKnown: Bool, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let given = try #require(given, sourceLocation: sourceLocation)
            #expect(
                given.paths == (["a.png", "b.png", "c.png", "d.png", "e.png"] + Self.sizes.keys.map(\.path)).sorted(),
                sourceLocation: sourceLocation)
            #expect(given["b.png"]?.record == .values(RecordValues(rating: 3)), sourceLocation: sourceLocation)
            #expect(Thumbnail(library.thumbnail(of: try #require(given["b.png"])))?.color == .red)
            #expect(
                given["c.png"]?.record == (isKnown ? .values(RecordValues(rating: 4)) : .unreadable),
                sourceLocation: sourceLocation)
            for photo in ["a.png", "d.png", "e.png"] {
                #expect(
                    given[photo]?.record == (isKnown ? ItemRecord.none : .unreadable), "\(photo)",
                    sourceLocation: sourceLocation)
            }
        }
        try await without([file, "d.png"]) {
            library = try open()
            try expectList(try? await library.refresh().list, isKnown: false)
            library = try open()
            try expectList(try? library.photoList(), isKnown: false)
        }
        #expect(folder.text(file) == text)
        #expect(folder.contents.isSuperset(of: thumbnails))

        try expectList(try await library.refresh().list, isKnown: true)
        try expectList(try folder.library().photoList(), isKnown: true)
    }

    /// Only the tag file said that this photo is private, and only the newer list tells of that. It can come while the refresh
    /// that goes by the older one is under way.
    @Test(arguments: [false, true])
    func PHOTOLIST_32_3_showsNoPhotoWhoseRecordOnlyTheNewerListKnows(comesMeanwhile: Bool) async throws {
        let photo = "大阪/IMG_0004.jpg"
        try folder.photo(photo, bytes: 600)
        var library = try open()
        try #require(try await library.refresh().list[photo]?.record == ItemRecord.none)
        try folder.writeTagFile(in: "大阪", [written("IMG_0004.jpg", size: 600, ["tags": ["私人"]])])
        var phone = try folder.library(as: iPhone)
        try #require(try await phone.refresh().list[photo]?.record == .values(RecordValues(tags: ["私人"])))
        try folder.remove("大阪/_photocase.json")

        let file = try folder.photoListFile()
        let (folder, drive) = (folder, drive)
        try await without([file]) {
            library = try open()
            for _ in 1...2 {
                let report = try? await library.refresh { _ in
                    guard comesMeanwhile else { return }
                    try? folder.setReadable(file, true)
                    drive.setNotDownloaded([])
                }
                #expect(report?.list[photo]?.record == .unreadable)
            }
        }
        #expect(try await library.refresh().list[photo]?.record == .unreadable)
    }

    // MARK: - What only this device knows of a lost record

    /// Another program wrote the private tag, and this device saw it, and the iPhone, whose list the cache then holds, did
    /// not. The record comes back as it was before.
    @Test func PHOTOLIST_40_1_knowsThePrivateTagThatOnlyItsOwnListTells() async throws {
        let photo = "大阪/IMG_0004.jpg"
        try folder.photo(photo, bytes: 600, modified: at("06:00"))
        try folder.writeTagFile(in: "大阪", [written("IMG_0004.jpg", size: 600, ["tags": ["地點|京都"]])])
        let first = try #require(folder.text("大阪/_photocase.json"))
        var phone = try folder.library(as: iPhone)
        try await phone.refresh()
        let other = try folder.copyOfLibrary()
        try folder.writeTagFile(in: "大阪", [written("IMG_0004.jpg", size: 600, ["tags": ["地點|京都", "私人"]])])
        var library = try open()
        try #require(
            try await library.refresh().list[photo]?.record == .values(RecordValues(tags: ["地點|京都", "私人"])))

        for folder in [folder, other] { try folder.remove("大阪/_photocase.json") }
        try #require(try await library.refresh().list[photo]?.record == .unreadable)
        phone = try other.library(as: iPhone)
        try #require(try await phone.refresh().list[photo]?.record == .unreadable)
        let list = try folder.photoListFile()
        try folder.write(try #require(other.text(list)), to: list)
        try folder.write(first, to: "大阪/_photocase.json")

        library = try open()
        for _ in 1...2 {
            #expect(try await library.refresh().list[photo]?.record == .unreadable)
        }
    }

    /// This device saw where the photo went, and the iPhone, whose list the cache then holds, did not.
    @Test func PHOTOLIST_40_1_knowsThePlaceThatOnlyItsOwnListTells() async throws {
        let photo = "大阪/IMG_0004.jpg", moved = "神戶/IMG_0004.jpg"
        try folder.photo(photo, bytes: 600, modified: at("06:00"))
        try folder.writeTagFile(in: "大阪", [written("IMG_0004.jpg", size: 600, ["tags": ["私人"]])])
        var library = try open()
        try #require(try await library.refresh().list[photo]?.record == .values(RecordValues(tags: ["私人"])))
        try folder.remove("大阪/_photocase.json")
        try #require(try await library.refresh().list[photo]?.record == .unreadable)
        let list = try folder.photoListFile()
        let before = try #require(folder.text(list))
        try folder.move(photo, to: moved)
        try #require(try await library.refresh().list[moved]?.record == .unreadable)

        try folder.write(before, to: list)
        try folder.photo(moved, bytes: 700)

        library = try open()
        for _ in 1...2 {
            #expect(try await library.refresh().list[moved]?.record == .unreadable)
        }
    }

    /// What a person does to the private photo.
    enum Change: CaseIterable { case rating, undo, rename }

    @Test(arguments: Change.allCases)
    func LIBRARY_31_2_changesNothingWhereTheDriveCannotFetchTheTagFile(change: Change) async throws {
        var library = try open()
        try library.bringUpToDate()
        let files = folder.allFiles
        let given = try #require(try library.loggedChanges().first { $0.records.first?.photo == Self.photo })

        try await without([Self.tagFile]) {
            let isReported = try await reports(Self.tagFile) {
                switch change {
                case .rating: try library.set(Self.photo, at: at("09:00")) { $0.rating = 4 }
                case .undo: try library.undo(given.id, at: at("09:00"))
                case .rename: try library.editTagList(at: at("09:00")) { try $0.rename("私人|日記", to: "手記") }
                }
            }
            #expect(isReported)
        }

        #expect(folder.allFiles == files)
    }

    /// A run and its undo write too, so they go by no copy: what they are about to change is fetched before the first line
    /// is logged.
    @Test func LIBRARY_31_2_runsNothingWhereTheDriveCannotFetchWhatItChanges() async throws {
        try folder.photo("京都/IMG_0003.jpg", bytes: 700)
        try folder.library(as: iPhone).set("京都/IMG_0003.jpg", at: at("08:30")) { $0.rating = 2 }
        let cache = try TestFolder()
        var library = try open()
        let first = try await library.organize(
            by: plan([["path": Self.otherPhoto.path, "folder": "大阪"]]), at: at("09:00"))
        let run = try #require(first.run)
        let moved = "大阪/IMG_0002.jpg"
        let back = plan([["path": moved, "folder": "京都"]])
        let items = try await library.list(.path(moved), previews: false, cache: cache.url)
        try #require(items.count == 1)
        let preview = try await library.dryRun(of: back)
        let changed = ["京都/_photocase.json", "大阪/_photocase.json", folder.logFile(macBook)]
        let state = folder.state

        try await without(Set(changed)) { () async throws in
            #expect(try await library.list(.path(moved), previews: false, cache: cache.url) == items)
            #expect(try await library.dryRun(of: back) == preview)
        }
        for file in changed {
            try await without([file]) { () async throws in
                #expect(
                    try await reports(file) { try await library.organize(by: back, at: at("10:30")) },
                    "a run without \(file)")
                #expect(
                    try await reports(file) { try library.undo(run.id, at: at("11:00"), onStep: nil) },
                    "the undo without \(file)")
            }
        }
        #expect(folder.state == state)
    }

    /// Only the tag file may hold the records that are beside the mark, so without the file nothing is written.
    @Test func LIBRARY_31_2_makesNoSetWithoutItsTagFile() async throws {
        var library = try open()
        try library.bringUpToDate()
        let state = folder.state

        try await without([Self.tagFile]) { () async throws in
            #expect(
                try await reports(Self.tagFile) {
                    try library.mark(["京都", "旅行"], asSets: true, at: at("09:00"))
                })
        }
        #expect(folder.state == state)

        drive.setNotDownloaded([Self.tagFile])
        try library.mark(["旅行"], asSets: true, at: at("09:10"))
        drive.setNotDownloaded([])
        #expect(folder.mark(of: "旅行") == Mark(true, "旅行", at("09:10")))
        #expect(try library.values(of: Self.photo) == RecordValues(tags: ["私人|日記"]))
    }

    /// The tag file is not downloaded, and another program has written to it. The core does not see that by its size and
    /// its time, but the drive fetches the file.
    @Test func LIBRARY_36_1_changesTheFileAsTheDriveBringsIt() throws {
        try folder.photo("旅行/IMG_0003.jpg", bytes: 700)
        try folder.library(as: iPhone).set("旅行/IMG_0003.jpg", at: at("08:30")) { $0.tags = ["地點|京都"] }
        var library = try open()
        try library.bringUpToDate()
        let path = folder.url.appendingPathComponent(Self.tagFile).path
        let time = try #require(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
        let text = try #require(folder.text(Self.tagFile))
        try folder.write(text.replacingOccurrences(of: "地點|京都", with: "地點|大阪"), to: Self.tagFile)
        try folder.setModified(Self.tagFile, time)
        drive.setNotDownloaded([Self.tagFile])

        try library.set(Self.photo, at: at("09:00")) { $0.rating = 4 }

        drive.setNotDownloaded([])
        let values = try library.values(of: Self.photo)
        #expect(values == RecordValues(tags: ["私人|日記"], rating: 4))
        #expect(try library.values(of: "旅行/IMG_0003.jpg")?.tags == ["地點|大阪"])
    }

    /// The log of the iPhone has come, and it swaps the tags of the two photos. Without the network one of the tag files
    /// cannot get that, and the photos have it all the same.
    @Test func RECORDS_43_2_takesTheRecordsThatATagFileCannotGet() async throws {
        var library = try open()
        try await library.refresh()
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p9", time: at("09:00"),
                    [
                        logged(
                            Self.photo, size: 1200, changed: at("09:00"), before: ["tags": ["私人|日記"]],
                            after: ["tags": ["地點|京都"], "rating": 5]),
                        logged(
                            Self.otherPhoto, size: 800, changed: at("09:00"), before: ["tags": ["地點|京都"]],
                            after: ["tags": ["私人|日記"]]),
                    ])
            ])
        let tagFiles = [Self.tagFile, "京都/_photocase.json"]
        let texts = tagFiles.map { folder.text($0) }

        try await without([Self.tagFile]) {
            library = try open()
            let list = try await library.refresh().list
            #expect(list[Self.photo.path]?.record == .values(RecordValues(tags: ["地點|京都"], rating: 5)))
            #expect(list[Self.otherPhoto.path]?.record == .values(RecordValues(tags: ["私人|日記"])))
        }
        #expect(tagFiles.map { folder.text($0) } == texts)

        try library.bringUpToDate()
        #expect(try library.values(of: Self.photo) == RecordValues(tags: ["地點|京都"], rating: 5))
        #expect(try library.values(of: Self.otherPhoto)?.tags == ["私人|日記"])
    }

    /// Only that version says that the photo is private, and no log does.
    @Test func RECORDS_43_2_keepsTheOtherVersionOfATagFileThatItLeaves() async throws {
        var library = try open()
        try await library.refresh()
        let file = "京都/_photocase.json"
        let text = try #require(folder.text(file))
        let later = written("IMG_0002.jpg", size: 800, changed: at("09:00"), ["tags": ["私人|日記"]])
        drive.keep(jsonText(["records": [later]]), asVersion: "v1", of: file)

        try await without([file]) {
            library = try open()
            let list = try await library.refresh().list
            #expect(list[Self.otherPhoto.path]?.record == .values(RecordValues(tags: ["私人|日記"])))
        }
        #expect(folder.text(file) == text)
        #expect(drive.versions(of: file) == ["v1"])

        try library.bringUpToDate()
        #expect(try library.values(of: Self.otherPhoto)?.tags == ["私人|日記"])
        #expect(drive.versions(of: file).isEmpty)
    }
}

/// Another program that takes part in the system's coordination, and hears when somebody wants to write a file.
private final class WriteWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    /// The shared queues get no thread while a test waits on each of Swift's.
    private let queue = DispatchQueue(label: "photocase.write-watcher")
    private let lock = NSLock()
    private var wasAsked = false

    init(_ file: URL) {
        presentedItemURL = file
        super.init()
        presentedItemOperationQueue.underlyingQueue = queue
    }

    var isAsked: Bool { lock.withLock { wasAsked } }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        lock.withLock { wasAsked = true }
        writer(nil)
    }
}
