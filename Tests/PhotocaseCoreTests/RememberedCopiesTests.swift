import Foundation
import Testing

@testable import PhotocaseCore

/// What a device remembers of the library's own files is good enough to go by, and never to write from, and it stops
/// nothing (ADR-0017).
@Suite struct RememberedCopiesTests {
    private let cutOff = CutOffTests()
    private var root: URL { cutOff.root }
    private var install: URL { root.appendingPathComponent("install") }
    private static let (tagFile, otherTagFile) = ("旅行/_photocase.json", "京都/_photocase.json")
    private static let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg", "京都/3.jpg", "京都/4.jpg"]

    /// What the drive does when it is asked for a file: it cannot fetch it, or it brings one that holds something else than
    /// the device remembers, and is as long and as old.
    enum Drive: CaseIterable { case cannotFetch, bringsAnother }

    // MARK: - Each change without each of the files

    /// The library in which each write is cut off elsewhere. Here the device has thrown out each of its files in turn, all of
    /// which it had read before.
    @Test(arguments: CutOffTests.Work.allCases, CutOffTests.Start.allCases)
    func changesAllOrNothingWithoutAFile(_ work: CutOffTests.Work, _ kind: CutOffTests.Start) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try cutOff.libraryThatHasNotHeardOfThePhone(kind)
        for file in try start.files.keys { try start.replaceNote("", with: "one", in: file) }
        let before = try Look(start.files, restricting: start.library.rules.restrictedTags)
        var whole = try start.copy(to: root.appendingPathComponent("whole"))
        try CutOffTests.start(work, in: whole.library)(&whole.library)
        let written = try whole.files(otherThanIn: start)
        let done = try whole.look
        try whole.library.bringUpToDate()
        let end = try whole.look

        // A device does not remember templates.
        for file in try start.files.keys.sorted() where !file.contains("/templates/") {
            for drive in Drive.allCases {
                var here = try remembering(start)
                let run = try CutOffTests.start(work, in: here.library)
                if drive == .bringsAnother { try here.replaceNote("one", with: "two", in: file) }
                let files = try here.files
                let isLeft =
                    drive == .cannotFetch && work == .update && file.hasSuffix(TagFile.name) && written.contains(file)
                let isRefused = drive == .cannotFetch && !isLeft && written.contains(file)
                try here.without([file], canFetch: drive == .bringsAnother) {
                    if isRefused {
                        #expect(throws: LibraryError.self, "\(file)") { try run(&here.library) }
                        // What a log restricts is hidden all the same.
                        let hidden = here.library.rules.restrictedTags
                        #expect(work != .update || done.restrictedTags.without(hidden) == [], "\(file)")
                    } else {
                        try run(&here.library)
                    }
                }
                let after = try here.files
                if isRefused {
                    #expect(after == files, "\(file)")
                    try run(&here.library)
                } else if isLeft {
                    let look = try here.look
                    #expect(
                        after.filter { $0.key.hasSuffix(TagFile.name) }
                            == files.filter { $0.key.hasSuffix(TagFile.name) })
                    #expect(here.drive.versions(of: file) == start.drive.versions(of: file))
                    #expect(look.leaks(since: before, done: done, until: end) == [], "\(file)")
                    #expect(before.restrictedTags.without(look.restrictedTags) == [], "\(file)")
                    #expect(try here.recordsOfAnUpdate(without: [file]) == end.names.filter { $0.key != "" }, "\(file)")
                    try run(&here.library)
                }
                #expect(try here.look == done, "\(file)")
                #expect(try here.note(in: file) == (drive == .bringsAnother ? "two" : "one"), "\(file)")
                try here.library.bringUpToDate()
                #expect(try here.look == end, "\(file)")
                try FileManager.default.removeItem(at: here.folder)
                try FileManager.default.removeItem(at: install)
            }
        }
    }

    /// A copy of a library on a device that has read all of its files.
    private func remembering(_ start: DeviceFolder) throws -> DeviceFolder {
        var here = try start.copy(to: root.appendingPathComponent("here"))
        here.install = install
        here.library = try here.open()
        (here.library.rules, here.library.tagList) = (start.library.rules, start.library.tagList)
        for photo in Self.photos { _ = try here.library.record(of: photo) }
        _ = try here.library.loggedChanges()
        return here
    }

    /// Another program made the photo private, and the device does not see that by the size and the time of the tag file. A
    /// change that went by what the device remembers would take the tag off again. An undo leaves such a photo as it is.
    @Test(arguments: [false, true]) func changesTheRecordThatTheDriveBrings(isUndone: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let photo: PhotoPath = "旅行/2.jpg"
        try start.library.change([photo], at: at(290)) { $1.rating = 3 }
        var here = try remembering(start)
        let id = try #require(here.library.loggedChanges().last).id
        try here.replace(Self.tagFile) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }

        try here.without([Self.tagFile], canFetch: true) {
            if isUndone {
                let report = try here.library.undo(id, at: at(300))
                #expect(report.left == [photo])
            } else {
                try here.library.change([photo], at: at(300)) { $1.rating = 5 }
            }
        }

        for _ in 1...2 {
            let values = try #require(try here.library.record(of: photo)).values
            #expect(values.tags.contains("私人|日記"))
            #expect(values.rating == (isUndone ? 3 : 5))
            try here.library.bringUpToDate()
        }
    }

    /// An update that went by what the device remembers would give the photo the record from before, in the folder to which
    /// somebody moved it, and only then hear of the other one.
    @Test func movesTheRecordThatTheDriveBrings() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        var here = try remembering(start)
        try here.replace(Self.tagFile) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }
        let photo = here.folder.appendingPathComponent("旅行/2.jpg")
        try FileManager.default.moveItem(at: photo, to: here.folder.appendingPathComponent("京都/2.jpg"))

        try here.without([Self.tagFile], canFetch: true) { try here.library.bringUpToDate() }

        let record = try #require(try here.library.record(of: "京都/2.jpg"))
        #expect(record.values.tags.contains("私人|日記"))
    }

    /// The tag list says which tag a keyword is. Here it has to change too, since the drive keeps another version of it.
    @Test func readsAFirstRecordByTheTagListThatTheDriveBrings() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        var other = try start.copy(to: root.appendingPathComponent("other"))
        try other.save(at: 300) { try $0.addTag("奈良", in: "地點") }
        var here = try remembering(start)
        here.drive.keep(try other.contents(Library.tagListFile), of: Library.tagListFile)
        try here.replace(Library.tagListFile) { $0.replacingOccurrences(of: "日記", with: "大阪") }
        let photo = here.folder.appendingPathComponent("旅行/5")
        try Data(repeating: 1, count: 105).write(to: photo.appendingPathExtension("jpg"))
        let xmp = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:subject><rdf:Bag><rdf:li>大阪</rdf:li><rdf:li>奈良</rdf:li></rdf:Bag></dc:subject>
            </rdf:Description></rdf:RDF></x:xmpmeta>
            """
        try Data(xmp.utf8).write(to: photo.appendingPathExtension("xmp"))

        try here.without([Library.tagListFile], canFetch: true) { try here.library.bringUpToDate() }

        let tags = try #require(try here.library.record(of: "旅行/5.jpg")).values.tags
        #expect(Set(tags) == ["私人|大阪", "地點|奈良"])
    }

    /// The settings keep a tag that was made public until every record can change, so until then nobody needs them.
    @Test func needsTheSettingsOnlyWhereTheyChange() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        var here = try remembering(start)
        try here.without([Self.tagFile]) { try here.library.bringUpToDate() }
        let files = try here.files
        let ended: TagPath = "朋友|阿明"
        #expect(try Look(files).restrictedTags.contains(ended))

        try here.without([Self.tagFile, Library.settingsFile]) {
            here.library = try here.open()
            try here.library.bringUpToDate()
        }
        #expect(try here.files == files)
        #expect(here.library.rules.restrictedTags.contains(ended))

        try here.without([Library.settingsFile]) {
            #expect(throws: LibraryError.self) { try here.library.bringUpToDate() }
        }
        #expect(try here.files == files)

        try here.library.bringUpToDate()
        #expect(try !Look(here.files).restrictedTags.contains(ended))
    }

    /// A person changes little, or nothing.
    enum Little: CaseIterable { case name, undo, rating, tag, restOfASave, sameTagList, sameRules, sameTemplate }

    /// The library is up to date, and the drive can fetch none of the files that stay as they are.
    @Test(arguments: Little.allCases) func needsOnlyTheFilesThatItChanges(_ little: Little) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        var whole = try start.copy(to: root.appendingPathComponent("whole"))
        let work = try Self.start(little, in: &whole)
        let before = try whole.files
        try work(&whole.library)
        let done = try whole.files
        let written = Set(done.keys.filter { done[$0] != before[$0] })
        #expect(written == Self.written(by: little))

        var here = try remembering(start)
        let run = try Self.start(little, in: &here)
        // A device does not remember templates.
        let others = before.keys.filter { !written.contains($0) && !$0.contains("/templates/") }
        let files = try here.files
        try here.without(others) { try run(&here.library) }
        #expect(try Look(here.files) == Look(done))
        #expect(try here.files.filter { others.contains($0.key) } == files.filter { others.contains($0.key) })
    }

    private static func written(by little: Little) -> Set<String> {
        switch little {
        case .name: [DeviceFolder.mac.log, Library.tagListFile, tagFile]
        case .undo: [DeviceFolder.mac.log, tagFile]
        case .rating: [DeviceFolder.mac.log, otherTagFile]
        case .tag: [Library.tagListFile]
        case .restOfASave: [tagFile]
        case .sameTagList, .sameRules, .sameTemplate: []
        }
    }

    private static func start(_ little: Little, in here: inout DeviceFolder) throws -> (inout Library) throws -> Void {
        let (tag, rules): (TagPath, _) = ("地點|京都", here.library.rules)
        var tagList = here.library.tagList
        switch little {
        case .name: try tagList.rename(tag, to: "大阪")
        case .undo:
            try here.save(at: 290) { try $0.rename(tag, to: "大阪") }
            let id = try #require(here.library.loggedChanges().last).id
            return { try $0.undo(id, at: at(300)) }
        case .rating: return { try $0.change(["京都/3.jpg"], at: at(300)) { $1.rating = 5 } }
        case .tag: try tagList.addTag("大阪", in: "地點")
        case .restOfASave:
            try tagList.rename(tag, to: "大阪")
            #expect(throws: (any Error).self) {
                try here.lock(tagFile) { try here.library.save(tagList, at: at(300)) }
            }
        case .sameTagList: break
        case .sameRules: return { try $0.save(rules, at: at(300)) }
        case .sameTemplate:
            let template = Template(name: "旅行", tagList: tagList, rules: rules)
            return { try $0.apply(template, replacingRules: true) }
        }
        return { [tagList] in try $0.save(tagList, at: at(300)) }
    }

    /// The device has thrown out the settings and the tag list, and `act` runs when the core is about to write a new log.
    private struct Meanwhile: CloudDrive {
        let act: @Sendable () -> Void
        func isDownloaded(_ url: URL) -> Bool {
            if url.pathExtension == "jsonl", isThere(url) == false { act() }
            return !FilesHad.all.contains { url.path.hasSuffix($0) }
        }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
    }

    /// A save that leaves the settings and the tag list as they are still goes by them. Another program that changes one of
    /// them waits until it is through.
    @Test(arguments: FilesHad.all) func letsNobodyChangeWhatItGoesBy(_ file: String) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        try start.save(at: 280) { try $0.addTag("大阪", in: "地點") }
        try start.library.change(["京都/3.jpg"], at: at(290)) { $1.tags = ["地點|大阪"] }
        // The photo gets another tag, and the tag list is as it was.
        func save(_ library: inout Library) throws {
            var tagList = library.tagList
            try tagList.merge("地點|大阪", into: "地點|京都")
            try tagList.addTag("大阪", in: "地點")
            try library.save(tagList, at: at(24 * 60))
        }
        var whole = try start.copy(to: root.appendingPathComponent("whole"))
        try save(&whole.library)
        let written = try whole.files(otherThanIn: start)
        #expect(written.contains(Self.otherTagFile) && written.isDisjoint(with: FilesHad.all))

        let here = try remembering(start)
        nonisolated(unsafe) var other = try Library.open(here.folder)
        var (rules, tagList) = (other.rules, other.tagList)
        rules.folderRule = "{yyyy}"
        try tagList.addTag("奈良", in: "地點")
        let (isDone, before) = (DispatchSemaphore(value: 0), try here.contents(file))
        let drive = Meanwhile { [rules, tagList] in
            Thread.detachNewThread {
                if file == Library.settingsFile { try? other.save(rules) } else { _ = try? other.save(tagList) }
                isDone.signal()
            }
            #expect(isDone.wait(timeout: .now() + 1) == .timedOut)
            #expect((try? here.contents(file)) == before)
        }
        var library = try Library.open(here.folder, as: here.device, cloudDrive: drive, keptIn: install)

        try save(&library)

        #expect(isDone.wait(timeout: .now() + 20) == .success)
        #expect(try here.contents(file) != before)
        #expect(try library.record(of: "京都/3.jpg")?.values.tags == ["地點|京都"])
    }

    // MARK: - Other versions

    @Test func keepsVersionsThatChangeNothingOfAFileThatIsAway() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let files = [Library.settingsFile, Library.tagListFile, Self.tagFile]
        for file in files { start.drive.keep(try start.contents(file), of: file) }
        var here = try remembering(start)
        let contents = try here.files

        try here.without(files) { try here.library.bringUpToDate() }
        #expect(files.map(here.drive.versions) == [1, 1, 1])
        #expect(try here.files == contents)

        try here.library.bringUpToDate()
        #expect(files.map(here.drive.versions) == [0, 0, 0])
        #expect(try here.files == contents)
    }

    /// The tag file, which cannot change now, has nothing of what hides the photo. The other version has that, and the log
    /// what came after it.
    @Test func showsWhatAVersionAndALogSayOfOnePhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let phone = try start.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        var here = try remembering(start)
        let photo: PhotoPath = "旅行/2.jpg"
        try phone.library.change([photo], at: at(300)) { $1.tags = ["私人|日記"] }
        here.drive.keep(try phone.contents(Self.tagFile), of: Self.tagFile)
        try phone.library.change([photo], at: at(310)) { $1.rating = 5 }
        try here.replace(phone.device.log, with: phone.contents(phone.device.log))

        let report = try await here.without([Self.tagFile]) { try await here.library.refresh() }

        let item = try #require(report.list.items.first { $0.photo == photo })
        #expect(item.record == .values(RecordValues(tags: ["私人|日記"], rating: 5)))
        #expect(here.drive.versions(of: Self.tagFile) == 1)
    }

    /// Another program puts the older file back each time, and the drive the newer one beside it. The change itself was the
    /// first time.
    @Test func leavesAVersionThatItTookInTwice() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var here = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try here.library.bringUpToDate()
        let old = try here.contents(Self.tagFile)
        try here.library.change(["旅行/1.jpg"], at: at(300)) { $1.title = "新" }
        let new = try here.contents(Self.tagFile)
        try here.replace(here.device.log, with: Data())
        func putBack() throws {
            try here.replace(Self.tagFile, with: old)
            here.drive.keep(new, of: Self.tagFile)
        }

        try putBack()
        try here.library.bringUpToDate()
        #expect(try here.contents(Self.tagFile) == new)
        #expect(here.drive.versions(of: Self.tagFile) == 0)

        try putBack()
        try here.library.bringUpToDate()
        #expect(try here.contents(Self.tagFile) == old)
        #expect(here.drive.versions(of: Self.tagFile) == 1)
        #expect(try here.recordsOfAnUpdate()["旅行/1.jpg"] == Look(["旅行/_photocase.json": new]).names["旅行/1.jpg"])

        // Something else has to change as well.
        try here.replace(Self.otherTagFile, with: Data(#"{"records": []}"#.utf8))
        try here.library.bringUpToDate()
        #expect(try here.contents(Self.tagFile) == new)
        #expect(here.drive.versions(of: Self.tagFile) == 0)
    }

    /// The list stays in the cache where the drive cannot fetch it, for whoever opens the library, and so do its thumbnails.
    @Test func keepsTheThumbnailsOfAListThatItCannotReplace() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var here = try remembering(cutOff.libraryThatHasNotHeardOfThePhone(.files))
        try await here.library.refresh()
        let photo = here.folder.appendingPathComponent("旅行/1.jpg")
        let name = Thumbnails.name(of: "旅行/1.jpg", try #require(FileStamp(of: photo)))
        let thumbnail = here.folder.appendingPathComponent(PhotoListCache.thumbnails).appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: thumbnail.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: thumbnail)

        try FileManager.default.removeItem(at: photo)
        for canFetch in [false, true] {
            let before = try here.contents(PhotoListCache.list)
            let report = try await here.without([PhotoListCache.list], canFetch: canFetch) {
                try await here.library.refresh()
            }
            #expect(!report.list.items.contains { $0.photo == "旅行/1.jpg" })
            #expect(try (here.contents(PhotoListCache.list) == before) == !canFetch)
            #expect(FileManager.default.fileExists(atPath: thumbnail.path) == !canFetch)
        }
    }

    /// A photo came with the tag file of the phone, and without its log. The drive could not fetch the list in the cache
    /// then, so only the device's own list has the record, and later the tag file is as it was before.
    @Test func knowsARecordOfAListThatItCouldNotWrite() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let phone = try start.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        let photo: PhotoPath = "旅行/5.jpg"
        try Data(repeating: 1, count: 105).write(to: phone.folder.appendingPathComponent(photo.path))
        try phone.library.change([photo], at: at(300)) { $1.tags = ["私人|日記"] }
        var here = try remembering(start)
        try await here.library.refresh()
        let before = try here.contents(Self.tagFile)
        func record(in report: RefreshReport) -> ItemRecord? { report.list.items.first { $0.photo == photo }?.record }

        try FileManager.default.copyItem(
            at: phone.folder.appendingPathComponent(photo.path), to: here.folder.appendingPathComponent(photo.path))
        try here.replace(Self.tagFile, with: phone.contents(Self.tagFile))
        let report = try await here.without([PhotoListCache.list]) { try await here.library.refresh() }
        #expect(record(in: report) == .values(RecordValues(tags: ["私人|日記"])))

        try here.replace(Self.tagFile, with: before)
        #expect(try record(in: here.library.bringUpToDateWithList()) == .unreadable)
        #expect(try await record(in: here.library.refresh()) == .unreadable)
    }

    /// The list in the cache names a photo without a record. The tag file that makes it private came while the drive could
    /// not fetch that list, and has gone again since. A list that another device wrote meanwhile counts as ever.
    @Test(arguments: [false, true]) func goesOnFromAListThatItCouldNotWrite(isWrittenByAnother: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let photo: PhotoPath = "旅行/5.jpg"
        try Data(repeating: 1, count: 105).write(to: start.folder.appendingPathComponent(photo.path))
        let phone = try start.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        try phone.library.change([photo], at: at(300)) { $1.tags = ["私人|日記"] }
        var here = try remembering(start)
        func record(in list: PhotoList?) -> ItemRecord? { list?.items.first { $0.photo == photo }?.record }
        #expect(try await record(in: here.library.refresh().list) == ItemRecord.none)
        let (list, tags) = (try here.contents(PhotoListCache.list), try here.contents(Self.tagFile))

        try await here.without([PhotoListCache.list]) {
            try here.replace(Self.tagFile, with: phone.contents(Self.tagFile))
            let last = try await here.library.refresh().list
            #expect(record(in: last) == .values(RecordValues(tags: ["私人|日記"])))
            here.library = try here.open()
            #expect(try here.library.photoList() == last)
            try here.replace(Self.tagFile, with: tags)
            #expect(try record(in: here.library.bringUpToDateWithList().list) == .unreadable)
            #expect(try await record(in: here.library.refresh().list) == .unreadable)
        }
        if isWrittenByAnother { try here.replace(PhotoListCache.list, with: list + Data("\n".utf8)) }
        let last = try await here.library.refresh().list
        #expect(record(in: last) == (isWrittenByAnother ? ItemRecord.none : .unreadable))
        #expect(
            try record(in: here.copy(to: root.appendingPathComponent("third")).library.photoList()) == record(in: last))
        // It has replaced the list in the cache now, so that whichever comes there counts.
        try here.replace(PhotoListCache.list, with: list)
        #expect(try record(in: here.library.photoList()) == ItemRecord.none)
    }

    /// A device that opens the library for the first time has no list of its own yet. Another one had refreshed the library
    /// while a tag file made a photo private, which has gone since.
    @Test func goesByTheListOfAnotherDeviceAtFirst() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        let photo: PhotoPath = "旅行/5.jpg"
        try Data(repeating: 1, count: 105).write(to: start.folder.appendingPathComponent(photo.path))
        let phone = try start.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        try phone.library.change([photo], at: at(300)) { $1.tags = ["私人|日記"] }
        let tags = try start.contents(Self.tagFile)
        try start.replace(Self.tagFile, with: phone.contents(Self.tagFile))
        let last = try await start.library.refresh().list
        #expect(last.items.first { $0.photo == photo }?.record == .values(RecordValues(tags: ["私人|日記"])))
        try start.replace(Self.tagFile, with: tags)

        var here = try remembering(start)
        #expect(try here.library.photoList() == start.library.photoList())
        #expect(try await here.library.refresh().list.items.first { $0.photo == photo }?.record == .unreadable)
    }

    /// The drive brings the name of another version of a file after the core has read it, and cannot fetch that any more.
    @Test(arguments: [tagFile, PhotoListCache.list]) func leavesAFileThatComesMeanwhile(_ file: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var here = try remembering(cutOff.libraryThatHasNotHeardOfThePhone(.files))
        if file == PhotoListCache.list {
            try await here.library.refresh()
            try Data(repeating: 1, count: 105).write(to: here.folder.appendingPathComponent("京都/5.jpg"))
        }
        let new = Data(#"{"note": "new"}"#.utf8)
        let (url, drive) = (here.folder.appendingPathComponent(file), here.drive)
        drive.asked.withLock {
            $0 = { asked in
                guard asked == Self.otherTagFile, drive.isDownloaded(url) else { return }
                try? new.write(to: url)
                try? FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
                drive.throwOut([file])
            }
        }
        let other = try here.contents(Self.otherTagFile)

        // Whoever makes the photo list needs every tag file.
        if file == Self.tagFile { try here.library.bringUpToDate() } else { try await here.library.refresh() }

        #expect(!drive.isDownloaded(url))
        drive.asked.withLock { $0 = { _ in } }
        try here.without([]) {}
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try here.contents(file) == new)
        if file == Self.tagFile { #expect(try here.contents(Self.otherTagFile) == other) }
    }

    /// For a moment the drive lists neither the photos nor the list in the cache, and then the photos without their tag file.
    /// What the device knew before that moment counts.
    @Test func knowsTheRecordsFromBeforeARefreshThatFoundNothing() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        // Only the tag file has the record.
        for device in [DeviceFolder.mac, DeviceFolder.phone] { try start.replace(device.log, with: Data()) }
        var here = try remembering(start)
        let photo: PhotoPath = "旅行/1.jpg"
        let values = try #require(try here.library.record(of: photo)).values
        func record(in report: RefreshReport) -> ItemRecord? { report.list.items.first { $0.photo == photo }?.record }
        #expect(try await record(in: here.library.refresh()) == .values(values))

        let away = root.appendingPathComponent("away")
        try FileManager.default.createDirectory(at: away, withIntermediateDirectories: true)
        let places = ["旅行", "京都"].map { (here.folder.appendingPathComponent($0), away.appendingPathComponent($0)) }
        for (place, other) in places { try FileManager.default.moveItem(at: place, to: other) }
        try FileManager.default.removeItem(at: here.folder.appendingPathComponent(PhotoListCache.list))
        let report = try await here.library.refresh()
        #expect(report.list.items.isEmpty)

        for (place, other) in places { try FileManager.default.moveItem(at: other, to: place) }
        try FileManager.default.removeItem(at: here.folder.appendingPathComponent(Self.tagFile))
        let found = try await record(in: here.library.refresh())
        #expect(found == .unreadable)
    }

    /// The drive has the list in the cache away for a moment, and a tag file. The update of the app also knows the records of
    /// the device's own list, and still does where it starts over since another program changes a record meanwhile.
    @Test(arguments: [false, true]) func knowsItsOwnRecordsInTheUpdateOfTheApp(startsOver: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.library.bringUpToDate()
        // Only the tag files have the records.
        for device in [DeviceFolder.mac, DeviceFolder.phone] { try start.replace(device.log, with: Data()) }
        let photo: PhotoPath = "京都/4.jpg"
        let tags = try #require(try start.library.record(of: photo)).values.tags
        let phone = try start.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        try phone.library.change([photo], at: at(300)) { $1.rating = 5 }
        let other = try start.copy(to: root.appendingPathComponent("third"))
        try other.library.change([photo], at: at(200)) { $1.tags.append("地點|京都") }
        let written = try other.contents(Self.otherTagFile)
        var here = try remembering(start)
        try await here.library.refresh()

        for file in [PhotoListCache.list, Self.tagFile] {
            try FileManager.default.removeItem(at: here.folder.appendingPathComponent(file))
        }
        try here.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let file = here.folder.appendingPathComponent(Self.otherTagFile)
        here.drive.whenAsked(for: Self.otherTagFile) { if startsOver, $0 == 1 { try written.write(to: file) } }
        let list = try here.library.bringUpToDateWithList().list

        #expect(list.items.first { $0.photo == "旅行/1.jpg" }?.record == .unreadable)
        let values = try #require(try here.library.record(of: photo)).values
        #expect(values.rating == 5 && values.tags == tags + (startsOver ? ["地點|京都"] : []))
    }

    // MARK: - The copies themselves

    /// An update goes on without one that is not here.
    @Test func remembersNoTemplate() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var here = try remembering(cutOff.libraryThatHasNotHeardOfThePhone(.files))
        let file = Library.templateFile("旅行")
        _ = try here.library.template(named: "旅行")

        try here.without([file]) {
            #expect(throws: LibraryError.self) { _ = try here.library.template(named: "旅行") }
            let report = try here.library.bringUpToDate()
            #expect(report.unreadable == [file])
        }
    }

    /// Its folder cannot be written any more, and a file gets other contents, as long and as old as they were.
    @Test func believesNoCopyThatItCouldNotRenew() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let start = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        try start.replaceNote("", with: "one", in: Self.tagFile)
        let here = try remembering(start)
        let copies = install.appendingPathComponent("library-files")
        let folder = try #require(try FileManager.default.contentsOfDirectory(atPath: copies.path).first)
        let path = copies.appendingPathComponent(folder).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }

        try here.without([Self.tagFile]) { _ = try here.library.record(of: "旅行/1.jpg") }
        try here.replaceNote("one", with: "two", in: Self.tagFile)
        _ = try here.library.record(of: "旅行/1.jpg")
        try here.without([Self.tagFile]) {
            #expect(throws: LibraryError.self) { _ = try here.library.record(of: "旅行/1.jpg") }
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        _ = try here.library.record(of: "旅行/1.jpg")
        try here.without([Self.tagFile]) { _ = try here.library.record(of: "旅行/1.jpg") }
    }

    @Test func believesNoCopyOfAFileThatChangedWhileItWasRead() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("file")
        try Data("one".utf8).write(to: file)
        let (copies, stamp) = (RememberedFiles(of: root, keptIn: install), FileStamp(of: file))
        copies.keep(Data("one".utf8), of: "file", stamp)
        #expect(copies.data(of: "file", at: file) == Data("one".utf8))
        copies.keep(Data("longer".utf8), of: "file", stamp)
        for copies in [copies, RememberedFiles(of: root, keptIn: install)] {
            #expect(copies.data(of: "file", at: file) == nil)
        }
    }

    /// Another device's version of a file can be as long, and only a little later.
    @Test(arguments: [-3, -2, 2, 3]) func believesACopyWithinTwoSeconds(later seconds: Int) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let (file, copies) = (root.appendingPathComponent("file"), RememberedFiles(of: root, keptIn: install))
        for (text, time) in [("one", 100), ("two", 100 + Double(seconds))] {
            try Data(text.utf8).write(to: file)
            let date = Date(timeIntervalSince1970: time)
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
            if text == "one" { copies.keep(Data(text.utf8), of: "file", FileStamp(of: file)) }
        }
        #expect(copies.data(of: "file", at: file) == (abs(seconds) > 2 ? nil : Data("one".utf8)))
    }

    /// A library that is opened by a link, and forgotten by either name, also once both are gone.
    @Test(arguments: [false, true], [false, true]) func forgetsALibraryByEachOfItsNames(isByLink: Bool, isGone: Bool)
        throws
    {
        defer { try? FileManager.default.removeItem(at: root) }
        var other = try cutOff.libraryThatHasNotHeardOfThePhone(.files)
        let real = try other.copy(to: root.appendingPathComponent("real")).folder
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        other.install = install
        _ = try other.open()
        let copies = install.appendingPathComponent("library-files")
        func kept() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: copies.path) }
        let first = try kept()
        for folder in [link, real] { _ = try Library.open(folder, as: other.device, keptIn: install) }
        #expect(try kept().count == 2)

        if isGone { for folder in [link, real] { try FileManager.default.removeItem(at: folder) } }
        try Library.forget(isByLink ? link : real, keptIn: install)
        #expect(try kept() == first)
        try Library.forget(other.folder, keptIn: install)
        #expect(!FileManager.default.fileExists(atPath: copies.path))
    }

    /// The system takes an accent for the same, whether it is written apart from its letter or not.
    @Test func knowsAFileByEachWayToWriteItsName() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        let copies = RememberedFiles(of: root, keptIn: install)
        copies.keep(Data([1]), of: "Cafe\u{301}/_photocase.json", FileStamp(of: file))
        #expect(copies.data(of: "Caf\u{e9}/_photocase.json", at: file) == Data([1]))
        copies.forget(allBut: ["Caf\u{e9}/_photocase.json"])
        #expect(copies.data(of: "Cafe\u{301}/_photocase.json", at: file) == Data([1]))
    }

    /// A library that is still open keeps nothing of itself any more once it was forgotten.
    @Test func keepsNothingOfALibraryThatWasForgotten() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var here = try remembering(cutOff.libraryThatHasNotHeardOfThePhone(.files))
        try Library.forget(here.folder, keptIn: install)
        try here.library.bringUpToDate()
        #expect(try FileManager.default.contentsOfDirectory(atPath: install.path) == [])
    }

    /// Each file that a refresh reads is kept, and a person can remove the library meanwhile.
    @Test func forgetsWhatIsKeptMeanwhile() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("file")
        try Data("one".utf8).write(to: file)
        let (copies, stamp) = (RememberedFiles(of: root, keptIn: install), FileStamp(of: file))
        for number in 0..<500 { copies.keep(Data("one".utf8), of: "\(number)", stamp) }
        let keeping = Task.detached {
            for number in 500... {
                copies.keep(Data("one".utf8), of: "\(number)", stamp)
                if Task.isCancelled { return }
            }
        }
        while copies.data(of: "500", at: file) == nil { try await Task.sleep(for: .milliseconds(1)) }
        let result = Result { try Library.forget(root, keptIn: install) }
        keeping.cancel()
        await keeping.value
        try result.get()
        #expect(try FileManager.default.contentsOfDirectory(atPath: install.path) == [])
    }

    /// An app can be ended while it deletes thousands of copies, and what says whose they are can be gone by then.
    @Test func deletesWhatIsLeftOfADeletionThatWasCutOff() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let here = try remembering(cutOff.libraryThatHasNotHeardOfThePhone(.files))
        let left = install.appendingPathComponent("library-files/gone-1")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data("私人|日記".utf8).write(to: left.appendingPathComponent("one"))
        try Library.forget(here.folder, keptIn: install)
        #expect(try FileManager.default.contentsOfDirectory(atPath: install.path) == [])
    }
}

extension DeviceFolder {
    /// Runs `body` while the device has thrown out these files, and the drive cannot fetch them, or can.
    func without(_ files: [String], canFetch: Bool = false, _ body: () throws -> Void) throws {
        try throwOut(files, canFetch: canFetch)
        defer { try? throwOut([], bringing: files) }
        try body()
    }

    func without<Value>(
        _ files: [String], canFetch: Bool = false, _ body: () async throws -> Value
    ) async throws -> Value {
        try throwOut(files, canFetch: canFetch)
        defer { try? throwOut([], bringing: files) }
        return try await body()
    }

    private func throwOut(_ files: [String], canFetch: Bool = false, bringing others: [String] = []) throws {
        for (file, permissions) in files.map({ ($0, canFetch ? 0o644 : 0o000) }) + others.map({ ($0, 0o644) }) {
            let path = folder.appendingPathComponent(file).path
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
        }
        drive.throwOut(files)
    }

    private static func note(_ text: String) -> String { text.isEmpty ? "" : #""note": "\#(text)", "# }

    /// Puts another note at the start of a file, which the core does not know and keeps, and leaves the file its time.
    fileprivate func replaceNote(_ old: String, with new: String, in file: String) throws {
        try replace(file) { text in
            try #require(text.hasPrefix("{" + Self.note(old)) || text.hasPrefix("{\n  \"note\": \"\(old)\""))
            return "{" + Self.note(new) + text.dropFirst(1 + Self.note(old).count)
        }
    }

    /// Gives a file another text, and leaves it its time.
    fileprivate func replace(_ file: String, _ change: (String) throws -> String) throws {
        let path = folder.appendingPathComponent(file).path
        let time = try #require(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
        let (old, new) = (try contents(file), try change(String(decoding: contents(file), as: UTF8.self)))
        try #require(old != Data(new.utf8))
        try replace(file, with: Data(new.utf8), at: time)
    }

    fileprivate func note(in file: String) throws -> String? {
        let text = String(decoding: try contents(file), as: UTF8.self)
        return ["one", "two"].first { text.contains("\"note\": \"\($0)\"") || text.contains("\"note\":\"\($0)\"") }
    }

    /// The tags of the photos as an update leaves them for a refresh, whether it can write them or not.
    fileprivate func recordsOfAnUpdate(without files: [String] = []) throws -> [String: [TagPath]] {
        var records: [String: [TagPath]] = [:]
        try without(files) {
            var library = library
            let (logs, folders) = (try DeviceLogs(in: library), try PhotoFolders(in: library))
            var known = KnownFiles(folders.files)
            _ = try library.bringUpToDate(logs: logs, folders: folders, files: &known)
            for (path, folder) in folders.folders {
                for (name, stored) in folder.tags.records {
                    records[PhotoPath(folder: path, filename: name).path] = stored.record.values.tags
                }
            }
        }
        return records
    }
}
