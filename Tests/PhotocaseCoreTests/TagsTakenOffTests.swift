import Foundation
import Testing

@testable import PhotocaseCore

/// A tag that the newest change of a photo only found, and that another device had taken off meanwhile: from where each line had
/// it, where several lines have one time, another program wrote it, or a line counts as never made.
@Suite struct TagsTakenOffTests {
    private static let photo: PhotoPath = "1.jpg"
    private let night: TagPath = "場景|Night"
    private let city: TagPath = "地點|京都"

    /// A change of the photo's tags, or of its rating where they stay. The times are in minutes.
    private func line(
        _ id: String, by device: String, at time: Double, since: Double?, _ old: [TagPath], _ new: [TagPath]
    ) -> LoggedChange {
        var entry = LoggedRecord(
            photo: Self.photo, size: 1200, changed: at(time), before: RecordValues(tags: old),
            after: RecordValues(tags: new, rating: old == new ? 4 : 0))
        entry.state.since = since.map { at($0) }
        return LoggedChange(
            id: id, device: Device(id: device, name: device), time: at(time), undoes: nil, records: [entry])
    }

    private func records(_ held: [TagPath], at time: Double, _ lines: [LoggedChange]) -> UpToDateRecords {
        let folder = PhotoFolder(path: "", tags: TagFile())
        let (name, values) = (Self.photo.filename, RecordValues(tags: held, rating: 4))
        folder.tags[name] = StoredRecord(Record(filename: name, size: 1200, values: values, changed: at(time)))
        folder.photos[name] = FileStamp(size: 1200, modified: 1_780_000_000)
        return UpToDateRecords(
            PhotoFolders(folders: ["": folder], files: [:], unreadable: []), lines, restricted: [])
    }

    /// The photo's tags where the tag file holds these, once the library is up to date.
    private func tags(_ held: [TagPath], at time: Double, _ lines: [LoggedChange]) -> [TagPath] {
        var records = records(held, at: time, lines)
        return records.changesOfAll().at[Self.photo]?.record?.record.values.tags ?? held
    }

    /// An undo that has logged what it takes back, and then leaves the photo, asks what the photo has without its line.
    @Test func aLineThatCountsAsNeverMadeTakesNothingOff() throws {
        let lines = [
            line("given", by: "a", at: 10, since: nil, [], [night]),
            line("taken", by: "a", at: 20, since: 10, [night], []),
            line("rated", by: "b", at: 30, since: 10, [night], [night]),
        ]
        #expect(tags([night], at: 30, lines) == [])

        let records = records([night], at: 30, lines)
        let taken = try #require(records.which.stated.lines.firstIndex { $0.id == "taken" })
        #expect(records.record(of: 0, without: taken, nil)?.record.values.tags == [night])
    }

    /// Two devices gave the tag, the second of them at the time at which a third one, `found`, rated the photo. Whoever takes the
    /// tag off a record of this time takes it from the second.
    @Test(arguments: [("b", "c"), ("c", "b")])
    func ofTwoLinesOfOneTimeTheOneThatGaveTheTagCounts(given: String, found: String) {
        let lines = [
            line("1", by: "a", at: 10, since: nil, [], [night]),
            line("2", by: given, at: 20, since: nil, [], [night]),
            line("3", by: found, at: 20, since: 10, [night], [night]),
            line("4", by: "a", at: 25, since: 10, [night], []),
        ]
        let rated = line("6", by: "d", at: 40, since: 10, [night], [night])
        #expect(tags([night], at: 40, lines + [rated]) == [night])
        #expect(tags([night], at: 40, lines + [line("5", by: "a", at: 30, since: 20, [night], []), rated]) == [])
    }

    /// One device takes the tag off and the other one rates the photo at one time, in either order of the devices.
    @Test(arguments: [("b", "c"), ("c", "b")])
    func aTagGoesThatOneOfTwoChangesOfOneTimeOnlyFound(taking: String, rating: String) {
        let lines = [
            line("1", by: "a", at: 10, since: nil, [], [city, night]),
            line("2", by: taking, at: 20, since: 10, [city, night], [city]),
            line("3", by: rating, at: 20, since: 10, [city, night], [city, night]),
        ]
        #expect(tags([city, night], at: 20, lines) == [city])
        #expect(tags([city], at: 20, lines) == [city])
    }

    /// Somebody writes the tag into the tag file by hand, a device takes it off, and somebody writes it there again.
    @Test func eachTimeAtWhichAnotherProgramWroteTheTagCounts() {
        let lines = [
            line("1", by: "a", at: 10, since: 0, [night], []), line("2", by: "a", at: 30, since: 20, [night], [night]),
        ]
        let rated = line("4", by: "b", at: 40, since: 0, [night], [night])
        #expect(tags([night], at: 40, lines + [rated]) == [night])
        #expect(tags([night], at: 40, lines + [line("3", by: "a", at: 35, since: 30, [night], []), rated]) == [])
    }

    /// The device that rated the photo had heard that the tag was taken off, but not yet that it was given back.
    @Test func aTagThatIsPutInAgainComesAfterTheOthers() {
        let lines = [
            line("1", by: "a", at: 10, since: nil, [], [night, city]),
            line("2", by: "a", at: 20, since: 10, [night, city], [city]),
            line("3", by: "a", at: 22, since: 20, [city], [city, night]),
            line("4", by: "b", at: 25, since: 10, [night, city], [night, city]),
        ]
        #expect(tags([city], at: 25, lines) == [city, night])
        #expect(tags([night, city], at: 25, lines) == [night, city])
    }

    @Test func aTagIsTheSameInAnotherWriting() {
        let lines = [
            line("1", by: "a", at: 10, since: nil, [], [night]),
            line("2", by: "a", at: 20, since: 10, ["场景|ＮＩＧＨＴ"], []),
            line("3", by: "b", at: 25, since: 10, ["場景|night"], ["場景|night"]),
        ]
        #expect(tags(["場景|night"], at: 25, lines) == [])
    }
}
