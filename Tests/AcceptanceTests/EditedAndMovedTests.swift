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
        as device: Device = macBook, in drive: TestCloudDrive? = nil
    ) async throws -> [String: [LookAlike]] {
        let items = try await folder.refresh(as: device, in: drive).list.items.filter { !$0.lookAlikes.isEmpty }
        return Dictionary(uniqueKeysWithValues: items.map { ($0.photo.path, $0.lookAlikes) })
    }

    /// Refreshes the library as the app does, which keeps on this device what its last refresh gave.
    private func refreshInApp() async throws -> [PhotoItem] {
        var library = try Library.open(folder.url, as: macBook, keptIn: install.url)
        return try await library.refresh().list.items
    }

    /// The photo list comes from a device that never knew the photo where it was, such as one with an older app.
    private func takeListOfAnotherDevice() async throws {
        try folder.remove(try folder.photoListFile())
        try await folder.refresh(as: iPhone)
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

    @Test func RECORDS_63_1_goesByWhatThisDeviceKnew() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        _ = try await refreshInApp()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/IMG_0001.jpg")
        try await takeListOfAnotherDevice()
        #expect(try folder.allValues() == ["匯入/IMG_0001.jpg": values])

        _ = try await refreshInApp()

        #expect(try folder.allValues() == ["旅行/IMG_0001.jpg": values])
    }

    /// It could be another photo in each of these, so the record waits where it was.
    enum Doubt: CaseIterable {
        case ofTwoFiles, ofTwoPhotos, anotherSecond, noTime, anotherName, aRecordOfItsOwn, notMoved, anOlderCopy
    }

    @Test(arguments: Doubt.allCases)
    func RECORDS_63_1_givesItToNobodyInDoubt(_ doubt: Doubt) async throws {
        let name = doubt == .noTime ? "image.png" : "IMG_0001.jpg"
        let (place, new) = (PhotoPath("匯入/\(name)"), doubt == .anotherName ? "旅行/清水寺.jpg" : "旅行/\(name)")
        let second = doubt == .noTime ? nil : 5
        try photo(place, second: second, with: values)
        if doubt == .ofTwoPhotos { try photo("備份/IMG_0001.jpg", with: RecordValues(rating: 2)) }
        if doubt == .anOlderCopy { try photo(new, width: 40, modified: Date().addingTimeInterval(-2 * day)) }
        try await folder.refresh()

        if doubt == .anOlderCopy {
            try folder.remove(place.path)
        } else {
            try crop(place.path, second: doubt == .anotherSecond ? 6 : second, andMoveTo: new)
        }
        switch doubt {
        case .notMoved: try photo(place.path, second: 6, width: 60)
        case .ofTwoFiles: try photo("龍/IMG_0001.jpg", width: 60)
        case .ofTwoPhotos: try folder.remove("備份/IMG_0001.jpg")
        case .aRecordOfItsOwn: try folder.writeTagFile(in: "旅行", [written(name, ["rating": 2])])
        case .anotherSecond, .noTime, .anotherName, .anOlderCopy: break
        }
        var left = try folder.allValues()
        for _ in 1...2 { try await folder.refresh() }

        #expect(left.removeValue(forKey: place.path) == values)
        #expect(try folder.library().values(of: place) == values)
        #expect(try folder.library().values(of: PhotoPath(new)) == left[new])
        #expect(try folder.allValues().count == left.count + 1)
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
        case anotherName, noTimeInEither, noTimeAnyMore
    }

    @Test(arguments: Change.allCases)
    func PHOTOLIST_41_1_looksLikeTheMissingPhotoThatItCouldBe(_ change: Change) async throws {
        let place: PhotoPath = change == .noTimeInEither ? "匯入/image.png" : "匯入/IMG_0001.jpg"
        let new = change == .anotherName ? "旅行/清水寺.jpg" : "旅行/\(place.filename)"
        try photo(place, second: change == .noTimeInEither ? nil : 5, with: values)
        try await folder.refresh()

        try crop(place.path, second: change == .anotherName ? 5 : nil, andMoveTo: new)

        let waiting = LookAlike(photo: place, tags: values.tags)
        for _ in 1...2 { #expect(try await looks() == [new: [waiting]]) }
        #expect(try await looks(as: iPhone) == [new: [waiting]])
        let items = try #require(try folder.library().photoList()).items
        #expect(items.filter(PhotoFilter(hiddenTags: [restricted]).matches).isEmpty)
        #expect(try folder.allValues() == [place.path: values])
    }

    @Test func PHOTOLIST_41_1_goesByWhatThisDeviceKnew() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        _ = try await refreshInApp()
        try crop("匯入/IMG_0001.jpg", andMoveTo: "旅行/清水寺.jpg")
        try await takeListOfAnotherDevice()

        let waiting = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        for _ in 1...2 { #expect(try await refreshInApp().map(\.lookAlikes) == [[waiting]]) }
    }

    /// Two photos are deleted, whose records wait for good: a frame of a burst, and a download that states no time.
    @Test func PHOTOLIST_41_1_looksLikeNoPhotoThatWasDeleted() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("匯入/image.png", second: nil, with: values)
        try photo("匯入/IMG_0002.jpg", modified: shot)
        try photo("旅行/image.png", second: nil, modified: Date().addingTimeInterval(-2 * day))
        try await folder.refresh()
        try folder.remove("匯入/IMG_0001.jpg")
        try folder.remove("匯入/image.png")
        #expect(try await looks().isEmpty)

        try photo("龍/image.png", second: nil, modified: Date().addingTimeInterval(2 * day))
        try photo("龍/IMG_0001.jpg", second: 6)
        #expect(try await looks().isEmpty)

        // Within a day of the deletion it could be the photo.
        try photo("京都/image.png", second: nil)
        #expect(try await looks().keys.sorted() == ["京都/image.png"])
    }

    /// Somebody kept the photo beside the edited one, or the drive has not taken it away yet.
    @Test func PHOTOLIST_41_1_looksLikeAPhotoThatIsStillThere() async throws {
        try photo("匯入/IMG_0001.jpg", with: values)
        try photo("匯入/image.png", second: nil, with: values)
        try await folder.refresh()
        try photo("精選/IMG_0001.jpg", width: 40)
        try photo("精選/IMG_0002.jpg", width: 40)
        try photo("相機/IMG_0001.jpg", second: 6)
        try photo("精選/image.png", second: nil, width: 40)

        let one = LookAlike(photo: "匯入/IMG_0001.jpg", tags: values.tags)
        for _ in 1...2 { #expect(try await looks() == ["精選/IMG_0001.jpg": [one]]) }
        #expect(try folder.allValues().keys.sorted() == ["匯入/IMG_0001.jpg", "匯入/image.png"])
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
