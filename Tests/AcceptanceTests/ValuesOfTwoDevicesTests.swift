import Foundation
import PhotocaseCore
import Testing

/// What several devices give one photo before they have heard of each other: each of its values is as the last change of this
/// value left it.
@Suite struct ValuesOfTwoDevicesTests {
    static let iPad = device("iPad", id: "33333333-3333-4333-8333-333333333333")
    let folder: TestFolder
    let photo: PhotoPath = "旅行/IMG_0001.jpg"
    let source = "https://example.com/1"

    init() throws {
        folder = try TestFolder()
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200, modified: at("07:00"))
    }

    /// Writes the record that the photo has before any of the devices does something.
    func start(with record: [String: Any], changed: String? = "08:00") throws {
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: changed.map(at), record)])
    }

    /// Changes the photo on a device, in the folder that this device has.
    @discardableResult
    func change(
        _ device: Device, at time: String, in library: TestFolder? = nil, _ edit: (inout RecordValues) -> Void
    ) throws -> LoggedChange {
        try #require(try (library ?? folder).library(as: device).set(photo, at: at(time), edit))
    }

    /// Expects this record, and that it stays, on either device.
    func expect(
        _ values: RecordValues, changed: String, of photo: PhotoPath? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let photo = photo ?? self.photo
        for device in [macBook, iPhone, macBook] {
            try folder.bringUpToDate(as: device)
            let record = Record(filename: photo.filename, size: 1200, values: values, changed: at(changed))
            #expect(try folder.library().record(of: photo) == record, sourceLocation: sourceLocation)
        }
    }

    // MARK: - Two devices

    enum Value: CaseIterable {
        case title, description, rating, source

        func give(_ values: inout RecordValues) {
            switch self {
            case .title: values.title = "清水寺"
            case .description: values.description = "夜景"
            case .rating: values.rating = 5
            case .source: values.source = "https://example.com/1"
            }
        }

        var next: Value { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % 4] }
    }

    @Test(arguments: Value.allCases, [true, false])
    func RECORDS_61_1_keepsWhatEachDeviceGave(value: Value, isEarlier: Bool) throws {
        for bringsTagFile in [true, false] {
            let folder = try folder.copyOfLibrary()
            let phone = try folder.copyOfLibrary()
            try change(iPhone, at: isEarlier ? "09:55" : "10:05", in: phone) { value.give(&$0) }
            try change(macBook, at: "10:00", in: folder) { value.next.give(&$0) }

            try folder.take(iPhone, from: phone, tagFilesIn: bringsTagFile ? ["旅行"] : [])

            var both = RecordValues()
            value.give(&both)
            value.next.give(&both)
            for device in [macBook, iPhone] {
                try folder.bringUpToDate(as: device)
                let record = Record(
                    filename: "IMG_0001.jpg", size: 1200, values: both, changed: at(isEarlier ? "10:00" : "10:05"))
                #expect(try folder.library().record(of: photo) == record)
            }
            #expect(try folder.logLines(macBook).count == 1)
        }
    }

    @Test func RECORDS_61_1_takesTheLaterOfTwoChangesOfOneValue() throws {
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { ($0.title, $0.description, $0.rating) = ("清水寺", "夜景", 3) }
        try change(macBook, at: "10:00") { ($0.title, $0.rating) = ("音羽山", 4) }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "音羽山", description: "夜景", rating: 4), changed: "10:00")
    }

    /// The clock of the MacBook is ten minutes behind. It has heard of the iPhone's title and gives another one, which is the later
    /// of the two. The iPad has heard of neither.
    @Test func RECORDS_61_1_goesByTheTimeThatAChangeGaveTheRecord() throws {
        let tablet = try folder.copyOfLibrary()
        try change(iPhone, at: "10:00") { $0.title = "清水寺" }
        try change(macBook, at: "09:50") { $0.title = "音羽山" }
        try change(Self.iPad, at: "10:05", in: tablet) { $0.rating = 5 }

        try folder.take(Self.iPad, from: tablet, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "音羽山", rating: 5), changed: "10:05")
    }

    /// One device takes the title away, the other one had found it.
    @Test(arguments: ["09:55", "10:05"])
    func RECORDS_61_1_takesAwayWhatOneDeviceTookAway(time: String) throws {
        try start(with: ["title": "音羽山", "rating": 2])
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: time, in: phone) { $0.title = "" }
        try change(macBook, at: "10:00") { $0.rating = 5 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(rating: 5), changed: time == "09:55" ? "10:00" : time)
    }

    /// A photo that is cleared loses what the device knew of.
    @Test func RECORDS_61_1_keepsWhatTheDeviceThatClearedAPhotoHadNotHeardOf() throws {
        try start(with: ["title": "音羽山", "rating": 2])
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { ($0.title, $0.description) = ("清水寺", "夜景") }
        try change(macBook, at: "10:00") { $0 = RecordValues() }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(description: "夜景"), changed: "10:00")
    }

    // MARK: - What no log has

    /// The MacBook has a record of the photo that the iPhone does not have yet: one that another program wrote, or what the
    /// MacBook has read from the photo.
    @Test(arguments: ["08:00", nil])
    func RECORDS_61_1_keepsWhatOnlyOneDeviceHadFound(changed: String?) throws {
        let phone = try folder.copyOfLibrary()
        try start(with: ["title": "音羽山", "source": source], changed: changed)
        try change(macBook, at: "10:00") { $0.rating = 5 }
        try change(iPhone, at: "10:05", in: phone) { $0.description = "夜景" }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(
            RecordValues(title: "音羽山", description: "夜景", rating: 5, source: source), changed: "10:05")
    }

    /// The MacBook replaces that title. The first thing that comes to the iPhone is the tag file from before that, so its record
    /// has the old title with the time of its own change.
    @Test(arguments: ["08:00", nil])
    func RECORDS_61_1_takesNoTitleFromAnOldTagFileForANewOne(changed: String?) throws {
        let phone = try folder.copyOfLibrary()
        try start(with: ["title": "音羽山", "source": source], changed: changed)
        let old = try #require(folder.text("旅行/_photocase.json"))
        try change(macBook, at: "10:00") { $0.title = "清水寺" }
        try change(iPhone, at: "10:05", in: phone) { $0.description = "夜景" }
        let drive = TestCloudDrive(phone)
        drive.keep(old, asVersion: "v1", of: "旅行/_photocase.json")
        try phone.bringUpToDate(as: iPhone, in: drive)
        let found = RecordValues(title: "音羽山", description: "夜景", source: source)
        #expect(try phone.library().values(of: photo) == found)

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "清水寺", description: "夜景", source: source), changed: "10:05")
    }

    /// The MacBook has only read the title that the photo carries, and the drive keeps its tag file beside that of the iPhone.
    @Test(arguments: [true, false])
    func RECORDS_61_1_keepsWhatOnlyAnotherVersionOfTheTagFileHas(isOther: Bool) throws {
        let first = jsonText(["records": [written("IMG_0001.jpg", size: 1200, ["title": "清水寺"])]])
        try change(iPhone, at: "10:00") { $0.rating = 5 }
        let rated = try #require(folder.text("旅行/_photocase.json"))
        try folder.write(isOther ? rated : first, to: "旅行/_photocase.json")
        let drive = TestCloudDrive(folder)
        drive.keep(isOther ? first : rated, asVersion: "v1", of: "旅行/_photocase.json")

        try folder.bringUpToDate(in: drive)

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "10:00")
    }

    /// Another program wrote a record on each of the two. That the later one has no description takes none away.
    @Test func RECORDS_61_1_keepsWhatEachDeviceHadFound() throws {
        let phone = try folder.copyOfLibrary()
        try phone.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("07:50"), ["description": "夜景"])])
        try start(with: ["title": "音羽山"])
        try change(macBook, at: "10:00") { $0.rating = 5 }
        try change(iPhone, at: "10:05", in: phone) { $0.source = source }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(
            RecordValues(title: "音羽山", description: "夜景", rating: 5, source: source), changed: "10:05")
    }

    /// A record that another program wrote is newer than all lines. What it does not have does not come back, neither at once nor
    /// with the next change in the app, but what a device gives the photo later comes to it.
    @Test func RECORDS_61_1_takesARecordThatWasWrittenByHandAsItIs() throws {
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { ($0.title, $0.source) = ("清水寺", source) }
        try change(macBook, at: "10:00") { ($0.rating, $0.title) = (5, "音羽山") }
        try start(with: ["rating": 3], changed: "10:30")
        try folder.take(iPhone, from: phone)
        try expect(RecordValues(rating: 3), changed: "10:30")

        try change(macBook, at: "11:00") { $0.rating = 4 }
        try expect(RecordValues(rating: 4), changed: "11:00")

        try change(iPhone, at: "10:40", in: phone) { $0.description = "夜景" }
        try folder.take(iPhone, from: phone)
        try expect(RecordValues(description: "夜景", rating: 4), changed: "11:00")
    }

    /// Another program corrects the title in the tag file, or takes it out, and leaves the time as it is. That is later than what
    /// the iPhone did before that time, and stays when the photo gets another value.
    @Test(arguments: ["音羽山清水寺", ""])
    func RECORDS_61_1_keepsATitleThatSomebodyCorrectedOrEmptiedByHand(title: String) throws {
        try start(with: ["title": "音羽山"])
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { ($0.title, $0.description) = ("清水寺", "夜景") }
        try change(macBook, at: "10:00") { $0.rating = 5 }
        var record = try #require(folder.writtenRecord(photo))
        record["title"] = title
        try folder.writeTagFile(in: "旅行", [record])

        try folder.take(iPhone, from: phone)
        try expect(RecordValues(title: title, description: "夜景", rating: 5), changed: "10:00")

        try change(macBook, at: "11:00") { $0.source = source }
        try expect(RecordValues(title: title, description: "夜景", rating: 5, source: source), changed: "11:00")
    }

    /// The conversion of an older library gave the photo only the name that it had before, so its line states that there is no
    /// record, and what the photo carries came into the record later. Who then takes the title away does not get it again.
    @Test func RECORDS_61_1_keepsATitleAwayThatThePhotoCarriesAndSomebodyEmptiedByHand() throws {
        let photo: PhotoPath = "旅行/夕陽.jpg"
        try folder.fixture("tagged.jpg", to: "旅行/夕陽.jpg")
        try folder.library().change([photo], at: at("09:00"), originalFilenames: [photo: "IMG_0002.jpg"]) { _, _ in }
        try folder.bringUpToDate()
        try #require(try folder.library().values(of: photo) == carriedByTaggedFiles)
        try folder.library().set(photo, at: at("10:00")) { $0.description = "夜景" }
        var record = try #require(folder.writtenRecord(photo))
        #expect(record.removeValue(forKey: "title") as? String == "稻妻的雷")
        try folder.writeTagFile(in: "旅行", [record])

        var values = carriedByTaggedFiles
        (values.title, values.description) = ("", "夜景")
        for device in [macBook, iPhone] {
            try folder.bringUpToDate(as: device)
            let found = try folder.library().record(of: photo)
            #expect(found?.values == values)
            #expect(found?.changed == at("10:00"))
        }

        try folder.library().set(photo, at: at("11:00")) { $0.source = source }
        values.source = source
        try folder.bringUpToDate()
        #expect(try folder.library().values(of: photo) == values)
    }

    /// Another program puts back the title from before the last change, and leaves the time as it is. It counts from then on, not
    /// from when the photo first had it.
    @Test(arguments: [true, false])
    func RECORDS_61_1_keepsATitleThatSomebodyPutBackByHand(isLogged: Bool) throws {
        if isLogged {
            try change(macBook, at: "09:00") { $0.title = "音羽山" }
        } else {
            try start(with: ["title": "音羽山"])
        }
        try change(macBook, at: "10:00") { $0.title = "清水寺" }
        var record = try #require(folder.writtenRecord(photo))
        record["title"] = "音羽山"
        try folder.writeTagFile(in: "旅行", [record])

        try expect(RecordValues(title: "音羽山"), changed: "10:00")

        try change(macBook, at: "11:00") { $0.rating = 5 }
        try expect(RecordValues(title: "音羽山", rating: 5), changed: "11:00")
    }

    // MARK: - What comes later

    /// The iPhone gives a title and a rating, and undoes that, the iPad, which has heard of the first, takes the title away and
    /// gives a description, and the MacBook, which has heard of nothing, gives a source.
    @Test(arguments: [["p1", "p2", "t1"], ["p1", "t1", "p2"], ["t1", "p1", "p2"], ["t1", "p2"], ["p2", "t1"]])
    func RECORDS_61_1_comesToOneRecordInWhateverOrderTheLogsCome(order: [String]) throws {
        try start(with: ["title": "音羽山"])
        var devices: [String: (device: Device, folder: TestFolder)] = [:]
        let phone = try folder.copyOfLibrary()
        let first = try change(iPhone, at: "09:50", in: phone) { ($0.title, $0.rating) = ("清水寺", 4) }
        let tablet = try phone.copyOfLibrary()
        try change(Self.iPad, at: "10:00", in: tablet) { ($0.title, $0.description) = ("", "夜景") }
        devices["p1"] = (iPhone, try phone.copyOfLibrary())
        try phone.undo(first.id, at: at("10:05"), as: iPhone)
        devices["p2"] = (iPhone, phone)
        devices["t1"] = (Self.iPad, tablet)
        try change(macBook, at: "10:10") { $0.source = source }

        for step in order {
            let (device, other) = try #require(devices[step])
            try folder.take(device, from: other)
            try folder.bringUpToDate()
        }

        try expect(RecordValues(description: "夜景", source: source), changed: "10:10")
    }

    /// Both devices have the logs, but the tag file has no title, as a version of the core leaves it that takes the newest record
    /// as a whole. The title comes back with the time that the record has, and no log gets a line.
    @Test func RECORDS_61_1_bringsBackATitleThatWasDropped() throws {
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { $0.title = "清水寺" }
        try change(macBook, at: "10:00") { $0.rating = 5 }
        let dropped = try #require(folder.text("旅行/_photocase.json"))
        try folder.take(iPhone, from: phone)
        try folder.write(dropped, to: "旅行/_photocase.json")

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "10:00")
        #expect(try folder.logLines(macBook).count == 1)
        #expect(try folder.logLines(iPhone).count == 1)

        try change(macBook, at: "11:00") { $0.title = "" }
        try expect(RecordValues(rating: 5), changed: "11:00")
    }

    /// A run of the MacBook moves the photo, and rates it. The iPhone, which has not heard of this, gives it a title where it was.
    @Test func RECORDS_61_1_keepsATitleThatAPhotoGotWhileARunMovedIt() async throws {
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { $0.title = "清水寺" }
        let report = try await folder.organize(
            [["path": photo.path, "folder": "京都", "rating": 5]], at: at("10:00"))
        #expect(report.left.isEmpty)

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "10:00", of: "京都/IMG_0001.jpg")
    }

    // MARK: - What a person has said of a photo

    /// Whether the photo is not restricted is not put together: only a device that has heard of the answer passes it on, and
    /// where a device took it back, it is gone. An undo of something else brings it no more than a change does.
    @Test(arguments: [true, false])
    func RECORDS_61_1_givesNoAnswerOfWhichTheNewestHadNotHeard(isGiven: Bool) throws {
        try start(with: isGiven ? ["rating": 2] : ["rating": 2, "notRestricted": true])
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:55", in: phone) { ($0.title, $0.isNotRestricted) = ("清水寺", isGiven) }
        try change(macBook, at: "10:00") { $0.rating = 5 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "10:00")

        let last = try change(macBook, at: "10:10") { $0.description = "夜景" }
        try folder.undo(last.id, at: at("10:20"))
        try expect(RecordValues(title: "清水寺", rating: 5), changed: "10:20")
    }

    /// The MacBook takes the answer back, undoes that, and gives a description. The iPhone, which has heard of the first alone,
    /// changes the photo later, and its record says nothing of the answer.
    @Test func RECORDS_61_1_givesNoAnswerThatTheNewestDoesNotHave() throws {
        try start(with: ["rating": 2, "notRestricted": true])
        let first = try change(macBook, at: "10:00") { $0.isNotRestricted = false }
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "10:20", in: phone) { $0.title = "清水寺" }
        try folder.undo(first.id, at: at("10:15"))
        try change(macBook, at: "10:16") { $0.description = "夜景" }
        #expect(try folder.library().values(of: photo)?.isNotRestricted == true)

        try folder.take(iPhone, from: phone, tagFilesIn: ["旅行"])

        try expect(RecordValues(title: "清水寺", description: "夜景", rating: 2), changed: "10:20")
    }

    /// The MacBook undoes the answer. The iPad has only heard that it was given, and its tag file comes before its log, so the
    /// next change of the MacBook finds the answer again. In doubt, the photo is hidden.
    @Test func RECORDS_61_1_givesNoAnswerThatIsUndoneBeforeTheLogThatStatesItComes() throws {
        let answer = try change(iPhone, at: "09:00") { $0.isNotRestricted = true }
        let pad = try folder.copyOfLibrary()
        try folder.undo(answer.id, at: at("10:00"))
        try change(Self.iPad, at: "10:30", in: pad) { $0.rating = 5 }
        try folder.write(try #require(pad.text("旅行/_photocase.json")), to: "旅行/_photocase.json")
        let last = try change(macBook, at: "11:00") { $0.title = "清水寺" }
        #expect(last.records.first?.before.isNotRestricted == true)

        try expect(RecordValues(title: "清水寺", rating: 5), changed: "11:00")

        try folder.take(Self.iPad, from: pad)
        try expect(RecordValues(title: "清水寺", rating: 5), changed: "11:00")
    }
}
