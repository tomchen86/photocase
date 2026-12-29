import Foundation
import PhotocaseCore
import Synchronization
import Testing

/// What the core gives of a library while it reads its photos for the first time.
@Suite struct FirstReadingTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    @Test func PHOTOLIST_42_1_givesEachPhotoAsSoonAsItIsRead() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        try folder.image("b.png")
        try folder.image("旅行/c.jpg")
        try folder.fixture("phone.mov", to: "旅行/c.mov")
        try folder.fixture("vp9.mp4", to: "旅行/d.m4v")
        try folder.fixture("nodate.mp4", to: "旅行/d.mp4")
        // Only the reading tells that it is the main file, and what belongs to it.
        try folder.makeLibrary(tags: ["山"], photos: ["旅行/d.mp4": ["山"]])
        let log = EarlyLog()
        var library = try folder.library()

        let list = try await library.refresh(early: { log.add($0) }).list

        #expect(list.paths == ["a.jpg", "b.png", "旅行/c.jpg", "旅行/d.mp4"])
        #expect(log.isInOrder && log.begun.count == 1 && log.found.count == 1)
        let begun = try #require(log.begun.first).report.list
        let found = try #require(log.found.first).report.list
        func names(_ items: [PhotoItem]) -> [[String]] {
            items.map { item in item.files.map { PhotoPath(folder: item.photo.folder, filename: $0).path }.sorted() }
                .sorted { $0[0] < $1[0] }
        }
        #expect(names(begun.items) == names(list.items) && begun.folders == list.folders)
        #expect(begun.items.allSatisfy { $0.contents == .pending })
        // What a file carries is taken in only afterwards.
        #expect(begun["a.jpg"]?.record == ItemRecord.none)
        #expect(found.items.count == 4)
        for item in found.items { #expect(item == list[item.photo.path]) }
        #expect(found["a.jpg"]?.record == .values(carriedByTaggedFiles))
        #expect(log.found.first?.library.tagList.tags == library.tagList.tags)
        #expect(sorted(log.read) == list.paths)
        for var item in log.read {
            let last = try #require(list[item.photo.path])
            if item.photo.path == "a.jpg" { item.record = last.record }
            #expect(item == last)
        }
        // The thumbnail can be asked for at once.
        #expect(log.read.allSatisfy { library.thumbnail(of: $0) == list[$0.photo.path].flatMap(library.thumbnail) })
    }

    /// A Mac watches the files, and gives the same.
    @Test func PHOTOLIST_42_1_givesThePhotosOfAWatchedLibrary() async throws {
        try folder.image("a.png")
        let log = EarlyLog()

        let watch = WatchLog(try folder.library(), early: { log.add($0) })
        #expect(try await watch.wait { !$0.refreshes.isEmpty })

        #expect(log.isInOrder && log.begun.count == 1 && log.found.count == 1 && sorted(log.read) == ["a.png"])
    }

    @Test func PHOTOLIST_42_1_readsTheNewestPhotosFirst() async throws {
        let newestFirst = (0..<130).shuffled().map { PhotoPath("\($0 % 7)/\($0).png") }
        for (days, photo) in newestFirst.enumerated() {
            try folder.image(photo.path, modified: at("08:00").addingTimeInterval(TimeInterval(-86_400 * days)))
        }
        let log = EarlyLog()
        // It is among those that are read after the update, which takes in what it carries.
        let old = "old.jpg"
        try folder.fixture("tagged.jpg", to: old)
        try FileManager.default.setAttributes(
            [.modificationDate: at("08:00").addingTimeInterval(-86_400 * 200)],
            ofItemAtPath: folder.url.appendingPathComponent(old).path)
        var library = try folder.library()

        let progress = ProgressLog()
        let list = try await library.refresh(progress: { progress.add($0) }, early: { log.add($0) }).list

        #expect(progress.steps == (0...131).map { RefreshProgress(done: $0, total: 131) })
        // Several are read at the same time, and the first one to begin need not be the first one to end.
        let atOnce = 2 * ProcessInfo.processInfo.activeProcessorCount
        #expect(log.isInOrder && log.read.count == 131)
        #expect(log.read.last { $0.photo.path == old }?.record == .values(carriedByTaggedFiles))
        for item in log.read { #expect(item == list[item.photo.path]) }
        for (place, item) in log.read.enumerated() where item.photo.path != old {
            let wanted = try #require(newestFirst.firstIndex(of: item.photo))
            #expect(wanted <= place + atOnce, "\(item.photo) came as number \(place), and not \(wanted)")
        }
    }

    @Test(arguments: [false, true])
    func PHOTOLIST_42_1_givesNoPhotoOfALibraryThatRestrictsATag(onlyInALog: Bool) async throws {
        try folder.image("a.png")
        try folder.image("b.png")
        if onlyInALog {
            try folder.writeLog(
                iPhone,
                [
                    logLine(
                        id: "r1", time: at("09:00"), [],
                        restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
                ])
        } else {
            try folder.write(#"{"restrictedTags": ["私人"]}"#, to: settingsFile)
        }
        let log = EarlyLog()
        var library = try folder.library()

        let list = try await library.refresh(early: { log.add($0) }).list

        #expect(library.rules.restrictedTags == ["私人"] && list.items.count == 2)
        #expect(log.isEmpty)
    }

    /// The log of another device comes as soon as the first list is given.
    @Test func PHOTOLIST_42_1_givesNoMorePhotosOnceALogRestrictsATag() async throws {
        for number in 0..<120 { try folder.image("\(number).png") }
        let line = logLine(
            id: "r1", time: at("09:00"), [],
            restrictedTags: loggedRestricted(changed: at("09:00"), added: ["私人"]))
        let (log, folder) = (EarlyLog(), folder)
        var library = try folder.library()

        let list = try await library.refresh(early: {
            log.add($0)
            if case .begun = $0 { #expect(throws: Never.self) { try folder.writeLog(iPhone, [line]) } }
        }).list

        #expect(library.rules.restrictedTags == ["私人"] && list.items.count == 120)
        #expect(log.begun.count == 1 && log.found.isEmpty && log.read.count == 100)
    }

    @Test func PHOTOLIST_42_1_givesNoPhotoWhereThereIsAList() async throws {
        try folder.image("a.png")
        try await folder.refresh(as: macBook)
        try folder.image("b.png")
        let log = EarlyLog()
        var library = try folder.library(as: iPhone)

        #expect(try await library.refresh(early: { log.add($0) }).list.items.count == 2)

        #expect(log.isEmpty)
    }

    @Test func PHOTOLIST_42_1_makesNoThumbnailAgainAfterARefreshThatWasCutOff() async throws {
        for number in 0..<40 { try folder.image("\(number).png") }
        let (log, goesOn) = (EarlyLog(), DispatchSemaphore(value: 0))
        let library = try folder.library()
        let refresh = Task {
            var library = library
            try await library.refresh(early: {
                log.add($0)
                // It is cancelled here, so that it cannot come to its end before.
                if log.read.count == 1 { _ = goesOn.wait(timeout: .now() + 60) }
            })
        }
        for _ in 0..<2000 where log.read.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!log.read.isEmpty, "the core gives no item while it reads")
        refresh.cancel()
        goesOn.signal()
        await #expect(throws: CancellationError.self) { try await refresh.value }
        let before = folder.cacheState
        #expect(!before.isEmpty && before.count < 40)

        let again = EarlyLog()
        var opened = try folder.library()
        let list = try await opened.refresh(early: { again.add($0) }).list

        #expect(again.isInOrder && sorted(again.read) == list.paths && list.items.count == 40)
        #expect(folder.cacheState.filter { before.keys.contains($0.key) } == before)
        #expect(list.items.allSatisfy { opened.thumbnail(of: $0) != nil })
    }
}
