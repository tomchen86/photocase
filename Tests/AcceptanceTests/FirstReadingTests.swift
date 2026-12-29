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
        #expect(log.beginsWithTheList)
        let found = try #require(log.found.first).report.list
        func names(_ items: [PhotoItem]) -> [[String]] {
            items.map { item in item.files.map { PhotoPath(folder: item.photo.folder, filename: $0).path }.sorted() }
                .sorted { $0[0] < $1[0] }
        }
        #expect(names(found.items) == names(list.items) && found.folders == list.folders)
        #expect(found.items.allSatisfy { $0.contents == .pending })
        #expect(found["a.jpg"]?.record == .values(carriedByTaggedFiles))
        #expect(log.found.first?.library.tagList.tags == library.tagList.tags)
        #expect(sorted(log.read) == list.paths)
        for item in log.read { #expect(item == list[item.photo.path]) }
        // The thumbnail can be asked for at once.
        #expect(log.read.allSatisfy { library.thumbnail(of: $0) == list[$0.photo.path].flatMap(library.thumbnail) })
    }

    /// A Mac watches the files, and gives the same.
    @Test func PHOTOLIST_42_1_givesThePhotosOfAWatchedLibrary() async throws {
        try folder.image("a.png")
        let log = EarlyLog()

        let watch = WatchLog(try folder.library(), early: { log.add($0) })
        #expect(try await watch.wait { !$0.refreshes.isEmpty })

        #expect(log.beginsWithTheList && log.found.count == 1 && sorted(log.read) == ["a.png"])
    }

    @Test func PHOTOLIST_42_1_readsTheNewestPhotosFirst() async throws {
        let newestFirst = (0..<60).shuffled().map { PhotoPath("\($0 % 7)/\($0).png") }
        for (days, photo) in newestFirst.enumerated() {
            try folder.image(photo.path, modified: at("08:00").addingTimeInterval(TimeInterval(-86_400 * days)))
        }
        let log = EarlyLog()
        var library = try folder.library()

        try await library.refresh(early: { log.add($0) })

        // Several are read at the same time, and the first one to begin need not be the first one to end.
        let atOnce = 2 * ProcessInfo.processInfo.activeProcessorCount
        #expect(log.read.count == 60)
        for (place, item) in log.read.enumerated() {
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

        #expect(again.beginsWithTheList && sorted(again.read) == list.paths && list.items.count == 40)
        #expect(folder.cacheState.filter { before.keys.contains($0.key) } == before)
        #expect(list.items.allSatisfy { opened.thumbnail(of: $0) != nil })
    }
}
