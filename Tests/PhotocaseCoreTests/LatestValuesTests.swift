import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// From where a photo has a value, where a device has put its record together out of what had come to it, or another program has
/// written into it. Each change here states what its device had found.
@Suite struct LatestValuesTests {
    private static let photo: PhotoPath = "1.jpg"

    /// The time that a line gives the record, in minutes. `old` and `new` are nil where the photo has no record.
    private func line(
        _ id: String, by device: String, at minutes: Double, undoes: String? = nil, _ old: RecordValues?,
        since: Double? = nil, _ new: RecordValues?
    ) -> LoggedChange {
        var entry = LoggedRecord(
            photo: Self.photo, size: 1200, changed: at(minutes), before: old ?? RecordValues(),
            after: new ?? RecordValues())
        entry.state.since = since.map { at($0) }
        (entry.state.hadNone, entry.state.hasNone) = (old == nil, new == nil)
        return LoggedChange(
            id: id, device: Device(id: device, name: device), time: at(minutes), undoes: undoes, records: [entry])
    }

    /// What the photo has where the tag file holds these values, or says that there is no record, and another version of it that
    /// the drive kept holds others with the same time or with an earlier one, once the library is up to date. Nil where it has no
    /// record.
    private func values(
        _ held: RecordValues?, and other: RecordValues? = nil, from earlier: Double? = nil, at minutes: Double,
        _ lines: [LoggedChange]
    ) -> RecordValues? {
        func record(_ values: RecordValues?, at minutes: Double) -> StoredRecord {
            let filename = Self.photo.filename
            var record = StoredRecord(
                Record(filename: filename, size: 1200, values: values ?? RecordValues(), changed: at(minutes)))
            record.saysNone = values == nil
            return record
        }
        let folder = PhotoFolder(path: "", tags: TagFile())
        folder.tags[Self.photo.filename] = record(held, at: minutes)
        if let other { folder.outdone[Self.photo.filename] = [record(other, at: earlier ?? minutes)] }
        folder.photos[Self.photo.filename] = FileStamp(size: 1200, modified: 1_780_000_000)
        var records = UpToDateRecords(
            PhotoFolders(folders: ["": folder], files: [:], unreadable: []), lines, restricted: [])
        guard let change = records.changesOfAll().at[Self.photo] else { return held }
        return change.record.flatMap { $0.saysNone ? nil : $0.record.values }
    }

    /// The app gives the title 清水寺, somebody writes 音羽山 by hand, the app rates the photo, and somebody writes 清水寺 again.
    @Test func aCorrectionByHandCountsAfterAnotherOne() {
        let (first, second) = (RecordValues(title: "清水寺"), RecordValues(title: "音羽山"))
        let (rated, corrected) = (RecordValues(title: "音羽山", rating: 5), RecordValues(title: "清水寺", rating: 5))
        let last = RecordValues(title: "清水寺", description: "夜", rating: 5)
        let lines = [
            line("1", by: "a", at: 10, nil, first), line("2", by: "a", at: 20, second, since: 10, rated),
            line("3", by: "a", at: 30, corrected, since: 20, last),
        ]
        #expect(values(last, at: 30, lines) == last)
    }

    /// Somebody corrects the title by hand and leaves the time, and the drive makes that another version of the tag file. The
    /// record states no identifier: a converted library gets one where a photo is changed.
    @Test func aCorrectionInAnotherVersionOfTheTagFileStays() {
        let (converted, corrected) = (RecordValues(title: "清水寺", rating: 4), RecordValues(title: "音羽山", rating: 4))
        #expect(values(converted, and: corrected, at: 10, [line("1", by: "a", at: 10, nil, converted)]) == corrected)
    }

    /// The iPad has heard of the title, and sees in the tag file that the photo has no record any more, but not yet why. So its
    /// next change gives the photo the title once more, until the line of the undo comes.
    @Test func aTitleWhoseUndoComesLateDoesNotStay() {
        let (title, rated) = (RecordValues(title: "清水寺"), RecordValues(rating: 2))
        let change = line("1", by: "a", at: 10, nil, title)
        let rating = line("3", by: "a", at: 30, nil, since: 20, rated)
        let both = RecordValues(title: "清水寺", rating: 2)
        #expect(values(rated, at: 30, [change, rating]) == both)

        let undo = line("2", by: "b", at: 20, undoes: "1", title, since: 10, nil)
        #expect(values(both, at: 30, [change, rating, undo]) == rated)
    }

    /// The Mac has replaced a title that only its tag file had. The iPhone rates the photo without a record, and then gets the
    /// tag file from before: its record has the old title with the time of the rating.
    @Test func anOldTitleThatATagFileBroughtLateDoesNotCountAsNewer() {
        let (old, new) = (RecordValues(title: "清水寺"), RecordValues(title: "夜景"))
        let lines = [
            line("1", by: "a", at: 10, old, since: 0, new), line("2", by: "b", at: 15, nil, RecordValues(rating: 3)),
        ]
        let held = RecordValues(title: "清水寺", rating: 3)
        #expect(values(held, at: 15, lines) == RecordValues(title: "夜景", rating: 3))
    }

    /// The Mac has given a title, and later a rating. The iPad gets the Mac's tag file before the line of the rating, takes the
    /// title for as new as that, and puts it together with what the iPhone has done. The iPhone's title is the later one.
    @Test func aTitleThatADeviceTookForNewerDoesNotStay() {
        let old = RecordValues(title: "海邊")
        let (macTitle, macRating) = (RecordValues(title: "清水寺"), RecordValues(title: "清水寺", rating: 5))
        let (title, described) = (RecordValues(title: "夜景"), RecordValues(title: "夜景", description: "夜"))
        let lines = [
            line("1", by: "a", at: 10, old, since: 0, macTitle), line("2", by: "b", at: 15, old, since: 0, title),
            line("3", by: "a", at: 20, macTitle, since: 10, macRating),
            line("4", by: "b", at: 30, title, since: 15, described),
        ]
        let held = RecordValues(title: "清水寺", description: "夜", rating: 5)
        #expect(values(held, at: 30, lines) == RecordValues(title: "夜景", description: "夜", rating: 5))
    }

    /// The iPad undoes the title of the iPhone. The tag file, which says that there is no record, comes to the Mac before the log
    /// of the iPad. The title does not come back, neither now nor once this log is there. Nor does one that only an older version
    /// of the tag file has, which the drive kept.
    @Test func aTitleWhoseUndoOnlyTheTagFileKnowsYetDoesNotComeBack() {
        let title = RecordValues(title: "清水寺")
        let (change, undo) = (
            line("1", by: "a", at: 10, nil, title), line("2", by: "b", at: 20, undoes: "1", title, since: 10, nil)
        )
        #expect(values(nil, at: 20, [change]) == nil)
        #expect(values(nil, at: 20, [change, undo]) == nil)
        let rated = line("3", by: "a", at: 5, nil, RecordValues(rating: 3))
        #expect(values(nil, and: RecordValues(title: "清水寺", rating: 3), from: 10, at: 20, [rated]) == nil)
    }

    /// Only the iPhone has the photo's first record, with a rating. The Mac has given the photo a title before that came, so it
    /// finds the rating in a record with the time of the title. The rating is as old as the first record, and stays.
    @Test func aRatingFromAFirstRecordThatCameLateStays() {
        let (first, described) = (
            RecordValues(title: "海邊", rating: 5), RecordValues(title: "海邊", description: "夜", rating: 5)
        )
        let (title, found) = (RecordValues(title: "清水寺"), RecordValues(title: "清水寺", rating: 5))
        let rated = RecordValues(title: "清水寺", rating: 3)
        let lines = [
            line("1", by: "a", at: 10, nil, title), line("2", by: "a", at: 20, found, since: 10, rated),
            line("3", by: "b", at: 25, first, described),
            line("4", by: "a", at: 40, undoes: "2", rated, since: 20, found),
        ]
        #expect(values(found, at: 40, lines) == RecordValues(title: "清水寺", description: "夜", rating: 5))
    }

    /// The title 清水寺 was given, taken back, and given again. Then somebody writes one by hand that is older than it.
    @Test func anOlderTitleThatSomebodyWritesAfterAnUndoneUndoStays() {
        let (old, older) = (RecordValues(title: "海邊"), RecordValues(title: "夜景"))
        let title = RecordValues(title: "清水寺")
        let lines = [
            line("1", by: "b", at: 5, old, since: 0, older), line("2", by: "a", at: 10, old, since: 0, title),
            line("3", by: "a", at: 20, undoes: "2", title, since: 10, old),
            line("4", by: "a", at: 30, undoes: "3", old, since: 20, title),
        ]
        #expect(values(older, at: 30, lines) == older)
    }

    /// Two devices give the record one time. The one that has put it together had not heard of the other's title.
    @Test func ofTwoChangesOfOneTimeEitherCanHavePutTheRecordTogether() {
        let old = RecordValues(title: "清水寺")
        let lines = [
            line("1", by: "a", at: 30, old, since: 0, RecordValues(title: "夜景")),
            line("2", by: "b", at: 25, old, since: 0, RecordValues(title: "海邊")),
            line("3", by: "c", at: 30, old, since: 0, RecordValues(title: "清水寺", rating: 2)),
        ]
        let held = RecordValues(title: "海邊", rating: 2)
        #expect(values(held, at: 30, lines) == RecordValues(title: "夜景", rating: 2))
    }

    /// Somebody said of the photo that it is not private, and took that back. A record that still says it comes from a device
    /// that had not heard of that, and whose line has not come yet. In doubt, the photo is hidden.
    @Test(arguments: [false, true]) func anAnswerThatWasTakenBackDoesNotComeBack(hasCome: Bool) {
        let (old, said) = (RecordValues(title: "海邊"), RecordValues(title: "海邊", isNotRestricted: true))
        let (rated, none) = (RecordValues(title: "海邊", rating: 3, isNotRestricted: true), RecordValues(title: "海邊"))
        var lines = [
            line("1", by: "a", at: 40, old, since: 0, said),
            line("2", by: "b", at: 55, undoes: "1", said, since: 40, old),
            line("4", by: "b", at: 105, rated, since: 60, none),
            line("5", by: "b", at: 120, undoes: "4", none, since: 105, rated),
        ]
        if hasCome { lines.insert(line("3", by: "a", at: 60, said, since: 40, rated), at: 1) }
        #expect(values(rated, at: 120, lines) == RecordValues(title: "海邊", rating: 3))
    }

    /// The photo is not private from the start. A rating is undone, and another program then writes a title and a new time into
    /// the record. Nobody has taken the answer back, so the next change in the app keeps it.
    @Test func anAnswerThatAnUndoneChangeHadOnlyFoundStays() {
        let (said, written) = (RecordValues(isNotRestricted: true), RecordValues(title: "海邊", isNotRestricted: true))
        let (rated, last) = (
            RecordValues(rating: 3, isNotRestricted: true), RecordValues(title: "海邊", rating: 5, isNotRestricted: true)
        )
        let lines = [
            line("1", by: "a", at: 10, said, since: 0, rated),
            line("2", by: "a", at: 20, undoes: "1", rated, since: 10, said),
            line("3", by: "a", at: 40, written, since: 30, last),
        ]
        #expect(values(last, at: 40, lines) == last)
    }

    /// Somebody takes the answer out of the tag file by hand and leaves the time. The Mac has given a title without having heard of
    /// the answer, so by the logs the record without it could be one that a device put together. The Mac's next change finds no
    /// answer, and is undone. The record that it had found is the newest that counts, and hides the photo.
    @Test func anAnswerThatSomebodyTookOutByHandDoesNotComeBackWithAnUndo() {
        let (said, other) = (RecordValues(isNotRestricted: true), RecordValues(title: "清水寺"))
        let title = RecordValues(title: "海邊")
        let lines = [
            line("1", by: "a", at: 10, nil, said),
            line("2", by: "a", at: 20, said, since: 10, RecordValues(title: "海邊", isNotRestricted: true)),
            line("3", by: "b", at: 15, nil, other), line("4", by: "b", at: 30, title, since: 20, other),
            line("5", by: "b", at: 40, undoes: "4", other, since: 30, title),
        ]
        #expect(values(title, at: 40, lines) == title)
    }

    /// The iPad has said of the photo that it is not private. Its line has not come, and only a version of the tag file that the
    /// drive kept says so. The Mac described the photo before that, and what it did later is undone, so its description is the
    /// newest that counts. In doubt, the photo is hidden.
    @Test func anAnswerInAnotherVersionOfTheTagFileDoesNotShowThePhoto() {
        let (old, said) = (RecordValues(title: "海邊"), RecordValues(title: "海邊", isNotRestricted: true))
        let described = RecordValues(title: "海邊", description: "夜")
        let rated = RecordValues(title: "海邊", description: "夜", rating: 3)
        let lines = [
            line("1", by: "a", at: 50, old, since: 0, described),
            line("2", by: "a", at: 70, described, since: 50, rated),
            line("3", by: "a", at: 85, undoes: "2", rated, since: 70, described),
        ]
        #expect(values(described, and: said, from: 60, at: 85, lines) == described)
    }

    /// The Mac rates a photo without a record, and undoes that. The iPad had read the title 清水寺 from the photo, and puts this
    /// together with the time of the undo. The iPhone has given the photo another title before the undo.
    @Test func whatThePhotoCarriesIsOlderThanWhatSomebodyGave() {
        let (rated, given) = (RecordValues(rating: 5), RecordValues(title: "夜景"))
        let lines = [
            line("1", by: "a", at: 10, nil, rated), line("2", by: "b", at: 15, nil, given),
            line("3", by: "a", at: 20, undoes: "1", rated, since: 10, nil),
        ]
        #expect(values(RecordValues(title: "清水寺"), at: 20, lines) == given)
    }

    /// Somebody takes a title away by hand before the change that gave it is undone. The photo keeps an empty record. Without
    /// one, it would get the title again that it carries.
    @Test func whatWasTakenAwayByHandIsStillFromARecord() {
        let title = RecordValues(title: "清水寺")
        let lines = [
            line("1", by: "a", at: 10, nil, title), line("2", by: "b", at: 20, undoes: "1", title, since: 10, nil),
        ]
        #expect(values(RecordValues(), at: 10, lines) == RecordValues())
    }

    /// The Mac puts a tag on a photo and takes it off. The iPhone, which has not heard of that, rates the photo and undoes this.
    /// The photo keeps the empty record that the Mac has left.
    @Test func anEmptyRecordThatAChangeHasLeftStays() {
        let (tagged, rated) = (RecordValues(tags: ["地點|京都"]), RecordValues(rating: 5))
        let lines = [
            line("1", by: "a", at: 10, nil, tagged), line("2", by: "a", at: 20, tagged, since: 10, RecordValues()),
            line("3", by: "b", at: 30, nil, rated), line("4", by: "b", at: 40, undoes: "3", rated, since: 30, nil),
        ]
        #expect(values(RecordValues(), at: 20, lines) == RecordValues())
    }

    /// A damaged log, in which each line has found another rating than the one before it had left.
    @Test func manyLinesThatDoNotFollowFromOneAnotherAreRead() {
        func values(at time: Double) -> RecordValues { RecordValues(title: "夜景 \(time)", rating: Int(time) % 5 + 1) }
        let lines = stride(from: 1.0, through: 300, by: 1).map { time -> LoggedChange in
            let found = RecordValues(rating: values(at: time).rating)
            return line("\(time)", by: "a", at: time, found, since: time - 1, values(at: time))
        }
        #expect(self.values(values(at: 300), at: 300, lines) == values(at: 300))
    }

    /// The same where each second line undoes the one before it, and leaves a title that nobody had given.
    @Test func manyUndosThatLeaveWhatNobodyGaveAreRead() {
        let given = RecordValues(title: "清水寺")
        func left(at time: Double) -> RecordValues { RecordValues(title: "夜景 \(time)") }
        let lines = stride(from: 1.0, to: 300, by: 2).flatMap { time -> [LoggedChange] in
            let (old, new) = (left(at: time - 1), left(at: time + 1))
            return [
                line("\(time)", by: "a", at: time, old, since: time - 1, given),
                line("\(time)-", by: "a", at: time + 1, undoes: "\(time)", given, since: time, new),
            ]
        }
        #expect(values(left(at: 300), at: 300, lines) == left(at: 300))
    }

    /// The same where a device finds ever older records, each with a rating that nobody had given.
    @Test func manyLinesThatFoundEverOlderRecordsAreRead() {
        func values(at time: Double, _ rating: Int = 0) -> RecordValues {
            RecordValues(title: "夜景 \(time)", rating: rating)
        }
        let given = stride(from: 1.0, through: 300, by: 1).map { time -> LoggedChange in
            line("\(time)", by: "a", at: time, values(at: time - 1), since: time - 1, values(at: time))
        }
        let found = stride(from: 300.0, through: 1, by: -1).map { time -> LoggedChange in
            line("\(time) found", by: "b", at: 601 - time, values(at: time, 5), since: time, values(at: time, 5))
        }
        #expect(self.values(values(at: 1, 5), at: 600, given + found) == values(at: 300, 5))
    }

    /// The run is to rate the photo where it is, and leaves it, since somebody has written another title into the tag file
    /// meanwhile. Only the line that takes the rating back says so afterwards.
    @Test func whatAnotherProgramWritesDuringARunStays() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("latest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var mac = try DeviceFolder(root, DeviceFolder.mac, photos: [Self.photo])
        let tagFile = "_photocase.json"
        try mac.replace(
            tagFile,
            with: Data(
                #"{"records": [{"filename": "1.jpg", "size": 100, "title": "清水寺", "changed": "2026-01-01T08:00:00.000Z"}]}"#
                    .utf8))
        let folder = mac
        let hasWritten = Mutex(false)
        let plan = Data(#"{"items": [{"path": "1.jpg", "rating": 5}]}"#.utf8)
        let report = try await mac.library.organize(by: plan, at: at(10), restricted: .everything) { _ in
            guard
                hasWritten.withLock({
                    let isFirst = !$0
                    $0 = true
                    return isFirst
                })
            else { return }
            let text = (try? folder.contents(tagFile)).map { String(decoding: $0, as: UTF8.self) } ?? ""
            try? folder.replace(tagFile, with: Data(text.replacing("清水寺", with: "音羽山").utf8))
        }

        #expect(report.left.map(\.photo) == [Self.photo])
        for _ in 1...3 {
            try mac.library.bringUpToDate()
            #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(title: "音羽山"))
        }
    }
}
