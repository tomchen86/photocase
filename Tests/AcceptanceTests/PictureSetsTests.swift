import Foundation
import PhotocaseCore
import Testing

/// Folders of which a person says that they are sets: where that is kept, how it is undone, and what the photo list says.
@Suite struct PictureSetsTests {
    let folder: TestFolder
    let one = "漫畫/第一話"
    let two = "漫畫/第二話"

    init() throws {
        folder = try TestFolder()
        try folder.photo("漫畫/第一話/1.png", bytes: 1200)
        try folder.photo("漫畫/第一話/2.png", bytes: 800)
        try folder.photo("漫畫/第二話/1.png", bytes: 900)
    }

    // MARK: - Said, and ended

    @Test func RECORDS_68_1_statesASetInTheTagFileAndInTheLog() throws {
        let library = try folder.library()
        try library.set("漫畫/第一話/2.png", at: at("08:00")) { $0.rating = 4 }
        let records = jsonText(folder.writtenRecords(in: one))

        let first = try #require(try library.mark([one, two], asSets: true, at: at("09:00")))

        #expect(folder.mark(of: one) == Mark(true, one, at("09:00")))
        #expect(folder.mark(of: two) == Mark(true, two, at("09:00")))
        #expect(jsonText(folder.writtenRecords(in: one)) == records)
        #expect(folder.json(folder.tagFile(in: two))?["records"] as? [String] == [])
        var lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.last?["id"] as? String == first.id)
        #expect(lines.last?["time"] as? String == "2026-12-20T09:00:00.000Z")
        #expect((lines.last?["records"] as? [Any])?.isEmpty == true)
        #expect(marks(lines.last).map(\.new) == [Mark(true, one, at("09:00")), Mark(true, two, at("09:00"))])
        #expect(marks(lines.last).allSatisfy { $0.before == nil })
        #expect(try library.loggedChanges().map(\.id).last == first.id)

        try library.mark([one], asSets: false, at: at("09:30"))

        #expect(folder.mark(of: one) == Mark(false, one, at("09:30")))
        #expect(folder.mark(of: two) == Mark(true, two, at("09:00")))
        #expect(jsonText(folder.writtenRecords(in: one)) == records)
        lines = try folder.logLines(macBook)
        #expect(lines.count == 3)
        #expect(marks(lines.last).map(\.new) == [Mark(false, one, at("09:30"))])
        #expect(marks(lines.last).map(\.before) == [Mark(true, one, at("09:00"))])
        #expect(folder.tagFiles == [folder.tagFile(in: one), folder.tagFile(in: two)])
    }

    @Test func RECORDS_68_1_writesNothingWhereNothingIsNew() throws {
        try folder.photo("旅行/a.png", bytes: 700)
        try folder.mark([one], at: at("09:00"))

        let change = try folder.mark([one, two], at: at("09:10"))
        #expect(change != nil)
        #expect(folder.mark(of: one) == Mark(true, one, at("09:00")))
        #expect(folder.mark(of: two) == Mark(true, two, at("09:10")))
        #expect(marks(try folder.logLines(macBook).last).map(\.new) == [Mark(true, two, at("09:10"))])

        let numbers = folder.fileNumbers
        #expect(try folder.mark([one, two], at: at("09:20")) == nil)
        #expect(try folder.mark(["旅行"], asSets: false, at: at("09:20")) == nil)
        #expect(folder.fileNumbers == numbers)
        #expect(try folder.logLines(macBook).count == 2)
    }

    @Test func RECORDS_68_1_givesATimeThatOnlyGoesForward() throws {
        try folder.mark([one], at: at("09:05"))

        try folder.mark([one], asSets: false, at: at("09:00"), as: iPhone)

        #expect(folder.mark(of: one) == Mark(false, one, at("09:05:00.001")))
        #expect(marks(try folder.logLines(iPhone).last).map(\.new) == [Mark(false, one, at("09:05:00.001"))])
    }

    @Test(arguments: ["", "不在", "空的", "漫畫", "筆記", "樂譜.pages", ".隱藏", "_photocase", "旅行/a.png", "../漫畫"])
    func RECORDS_68_1_refusesWhatCannotBeASet(name: String) throws {
        try folder.photo("a.png", bytes: 700)
        try folder.photo("旅行/a.png", bytes: 700)
        try folder.write("共兩頁", to: "筆記/說明.txt")
        try folder.photo("樂譜.pages/a.png", bytes: 700)
        try folder.photo(".隱藏/a.png", bytes: 700)
        try folder.photo("_photocase/a.png", bytes: 700)
        try FileManager.default.createDirectory(
            at: folder.url.appendingPathComponent("空的"), withIntermediateDirectories: true)
        let before = folder.contents

        #expect(throws: RecordsError.cannotBeASet(folder: name)) { try folder.mark(["旅行", name], at: at("09:00")) }

        #expect(folder.contents == before)
        let text = RecordsError.cannotBeASet(folder: name).localizedDescription
        #expect(text.contains(name) || name.isEmpty)
        #expect(isChinese(text))
    }

    @Test func RECORDS_68_1_refusesALibraryWithoutADevice() throws {
        let before = folder.contents
        #expect(throws: RecordsError.noDevice) { try folder.library(as: nil).mark([one], asSets: true) }
        #expect(folder.contents == before)
    }

    @Test func RECORDS_68_1_leavesWhatElseATagFileHolds() throws {
        try folder.writeTagFile(in: one, [], top: ["x-folder": 1])
        let openedBefore = try folder.library()
        try folder.mark([one], at: at("09:00"))

        try openedBefore.set("漫畫/第一話/1.png", at: at("09:10")) { $0.rating = 5 }

        #expect(folder.mark(of: one) == Mark(true, one, at("09:00")))
        #expect(folder.json(folder.tagFile(in: one))?["x-folder"] as? Int == 1)
        #expect(try openedBefore.values(of: "漫畫/第一話/1.png")?.rating == 5)
    }

    @Test func RECORDS_68_1_readsAMarkThatWasWrittenByHand() async throws {
        try folder.writeTagFile(in: one, [], top: ["pictureSet": ["is": true]])
        try folder.writeTagFile(in: two, [], top: ["pictureSet": ["changed": stamp(at("09:00"))]])

        #expect(try await folder.refresh().list.sets == [one])

        try folder.mark([one], asSets: false, at: at("09:00"))
        #expect(folder.mark(of: one) == Mark(false, one, at("09:00")))
        #expect(marks(try folder.logLines(macBook).last).map(\.before?.isSet) == [true])
    }

    // MARK: - The last thing that was said

    /// What a device says of `漫畫/第一話`, and when.
    enum Said: Sendable {
        case set(String)
        /// After it was a set since 08:00.
        case ended(String)
        case rated(String)
    }

    struct Row: Sendable, CustomTestStringConvertible {
        var mac: Said
        var phone: Said
        var isSet: Bool
        var time: String

        var testDescription: String { "the Mac \(mac), the iPhone \(phone)" }
    }

    static let rows = [
        Row(mac: .set("09:00"), phone: .ended("09:10"), isSet: false, time: "09:10"),
        Row(mac: .set("09:20"), phone: .ended("09:10"), isSet: true, time: "09:20"),
        Row(mac: .set("09:00"), phone: .rated("09:10"), isSet: true, time: "09:00"),
        Row(mac: .ended("09:00"), phone: .set("09:00"), isSet: true, time: "09:00"),
    ]

    private func say(_ said: Said, in library: TestFolder, as device: Device) throws {
        switch said {
        case .set(let time): try library.mark([one], at: at(time), as: device)
        case .ended(let time):
            try library.mark([one], at: at("08:00"), as: device)
            try library.mark([one], asSets: false, at: at(time), as: device)
        case .rated(let time): try library.library(as: device).set("漫畫/第一話/1.png", at: at(time)) { $0.rating = 5 }
        }
    }

    @Test(arguments: rows, [true, false])
    func RECORDS_69_1_takesWhatWasSaidLast(row: Row, hasTagFileOfThePhone: Bool) throws {
        let ofThePhone = try folder.copyOfLibrary()
        try say(row.mac, in: folder, as: macBook)
        try say(row.phone, in: ofThePhone, as: iPhone)
        try folder.take(iPhone, from: ofThePhone, tagFilesIn: hasTagFileOfThePhone ? [one] : [])
        let logs = folder.logs
        let other = try folder.copyOfLibrary()

        for (library, device) in [(folder, macBook), (other, iPhone)] {
            try library.bringUpToDate(as: device)
            #expect(library.mark(of: one) == Mark(row.isSet, one, at(row.time)))
            #expect(library.logs == logs)
        }
        if case .rated = row.phone { #expect(try folder.allValues()["漫畫/第一話/1.png"]?.rating == 5) }
    }

    @Test(arguments: [true, false])
    func RECORDS_69_1_joinsTheMarksOfTwoVersionsOfATagFile(isLaterInTheFile: Bool) throws {
        let drive = TestCloudDrive(folder)
        let earlier: (records: [[String: Any]], mark: Mark) = ([], Mark(true, one, at("09:00")))
        let later = (
            [written("1.png", size: 1200, changed: at("08:00"), ["rating": 4])], Mark(false, one, at("09:30"))
        )
        let (inFile, other) = isLaterInTheFile ? (later, earlier) : (earlier, later)
        try folder.writeTagFile(in: one, inFile.0, top: ["pictureSet": inFile.1.json])
        drive.keep(
            jsonText(["records": other.0, "pictureSet": other.1.json]), asVersion: "v1", of: folder.tagFile(in: one))

        try folder.bringUpToDate(in: drive)

        #expect(folder.mark(of: one) == Mark(false, one, at("09:30")))
        #expect(folder.writtenRecords(in: one).map { $0["rating"] as? Int } == [4])
        #expect(drive.versions(of: folder.tagFile(in: one)) == [])
        #expect(!folder.hasLogs)
    }

    @Test(arguments: ["漫畫/01", "書櫃/第一話"])
    func RECORDS_69_1_goesWithAFolderThatFinderMoves(place: String) throws {
        try folder.mark([one], at: at("09:00"))
        try folder.move(one, to: place)
        try folder.photo("漫畫/第一話/9.png", bytes: 500)

        try folder.bringUpToDate()
        #expect(folder.markedFolders == [place])
        #expect(folder.mark(of: place) == Mark(true, one, at("09:00")))
        #expect(folder.mark(of: one) == nil)

        // The mark at the new place is another one from here on, and only the log still tells of the first.
        try folder.mark([place], asSets: false, at: at("10:00"))
        try folder.bringUpToDate(as: iPhone)
        #expect(folder.mark(of: place) == Mark(false, place, at("10:00")))
        #expect(folder.mark(of: one) == nil)
    }

    @Test func RECORDS_69_1_tellsTwoFoldersApartThatTakeEachOthersNames() throws {
        try folder.mark([one], at: at("08:00"))
        try folder.mark([one], asSets: false, at: at("08:10"))
        try folder.mark([two], at: at("08:30"))
        try folder.exchange(one, two)

        try folder.bringUpToDate()

        #expect(folder.mark(of: one) == Mark(true, two, at("08:30")))
        #expect(folder.mark(of: two) == Mark(false, one, at("08:10")))
    }

    @Test func RECORDS_69_1_tellsACopyFromItsOriginal() throws {
        try folder.mark([one], at: at("09:00"))
        try folder.copy(one, to: "漫畫/第一話 拷貝")
        try folder.bringUpToDate()
        #expect(folder.markedFolders == [one, "漫畫/第一話 拷貝"])

        try folder.mark(["漫畫/第一話 拷貝"], asSets: false, at: at("10:00"))
        try folder.bringUpToDate()

        #expect(folder.markedFolders == [one])
    }

    @Test(arguments: [true, false])
    func RECORDS_69_1_putsBackAMarkThatTheDriveHasDropped(isFileGone: Bool) throws {
        try folder.library().set("漫畫/第一話/1.png", at: at("08:00")) { $0.rating = 4 }
        let older = try #require(folder.text(folder.tagFile(in: one)))
        try folder.mark([one], at: at("09:00"))
        if isFileGone {
            try folder.remove(folder.tagFile(in: one))
        } else {
            try folder.write(older, to: folder.tagFile(in: one))
        }

        try folder.bringUpToDate(as: iPhone)

        #expect(folder.mark(of: one) == Mark(true, one, at("09:00")))
        #expect(try folder.allValues()["漫畫/第一話/1.png"]?.rating == 4)
        #expect(try folder.logLines(iPhone).isEmpty)
    }

    @Test(arguments: [true, false])
    func RECORDS_69_1_makesNoFolderForAMark(isFolderGone: Bool) throws {
        try folder.mark([one], at: at("09:00"))
        #expect(folder.mark(of: one)?.isSet == true)
        if isFolderGone {
            try folder.remove(one)
        } else {
            for name in ["1.png", "2.png", "_photocase.json"] { try folder.remove("漫畫/第一話/" + name) }
        }

        try folder.bringUpToDate()
        #expect(folder.contents.contains(one + "/") == !isFolderGone)
        #expect(folder.tagFiles.isEmpty)

        // As where somebody puts it back.
        try folder.photo("漫畫/第一話/1.png", bytes: 1200)
        try folder.bringUpToDate()
        #expect(folder.mark(of: one) == Mark(true, one, at("09:00")))
    }

    @Test func RECORDS_69_1_changesNothingWhereNothingIsNew() throws {
        try folder.photo("旅行/a.png", bytes: 700)
        try folder.mark([one, two], at: at("09:00"))
        try folder.mark([two], asSets: false, at: at("09:30"))
        let numbers = folder.fileNumbers

        try folder.bringUpToDate()
        try folder.bringUpToDate(as: iPhone)

        #expect(folder.fileNumbers == numbers)
        #expect(folder.markedFolders == [one])
        #expect(try folder.logLines(macBook).count == 2)
    }

    // MARK: - Undone

    @Test func RECORDS_70_1_givesBackWhatWasSaidBefore() throws {
        try folder.mark([one], at: at("07:00"))
        try folder.mark([one], asSets: false, at: at("08:00"))
        let change = try #require(try folder.mark([one, two], at: at("09:00")))

        let undone = try folder.library(as: iPhone).undoing(change.id, at: at("10:00"))

        #expect(folder.mark(of: one) == Mark(false, one, at("10:00")))
        #expect(folder.mark(of: two) == Mark(false, two, at("10:00")))
        #expect(undone.left == [] && undone.leftFolders == [])
        let undo = try #require(undone.undo)
        #expect(undo.undoes == change.id)

        try folder.library(as: iPhone).undoing(undo.id, at: at("10:10"))

        #expect(folder.mark(of: one) == Mark(true, one, at("10:10")))
        #expect(folder.mark(of: two) == Mark(true, two, at("10:10")))
        let lines = try folder.logLines(iPhone)
        #expect(lines.map { $0["undoes"] as? String } == [change.id, undo.id])
        #expect(lines.allSatisfy { entries($0).isEmpty && $0["records"] != nil && marks($0).count == 2 })
        #expect(try folder.logLines(macBook).count == 3)
    }

    @Test func RECORDS_70_1_leavesAFolderOfWhichSomethingElseWasSaidSince() throws {
        try folder.photo("漫畫/第三話/1.png", bytes: 1100)
        let change = try #require(try folder.mark([one, two, "漫畫/第三話"], at: at("09:00")))
        try folder.mark([one], asSets: false, at: at("09:10"))
        try folder.mark([one], at: at("09:20"))
        try folder.move(two, to: "漫畫/02")

        let report = try folder.library().undoing(change.id, at: at("10:00"))

        #expect(folder.markedFolders == [one, "漫畫/02"])
        #expect(folder.mark(of: "漫畫/第三話") == Mark(false, "漫畫/第三話", at("10:00")))
        #expect(report.leftFolders == [one, two])
        #expect(marks(try folder.logLines(macBook).last).map(\.new?.folder) == ["漫畫/第三話"])
    }

    // MARK: - The photo list

    @Test func PHOTOLIST_46_1_saysWhichFoldersAreSets() async throws {
        let paper = try TestFolder()
        try paper.image("漫畫/第一話/1.png")
        try paper.image("漫畫/第二話/1.png", .blue)
        try paper.mark([one, two], at: at("09:00"))
        try paper.mark([two], asSets: false, at: at("09:30"))

        #expect(try await paper.refresh().list.sets == [one])
        #expect(try paper.library().photoList()?.sets == [one])

        try paper.markNotRead("漫畫/第一話/1.png")
        try paper.mark([one], asSets: false, at: at("10:00"))
        let list = try await paper.refresh().list
        #expect(list.sets == [])
        #expect(list.paths == ["漫畫/第一話/1.png", "漫畫/第二話/1.png"])
        #expect(try paper.library().photoList()?.sets == [])
        if TestFolder.showsReads() { #expect(!paper.wasRead("漫畫/第一話/1.png")) }
    }

    @Test func PHOTOLIST_46_1_readsAListThatSaysNothingOfSets() async throws {
        let paper = try TestFolder()
        try paper.image("漫畫/第一話/1.png")
        try await paper.refresh()
        let file = try paper.photoListFile()
        let list = try #require(paper.data(file))
        try paper.mark([one], at: at("09:00"))
        try await paper.refresh()
        #expect(try paper.photoListFile() == file)
        try list.write(to: paper.url.appendingPathComponent(file))
        try paper.markNotRead("漫畫/第一話/1.png")

        let opened = try #require(try paper.library().photoList())
        #expect(opened.sets == [])
        #expect(opened.paths == ["漫畫/第一話/1.png"])

        #expect(try await paper.refresh().list.sets == [one])
        #expect(try paper.library().photoList()?.sets == [one])
        if TestFolder.showsReads() { #expect(!paper.wasRead("漫畫/第一話/1.png")) }
    }
}

extension Library {
    /// Undoes a change on this device.
    @discardableResult
    fileprivate func undoing(_ id: String, at time: Date) throws -> UndoReport {
        var library = self
        return try library.undo(id, at: time)
    }
}
