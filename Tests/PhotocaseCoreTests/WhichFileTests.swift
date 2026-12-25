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
}
