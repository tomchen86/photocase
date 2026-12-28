import Foundation
import Testing

@testable import PhotocaseCore

/// A photo with a private tag was moved in Finder, two files can be it, and another photo is at its place. So its record is
/// kept beside that one's, as `旅行/a.png (2)` (RECORDS-48.1).
@Suite final class KeptRecordsTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let hidden: TagPath = "分級|限制級"
    let (place, kept): (PhotoPath, PhotoPath) = ("旅行/a.png", "旅行/a.png (2)")
    let candidates: [PhotoPath] = ["秘密/c.png", "龍/b.png"]
    var library: Library
    /// The line in the log that gave the tag.
    let line: String

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = try Library.open(root, as: Device(id: UUID().uuidString.lowercased(), name: "Mac"))
        var tagList = library.tagList
        _ = try tagList.addCategory("分級", in: nil)
        _ = try tagList.addTag("限制級", in: "分級")
        try library.save(tagList)
        var rules = library.rules
        rules.restrictedTags = [hidden]
        try library.save(rules)
        for (path, size) in [(place, 1200), ("京都/a.png", 1300)] { try Self.put(path, size: size, in: root) }
        let change = try library.change([place]) { [hidden] in $1.tags = [hidden] }
        line = try #require(change).id
        try library.change(["京都/a.png"]) { $1.rating = 3 }
        try FileManager.default.removeItem(at: file(place))
        for path in candidates { try Self.put(path, size: 1200, in: root) }
        try FileManager.default.moveItem(at: file("京都/a.png"), to: file(place))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func file(_ photo: PhotoPath) -> URL { root.appendingPathComponent(photo.path) }

    /// Writes a photo. Those of one size have one modification time, so each of them can be the other.
    static func put(_ photo: PhotoPath, size: Int, in root: URL) throws {
        let file = root.appendingPathComponent(photo.path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: size).write(to: file)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_770_000_000 + Double(size))], ofItemAtPath: file.path)
    }

    /// The tags in the tag file of `旅行`, by filename.
    var tags: [String: [TagPath]] {
        get throws {
            let records = try TagFile(
                json: JSONObject(data: Data(contentsOf: root.appendingPathComponent("旅行/_photocase.json"))))
            return Dictionary(uniqueKeysWithValues: records.records.map { ($0.name, $0.stored.record.values.tags) })
        }
    }

    /// The app hides both files by what the report says of the record, in the refresh that keeps it, in the next one, and where
    /// it looks without a refresh.
    @Test func isReportedWithItsTagsAndBothFiles() async throws {
        for isRefresh in [true, true, false] {
            let report = isRefresh ? try await library.refresh() : try library.bringUpToDateWithList()
            #expect(report.upToDate.notMoved.map(\.record) == [kept])
            #expect(report.upToDate.notMoved.map(\.couldTake) == [candidates])
            #expect(report.upToDate.notMoved.map(\.tags) == [[hidden]])
            #expect(report.list.items.first { $0.photo == place }?.record == .values(RecordValues(rating: 3)))
        }
    }

    /// The tag gets another name before an update has kept the record, or after it. No record has the old name then.
    @Test(arguments: [false, true]) func followsTheTagList(isUpToDate: Bool) throws {
        if isUpToDate { try library.bringUpToDate() }
        var tagList = library.tagList
        _ = try tagList.rename(hidden, to: "R18")
        try library.save(tagList)
        #expect(try tags[kept.filename] == ["分級|R18"])
        #expect(try tags.values.flatMap(\.self) == ["分級|R18"])
        #expect(library.rules.restrictedTags.contains("分級|R18"))

        try library.bringUpToDate()
        #expect(try tags == [place.filename: [], kept.filename: ["分級|R18"]])
    }

    /// An undo of the change that gave the tag finds no photo at the place that it names, and takes the tag from none.
    @Test(arguments: [false, true]) func isLeftByAnUndo(isUpToDate: Bool) throws {
        if isUpToDate { try library.bringUpToDate() }
        #expect(try library.undo(line) == UndoReport(undo: nil, left: [place]))
        try library.bringUpToDate()
        #expect(try tags == [place.filename: [], kept.filename: [hidden]])

        // Once one file is left, it is the photo.
        try FileManager.default.removeItem(at: file(candidates[0]))
        try library.bringUpToDate()
        #expect(try tags == [place.filename: []])
        #expect(try library.record(of: candidates[1])?.values.tags == [hidden])
    }

    /// No photo can come to such a place, so nobody waits there for the file of a record. Here both files have older records of
    /// their own, as from a device that has not heard of the tag.
    @Test func goesOnceItsPhotoIsFound() throws {
        try library.change(candidates, at: Date(timeIntervalSince1970: 1_770_010_000)) { $1.rating = 4 }
        try library.bringUpToDate()
        #expect(try tags == [place.filename: [], kept.filename: [hidden]])
        try FileManager.default.removeItem(at: file(candidates[0]))
        try library.bringUpToDate()
        #expect(try tags == [place.filename: []])
        #expect(try library.record(of: candidates[1])?.values.tags == [hidden])
    }

    // MARK: - In memory

    /// A record that states no identifier, as one of another program that knows the size and the time.
    func record(_ tag: TagPath, size: Int, changed: Double) -> StoredRecord {
        let time = Date(timeIntervalSince1970: changed)
        var record = StoredRecord(
            Record(filename: "", size: size, values: RecordValues(tags: [tag]), changed: time))
        record.modified = 1_770_000_000 + size
        return record
    }

    /// What an update makes of these records, by their places. The files are those that the library here has, and `others`, with
    /// their sizes.
    func upToDate(_ records: [PhotoPath: StoredRecord], others: [PhotoPath: Int] = [:]) -> [PhotoPath: StoredRecord] {
        var files: [String: [String: FileStamp]] = [:]
        for (photo, size) in [(place, 1300)] + candidates.map({ ($0, 1200) }) + others.map({ ($0.key, $0.value) }) {
            files[photo.folder, default: [:]][photo.filename] = FileStamp(size: size, modified: 1_770_000_000 + size)
        }
        var folders: [String: PhotoFolder] = [:]
        for folder in Set(files.keys).union(records.keys.map(\.folder)) {
            var tags = TagFile()
            for (photo, record) in records where photo.folder == folder { tags[photo.filename] = record }
            folders[folder] = PhotoFolder(path: folder, tags: tags)
            folders[folder]?.photos = files[folder] ?? [:]
        }
        let all = PhotoFolders(folders: folders, files: files, unreadable: [])
        var records = UpToDateRecords(all, [], restricted: [])
        all.withhold(records.changesOfAll())
        return Dictionary(
            uniqueKeysWithValues: all.folders.values.flatMap { folder in
                folder.tags.records.map { (folder.photo($0.name), $0.stored) }
            })
    }

    /// Its filename no longer tells which photo it is about.
    @Test func statesItsPhoto() {
        let after = upToDate([
            place: record(hidden, size: 1200, changed: 1), "京都/a.png": record("其他", size: 1300, changed: 1),
        ])
        #expect(Set(after.keys) == [place, kept])
        #expect(after[place]?.record.values.tags == ["其他"])
        #expect(after[kept]?.record.values.tags == [hidden])
        #expect(after[kept]?.stated.photo?.hasPrefix("旅行/a.png/1200/") == true)
    }

    /// Another photo that is missing has the first of the names.
    @Test func takesTheNameOfNoOtherRecord() {
        let after = upToDate([
            place: record(hidden, size: 1200, changed: 1), "京都/a.png": record("其他", size: 1300, changed: 1),
            kept: record("早先", size: 1100, changed: 1),
        ])
        #expect(after.mapValues(\.record.values.tags) == [place: ["其他"], kept: ["早先"], "旅行/a.png (3)": [hidden]])
    }

    /// The photo has another record, whose place is free: that one is enough, and has the newest values.
    @Test func isNotKeptTwice() {
        var other = record("早先", size: 1200, changed: 1)
        var newest = record(hidden, size: 1200, changed: 2)
        let photo = PhotoIdentifier(
            place: place, stamp: FileStamp(size: 1200, modified: 1_770_001_200)
        ).text
        (other.stated.photo, newest.stated.photo) = (photo, photo)
        let after = upToDate([place: newest, "京都/a.png": record("其他", size: 1300, changed: 1), "龍/x.png": other])
        #expect(after.mapValues(\.record.values.tags) == [place: ["其他"], "龍/x.png": [hidden]])
    }

    /// Other photos are at the places of both its records. It is kept once, beside the first of them, with the newest values
    /// and the number of copies that this one states: without it, the photo could be taken for the only copy that is left.
    @Test func isKeptBesideTheFirstOfItsRecords() {
        var other = record("早先", size: 1200, changed: 1)
        var newest = record(hidden, size: 1200, changed: 2)
        let photo = PhotoIdentifier(
            place: place, stamp: FileStamp(size: 1200, modified: 1_770_001_200)
        ).text
        other.stated = StatedIdentifier(photo: photo, copies: 2)
        newest.stated.photo = photo
        let after = upToDate(
            [
                place: newest, "京都/x.png": other, "大阪/a.png": record("其他", size: 1300, changed: 1),
                "大阪/x.png": record("早先", size: 1400, changed: 1),
            ], others: ["京都/x.png": 1400])
        let expected: [PhotoPath: [TagPath]] = [
            place: ["其他"], "京都/x.png": ["早先"], "京都/x.png (2)": [hidden],
        ]
        #expect(after.mapValues(\.record.values.tags) == expected)
        #expect(after["京都/x.png (2)"]?.stated.copies == 2)
    }
}
