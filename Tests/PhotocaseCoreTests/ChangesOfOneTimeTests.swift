import Foundation
import Testing

@testable import PhotocaseCore

/// Two devices whose clocks are behind the one that wrote a record change the photo before they hear of each other. Both
/// changes give the record the same time, a millisecond after the one that it had.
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
}
