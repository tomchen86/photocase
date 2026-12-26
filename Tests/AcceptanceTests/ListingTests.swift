import Foundation
import PhotocaseCore
import Testing

/// What an agent is shown of the items that need organizing.
@Suite struct ListingTests {
    let folder: TestFolder
    /// Stands in for the tool's folder in this Mac's caches.
    let cache: TestFolder
    let drive: TestCloudDrive

    init() throws {
        folder = try TestFolder()
        cache = try TestFolder()
        drive = TestCloudDrive(folder)
    }

    func list(
        _ part: LibraryPart, restricted: RestrictedPhotos = .placesOnly, previews: Bool = true,
        places: TestPlaces? = nil
    ) async throws -> [ListedItem] {
        var library = try folder.library(in: drive)
        return try await library.list(
            part, restricted: restricted, previews: previews, places: places, cache: cache.url,
            patience: .milliseconds(300))
    }

    /// When the files that state no date were last modified.
    let modified = utc("2026-03-05T20:15:30.000Z")

    // MARK: - Which items

    @Test(arguments: [
        (LibraryPart.unfiled, ["a.png", "b.png"]),
        (.untagged(in: ""), ["a.png", "b.png", "旅行/京都/d.png", "旅行記/e.png"]),
        (.untagged(in: "旅行"), ["旅行/京都/d.png"]),
        (.path("旅行"), ["旅行/c.png", "旅行/京都/d.png"]),
        (.path("旅行/c.png"), ["旅行/c.png"]),
    ])
    func ORGANIZE_15_1_listsAPartOfTheLibrary(part: LibraryPart, paths: [String]) async throws {
        for path in ["b.png", "a.png", "旅行/c.png", "旅行/京都/d.png", "旅行記/e.png"] {
            try folder.image(path)
        }
        try folder.library().set("旅行/c.png", at: at("09:00")) { $0.tags = ["地點|京都"] }
        try folder.library().set("旅行/京都/d.png", at: at("09:00")) { $0.title = "清水寺" }

        let items = try await list(part, previews: false)

        #expect(items.map(\.photo.path) == paths)
    }

    /// A package is no folder of the library.
    @Test(arguments: ["大阪", "相片圖庫.photoslibrary"])
    func ORGANIZE_15_1_refusesAPathThatIsNotThere(path: String) async throws {
        try folder.image("旅行/c.png")
        try folder.image("相片圖庫.photoslibrary/1.jpg")

        await #expect(throws: LibraryPathError.nothingThere(path)) { try await list(.path(path)) }
    }

    // MARK: - What is said about an item

    @Test func ORGANIZE_16_1_saysWhatIsKnownOfAnItem() async throws {
        try folder.fixture("phone.mov", to: "phone.mov")
        try folder.image("聊天.png", modified: modified)
        try folder.library().set("phone.mov", at: at("09:00")) { $0.tags = ["地點|東京"] }

        let items = try await list(.unfiled)

        #expect(items.map(\.photo) == ["phone.mov", "聊天.png"])
        #expect(items.allSatisfy { $0.isDownloaded && !$0.isRestricted })
        let video = try #require(items.first?.details).item
        #expect(video.taken == DateTaken(time: local(23, 30, 0), source: .photo))
        #expect(abs((video.place?.latitude ?? 0) - 35.6586) < 0.0001)
        #expect(abs((video.place?.longitude ?? 0) - 139.7454) < 0.0001)
        #expect(video.camera == "Apple iPhone 15 Pro")
        #expect(video.record == .values(RecordValues(tags: ["地點|東京"])))
        let picture = try #require(items.last?.details).item
        #expect(picture.taken == DateTaken(time: onThisDevice(modified), source: .file))
        #expect(picture.place == nil && picture.camera == nil)
        #expect(picture.record == ItemRecord.none)
    }

    // MARK: - Files that are not downloaded

    @Test func ORGANIZE_18_1_fetchesTheMainFileAndNoOther() async throws {
        try folder.fixture("tagged.jpg", to: "a.jpg")
        try folder.setModified("a.jpg", modified)
        try folder.fixture("phone.mov", to: "a.mov")
        try folder.image("旅行/b.jpg")
        let all: Set = ["a.jpg", "a.mov", "旅行/b.jpg"]
        drive.setNotDownloaded(all, arriving: all)

        let items = try await list(.unfiled)

        #expect(drive.downloads == ["a.jpg"])
        #expect(items.count == 1)
        #expect(items.map(\.isDownloaded) == [true])
        let details = try #require(items.first?.details)
        #expect(details.item.taken == DateTaken(time: onThisDevice(modified), source: .file))
        #expect(details.item.record == .values(carriedByTaggedFiles))
        #expect(details.preview.file != nil)
    }

    @Test func ORGANIZE_18_1_saysWhichFilesDidNotArrive() async throws {
        try folder.image("a.jpg", stating: Stated(original: "2026:08:14 23:30:05"))
        try folder.image("b.jpg")
        try folder.library().set("a.jpg", at: at("09:00")) { $0.rating = 4 }
        drive.setNotDownloaded(["a.jpg", "b.jpg"], arriving: ["b.jpg"])

        let items = try await list(.unfiled)

        #expect(Set(drive.downloads) == ["a.jpg", "b.jpg"])
        #expect(items.map(\.photo) == ["a.jpg", "b.jpg"])
        #expect(items.map(\.isDownloaded) == [false, true])
        let missing = try #require(items.first?.details)
        #expect(missing.preview == .notDownloaded)
        #expect(missing.item.record == .values(RecordValues(rating: 4)))
        #expect(missing.item.taken == nil)
        #expect(items.last?.details?.preview.file != nil)
    }

    @Test func ORGANIZE_18_1_keepsWhatWasReadBefore() async throws {
        try folder.image("a.jpg", stating: Stated(original: "2026:08:14 23:30:05"))
        try await folder.refresh()
        drive.setNotDownloaded(["a.jpg"])

        let items = try await list(.unfiled)

        #expect(drive.downloads == ["a.jpg"])
        #expect(items.map(\.isDownloaded) == [false])
        #expect(items.first?.details?.preview == .notDownloaded)
        #expect(items.first?.details?.item.taken == DateTaken(time: local(23, 30, 5), source: .photo))
    }

    @Test func ORGANIZE_18_1_fetchesNothingWithoutPreviews() async throws {
        try folder.image("a.jpg")
        drive.setNotDownloaded(["a.jpg"], arriving: ["a.jpg"])

        let items = try await list(.unfiled, previews: false)

        #expect(items.map(\.isDownloaded) == [false])
        #expect(drive.downloads == [])
    }

    // MARK: - Restricted photos

    /// Photos of which the first four are restricted.
    func addRestrictedPhotos() throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級", "私人"] }
        for path in ["a.png", "b.png", "c.jpg", "壞/d.png", "e.png", "f.png"] {
            try folder.image(path)
        }
        try folder.fixture("plain.jpg", to: "c.CR2")
        for (path, tag) in [("a.png", "分级|限制级"), ("b.png", "私人|小明"), ("c.CR2", "分級|限制級"), ("f.png", "分級|全年齡")] {
            try folder.library().set(PhotoPath(path), at: at("09:00")) { $0.tags = [TagPath(tag)] }
        }
        try folder.write("not json", to: "壞/_photocase.json")
    }

    @Test func ORGANIZE_19_1_saysOnlyWhereARestrictedPhotoIsUnlessAsked() async throws {
        try addRestrictedPhotos()

        let items = try await list(.path(""))
        // A picture of a restricted photo that is made and not named could still be opened.
        let made = cache.contents.filter {
            (try? Data(contentsOf: cache.url.appendingPathComponent($0)))?.starts(with: [0xFF, 0xD8]) == true
        }.count
        let all = try await list(.path(""), restricted: .everything)

        let restricted: Set = ["a.png", "b.png", "c.jpg", "壞/d.png"]
        #expect(items.count == 6 && items.allSatisfy(\.isDownloaded))
        #expect(Set(items.filter(\.isRestricted).map(\.photo.path)) == restricted)
        #expect(Set(items.filter { $0.details == nil }.map(\.photo.path)) == restricted)
        #expect(Set(items.filter { $0.details?.preview.file != nil }.map(\.photo.path)) == ["e.png", "f.png"])
        #expect(made == 2)
        #expect(Set(all.filter(\.isRestricted).map(\.photo.path)) == restricted)
        #expect(all.filter { $0.details?.preview.file != nil }.count == 6)
        let first = try #require(all.first { $0.photo == "a.png" }?.details)
        #expect(first.item.record == .values(RecordValues(tags: ["分级|限制级"])))
    }

    @Test func ORGANIZE_19_1_restrictsAPhotoWhoseXMPFileTheDriveCannotFetch() async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.png")
        try folder.write(exiftoolXMP(Carried(rating: "2")), to: "a.xmp")
        drive.setNotDownloaded(["a.xmp"])
        try folder.setReadable("a.xmp", false)

        let waiting = try await list(.unfiled)
        #expect(waiting == [ListedItem(photo: "a.png", isRestricted: true, isDownloaded: true)])

        drive.setNotDownloaded([])
        try folder.setReadable("a.xmp", true)
        let items = try await list(.unfiled)
        #expect(items.map(\.isRestricted) == [false])
        #expect(items.first?.details?.preview.file != nil)
    }

    @Test func ORGANIZE_19_1_restrictsNothingWhereNoTagIsRestricted() async throws {
        try folder.image("壞/d.png")
        try folder.write("not json", to: "壞/_photocase.json")

        let items = try await list(.path("壞"))

        #expect(items.map(\.isRestricted) == [false])
        #expect(items.first?.details?.preview.file != nil)
    }

    @Test func ORGANIZE_19_1_restrictsAPhotoByTheTagsThatItCarries() async throws {
        try folder.setRules { $0.restrictedTags = ["角色|原神"] }
        try folder.fixture("tagged.jpg", to: "tagged.jpg")
        drive.setNotDownloaded(["tagged.jpg"], arriving: ["tagged.jpg"])

        for hasArrived in [true, false] {
            let items = try await list(.unfiled)
            #expect(items == [ListedItem(photo: "tagged.jpg", isRestricted: true, isDownloaded: hasArrived)])
            #expect(try folder.allValues() == ["tagged.jpg": carriedByTaggedFiles])
            // The second time, its record says so before anybody asks for the file.
            #expect(drive.downloads == ["tagged.jpg"])
            drive.setNotDownloaded(["tagged.jpg"])
        }
    }

    /// Only the tag file says that the photo is private, and it is gone. The last photo list knew it. `isListed` is whether the
    /// library is listed, and so refreshed, each time before a plan is made for the photo.
    @Test(arguments: [false, true])
    func ORGANIZE_19_1_saysNothingOfAPhotoWhoseRecordIsLost(isListed: Bool) async throws {
        try folder.nameBy("{keywords}")
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        let size = try folder.image("旅行/a.png")
        let secret: [String: Any] = ["tags": ["分級|限制級"], "title": "秘密"]
        try folder.writeTagFile(in: "旅行", [written("a.png", size: size, changed: at("08:00"), secret)])
        try await folder.refresh()
        try folder.remove("旅行/_photocase.json")
        /// Expects that a listing says only where the photo is, and that it is private.
        func expectListed(_ photo: PhotoPath, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            #expect(
                try await list(.path("")) == [ListedItem(photo: photo, isRestricted: true, isDownloaded: true)],
                sourceLocation: sourceLocation)
        }
        /// Expects that a dry run says no more, and that no plan gives the photo a value.
        func expectPrivate(_ photo: PhotoPath, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            if isListed { try await expectListed(photo, sourceLocation: sourceLocation) }
            let preview = try await folder.dryRun([["path": photo.path, "folder": "大阪"]])
            #expect(preview.items.map(\.isRestricted) == [true], sourceLocation: sourceLocation)
            #expect(preview.items.map(\.before) == [nil], sourceLocation: sourceLocation)
            #expect(preview.items.map(\.after) == [nil], sourceLocation: sourceLocation)
            let to = preview.items.flatMap(\.files).map(\.to.path)
            #expect(to == ["大阪/" + photo.filename], sourceLocation: sourceLocation)
            let rating: [[String: Any]] = [["path": photo.path, "rating": 5]]
            for isDry in [true, false] {
                let error = await #expect(throws: PlanError.self, sourceLocation: sourceLocation) {
                    if isDry { _ = try await folder.dryRun(rating) } else { try await folder.organize(rating) }
                }
                let mistakes = error?.mistakes ?? []
                #expect(Set(mistakes.map(\.field)) == ["path", "rating"], sourceLocation: sourceLocation)
                #expect(
                    mistakes.first { $0.field == "rating" }?.explanation.contains("--restricted") == true,
                    sourceLocation: sourceLocation)
                #expect(mistakes.allSatisfy { !$0.explanation.contains("秘密") }, sourceLocation: sourceLocation)
            }
        }

        try await expectPrivate("旅行/a.png")
        let plan = [["path": "旅行/a.png", "folder": "京都", "keywords": "海邊"]]
        let run = try #require(try await folder.organize(plan).run)
        try await expectPrivate("京都/海邊.png")
        try folder.undo(run.id)
        try await expectPrivate("旅行/a.png")

        try await expectListed("旅行/a.png")
        let asked = try await list(.path(""), restricted: .everything)
        #expect(asked.map(\.isRestricted) == [true])
        #expect(asked.first?.details?.item.record == .unreadable)
    }

    @Test func ORGANIZE_19_1_saysOnlyWhereACopyOfARestrictedPhotoIs() async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.png")
        try folder.copy("a.png", to: "b.png")
        try folder.library().set("a.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        try folder.library().set("b.png", at: at("09:01")) { $0.title = "清水寺" }
        let rating: [[String: Any]] = [["path": "b.png", "rating": 5]]

        let items = try await list(.path(""))
        #expect(items == ["a.png", "b.png"].map { ListedItem(photo: $0, isRestricted: true, isDownloaded: true) })
        let preview = try await folder.dryRun([["path": "b.png", "folder": "旅行"]])
        #expect(preview.items.map(\.isRestricted) == [true])
        #expect(preview.items.map(\.before) == [nil] && preview.items.map(\.after) == [nil])
        #expect(preview.items.flatMap(\.files).map(\.to) == ["旅行/b.png"])
        let error = await #expect(throws: PlanError.self) { try await folder.dryRun(rating) }
        #expect(error?.mistakes.map(\.field) == ["rating"])

        try folder.library().set("b.png", at: at("09:02")) { $0.isNotRestricted = true }

        let after = try await list(.path(""))
        #expect(after.map(\.isRestricted) == [true, false])
        #expect(after.last?.details?.preview.file != nil)
        try await folder.organize(rating)
        #expect(
            try folder.allValues()["b.png"] == RecordValues(title: "清水寺", rating: 5, isNotRestricted: true))
    }

    /// What could be the file of a record whose photo is missing: two photos, or the raws beside two photos.
    enum Waiting: Sendable, CaseIterable { case photos, raws, photosOfARecordThatIsNotRestricted }

    @Test(arguments: Waiting.allCases)
    func ORGANIZE_19_1_saysNothingOfFilesThatCouldBeAPrivatePhoto(waiting: Waiting) async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        let main = waiting == .raws ? "jpg" : "png"
        let missing = waiting == .raws ? "CR2" : "png"
        if waiting == .raws {
            try folder.image("旅行/a.jpg")
            try folder.image("旅行/b.jpg", .blue)
            try folder.fixture("plain.jpg", to: "旅行/a.CR2")
        } else {
            try folder.image("旅行/a.png")
        }
        try folder.setModified("旅行/a." + missing, at("07:00"))
        try folder.copy("旅行/a." + missing, to: "旅行/b." + missing)
        let size = try #require(folder.data("旅行/a." + missing)).count
        let tag = waiting == .photosOfARecordThatIsNotRestricted ? "地點|京都" : "分級|限制級"
        let values: [String: Any] = ["tags": [tag], "title": "秘密", "modified": stamp(at("07:00"))]
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001." + missing, size: size, changed: at("08:00"), values)])
        let (first, second) = (PhotoPath("旅行/a." + main), PhotoPath("旅行/b." + main))
        drive.setNotDownloaded([second.path])

        let items = try await list(.path(""))
        if waiting == .photosOfARecordThatIsNotRestricted {
            #expect(items.map(\.isRestricted) == [false, false])
            return
        }
        #expect(
            items == [
                ListedItem(photo: first, isRestricted: true, isDownloaded: true),
                ListedItem(photo: second, isRestricted: true, isDownloaded: false),
            ])
        #expect(drive.downloads == [])

        let asked = try await list(.path(""), restricted: .everything)
        #expect(asked.map(\.photo) == [first, second] && asked.map(\.isRestricted) == [true, true])
        #expect(asked.map(\.details?.item.record) == [ItemRecord.none, ItemRecord.none])
        #expect(asked.first?.details?.preview.file != nil)
    }

    // MARK: - The names of places

    /// Photos of three places, two of them within a few steps, and one that states no place.
    func addPlaces() throws {
        try folder.image("a.jpg", stating: Stated(place: (35.6586, "N", 139.7454, "E")))
        try folder.image("b.jpg", stating: Stated(place: (35.65861, "N", 139.74539, "E")))
        try folder.image("c.jpg", stating: Stated(place: (25.0336, "N", 121.5646, "E")))
        try folder.image("d.jpg")
    }

    let names = ["35.659, 139.745", "35.659, 139.745", "25.034, 121.565", nil]

    @Test func ORGANIZE_20_1_asksOnceForAPlace() async throws {
        try addPlaces()
        let places = TestPlaces()

        for _ in 1...2 {
            let items = try await list(.unfiled, places: places)
            #expect(items.map(\.details?.placeName) == names)
        }

        #expect(places.asked.count == 2)
        #expect(Set(places.asked.map(TestPlaces.text)) == ["35.659, 139.745", "25.034, 121.565"])
        // Nothing but these three decimals is handed out.
        #expect(places.asked.allSatisfy { abs($0.latitude * 1000 - ($0.latitude * 1000).rounded()) < 0.000001 })
        #expect(places.asked.allSatisfy { abs($0.longitude * 1000 - ($0.longitude * 1000).rounded()) < 0.000001 })
        #expect(folder.contents.allSatisfy { folder.text($0)?.contains("35.659, 139.745") != true })
    }

    @Test func ORGANIZE_20_1_listsWithoutNamesWhereTheServiceFails() async throws {
        try addPlaces()
        try folder.image("b.jpg", stating: Stated(place: (34.9949, "N", 135.785, "E")))
        let places = TestPlaces()
        places.setFailing(true)

        let without = try await list(.unfiled, places: places)

        #expect(without.map(\.details?.placeName) == [nil, nil, nil, nil])
        #expect(without.compactMap(\.details?.item.place).count == 3)
        #expect(places.asked.count == 1)
        places.setFailing(false)
        let with = try await list(.unfiled, places: places)
        #expect(with.map(\.details?.placeName) == ["35.659, 139.745", "34.995, 135.785", "25.034, 121.565", nil])
    }

    @Test func ORGANIZE_20_1_asksForNoNameOfWhereARestrictedPhotoWasTaken() async throws {
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.image("a.jpg", stating: Stated(place: (35.6586, "N", 139.7454, "E")))
        try folder.library().set("a.jpg", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        let places = TestPlaces()

        #expect(try await list(.unfiled, places: places).map(\.isRestricted) == [true])
        #expect(places.asked.isEmpty)
        let asked = try await list(.unfiled, restricted: .everything, places: places)
        #expect(asked.map(\.details?.placeName) == ["35.659, 139.745"])
    }

    @Test func ORGANIZE_20_1_asksForNoNameWhereNamesAreTurnedOff() async throws {
        try addPlaces()

        let items = try await list(.unfiled, places: nil)

        #expect(items.compactMap(\.details?.item.place).count == 3)
        #expect(items.allSatisfy { $0.details?.placeName == nil })
    }
}

/// Stands in for the maps service. The name of a place is its coordinates.
final class TestPlaces: PlaceNames, @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [Coordinates] = []
    private var isFailing = false

    /// What the service was asked, in order.
    var asked: [Coordinates] {
        lock.withLock { kept }
    }

    func setFailing(_ fails: Bool) {
        lock.withLock { isFailing = fails }
    }

    func name(of place: Coordinates) async throws -> String? {
        let fails = lock.withLock {
            kept.append(place)
            return isFailing
        }
        if fails { throw URLError(.notConnectedToInternet) }
        return Self.text(place)
    }

    static func text(_ place: Coordinates) -> String {
        String(format: "%.3f, %.3f", place.latitude, place.longitude)
    }
}

extension Preview {
    /// The JPEG file, or nil where there is none.
    var file: URL? {
        if case .file(let file) = self { file } else { nil }
    }
}
