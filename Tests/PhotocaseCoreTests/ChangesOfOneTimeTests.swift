import Foundation
import Testing

@testable import PhotocaseCore

/// Devices change a photo before they hear of each other. Where the clocks of two are behind the one that wrote the record,
/// both changes give it the same time, a millisecond after the one that it had.
@Suite struct ChangesOfOneTimeTests {
    private let photo: PhotoPath = "IMG_0001.jpg"
    private let restricted: TagPath = "分級|限制級"

    private func records(_ tags: TagFile, _ lines: [LoggedChange]) -> UpToDateRecords {
        let folder = PhotoFolder(path: "", tags: tags)
        folder.photos[photo.filename] = FileStamp(size: 1200, modified: 1_780_000_000)
        return UpToDateRecords(PhotoFolders(folders: ["": folder], files: [:], unreadable: []), lines)
    }

    /// The tag file and the line of the log that a change leaves on a device.
    private func change(
        _ tags: TagFile, _ lines: [LoggedChange], by device: String, at time: TimeInterval,
        _ edit: @escaping (inout RecordValues) -> Void
    ) throws -> (tags: TagFile, line: LoggedChange) {
        var (records, tags) = (records(tags, lines), tags)
        let time = Date(timeIntervalSince1970: time)
        let edit = try records.edit([photo], at: time) { edit(&$1) }
        tags[photo.filename] = edit.changes.at[photo]?.record
        let line = LoggedChange(
            id: device, device: Device(id: device, name: device), time: time, undoes: nil, records: edit.entries)
        return (tags, line)
    }

    /// `restricting` is the device that gives the photo the restricted tag, `winning` the one whose tag file the drive
    /// keeps.
    @Test(arguments: ["b", "c"], ["b", "c"])
    func aTagThatEitherOfThemGaveStays(restricting: String, winning: String) throws {
        let ahead = try change(TagFile(), [], by: "a", at: 1_800_003_600) { $0.rating = 1 }
        let both = try ["b", "c"].map { device in
            try change(ahead.tags, [ahead.line], by: device, at: 1_800_000_000) { [restricted] in
                if device == restricting { $0.tags = [restricted] } else { $0.rating = 4 }
            }
        }
        let kept = try #require(both.first { $0.line.device.id == winning }).tags

        var update = records(kept, [ahead.line] + both.map(\.line))
        let record = update.changesOfAll().at[photo]?.record ?? kept[photo.filename]

        #expect(Set(both.map { $0.tags[photo.filename]?.record.changed }).count == 1)
        #expect(record?.record.values.tags == [restricted])
        #expect(record?.record.values.rating == (winning == restricting ? 1 : 4))
    }

    /// Another program gave the tag, so the first change that states it takes it off. The second one has not heard of that,
    /// and the last one has not heard of the second.
    @Test func aTagThatAChangeTookOffDoesNotComeBack() throws {
        var given = TagFile()
        given[photo.filename] = StoredRecord(
            Record(filename: photo.filename, size: nil, values: RecordValues(tags: [restricted]), changed: nil))
        let first = try change(given, [], by: "b", at: 1_800_000_000) { $0.tags = [] }
        let second = try change(given, [], by: "c", at: 1_800_000_300) { $0.rating = 4 }
        let last = try change(first.tags, [first.line], by: "d", at: 1_800_000_600) { $0.rating = 5 }

        var update = records(last.tags, [first.line, second.line, last.line])
        let record = update.changesOfAll().at[photo]?.record ?? last.tags[photo.filename]

        #expect(second.tags[photo.filename]?.record.values.tags == [restricted])
        #expect(record?.record.values == RecordValues(rating: 5))
    }
}
