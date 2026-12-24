import Foundation
import Testing

@testable import PhotocaseCore

/// What becomes of the records that a photo list knows, where photos and tag files come and go.
@Suite struct KnownRecordsTests {
    let secret: TagPath = "分級|限制級"
    let thumbnails: Thumbnails
    /// The size and the time of the photos here, and those of a photo that another program changed.
    let old = FileStamp(size: 5, modified: 1_000)
    let new = FileStamp(size: 6, modified: 2_000)

    init() throws { thumbnails = try KnownFilesTests().noThumbnails() }

    /// `photo` is the place in the identifier that the record states.
    func record(_ tags: [TagPath], photo: PhotoPath? = nil, changed: TimeInterval? = nil) -> StoredRecord {
        let changed = changed.map { Date(timeIntervalSince1970: $0) }
        var record = StoredRecord(
            Record(filename: "", size: nil, values: RecordValues(tags: tags), changed: changed))
        record.stated.photo = photo.map { PhotoIdentifier(place: $0, stamp: old).text }
        return record
    }

    /// The photo list of a refresh. The next one, for which nothing has changed, makes the same.
    func list(
        _ files: [PhotoPath: FileStamp], _ records: [PhotoPath: StoredRecord], reported: [RecordWithoutFile] = [],
        isRestricted: Bool = true, after last: StoredPhotoList? = nil
    ) -> StoredPhotoList {
        let listing = Dictionary(grouping: files, by: \.key.folder).mapValues { files in
            Dictionary(uniqueKeysWithValues: files.map { ($0.key.filename, $0.value) })
        }
        var tags = listing.mapValues { _ in TagFile() }
        for (place, record) in records { tags[place.folder, default: TagFile()][place.filename] = record }
        let items = listing.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        func next(_ last: StoredPhotoList?) -> StoredPhotoList {
            StoredPhotoList(
                items: items.map { MainFile(photo: $0.photo($0.candidates[0]), files: $0.files) },
                files: KnownFiles(listing, last: last, thumbnails: thumbnails),
                records: RecordsNow(tags: tags, reported: reported, restricted: isRestricted ? [secret] : []),
                after: last,
                isUnlisted: { _ in false }, mayGetRecord: { _ in false })
        }
        let list = next(last)
        #expect(next(list) == list)
        return list
    }

    /// The items whose record is not known.
    func unknown(_ list: StoredPhotoList) -> [String] {
        PhotoList(list).items.filter { $0.record == .unreadable }.map(\.photo.path)
    }

    /// Photos can have one size and one time, or times that are the same.
    @Test(arguments: [0, 2]) func takesOneRecordForOnePhoto(seconds: Int) {
        let other = FileStamp(size: old.size, modified: old.modified + seconds)
        let last = list(
            ["甲/a.jpg": old, "甲/b.jpg": other], ["甲/a.jpg": record([secret]), "甲/b.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["乙/c.jpg": old, "乙/d.jpg": other, "乙/e.jpg": old]
        var records = ["乙/c.jpg": record([secret], photo: "乙/c.jpg")] as [PhotoPath: StoredRecord]
        #expect(unknown(list(files, records, after: last)) == ["乙/d.jpg", "乙/e.jpg"])
        records["乙/d.jpg"] = record([secret], photo: "乙/d.jpg")
        #expect(unknown(list(files, records, after: last)).isEmpty)
    }

    @Test func keepsManyPhotosThatAreTheSameOnce() {
        func files(_ folder: String) -> [PhotoPath: FileStamp] {
            Dictionary(uniqueKeysWithValues: (0..<500).map { (PhotoPath(folder: folder, filename: "\($0).jpg"), old) })
        }
        let last = list(files("甲"), files("甲").mapValues { _ in record([secret]) })
        let moved = list(files("乙"), [:], after: last)
        #expect(unknown(moved).count == 500)
        #expect(moved.away?.map(\.photos.count) == [500])
        #expect(unknown(list(files("乙"), files("甲").mapValues { _ in record([secret]) }, after: moved)).count == 500)
        #expect(unknown(list(files("乙"), files("乙").mapValues { _ in record([secret]) }, after: moved)).isEmpty)
    }

    /// The record of a photo that is new to the list says nothing of the others that can be the lost one.
    @Test func believesARecordOfAnotherPhotoForItsFileAlone() {
        let last = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret], photo: "甲/a.jpg", changed: 1)])
        let files: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "乙/b.jpg": old]
        let other = record(["地點|京都"], photo: "丙/b.jpg", changed: 2)
        #expect(unknown(list(files, ["乙/b.jpg": other], after: last)) == ["乙/a.jpg"])
        // One without a time can be a first record, for lack of the lost one.
        let first = record(["地點|京都"], photo: "乙/b.jpg")
        #expect(unknown(list(files, ["乙/b.jpg": first], after: last)) == ["乙/a.jpg", "乙/b.jpg"])
    }

    /// `b.jpg` was edited in place, and what is left of it has the time that `a.jpg` had: its record can be that of
    /// either, but not of both.
    @Test func takesOneRecordForOneOfTwoPhotos() {
        let records = ["甲/a.jpg": record([secret]), "甲/b.jpg": record([secret])] as [PhotoPath: StoredRecord]
        let last = list(["甲/a.jpg": old, "甲/b.jpg": old], records)
        let edited: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "甲/b.jpg": new, "甲/b.jpg_original": old]
        #expect(unknown(list(edited, ["甲/b.jpg": record([secret])], after: last)) == ["乙/a.jpg"])
    }

    /// The record of a photo is looked for where the photo appeared, and only then at the path that it had.
    @Test func findsTheRecordsOfPhotosThatChangedPlaces() {
        let other = record(["地點|京都"])
        let last = list(["甲/a.jpg": new, "甲/b.jpg": old], ["甲/a.jpg": other, "甲/b.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/b.jpg": new]
        #expect(unknown(list(files, ["甲/a.jpg": record([secret]), "甲/b.jpg": other], after: last)).isEmpty)
    }

    /// A tag counts that was restricted at a refresh since the record was lost, though it is not any more.
    @Test func remembersWhatWasRestricted() {
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old]
        let lost = list(files, [:], after: list(files, ["甲/a.jpg": record([secret])]))
        let free = list(files, [:], isRestricted: false, after: lost)
        let first = ["甲/a.jpg": record([])] as [PhotoPath: StoredRecord]
        #expect(unknown(list(files, first, isRestricted: false, after: free)) == ["甲/a.jpg"])
    }

    /// The drive can bring what an editing program left of a photo before the photo.
    @Test func findsThePhotoThatComesAfterWhatIsLeftOfIt() {
        let first = list(["甲/a.png": old], ["甲/a.png": record([secret])])
        let left = list(["甲/a.png": old, "乙/b.png_original": old], ["甲/a.png": record([secret])], after: first)
        #expect(unknown(left).isEmpty)
        let edited: [PhotoPath: FileStamp] = ["乙/b.png": new, "乙/b.png_original": old]
        #expect(unknown(list(edited, [:], after: left)) == ["乙/b.png"])
    }

    /// What is left of a photo is named after it, also where another photo has it in its item.
    @Test func findsThePhotoThatWhatIsLeftIsNamedAfter() {
        let last = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["乙/b.heic": new, "乙/b.jpg": new, "乙/b.jpg_original": old]
        let list = list(files, [:], after: last)
        #expect(PhotoList(list).items.map(\.files) == [["b.heic", "b.jpg_original"], ["b.jpg"]])
        #expect(unknown(list) == ["乙/b.jpg"])
    }

    /// A record that waits for a person is not lost to the files that it is reported with.
    @Test func hidesAPhotoThatAWaitingRecordIsNotReportedWith() {
        let place: PhotoPath = "甲/a.jpg"
        let last = list([place: old], [place: record([secret], photo: place, changed: 1)])
        let files: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "乙/b.jpg": old]
        let waiting = [place: record([secret], photo: place, changed: 1)]
        let reported = [RecordWithoutFile(record: place, couldTake: ["乙/a.jpg"])]
        let waits = list(files, waiting, reported: reported, after: last)
        #expect(unknown(waits) == ["乙/b.jpg"])
        // Another photo has come to its place, and it is nowhere any more.
        let gone = list(files.merging([place: new]) { $1 }, [place: record([])], after: waits)
        #expect(unknown(gone) == ["乙/a.jpg", "乙/b.jpg"])
        // Somebody took the restricted tag off it while it waited.
        let changed = list(files, [place: record([], photo: place, changed: 2)], reported: reported, after: last)
        #expect(changed.away?.first { $0.waits == true }?.records.map(\.restricted) == [nil])
    }

    /// The time that counts is the one that the main file's record stated when the other file's was lost.
    @Test func believesALaterChangeOfTheMainFile() {
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/a.cr2": new]
        func records(_ changed: TimeInterval) -> [PhotoPath: StoredRecord] {
            ["甲/a.jpg": record([], photo: "甲/a.jpg", changed: changed)]
        }
        let last = list(files, records(5).merging(["甲/a.cr2": record([secret])]) { $1 })
        #expect(unknown(last).isEmpty)
        let lost = list(files, records(6), after: last)
        #expect(unknown(lost) == ["甲/a.jpg"])
        #expect(unknown(list(files, records(6), after: lost)) == ["甲/a.jpg"])
        #expect(unknown(list(files, records(7), after: lost)).isEmpty)
    }
}
