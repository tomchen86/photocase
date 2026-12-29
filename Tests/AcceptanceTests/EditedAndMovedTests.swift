import Foundation
import PhotocaseCore
import Testing

/// A photo that another program changed, and that was then moved or renamed before anybody brought the library up to date.
@Suite struct EditedAndMovedTests {
    let folder: TestFolder
    /// Where the app keeps its own data on this device.
    let install: TestFolder
    let restricted: TagPath = "分級|限制級"
    let values = RecordValues(tags: ["分級|限制級", "地點|京都"], title: "清水寺", rating: 4)
    let shot = utc("2026-08-14T15:30:05.000Z")
    let now = Date()
    let day: TimeInterval = 86_400

    init() throws {
        folder = try TestFolder()
        install = try TestFolder()
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
    }

    /// Writes a photo that states the second in which it was taken, or, with nil, no time at all. Its file has another size
    /// with another width.
    private func photo(_ path: String, second: Int? = 5, width: Int = 80, modified: Date? = nil) throws {
        let taken = second.map { "2026:08:14 15:30:0\($0)" }
        try folder.image(path, width: width, stating: Stated(original: taken), modified: modified)
    }

    /// Writes a photo as a camera or a download leaves it, and gives it a record.
    private func photo(_ path: PhotoPath, second: Int? = 5, with values: RecordValues) throws {
        try photo(path.path, second: second, modified: shot)
        try folder.library().set(path, at: at("09:00")) { $0 = values }
    }

    /// Crops a photo in another program, a moment ago, and moves it or gives it another name in Finder.
    private func crop(_ path: String, second: Int? = 5, andMoveTo newPath: String, modified: Date? = nil) throws {
        try photo(path, second: second, width: 40, modified: modified)
        try folder.move(path, to: newPath)
    }

    /// What each item looks like, once the library is refreshed.
    private func looks(
        as device: Device = macBook, in drive: TestCloudDrive? = nil, after days: Double = 0
    ) async throws -> [String: [LookAlike]] {
        let list = try await folder.refresh(as: device, in: drive, at: now + days * day).list
        let items = list.items.filter { !$0.lookAlikes.isEmpty }
        return Dictionary(uniqueKeysWithValues: items.map { ($0.photo.path, $0.lookAlikes) })
    }

    /// Refreshes the library as the app does, which keeps on this device what its last refresh gave.
    private func refreshInApp(after days: Double = 0) async throws -> [PhotoItem] {
        var library = try Library.open(folder.url, as: macBook, keptIn: install.url)
        return try await library.refresh(at: now + days * day).list.items
    }

    /// What another device knew when it made its photo list: it never had the photo where it was, as with an older app, it has not
    /// heard of the move, it has the photo at its new place and has not downloaded it, or the drive has only taken the old one away.
    enum Other: CaseIterable {
        case neverHadIt, hasItWhereItWas, hasNotReadIt, sawItGo
    }

    /// Refreshes the library here, crops the photo and moves it, and lets the photo list of another device take the place of this
    /// one's, which comes from that day, or, where that device has not heard of the move, from three days later.
    private func crop(_ path: String, andMoveTo newPath: String, thenTakeListOf other: Other) async throws {
        _ = try await refreshInApp()
        let there = try folder.copyOfLibrary()
        try crop(path, andMoveTo: newPath)
        let list = try folder.photoListFile()
        switch other {
        case .neverHadIt:
            try folder.remove(list)
            try await folder.refresh(as: iPhone, at: now)
        case .hasNotReadIt:
            let drive = TestCloudDrive(folder)
            drive.setNotDownloaded([newPath])
            try await folder.refresh(as: iPhone, in: drive, at: now)
        case .hasItWhereItWas:
            try there.image("家/c.png")
            try await there.refresh(as: iPhone, at: now + 3 * day)
            try takeList(of: there)
        case .sawItGo:
            try there.image("家/c.png")
            try there.remove(path)
            try await there.refresh(as: iPhone, at: now)
            try takeList(of: there)
        }
    }

    /// The photo list of another copy of the library takes the place of this one's, as a drive brings it.
    private func takeList(of there: TestFolder) throws {
        let list = try there.photoListFile()
        try #require(there.data(list)).write(to: folder.url.appendingPathComponent(list))
    }

    // MARK: - The record that follows by itself

    @Test(arguments: [true, false])
    func RECORDS_63_1_givesTheRecordToAPhotoThatWasCroppedAndMoved(isRestricted: Bool) async throws {
        var values = values
        if !isRestricted { values.tags = ["地點|京都"] }
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")

        let list = try await folder.refresh().list

        #expect(list.items.map(\.record) == [.values(values)])
        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
        let record = folder.writtenRecord("旅行/IMG_0001.jpg")
        #expect(number(record, "size") == folder.data("旅行/IMG_0001.jpg")?.count)
        #expect(textValue(record, "changed") == stamp(at("09:00")))
        let files = folder.files(under: "")
        #expect(try await folder.refresh().list == list)
        #expect(folder.files(under: "") == files)
    }

    /// Each has only the photo as it is now, and what the library held before.
    @Test func RECORDS_63_1_isTheSameOnEachDevice() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")
        let other = try folder.copyOfLibrary()

        try await folder.refresh(as: macBook)
        try await other.refresh(as: iPhone)

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
        #expect(folder.tagFiles.sorted() == other.tagFiles.sorted())
        for file in folder.tagFiles { #expect(folder.data(file) == other.data(file), "\(file)") }
    }

    @Test(arguments: Other.allCases)
    func RECORDS_63_1_goesByWhatThisDeviceKnew(_ other: Other) async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg", thenTakeListOf: other)
        #expect(try folder.allValues() == ["匯入/IMG_0001.jpg": values])

        _ = try await refreshInApp(after: 3)

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
    }

    /// The photo has its record again, so the video or the raw that was beside it must not make that record count as lost.
    @Test(arguments: ["MOV", "CR2"], [true, false])
    func PHOTOLIST_37_3_knowsTheRecordOfAPhotoThatIsMovedWithItsVideo(part: String, isRestricted: Bool) async throws {
        var values = values
        if !isRestricted { values.tags = ["地點|京都"] }
        try photo("匯入/IMG_0001.jpg", with: values)
        try folder.photo("匯入/IMG_0001.\(part)", bytes: 2100)
        let phone = try TestFolder()
        func refreshOnPhone() async throws -> [PhotoItem] {
            var library = try Library.open(folder.url, as: iPhone, keptIn: phone.url)
            return try await library.refresh(at: now).list.items
        }
        _ = try await refreshOnPhone()
        _ = try await refreshInApp()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")
        try folder.move("匯入/IMG_0001.\(part)", to: "旅行/IMG_0001.\(part)")

        for items in [try await refreshInApp(), try await refreshOnPhone(), try await refreshInApp()] {
            #expect(items.map(\.photo.path) == ["旅行/IMG_0001.jpg"])
            #expect(items.map(\.record) == [.values(values)])
        }
    }

    /// Somebody moves everything out of the folder, and then removes it with the tag file in it.
    @Test func RECORDS_63_1_goesByTheLogWhereTheTagFileIsGone() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")
        try folder.remove("匯入")

        try await folder.refresh()

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
    }

    /// It could be another photo in each of these, so the record waits where it was.
    enum Doubt: CaseIterable {
        case ofTwoFiles, ofTwoPhotos, anotherSecond, noTime, anotherName, aRecordOfItsOwn, notMoved, wasThere
        case cameBefore, isAnotherOne
    }

    @Test(arguments: Doubt.allCases)
    func RECORDS_63_1_givesItToNobodyInDoubt(_ doubt: Doubt) async throws {
        let name = doubt == .noTime ? "image.png" : "IMG_0001.jpg"
        let (place, new) = (PhotoPath("匯入/\(name)"), doubt == .anotherName ? "旅行/清水寺.jpg" : "旅行/\(name)")
        let second = doubt == .noTime ? nil : 5
        try photo(place, second: second, with: values)
        if doubt == .ofTwoPhotos { try photo("備份/IMG_0001.jpg", with: RecordValues(rating: 2)) }
        if doubt == .wasThere { try photo(new, width: 60) }
        if doubt == .isAnotherOne { try photo("備份/IMG_0001.jpg", width: 60) }
        _ = try await refreshInApp()

        if doubt == .wasThere {
            try folder.remove(place.path)
            try photo(new, width: 40)
        } else if doubt == .cameBefore {
            try photo(new, width: 40)
            try await folder.refresh(as: iPhone, at: now + 0.1 * day)
            try folder.remove(place.path)
        } else if doubt == .isAnotherOne {
            try folder.remove(place.path)
            try await folder.refresh()
            try crop("備份/IMG_0001.jpg", andMoveTo: new)
        } else {
            try crop(place.path, second: doubt == .anotherSecond ? 6 : second, andMoveTo: new)
        }
        switch doubt {
        case .notMoved: try photo(place.path, second: 6, width: 60)
        case .ofTwoFiles: try photo("龍/IMG_0001.jpg", width: 60)
        case .ofTwoPhotos: try folder.remove("備份/IMG_0001.jpg")
        case .aRecordOfItsOwn: try folder.writeTagFile(in: "旅行", [written(name, ["rating": 2])])
        case .anotherSecond, .noTime, .anotherName, .wasThere, .cameBefore, .isAnotherOne: break
        }
        var left = try folder.allValues()
        for _ in 1...2 { _ = try await refreshInApp(after: 0.2) }

        #expect(left.removeValue(forKey: place.path) == values)
        #expect(try folder.library().values(of: place) == values)
        #expect(try folder.library().values(of: PhotoPath(new)) == left[new])
        #expect(try folder.allValues().count == left.count + 1)
    }

    /// On another device the photo was copied and then cropped at its place, so the copy is the photo now. A drive brings the tag
    /// files and the cropped photo first, and the copy and the photo list later.
    @Test func RECORDS_63_1_waitsForAPhotoThatADriveHasNotBroughtYet() async throws {
        try photo("相機/IMG_0001.jpg", with: values)
        _ = try await refreshInApp()
        let list = try folder.photoListFile()
        let last = try #require(folder.data(list))
        try folder.copy("相機/IMG_0001.jpg", to: "精選/IMG_0001.jpg")
        try photo("相機/IMG_0001.jpg", width: 40)
        try await folder.refresh(as: iPhone, at: now)
        #expect(try folder.allValues() == ["精選/IMG_0001.jpg": values])
        try folder.remove("精選/IMG_0001.jpg")
        try last.write(to: folder.url.appendingPathComponent(list))

        for _ in 1...2 { _ = try await refreshInApp(after: 0.1) }

        #expect(try folder.allValues() == ["精選/IMG_0001.jpg": values])
    }

    /// Without the record that waits, the photo would get the tag and the rating that it carries.
    @Test func RECORDS_63_1_comesBeforeWhatThePhotoCarries() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")
        try folder.write(exiftoolXMP(Carried(hierarchical: ["海邊"], rating: "2")), to: "旅行/IMG_0001.xmp")

        try await folder.refresh()

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
    }

    // MARK: - What could be the photo

    enum Change: CaseIterable {
        case anotherName, noTimeInEither, noTimeAnyMore, noTimeBefore, dateOfTIFF, neverRead
    }

    @Test(arguments: Change.allCases)
    func PHOTOLIST_41_1_looksLikeTheMissingPhotoThatItCouldBe(_ change: Change) async throws {
        let isDownload = change == .noTimeInEither || change == .noTimeBefore
        let place: PhotoPath = isDownload ? "匯入/image.png" : "匯入/IMG_0001.jpg"
        let new = change == .anotherName ? "旅行/清水寺.jpg" : "旅行/\(place.filename)"
        try photo(place, second: isDownload ? nil : 5, with: values)
        let drive = TestCloudDrive(folder)
        if change == .neverRead { drive.setNotDownloaded([place.path]) }
        try await folder.refresh(in: drive)

        let second = [.anotherName, .noTimeBefore, .neverRead].contains(change) ? 5 : nil
        if change == .dateOfTIFF {
            try folder.image(place.path, width: 40, stating: Stated(tiffDate: "2026:12:20 10:00:00"))
            try folder.move(place.path, to: new)
        } else {
            try crop(place.path, second: second, andMoveTo: new)
        }

        let waiting = LookAlike(photo: place, tags: values.tags)
        for _ in 1...2 { #expect(try await looks() == [new: [waiting]]) }
        #expect(try await looks(as: iPhone) == [new: [waiting]])
        let items = try #require(try folder.library().photoList()).items
        #expect(items.filter(PhotoFilter(hiddenTags: [restricted]).matches).isEmpty)
        #expect(try folder.allValues() == [place.path: values])

        try photo(new, second: second, width: 30)
        #expect(try await looks(after: 2) == [new: [waiting]], "cropped again")
    }

    @Test(arguments: Other.allCases)
    func PHOTOLIST_41_1_goesByWhatThisDeviceKnew(_ other: Other) async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/清水寺.jpg", thenTakeListOf: other)

        let waiting = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        for _ in 1...2 { #expect(try await refreshInApp(after: 3).map(\.lookAlikes) == [[waiting]]) }
    }

    /// A drive can bring the edited photo before it takes the other one away.
    @Test(arguments: [false, true])
    func PHOTOLIST_41_1_looksLikeAPhotoThatWentAfterItCame(isDownload: Bool) async throws {
        let place: PhotoPath = isDownload ? "匯入/image.png" : "匯入/IMG_0001.jpg"
        let new = isDownload ? "旅行/image.png" : "旅行/清水寺.jpg"
        let second = isDownload ? nil : 5
        try photo(place, second: second, with: values)
        try await folder.refresh(at: now)
        try photo(new, second: second, width: 40)
        #expect(try await looks(after: 1).isEmpty)
        try folder.remove(place.path)

        let waiting = LookAlike(photo: place, tags: values.tags)
        for days in [1.5, 4] { #expect(try await looks(after: days) == [new: [waiting]]) }
        #expect(try folder.allValues() == [place.path: values])
    }

    /// Of a burst that is imported, one frame is deleted the same evening.
    @Test func PHOTOLIST_41_1_looksLikeNoPhotoThatCameWithIt() async throws {
        try photo("家/c.jpg", second: 9)
        try await folder.refresh(at: now)
        try photo("匯入/IMG_0001.jpg", with: values)
        for number in 2...4 { try photo("匯入/IMG_000\(number).jpg", width: 40 + number) }
        try await folder.refresh(at: now + 3 * day)
        try folder.remove("匯入/IMG_0001.jpg")

        #expect(try await looks(after: 3.2).isEmpty)
    }

    /// Two photos are deleted, whose records wait for good: a frame of a burst, and a download that states no time. What was
    /// there beside them for longer than a day is not hidden, also where it is moved, or changed at its place, at the same time.
    @Test func PHOTOLIST_41_1_looksLikeNoPhotoThatWasDeleted() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("匯入/image.png", second: nil, with: values)
        _ = try await refreshInApp()
        try photo("匯入/IMG_0002.jpg")
        try photo("旅行/image.png", second: nil)
        try await folder.refresh(as: iPhone, at: now + 0.5 * day)
        try folder.remove("匯入/IMG_0001.jpg")
        try folder.remove("匯入/image.png")
        try folder.move("匯入/IMG_0002.jpg", to: "京都/IMG_0002.jpg")
        try photo("旅行/image.png", second: nil, width: 60)
        try photo("龍/IMG_0001.jpg", second: 6)
        #expect(try await looks(as: iPhone, after: 2).isEmpty)
        // This device saw none of this until now.
        #expect(try await refreshInApp(after: 2).filter { !$0.lookAlikes.isEmpty }.isEmpty)

        let evening = try folder.copyOfLibrary()
        try photo("龍/image.png", second: nil)
        #expect(try await looks(after: 4).isEmpty)

        // On the day of the deletion it could be the photo.
        try evening.image("京都/image.png", stating: Stated())
        let items = try await evening.refresh(at: now + 2.5 * day).list.items
        #expect(items.filter { !$0.lookAlikes.isEmpty }.map(\.photo.path) == ["京都/image.png"])
    }

    /// Downloads come one after another at one place, and each is moved on. Only the one that came on the day of the deletion could
    /// be the photo, also at its new place.
    @Test func PHOTOLIST_41_1_looksLikeNoPhotoWhereAnotherOneWasBefore() async throws {
        try photo("匯入/image.png", second: nil, with: values)
        try await folder.refresh(at: now)
        try folder.remove("匯入/image.png")
        try photo("下載/image.png", second: nil, width: 40)
        try await folder.refresh(at: now)
        try folder.move("下載/image.png", to: "京都/image.png")
        try photo("下載/image.png", second: nil, width: 60)

        let waiting = LookAlike(photo: "匯入/image.png", tags: values.tags)
        #expect(try await looks(after: 2) == ["京都/image.png": [waiting]])
    }

    /// A new device gets the files one by one, the last of them while the private photo is still there, or once it has gone. Its
    /// list says that the last one came today, and this device knows better.
    @Test(arguments: [false, true])
    func PHOTOLIST_41_1_goesByTheListThatHadAFileFirst(isGone: Bool) async throws {
        try photo("匯入/image.png", second: nil, with: values)
        try photo("旅行/image.png", second: nil, width: 40, modified: shot)
        _ = try await refreshInApp()
        let there = try folder.copyOfLibrary()
        try there.remove(there.photoListFile())
        try there.image("家/c.png")
        try there.remove("旅行/image.png")
        try await there.refresh(as: iPhone, at: now + 9 * day)
        if isGone { try there.remove("匯入/image.png") }
        try there.image("旅行/image.png", width: 40, stating: Stated(), modified: shot)
        try await there.refresh(as: iPhone, at: now + 9.1 * day)
        try takeList(of: there)

        try folder.remove("匯入/image.png")
        try photo("京都/image.png", second: nil, width: 60)

        for days in [9.3, 9.4] {
            let alike = try await refreshInApp(after: days).filter { !$0.lookAlikes.isEmpty }
            #expect(alike.map(\.photo.path) == ["京都/image.png"])
        }
    }

    /// The list of the device on which the photo was cropped comes before the photo itself does.
    @Test func PHOTOLIST_41_1_looksLikeAPhotoThatAListNamedBeforeItCame() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        _ = try await refreshInApp()
        let cropped = Stated(original: "2026:08:14 15:30:05")
        let there = try folder.copyOfLibrary()
        try there.remove("匯入/IMG_0001.jpg")
        try there.image("旅行/清水寺.jpg", width: 40, stating: cropped, modified: shot)
        try await there.refresh(as: iPhone, at: now)
        try folder.remove("匯入/IMG_0001.jpg")
        try photo("家/c.jpg", second: 9)
        try takeList(of: there)
        _ = try await refreshInApp(after: 4)

        try folder.image("旅行/清水寺.jpg", width: 40, stating: cropped, modified: shot)
        let alike = try await refreshInApp(after: 4.1).filter { !$0.lookAlikes.isEmpty }
        #expect(alike.map(\.photo.path) == ["旅行/清水寺.jpg"])
    }

    /// This device falls asleep when the drive has brought the cropped photo, and has not taken the old one away yet. The other
    /// one saw it go that day.
    @Test func PHOTOLIST_41_1_goesByTheListThatMissedThePhotoFirst() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        _ = try await refreshInApp()
        let cropped = Stated(original: "2026:08:14 15:30:05")
        let there = try folder.copyOfLibrary()
        try there.remove("匯入/IMG_0001.jpg")
        for library in [there, folder] {
            try library.image("旅行/清水寺.jpg", width: 40, stating: cropped, modified: shot)
        }
        try await there.refresh(as: iPhone, at: now + 0.5 * day)
        #expect(try await refreshInApp(after: 0.6).allSatisfy(\.lookAlikes.isEmpty))
        try folder.remove("匯入/IMG_0001.jpg")
        try takeList(of: there)

        #expect(try await refreshInApp(after: 4).map(\.lookAlikes.count) == [1])
    }

    /// Somebody takes the old photo out of the trash, and deletes it again days later.
    @Test func PHOTOLIST_41_1_looksLikeAPhotoThatGoesAgain() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh(at: now)
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/清水寺.jpg")
        let waiting = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        #expect(try await looks() == ["旅行/清水寺.jpg": [waiting]])

        try photo("匯入/IMG_0001.jpg", modified: shot)
        #expect(try await looks(after: 2).isEmpty)
        try folder.remove("匯入/IMG_0001.jpg")
        #expect(try await looks(after: 4) == ["旅行/清水寺.jpg": [waiting]])
    }

    /// Somebody kept the photo beside the edited one, or the drive has not taken it away yet. One has another name by now.
    @Test func PHOTOLIST_41_1_looksLikeAPhotoThatIsStillThere() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("匯入/image.png", second: nil, with: values)
        try photo("匯入/IMG_0009.jpg", second: 9, with: values)
        try await folder.refresh()
        try folder.move("匯入/IMG_0009.jpg", to: "匯入/清水寺.jpg")
        try await folder.refresh()
        try photo("精選/IMG_0001.jpg", width: 40)
        try photo("精選/IMG_0009.jpg", second: 9, width: 40)
        try photo("精選/IMG_0002.jpg", width: 40)
        try photo("相機/IMG_0001.jpg", second: 6)
        try photo("精選/image.png", second: nil, width: 40)

        let one = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        let renamed = LookAlike(photo: "匯入/清水寺.jpg", tags: values.tags)
        for _ in 1...2 {
            #expect(try await looks() == ["精選/IMG_0001.jpg": [one], "精選/IMG_0009.jpg": [renamed]])
        }
        #expect(
            try folder.allValues().keys.sorted() == ["匯入/IMG_0001.jpg", "匯入/image.png", "匯入/清水寺.jpg"])
    }

    /// Nobody has recorded anything yet: only an `.xmp` file says that the photo is private, as exiftool or a raw converter leaves
    /// it, and the refresh that finds the edited copy is the one that reads it.
    @Test(arguments: [false, true])
    func PHOTOLIST_41_1_looksLikeAPhotoWhoseTagTheSameRefreshReads(hasRaw: Bool) async throws {
        try photo("匯入/IMG_0001.jpg")
        if hasRaw { try folder.photo("匯入/IMG_0001.CR2", bytes: 2100) }
        try folder.write(exiftoolXMP(Carried(hierarchical: ["分級|限制級", "地點|京都"])), to: "匯入/IMG_0001.xmp")
        try photo("精選/IMG_0001.jpg", width: 40)

        let list = try await folder.refresh().list

        #expect(try folder.allValues()["匯入/IMG_0001.jpg"]?.tags == ["分級|限制級", "地點|京都"])
        let one = LookAlike(photo: "匯入/IMG_0001.jpg", tags: ["分級|限制級", "地點|京都"])
        #expect(list.items.first { $0.photo == "精選/IMG_0001.jpg" }?.lookAlikes == [one])
        #expect(list.items.filter(PhotoFilter(hiddenTags: [restricted]).matches).isEmpty)
        let files = folder.files(under: "")
        #expect(try await folder.refresh().list == list)
        #expect(folder.files(under: "") == files)
    }

    // MARK: - What exiftool leaves

    /// exiftool leaves what the photo was beside it, as `IMG_0001.jpg_original`: no photo by its name, and so no copy of one.
    private func editWithExiftool(_ path: String, width: Int) throws {
        try folder.move(path, to: path + "_original")
        try photo(path, width: width)
    }

    @Test(arguments: [false, true])
    func RECORDS_63_1_givesTheRecordToAPhotoThatExiftoolEdited(isMovedAlone: Bool) async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try await folder.refresh()
        try editWithExiftool("匯入/IMG_0001.jpg", width: 40)
        try folder.move("匯入/IMG_0001.jpg", to: "旅行/IMG_0001.jpg")
        if !isMovedAlone { try folder.move("匯入/IMG_0001.jpg_original", to: "旅行/IMG_0001.jpg_original") }

        try await folder.refresh()

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
    }

    /// exiftool edits two photos that were there all along on the day when the private one is deleted, and an edited version of that
    /// one a week later.
    @Test func PHOTOLIST_41_1_isTheSameWhereExiftoolEditsAPhotoInItsPlace() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("修圖/IMG_0001.jpg", width: 60)
        try photo("精選/IMG_0002.jpg", width: 50)
        try await folder.refresh(at: now)
        try folder.remove("匯入/IMG_0001.jpg")
        try photo("旅行/清水寺.jpg", width: 40)
        try editWithExiftool("修圖/IMG_0001.jpg", width: 65)
        try editWithExiftool("精選/IMG_0002.jpg", width: 55)

        let one = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        #expect(try await looks(after: 2) == ["修圖/IMG_0001.jpg": [one], "旅行/清水寺.jpg": [one]])
        try editWithExiftool("旅行/清水寺.jpg", width: 45)
        #expect(try await looks(after: 9) == ["修圖/IMG_0001.jpg": [one], "旅行/清水寺.jpg": [one]])
        #expect(try folder.allValues() == ["匯入/IMG_0001.jpg": values])
    }

    /// Until somebody has read it, nobody knows whether it states another time. Only a private photo is worth the doubt.
    @Test func PHOTOLIST_41_1_looksLikeAPhotoOfItsNameUntilItIsRead() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("匯入/IMG_0002.jpg", with: RecordValues(tags: ["地點|京都"]))
        try await folder.refresh()
        try photo("相機/IMG_0001.jpg", second: 6)
        try photo("相機/IMG_0002.jpg", second: 6)
        let drive = TestCloudDrive(folder)
        drive.setNotDownloaded(["相機/IMG_0001.jpg", "相機/IMG_0002.jpg"])

        let one = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        #expect(try await looks(as: iPhone, in: drive) == ["相機/IMG_0001.jpg": [one]])
        #expect(try await looks().isEmpty)
        #expect(try await looks(as: iPhone, in: drive).isEmpty)
    }
}
