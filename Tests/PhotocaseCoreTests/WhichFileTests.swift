import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct WhichFileTests {
    /// The photo is as it was before it was changed, and the record says what it was like then only in its identifier. What
    /// exiftool left is like what the record states, but it is no photo by its name.
    @Test(arguments: ["甲/a.png_original", "甲/c.png"] as [PhotoPath])
    func findsAPhotoBesideWhatIsLeftOfIt(other: PhotoPath) {
        let (old, new) = (FileStamp(size: 5, modified: 1_000), FileStamp(size: 6, modified: 2_000))
        var record = StoredRecord(Record(filename: "a.png", size: new.size, values: RecordValues(), changed: nil))
        record.modified = new.modified
        record.stated.photo = PhotoIdentifier(place: "甲/a.png", stamp: old).text
        let which = WhichFile(
            StatedPhotos(
                lines: [], records: [("甲/a.png", record)],
                files: [ListedFile(place: other, stamp: new), ListedFile(place: "乙/a.png", stamp: old)]))
        #expect(which.photo[1] == (other.isNamedAsPhoto ? nil : 0))
    }

    /// An editing program can have given the record the name of what it left.
    @Test func findsAPhotoWhoseRecordHasTheNameOfWhatIsLeftOfIt() {
        let (stamp, left): (FileStamp, PhotoPath) = (FileStamp(size: 5, modified: 1_000), "甲/a.png_original")
        let values = RecordValues()
        var record = StoredRecord(Record(filename: left.filename, size: stamp.size, values: values, changed: nil))
        record.modified = stamp.modified
        record.stated.photo = PhotoIdentifier(place: "甲/a.png", stamp: stamp).text
        let which = WhichFile(
            StatedPhotos(
                lines: [], records: [(left, record)],
                files: [ListedFile(place: left, stamp: stamp), ListedFile(place: "乙/a.png", stamp: stamp)]))
        #expect(which.photo == [nil, 0])
    }

    /// What moved from `甲/a.png`, where its record still is, and what is in the folder whose tag file cannot be read.
    enum There: CaseIterable {
        /// The photo, as the log says.
        case itself
        /// The same, but the log states no time, and only the place tells that it is the photo.
        case itselfByItsPlace
        /// What exiftool leaves of the photo, which is elsewhere.
        case otherKind
        /// Nothing that is like it.
        case none
    }

    /// A file in a folder whose tag file cannot be read "becomes no photo's", and "can be each photo that it fits"
    /// (RECORDS-46.1). So one elsewhere that only looks like the photo is not taken for it. One that is no photo by its name
    /// stands in nobody's way.
    @Test(arguments: There.allCases)
    func leavesAPhotoThatCanBeInAFolderThatCannotBeRead(there: There) {
        let (stamp, start): (FileStamp, PhotoPath) = (FileStamp(size: 5, modified: 1_000), "甲/a.png")
        var record = StoredRecord(Record(filename: "a.png", size: stamp.size, values: RecordValues(), changed: nil))
        if there != .itselfByItsPlace { record.modified = stamp.modified }
        let end: PhotoPath = there == .otherKind ? "密/a.png_original" : "密/b.png"
        var files = [ListedFile(place: "乙/a.png", stamp: stamp)]
        if there != .none { files.append(ListedFile(place: end, stamp: stamp, isUnknown: true)) }
        let time = Date(timeIntervalSince1970: 1_000)
        var line = LoggedChange(id: "1", device: Device(id: "mac", name: "Mac"), time: time, undoes: nil, records: [])
        if there == .itself || there == .itselfByItsPlace {
            let modified = there == .itself ? time : nil
            line.moves = [
                LoggedMove(
                    from: start, to: end, size: stamp.size, modified: modified, stated: StatedIdentifier(), record: nil)
            ]
        }
        let which = WhichFile(StatedPhotos(lines: [line], records: [(start, record)], files: files))
        let isFound = there == .otherKind || there == .none
        #expect(which.file == [isFound ? 0 : nil])
        #expect(which.photo == (isFound ? [0] : [nil]) + (there == .none ? [] : [nil]))
    }

    /// The photo is at `乙`, where its record is. One like it is at `甲`, the last place that the logs name (step 4). As long as
    /// nobody changes the photo, its own place comes first (step 1). Another program then changes it. If no more files are like
    /// it than the record says, "those that fit are then the copies" (step 3), else it can be one of them. All of this is so
    /// also where one more is in a folder whose tag file cannot be read.
    @Test(arguments: [false, true]) func isAtTheSamePlaceAlsoWhereACopyIsInSuchAFolder(isUnknown: Bool) {
        let (old, new) = (FileStamp(size: 5, modified: 1_000), FileStamp(size: 6, modified: 2_000))
        let (place, start): (PhotoPath, PhotoPath) = ("乙/a.png", "甲/a.png")
        let time = Date(timeIntervalSince1970: 1_500)
        for (stamp, copies, expected) in [(old, 1, place), (new, 2, place), (new, 1, start)] {
            var record = StoredRecord(
                Record(filename: "a.png", size: old.size, values: RecordValues(rating: 3), changed: time))
            record.modified = old.modified
            record.stated = StatedIdentifier(photo: PhotoIdentifier(place: start, stamp: old).text, copies: copies)
            var entry = LoggedRecord(
                photo: start, size: old.size, modified: Date(timeIntervalSince1970: 1_000), changed: time,
                before: RecordValues(), after: RecordValues(rating: 3))
            entry.stated.photo = record.stated.photo
            let line = LoggedChange(
                id: "1", device: Device(id: "mac", name: "Mac"), time: time, undoes: nil, records: [entry])
            let files = [
                ListedFile(place: place, stamp: stamp), ListedFile(place: start, stamp: old),
                ListedFile(place: "密/b.png", stamp: old, isUnknown: isUnknown),
            ]
            let which = WhichFile(StatedPhotos(lines: [line], records: [(place, record)], files: files))
            #expect(which.file[0].map { files[$0].place } == expected, "\(stamp.size) bytes, \(copies) copies")
        }
    }
}
