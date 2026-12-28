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

    /// `photo` is the place in the identifier that the record states, and `stamp` what else is in it.
    func record(
        _ tags: [TagPath], photo: PhotoPath? = nil, _ stamp: FileStamp? = nil, changed: TimeInterval? = nil
    ) -> StoredRecord {
        let changed = changed.map { Date(timeIntervalSince1970: $0) }
        var record = StoredRecord(
            Record(filename: "", size: nil, values: RecordValues(tags: tags), changed: changed))
        record.stated.photo = photo.map { PhotoIdentifier(place: $0, stamp: stamp ?? old).text }
        return record
    }

    /// The photo list of a refresh. The next one, for which nothing has changed, makes the same. `unlisted` is a folder that
    /// lists nothing for now, and `own` the list that the last refresh on this device gave, where another device has
    /// written `last` since.
    func list(
        _ files: [PhotoPath: FileStamp], _ records: [PhotoPath: StoredRecord], reported: [RecordWithoutFile] = [],
        isRestricted: Bool = true, unlisted: String? = nil, after last: StoredPhotoList? = nil,
        and own: StoredPhotoList? = nil
    ) -> StoredPhotoList {
        let listing = Dictionary(grouping: files, by: \.key.folder).mapValues { files in
            Dictionary(uniqueKeysWithValues: files.map { ($0.key.filename, $0.value) })
        }
        var tags = listing.mapValues { _ in TagFile() }
        for (place, record) in records { tags[place.folder, default: TagFile()][place.filename] = record }
        let items = listing.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        func next(_ last: StoredPhotoList?, _ own: StoredPhotoList? = nil) -> StoredPhotoList {
            StoredPhotoList(
                items: items.map { MainFile(photo: $0.photo($0.candidates[0]), files: $0.files) },
                files: KnownFiles(listing, last: last, thumbnails: thumbnails) { $0 == unlisted },
                records: RecordsNow(
                    tags: tags, reported: reported, restricted: isRestricted ? [secret] : [], moves: []),
                after: last, and: own, isUnlisted: { $0 == unlisted }, mayGetRecord: { _ in false })
        }
        let list = next(last, own)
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

    /// What is left of `b.jpg` has the time that `a.jpg` had. So it can be this photo, but its record says nothing of another
    /// file that can: it may have been edited where it was.
    @Test func believesTheRecordOfAnEditedPhotoForItsFileAlone() {
        let (a, b): (PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/b.jpg")
        let last = list([a: old, b: old], [a: record([secret])])
        let edited: [PhotoPath: FileStamp] = [b: new, "甲/b.jpg_original": old]
        #expect(unknown(list(edited, [:], after: last)) == ["甲/b.jpg"])
        #expect(unknown(list(edited, [b: record([secret])], after: last)).isEmpty)
        let moved = edited.merging(["乙/a.jpg": old]) { $1 }
        #expect(unknown(list(moved, [b: record([secret])], after: last)) == ["乙/a.jpg"])
    }

    /// An edited photo took its record along to where somebody moved it, with its video or without it. A drive can bring the tag
    /// file there after the photo, or both before it takes the old ones away.
    @Test(arguments: ["乙/a.MOV", "甲/a.MOV"])
    func findsTheRecordOfAnEditedPhotoThatWasBesideAVideo(video: PhotoPath) {
        let (stamp, own) = (FileStamp(size: 9, modified: 1_000), record([secret], photo: "甲/a.jpg", changed: 1))
        let before: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/a.MOV": stamp]
        let last = list(before, ["甲/a.jpg": own])
        let moved: [PhotoPath: FileStamp] = ["乙/a.jpg": new, video: stamp]
        #expect(unknown(list(moved, ["乙/a.jpg": own], after: last)).isEmpty)

        let without = list(moved, [:], after: last)
        #expect(unknown(without) == [video.folder + "/a." + (video.folder == "乙" ? "jpg" : "MOV")])
        #expect(unknown(list(moved, ["乙/a.jpg": own], after: without)).isEmpty)
        for records in [["乙/a.jpg": own], ["乙/a.jpg": own, "甲/a.jpg": own]] as [[PhotoPath: StoredRecord]] {
            let both = list(before.merging(moved) { $1 }, records, after: last)
            #expect(unknown(list(moved, ["乙/a.jpg": own], after: both)).isEmpty)
        }
    }

    /// A photo is the one whose identifier its record states, and no other that is like it, or that was at its path.
    @Test func takesAPhotoForTheOneThatItsRecordStates() {
        let (a, b): (PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/b.jpg")
        let alike = list([a: old, b: old], [a: record([secret], photo: a), b: record([], photo: b)])
        let moved = list(["乙/a.jpg": old, "乙/b.jpg": old], ["乙/b.jpg": record([], photo: b)], after: alike)
        #expect(unknown(moved) == ["乙/a.jpg"])
        // So it is where both records were lost, and one is there again.
        let lost = list(
            ["乙/a.jpg": old, "乙/b.jpg": old], [:],
            after: list([a: old, b: old], [a: record([secret]), b: record([secret])]))
        let back = list(["乙/a.jpg": old, "乙/b.jpg": old], ["乙/a.jpg": record([secret], photo: a)], after: lost)
        #expect(unknown(back) == ["乙/b.jpg"])
        // One that is found is lost to no other file, also where somebody took the restricted tag off it since.
        let copied = list(["乙/a.jpg": old, "乙/b.jpg": old], [:], after: list([a: old], [a: record([secret])]))
        let changed = ["乙/a.jpg": record([], photo: a, changed: 9)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["乙/a.jpg": old, "乙/b.jpg": old], changed, after: copied)).isEmpty)
        // An older tag file has `a.jpg`, and `b.jpg` is new to the list, and private too.
        let older = ["乙/a.jpg": record([], photo: a), "乙/b.jpg": record([secret])] as [PhotoPath: StoredRecord]
        let alone = list([a: old], [a: record([secret], photo: a)])
        #expect(unknown(list(["乙/a.jpg": old, "乙/b.jpg": old], older, after: alone)) == ["乙/a.jpg"])

        let last = list([a: old, b: new], [a: record([secret], photo: a), b: record([secret], photo: b, new)])
        let replaced = list([a: new, "乙/a.jpg": old], [a: record([secret], photo: b, new)], after: last)
        #expect(unknown(replaced) == ["乙/a.jpg"])
    }

    /// Another program wrote a record of a photo for which one waited, and once the photo is moved it has the latter.
    @Test func hidesAPhotoThatGetsTheRecordThatWaitedForIt() {
        let (gone, place): (PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/b.jpg")
        let first = record([], photo: gone)
        let last = list(
            [place: old], [gone: first, place: record([secret])],
            reported: [RecordWithoutFile(record: gone, couldTake: [place])], after: list([gone: old], [gone: first]))
        #expect(last.away?.map(\.waits) == [true])
        let moved = list(["乙/b.jpg": old], ["乙/b.jpg": first, place: record([secret])], after: last)
        #expect(unknown(moved) == ["乙/b.jpg"])
    }

    /// The record of a photo is looked for where the photo appeared, and only then at the path that it had.
    @Test func findsTheRecordsOfPhotosThatChangedPlaces() {
        let other = record(["地點|京都"])
        let last = list(["甲/a.jpg": new, "甲/b.jpg": old], ["甲/a.jpg": other, "甲/b.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/b.jpg": new]
        #expect(unknown(list(files, ["甲/a.jpg": record([secret]), "甲/b.jpg": other], after: last)).isEmpty)
        // Of two that are alike, the one with the restricted tag chooses first.
        let alike = list(["甲/a.jpg": old, "甲/b.jpg": old], ["甲/a.jpg": other, "甲/b.jpg": record([secret])])
        let moved: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "乙/b.jpg": old]
        #expect(unknown(list(moved, ["乙/a.jpg": record([secret]), "乙/b.jpg": other], after: alike)).isEmpty)
        // Neither is the other one while both are at their paths, though another program changed them.
        let changed = list(["甲/a.jpg": new, "甲/b.jpg": new], ["甲/a.jpg": other], after: alike)
        #expect(unknown(changed) == ["甲/b.jpg"])
    }

    /// Where a folder lists nothing for a while, its photo can still be the one whose record is lost.
    @Test func remembersALostRecordOfAFolderThatListsNothing() {
        let place: PhotoPath = "甲/a.jpg"
        let found = list([place: old], [place: record([secret])])
        // The list has the record with the photo then.
        #expect(list([:], [:], unlisted: "甲", after: found).away == nil)
        let lost = list([place: old], [:], after: found)
        let away = list([:], [:], unlisted: "甲", after: lost)
        #expect(unknown(list([place: old], [:], after: away)) == ["甲/a.jpg"])
    }

    /// While a folder lists nothing, a photo that is like one in it and has the same name can move. Its record tells.
    @Test func remembersAPhotoOfAFolderThatListsNothingWhereOneLikeItMoved() {
        let (place, other, moved): (PhotoPath, PhotoPath, PhotoPath) = ("甲/a.jpg", "乙/c.jpg", "丙/a.jpg")
        let found = list([place: old, other: old], [place: record([secret]), other: record([])])
        let records = [moved: record([], photo: other)] as [PhotoPath: StoredRecord]
        let away = list([moved: old], records, unlisted: "甲", after: found)
        #expect(unknown(list([place: old, moved: old], records, after: away)) == ["甲/a.jpg"])
        // Where the photo itself moved, the list has it only there.
        let own = [moved: record([secret], photo: place)] as [PhotoPath: StoredRecord]
        #expect(list([moved: old], own, unlisted: "甲", after: found).unlisted == nil)
    }

    /// While a folder lists nothing, its photo does not become that of a record that waits in another one.
    @Test func leavesAPhotoOfAFolderThatListsNothingItsRecord() {
        let (place, waiting): (PhotoPath, PhotoPath) = ("甲/a.jpg", "乙/b.jpg")
        let records = [place: record([]), waiting: record([secret])] as [PhotoPath: StoredRecord]
        let reported = [RecordWithoutFile(record: waiting, couldTake: ["乙/c.jpg"])]
        let away = list(
            ["乙/c.jpg": old], [waiting: record([secret])], reported: reported, unlisted: "甲",
            after: list([place: old, waiting: old], records))
        #expect(unknown(list([place: old, "乙/c.jpg": old], records, reported: reported, after: away)).isEmpty)
    }

    // MARK: - What only the list of this device's last refresh knows

    /// Another device wrote the list while it did not have `甲/a.jpg`, or there is no list for a moment.
    @Test func remembersWhatTheOtherListDoesNotName() {
        let (place, other): (PhotoPath, PhotoPath) = ("甲/a.jpg", "乙/b.jpg")
        let own = list([place: old], [place: record([secret])])
        let files = [place: old, other: new]
        for last in [list([other: new], [:]), list([place: new, other: new], [:]), nil] {
            #expect(unknown(list(files, [:], after: last, and: own)) == [place.path])
            #expect(unknown(list(files, [place: record([secret])], after: last, and: own)).isEmpty)
            // The folder of the photo can list nothing meanwhile.
            let away = list([other: new], [:], unlisted: "甲", after: last, and: own)
            #expect(unknown(list(files, [:], after: away)) == [place.path])
        }
        // One that names the photo as it is says what is known of it.
        #expect(unknown(list(files, [:], after: list(files, [:]), and: own)).isEmpty)
    }

    /// The other device has listed a photo at its new place already, before the tag file there had come.
    @Test func looksForAPhotoSinceThisDevicesList() {
        let own = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["乙/a.jpg": old]
        #expect(unknown(list(files, [:], after: list(files, [:]), and: own)) == ["乙/a.jpg"])
    }

    /// Each list knows one of two photos that are alike, and one record has come.
    @Test func takesOneRecordForOnePhotoOfBothLists() {
        let (own, other) = (list(["甲/a.jpg": old], ["甲/a.jpg": record([secret])]), "甲/b.jpg" as PhotoPath)
        let files: [PhotoPath: FileStamp] = ["乙/c.jpg": old, "乙/d.jpg": old]
        let last = list([other: old], [other: record([secret])])
        #expect(unknown(list(files, ["乙/c.jpg": record([secret])], after: last, and: own)) == ["乙/d.jpg"])
        // Where both know the same one, it is lost once.
        let lost = [own, own].map { list(["甲/a.jpg": old], [:], after: $0) }
        #expect(list(["甲/a.jpg": old], [:], after: lost[0], and: lost[1]) == lost[0])
    }

    /// The tag was restricted when one of the lists was made.
    @Test(arguments: [false, true]) func remembersWhatWasRestrictedInEitherList(isInOwn: Bool) {
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old]
        let last = list(["乙/b.jpg": new], [:], isRestricted: !isInOwn)
        let own = list(files, ["甲/a.jpg": record([secret])], isRestricted: isInOwn)
        let first = ["甲/a.jpg": record([])] as [PhotoPath: StoredRecord]
        #expect(unknown(list(files, first, isRestricted: false, after: last, and: own)) == ["甲/a.jpg"])
        // Also where both name the photo.
        let both = [isInOwn, !isInOwn].map { list(files, ["甲/a.jpg": record([secret])], isRestricted: !$0) }
        #expect(unknown(list(files, first, isRestricted: false, after: both[0], and: both[1])) == ["甲/a.jpg"])
    }

    /// Both lists know that the record is lost. Another program has changed the photo since the one in the library was made,
    /// so only this device knows what it was like before somebody moved it.
    @Test(arguments: [false, true]) func looksForWhatAPhotoWasLikeLast(hadRecord: Bool) {
        let found = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret], photo: "甲/a.jpg")])
        let last = list(["甲/a.jpg": old], [:], after: found)
        let changed = hadRecord ? ["甲/a.jpg": record([secret], photo: "甲/a.jpg")] : [:] as [PhotoPath: StoredRecord]
        let own = list(["甲/a.jpg": new], changed, after: last)
        let now = list(["乙/a.jpg": new], [:], after: last, and: own)
        #expect(unknown(now) == ["乙/a.jpg"])
        #expect(unknown(list(["乙/a.jpg": new], ["乙/a.jpg": record([secret], photo: "甲/a.jpg")], after: now)).isEmpty)
        // The list keeps the record once, so that finding it once is enough, also for a photo that is at the old path.
        let files = ["甲/a.jpg": FileStamp(size: 7, modified: 3_000), "乙/a.jpg": new] as [PhotoPath: FileStamp]
        let both = list(files, [:], after: last, and: own)
        #expect(Set(unknown(both)) == ["甲/a.jpg", "乙/a.jpg"] && both.away?.flatMap(\.records).count == 1)
        #expect(unknown(list(files, ["乙/a.jpg": record([secret], photo: "甲/a.jpg")], after: both)).isEmpty)
        // It was gone for a moment, while the other photo was at its path already.
        let without = list(["甲/a.jpg": FileStamp(size: 7, modified: 3_000)], [:], after: own)
        #expect(Set(unknown(list(files, [:], after: last, and: without))) == ["甲/a.jpg", "乙/a.jpg"])
    }

    /// The library's list knows that a record is lost, and only this device has seen another photo at that path since. Where
    /// that one is moved, it is not taken for the lost one.
    @Test func takesNoOtherPhotoForTheLostOne() {
        let found = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret], photo: "甲/a.jpg")])
        let last = list(["甲/a.jpg": old], [:], after: found)
        let own = list(["甲/a.jpg": new], [:])
        #expect(unknown(list(["乙/a.jpg": old, "乙/b.jpg": new], [:], after: last, and: own)) == ["乙/a.jpg"])
    }

    /// A tag counts that was restricted at a refresh since, or at the one that found the record, though it is not any more.
    @Test func remembersWhatWasRestricted() {
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old]
        let first = ["甲/a.jpg": record([])] as [PhotoPath: StoredRecord]
        let found = list(files, ["甲/a.jpg": record([secret])])
        #expect(unknown(list(files, first, isRestricted: false, after: found)) == ["甲/a.jpg"])
        let free = list(files, [:], isRestricted: false, after: list(files, [:], after: found))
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

    /// What is left of a photo is named after it, also where another photo has it in its item, or else is in its item.
    @Test func findsThePhotoThatWhatIsLeftIsNamedAfter() {
        let last = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["乙/b.heic": new, "乙/b.jpg": new, "乙/b.jpg_original": old]
        let list = list(files, [:], after: last)
        #expect(PhotoList(list).items.map(\.files) == [["b.heic", "b.jpg_original"], ["b.jpg"]])
        #expect(unknown(list) == ["乙/b.jpg"])
        let other: [PhotoPath: FileStamp] = ["乙/b.heic": new, "乙/b.jpg": new, "乙/b.bak": old]
        #expect(unknown(self.list(other, [:], after: last)) == ["乙/b.heic"])
        // Where that photo was there before, as it is now, it is not left of the new one beside it.
        let both = self.list(["甲/a.jpg": old, "乙/b.jpg": new], ["甲/a.jpg": record([secret])])
        #expect(unknown(self.list(files, [:], after: both)).isEmpty)
    }

    /// A record that waits for a person is not lost to the files that it is reported with. Of these, `c.jpg` was there
    /// already, and cannot be its photo.
    @Test func hidesAPhotoThatAWaitingRecordIsNotReportedWith() {
        let (place, copy): (PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/c.jpg")
        let last = list([place: old, copy: old], [place: record([secret], photo: place, changed: 1)])
        let files: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "乙/b.jpg": old, copy: old]
        let waiting = [place: record([secret], photo: place, changed: 1)]
        let reported = [RecordWithoutFile(record: place, couldTake: ["乙/a.jpg", copy])]
        let waits = list(files, waiting, reported: reported, after: last)
        #expect(unknown(waits) == ["乙/b.jpg"])
        // Another program took the restricted tag off it, and states no time.
        let first = list(files, [place: record([], photo: place)], reported: reported, after: last)
        #expect(unknown(first) == ["乙/a.jpg", "乙/b.jpg"])
        // Another photo has come to its place, and it is nowhere any more.
        let gone = list(files.merging([place: new]) { $1 }, [place: record([])], after: waits)
        #expect(unknown(gone) == ["乙/a.jpg", "乙/b.jpg"])
        // Somebody took the restricted tag off it while it waited.
        let changed = list(files, [place: record([], photo: place, changed: 2)], reported: reported, after: last)
        #expect(changed.away?.first { $0.waits == true }?.records.map(\.restricted) == [nil])
    }

    /// An item had a raw with tags, whose record is gone with it, and its main file is elsewhere now, or in another item.
    @Test func hidesAnItemThatHadARaw() {
        let last = list(["甲/a.jpg": old, "甲/a.cr2": new], ["甲/a.cr2": record([secret])])
        #expect(unknown(list(["乙/a.jpg": old], [:], after: last)) == ["乙/a.jpg"])

        let records =
            ["甲/a.jpg": record([], photo: "甲/a.jpg"), "甲/a.cr2": record([secret])] as [PhotoPath: StoredRecord]
        let known = list(["甲/a.jpg": old, "甲/a.cr2": new], records)
        let moved = ["乙/a.jpg": record([], photo: "甲/a.jpg")] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["乙/a.jpg": old], moved, after: known)) == ["乙/a.jpg"])

        // The record at the raw's place is another photo's.
        let other = ["甲/a.cr2": record([], photo: "丙/c.cr2", changed: 5)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old], other, after: last)) == ["甲/a.jpg"])

        // The raw is elsewhere, and somebody took the tag off it.
        let taken = ["乙/a.cr2": record([], changed: 5)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old, "乙/a.cr2": new], taken, after: last)).isEmpty)
        // The raw is gone, and what is elsewhere is another photo that is like it.
        let c = record([], photo: "甲/c.jpg", new)
        let withOther = list(
            ["甲/a.jpg": old, "甲/a.cr2": new, "甲/c.jpg": new], ["甲/a.cr2": record([secret]), "甲/c.jpg": c])
        #expect(unknown(list(["甲/a.jpg": old, "乙/c.jpg": new], ["乙/c.jpg": c], after: withOther)) == ["甲/a.jpg"])

        let two: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/a.cr2": new, "甲/b.jpg": old, "甲/b.cr2": new]
        let alike = list(two, ["甲/a.cr2": record([secret]), "甲/b.cr2": record([secret])])
        #expect(unknown(list(["甲/a.jpg": old, "甲/b.jpg": old], [:], after: alike)) == ["甲/a.jpg", "甲/b.jpg"])

        let raw = list(["甲/a.cr2": old, "甲/a.mov": new], ["甲/a.mov": record([secret])])
        let jpeg = FileStamp(size: 7, modified: 3_000)
        #expect(unknown(list(["甲/a.cr2": old, "甲/a.jpg": jpeg], [:], after: raw)) == ["甲/a.jpg"])
    }

    /// A drive brings a raw that was moved after it took it away, and its record last. A copy can come before the raw.
    @Test(arguments: [nil, "甲/a.cr2", "乙/a.cr2"] as [PhotoPath?]) func findsARawThatComesLater(photo: PhotoPath?) {
        let (main, raw): (PhotoPath, PhotoPath) = ("甲/a.jpg", "乙/a.cr2")
        let first = list([main: old, "甲/a.cr2": new], ["甲/a.cr2": record([secret])])
        let gone = list([main: old], [:], after: first)
        #expect(unknown(gone) == ["甲/a.jpg"])
        let back = [raw: record([secret], photo: photo, new)] as [PhotoPath: StoredRecord]
        #expect(unknown(list([main: old, raw: new], back, after: gone)).isEmpty)
        let there = list([main: old, raw: new], [:], after: gone)
        #expect(unknown(there) == ["乙/a.cr2", "甲/a.jpg"])
        #expect(unknown(list([main: old, raw: new], back, after: there)).isEmpty)

        let copy: PhotoPath = "丙/c.cr2"
        let copied = list([main: old, copy: new], [:], after: gone)
        #expect(unknown(copied) == ["丙/c.cr2", "甲/a.jpg"])
        let both = list([main: old, copy: new, raw: new], [:], after: copied)
        #expect(unknown(both) == ["丙/c.cr2", "乙/a.cr2", "甲/a.jpg"])
        // One record is there for one that was lost, and says nothing of another photo that is like it.
        #expect(unknown(list([main: old, copy: new, raw: new], back, after: both)).allSatisfy { $0 == "丙/c.cr2" })
        // It is taken away once more, and comes to a third place.
        let away = list([main: old], [:], after: there)
        #expect(unknown(list([main: old, copy: new], [:], after: away)) == ["丙/c.cr2", "甲/a.jpg"])
    }

    /// An update moved the record with its photo, and no refresh saw that. A record that stated no identifier has one then.
    @Test(arguments: ["甲/a.jpg", "乙/a.jpg"] as [PhotoPath]) func findsARecordThatWaitsWhereNoListHadIt(photo: PhotoPath)
    {
        let (b, c, place): (PhotoPath, PhotoPath, PhotoPath) = ("乙/b.jpg", "乙/c.jpg", "乙/a.jpg")
        let last = list(["甲/a.jpg": old], ["甲/a.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = [b: old, c: old]
        var waiting = record([secret], photo: photo)
        (waiting.record.size, waiting.modified) = (old.size, old.modified)
        let reported = [RecordWithoutFile(record: place, couldTake: [b, c])]
        let waits = list(files, [place: waiting], reported: reported, after: last)
        #expect(unknown(waits).isEmpty)
        // It is known from now on, and can be lost there, and be with a photo again.
        let lost = list(files, [:], after: waits)
        #expect(unknown(lost) == ["乙/b.jpg", "乙/c.jpg"])
        #expect(unknown(list(files, [c: waiting], after: lost)).isEmpty)
        // So it is where the photo was found without it before.
        let hidden = list(files, [:], after: last)
        #expect(unknown(hidden) == ["乙/b.jpg", "乙/c.jpg"])
        // One that states another identifier can be another photo's, and the photos stay hidden until a person has chosen.
        let found = list(files, [place: waiting], reported: reported, after: hidden)
        #expect(unknown(found).count == (photo == place ? 2 : 0))
        #expect(unknown(list(files, [c: waiting], after: found)).isEmpty)
        // One without the restricted tag is only the known one where it says so, or states a later change.
        waiting.record.values.tags = []
        #expect(unknown(list(files, [place: waiting], reported: reported, after: last)).count == 2)
    }

    /// The same, and the photo is gone then.
    @Test func leavesAnItemItsRecordWhereThatOfItsRawIsElsewhere() {
        let last = list(["甲/a.jpg": old, "甲/a.cr2": new], ["甲/a.cr2": record([secret])])
        let moved = ["乙/a.cr2": record([secret], photo: "甲/a.cr2", new)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old], moved, after: last)).isEmpty)
        let other = ["乙/a.cr2": record([secret], photo: "丙/c.cr2", new)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old], other, after: last)) == ["甲/a.jpg"])
        // Another photo came to the raw's place after the record was lost.
        let lost = list(["甲/a.jpg": old], [:], after: last)
        let third = FileStamp(size: 7, modified: 3_000)
        let came = ["甲/a.cr2": record([], changed: 5)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old, "甲/a.cr2": third], came, after: lost)) == ["甲/a.jpg"])
        // The raw came back after an edit, with the record that says so.
        let back = ["甲/a.cr2": record([secret], photo: "甲/a.cr2", new)] as [PhotoPath: StoredRecord]
        #expect(unknown(list(["甲/a.jpg": old, "甲/a.cr2": third], back, after: lost)).isEmpty)
    }

    /// Of two records that wait, a photo whose record had the restricted tag takes the one that has it.
    @Test func takesAWaitingRecordWithTheRestrictedTagFirst() {
        let last = list(["甲/a.jpg": old, "甲/b.jpg": old], ["甲/a.jpg": record([]), "甲/b.jpg": record([secret])])
        let files: [PhotoPath: FileStamp] = ["乙/c.jpg": old, "乙/d.jpg": old, "乙/e.jpg": old]
        func waiting(_ tags: [TagPath], _ place: PhotoPath) -> StoredRecord {
            var record = record(tags, photo: place)
            (record.record.size, record.modified) = (old.size, old.modified)
            return record
        }
        let (a, b): (PhotoPath, PhotoPath) = ("乙/a.jpg", "乙/b.jpg")
        let reported = [a, b].map { RecordWithoutFile(record: $0, couldTake: files.keys.inOrder(of: \.path)) }
        let both = [a: waiting([secret], a), b: waiting([], b)]
        #expect(unknown(list(files, both, reported: reported, after: last)).isEmpty)
        // One is not that of two photos.
        let private2 = list(
            ["甲/a.jpg": old, "甲/b.jpg": old], ["甲/a.jpg": record([secret]), "甲/b.jpg": record([secret])])
        #expect(unknown(list(files, [a: both[a]!], reported: [reported[0]], after: private2)).count == 3)
        // Nor is one that says whose it is.
        let ofB = [b: waiting([secret], "甲/b.jpg")]
        #expect(unknown(list(files, ofB, reported: [reported[1]], after: private2)).count == 3)
    }

    /// A photo has a first record with the identifier of the known one, which waits under the old name with the restricted
    /// tag. A second refresh finds nothing else.
    @Test func findsARecordThatWaitsForAPhotoWithAFirstRecord() {
        let last = list(["甲/c.cr2": old], ["甲/c.cr2": record([secret], photo: "甲/a.jpg")])
        let records =
            ["甲/a.jpg": record([], photo: "甲/a.jpg"), "甲/c.cr2": record([secret])] as [PhotoPath: StoredRecord]
        let reported = [RecordWithoutFile(record: "甲/c.cr2", couldTake: ["甲/a.jpg"])]
        let found = list(["甲/a.jpg": old], records, reported: reported, after: last)
        #expect(unknown(found).isEmpty)
        #expect(list(["甲/a.jpg": old], records, reported: reported, after: found) == found)
        // No report says so any more, and the photo's own record lacks the tag.
        #expect(unknown(list(["甲/a.jpg": old], records, after: found)) == ["甲/a.jpg"])
    }

    /// Another device gave the photo that is still here the record of a photo that was moved to `b.jpg`, so that its list
    /// has that identifier for it. A photo at `b.jpg` that states it is not the one that is still here.
    @Test func hidesAPhotoThatStatesItsOwnPathThoughAnotherHadThat() {
        let (a, other, b): (PhotoPath, PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/c.jpg", "甲/b.jpg")
        let last = list([a: old, other: old], [a: record([secret]), other: record([], photo: b)])
        let moved = [other: record([], photo: b), b: record([], photo: b)] as [PhotoPath: StoredRecord]
        #expect(unknown(list([other: old, b: old], moved, after: last)) == ["甲/b.jpg"])
        // Where that one is gone, this one is it.
        #expect(unknown(list([b: old], [b: record([], photo: b)], after: last)).isEmpty)
    }

    /// The time that counts is the one that the main file's record stated when the other file's was lost.
    @Test func believesALaterChangeOfTheMainFile() {
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "甲/a.cr2": new]
        func records(_ changed: TimeInterval) -> [PhotoPath: StoredRecord] {
            ["甲/a.jpg": record([], photo: "甲/a.jpg", changed: changed)]
        }
        let last = list(files, records(5).merging(["甲/a.cr2": record([secret])]) { $1 })
        #expect(unknown(last).isEmpty)
        // One of the raw that states a time is believed too.
        let changed = records(5).merging(["甲/a.cr2": record([], changed: 6)]) { $1 }
        #expect(unknown(list(files, changed, after: last)).isEmpty)
        let lost = list(files, records(6), after: last)
        #expect(unknown(lost) == ["甲/a.jpg"])
        #expect(unknown(list(files, records(6), after: lost)) == ["甲/a.jpg"])
        #expect(unknown(list(files, records(7), after: lost)).isEmpty)
    }

    /// A change that the main file got while the record of the raw waited for it is no later one once that is lost again.
    @Test func doesNotBelieveAChangeFromBeforeTheRecordWasLostAgain() {
        let (jpeg, raw, place): (PhotoPath, PhotoPath, PhotoPath) = ("乙/a.jpg", "乙/a.cr2", "甲/a.cr2")
        let files: [PhotoPath: FileStamp] = [jpeg: old, raw: new]
        func records(_ changed: TimeInterval) -> [PhotoPath: StoredRecord] {
            [jpeg: record([], photo: "甲/a.jpg", changed: changed)]
        }
        let last = list(
            ["甲/a.jpg": old, place: new], ["甲/a.jpg": record([], changed: 1), place: record([secret])])
        let lost = list(files, records(1), after: last)
        #expect(unknown(lost) == ["乙/a.jpg"])
        let waiting = records(2).merging([place: record([secret], photo: place, new)]) { $1 }
        let waits = list(files, waiting, reported: [RecordWithoutFile(record: place, couldTake: [raw])], after: lost)
        #expect(unknown(waits).isEmpty)
        let away = list(files, [:], after: waits)
        #expect(unknown(list(files, records(2), after: away)) == ["乙/a.jpg"])
        #expect(unknown(list(files, records(3), after: away)).isEmpty)
    }

    /// The record of the main file is lost, and then the file goes too.
    @Test func hidesWhatWasBesideAPhotoWhoseRecordIsLost() {
        let first = list(["甲/a.jpg": old, "甲/a.cr2": new], ["甲/a.jpg": record([secret])])
        #expect(unknown(list(["甲/a.cr2": new], [:], after: first)) == ["甲/a.cr2"])
        let lost = list(["甲/a.jpg": old, "甲/a.cr2": new], [:], after: first)
        #expect(unknown(lost) == ["甲/a.jpg"])
        let left = list(["甲/a.cr2": new], [:], after: lost)
        #expect(unknown(left) == ["甲/a.cr2"])
        // It goes first, and the photo is still there.
        for last in [first, lost] {
            let apart: [PhotoPath: FileStamp] = ["甲/a.jpg": old, "乙/a.cr2": new]
            #expect(unknown(list(apart, [:], after: last)) == ["乙/a.cr2", "甲/a.jpg"])
            // Another raw is at its path.
            let another = apart.merging(["甲/a.cr2": FileStamp(size: 7, modified: 3_000)]) { $1 }
            #expect(unknown(list(another, [:], after: last)) == ["乙/a.cr2", "甲/a.jpg"])
            // Its own record was there before that, and a person changes it.
            let its = list(apart, ["乙/a.cr2": record([], changed: 3_000)], after: last)
            #expect(unknown(its) == ["乙/a.cr2", "甲/a.jpg"])
            #expect(unknown(list(apart, ["乙/a.cr2": record([], changed: 4_000)], after: its)) == ["甲/a.jpg"])
        }
        let moved = list(["乙/a.cr2": new], [:], after: left)
        #expect(unknown(moved) == ["乙/a.cr2"])
        let both: [PhotoPath: FileStamp] = ["乙/a.cr2": new, "乙/a.jpg": old]
        #expect(unknown(list(both, [:], after: moved)) == ["乙/a.jpg"])
        #expect(unknown(list(both, ["乙/a.jpg": record([secret], photo: "甲/a.jpg")], after: moved)).isEmpty)
        // It comes beside another photo, whose record was changed before that.
        let others: [PhotoPath: FileStamp] = ["乙/a.cr2": new, "乙/a.jpg": FileStamp(size: 7, modified: 3_000)]
        let beside = list(others, ["乙/a.jpg": record([], changed: 3_000)], after: moved)
        #expect(unknown(beside) == ["乙/a.jpg"])
        #expect(unknown(list(others, ["乙/a.jpg": record([], changed: 4_000)], after: beside)).isEmpty)
    }

    /// A person changed the photo while the raw was not beside it.
    @Test func hidesAPhotoOnceItsRawIsBack() {
        let (jpeg, raw, away): (PhotoPath, PhotoPath, PhotoPath) = ("甲/a.jpg", "甲/a.cr2", "乙/a.cr2")
        let first = list([jpeg: old, raw: new], [raw: record([secret])])
        let left = list([jpeg: old, away: new], [:], after: first)
        #expect(unknown(left) == ["乙/a.cr2", "甲/a.jpg"])
        let changed = list([jpeg: old, away: new], [jpeg: record([], changed: 3_000)], after: left)
        #expect(unknown(changed) == ["乙/a.cr2"])
        let back = list([jpeg: old, raw: new], [jpeg: record([], changed: 3_000)], after: changed)
        #expect(unknown(back) == ["甲/a.jpg"])
        #expect(unknown(list([jpeg: old, raw: new], [jpeg: record([], changed: 4_000)], after: back)).isEmpty)
    }

    /// Nothing is lost where the record stays, so what was beside the file is a photo without one.
    @Test func showsWhatWasBesideAPhotoWhoseRecordStays() {
        let records: [PhotoPath: StoredRecord] = ["甲/a.jpg": record([secret])]
        let first = list(["甲/a.jpg": old, "甲/a.cr2": new], records)
        #expect(unknown(list(["甲/a.cr2": new], records, after: first)).isEmpty)
    }

    /// Another photo has its path when the drive brings it to its new folder, before its record or with it.
    @Test(arguments: ["分級|限制級", "地點|京都"] as [TagPath]) func findsAPhotoThatComesAfterAnotherOneAtItsPath(tag: TagPath) {
        let first = list(["甲/a.jpg": old], ["甲/a.jpg": record([tag])])
        let another = list(["甲/a.jpg": new], [:], after: first)
        #expect(unknown(another) == ["甲/a.jpg"])
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": new, "乙/b.jpg": old]
        let without = list(files, [:], after: another)
        #expect(unknown(without) == ["乙/b.jpg", "甲/a.jpg"])
        for last in [another, without] {
            #expect(unknown(list(files, ["乙/b.jpg": record([tag])], after: last)).isEmpty)
        }
    }

    /// It is still beside the photo, from which a person took the tag. Another file is like the photo was.
    @Test func showsAPhotoWithWhatIsBesideIt() {
        let first = list(["甲/a.jpg": old, "甲/a.cr2": new], ["甲/a.jpg": record([secret])])
        for raw in [new, FileStamp(size: 7, modified: 3_000)] {
            let files: [PhotoPath: FileStamp] = ["甲/a.jpg": new, "甲/a.cr2": raw, "乙/a.jpg": old]
            #expect(unknown(list(files, ["甲/a.jpg": record([], changed: 3_000)], after: first)) == ["乙/a.jpg"])
        }
    }

    /// Without a restricted tag, one record that is found is enough.
    @Test func showsAPublicPhotoWhereAnotherOneIsNow() {
        let first = list(["甲/a.jpg": old], ["甲/a.jpg": record(["地點|京都"])])
        #expect(unknown(list(["甲/a.jpg": new, "乙/a.jpg": old], ["甲/a.jpg": record([])], after: first)).isEmpty)
    }

    /// Both are private, and only the other one, which is at the old path now, has its record. The identifier of an edited
    /// photo tells what it was like before that.
    @Test(arguments: [nil, 3_000], [false, true])
    func hidesAPhotoWhereAnotherPrivateOneIsNow(changed: TimeInterval?, isEdited: Bool) {
        let was = record([secret], photo: isEdited ? "甲/a.jpg" : nil, FileStamp(size: 7, modified: 3_000))
        let first = list(["甲/a.jpg": old], ["甲/a.jpg": was])
        let files: [PhotoPath: FileStamp] = ["甲/a.jpg": new, "乙/a.jpg": old]
        let its = record([secret], photo: changed == nil ? nil : "甲/a.jpg", new, changed: changed)
        #expect(unknown(list(files, ["甲/a.jpg": its], after: first)) == ["乙/a.jpg"])
        // A person makes it private later.
        let without = list(files, [:], after: first)
        #expect(unknown(without) == ["乙/a.jpg", "甲/a.jpg"])
        let later = list(files, ["甲/a.jpg": its], after: without)
        #expect(unknown(later) == ["乙/a.jpg"])
        #expect(unknown(list(files, ["甲/a.jpg": its, "乙/a.jpg": record([secret])], after: later)).isEmpty)
        #expect(unknown(list(files, ["乙/a.jpg": record([secret])], after: without)).isEmpty)
        // It has moved on before that.
        let both: [PhotoPath: FileStamp] = ["乙/a.jpg": old, "丙/a.jpg": new]
        let on = list(both, [:], after: without)
        #expect(unknown(on) == ["丙/a.jpg", "乙/a.jpg"])
        #expect(unknown(list(both, ["丙/a.jpg": record([secret])], after: on)) == ["乙/a.jpg"])
    }

    /// The photo was renamed into another folder while its own listed nothing. A device that has not heard of that takes over
    /// the list, and still has the photo where it was, as its record says, or not where that was written after the move.
    @Test(arguments: ["甲/a.jpg", "乙/b.jpg"] as [PhotoPath]) func hidesAPhotoWhereItWas(photo: PhotoPath) {
        let (before, now): (PhotoPath, PhotoPath) = ("甲/a.jpg", "乙/b.jpg")
        let records = [now: record([secret], photo: photo)] as [PhotoPath: StoredRecord]
        let last = list([now: old], records, unlisted: "甲", after: list([before: old], [:]))
        #expect(unknown(list([before: old], [:], after: last)) == [before.path])
        // With a record of its own it is another photo, unless the known one names its path.
        let own = list([before: old], [before: record(["地點|京都"])], after: last)
        #expect(unknown(own) == (photo == before ? [before.path] : []))
        // Where the other one is still there, it can be a copy, and has its record.
        let both = [before: old, now: old]
        #expect(unknown(list(both, records, after: last)).isEmpty)
        #expect(unknown(list(both, [:], after: last)) == [now.path])
        // This one was there all the time, and the other one is deleted.
        #expect(unknown(list([before: old], [:], after: list(both, records))).isEmpty)
    }

    /// Their times are the same, but not equal, and the public one comes first in the last list.
    @Test func givesAPrivatePhotoItsRecordBeforeAPublicOneLikeIt() {
        let later = FileStamp(size: old.size, modified: old.modified + 1)
        let first = list(["乙/1.jpg": old, "甲/1.jpg": later], ["乙/1.jpg": record([]), "甲/1.jpg": record([secret])])
        let records: [PhotoPath: StoredRecord] = [
            "丙/1.jpg": record([secret], photo: "丙/1.jpg"), "丙/2.jpg": record([], photo: "丙/2.jpg"),
        ]
        #expect(unknown(list(["丙/1.jpg": later, "丙/2.jpg": old], records, after: first)).isEmpty)
    }

    /// A folder lists nothing, and the raw that was beside a photo in there, and is like it, is in another folder now.
    @Test func writesTheListOnceWhereAFolderListsNothing() {
        let first = list(
            ["甲/a.jpg": old, "甲/a.cr2": old], ["甲/a.jpg": record([secret]), "甲/a.cr2": record([secret])])
        let moved = record([secret], photo: "甲/a.cr2")
        let without = list(["乙/b.cr2": old], ["乙/b.cr2": moved], unlisted: "甲", after: first)
        #expect(unknown(without) == ["乙/b.cr2"])
        // The raw is back there, or was there all the time, and the photo is not.
        #expect(unknown(list(["甲/a.cr2": old], [:], after: without)) == ["甲/a.cr2"])
    }

    /// A raw had no tag but its photo's, or none, so the photo is known without the record of the raw. The raw is not, once it
    /// is somewhere else, nor is another photo beside which it is then, if it had a tag.
    @Test(arguments: [[], ["分級|限制級"]] as [[TagPath]])
    func needsTheRecordOfARawOnlyWhereItIsApart(tags: [TagPath]) {
        let files: [PhotoPath: FileStamp] = ["旅行/a.jpg": old, "旅行/a.CR2": new]
        let photo = ["旅行/a.jpg": record([secret], photo: "旅行/a.jpg", changed: 3_000)] as [PhotoPath: StoredRecord]
        let raw = ["旅行/a.CR2": record(tags, photo: "旅行/a.CR2", new, changed: 3_000)] as [PhotoPath: StoredRecord]

        let lost = list(files, photo, after: list(files, photo.merging(raw) { $1 }))
        #expect(unknown(lost).isEmpty)
        let apart = list(["旅行/a.jpg": old, "匯出/a.CR2": new], photo, after: lost)
        #expect(unknown(apart) == ["匯出/a.CR2"])

        let other = FileStamp(size: 7, modified: 1_000)
        let records = photo.merging(["匯出/a.jpg": record([], photo: "匯出/a.jpg", other, changed: 3_000)]) { $1 }
        let beside = list(["旅行/a.jpg": old, "匯出/a.jpg": other, "匯出/a.CR2": new], records, after: lost)
        #expect(unknown(beside) == (tags.isEmpty ? [] : ["匯出/a.jpg"]))
    }

    /// A drive takes a raw or a video away with its record, brings the file to where somebody moved it, and its record last. It
    /// had no tag but its photo's. So nothing is hidden while it is nowhere, and the list still has its record then, as long as
    /// the photo is there, which can be moved at the same time. The list can see that the file is gone before the record is.
    @Test(arguments: ["a.CR2", "a.MOV"], [("旅行/a.jpg", false), ("旅行/a.jpg", true), ("京都/a.jpg", false)])
    func findsARawOfAPrivatePhotoThatComesLater(name: String, _ story: (photo: PhotoPath, isFileGoneFirst: Bool)) {
        let (first, raw, photo) = (PhotoPath("旅行/a.jpg"), PhotoPath(folder: "旅行", filename: name), story.photo)
        var last = list([first: old, raw: new], [first: record([secret]), raw: record([secret])])
        let own = [photo: record([secret], photo: first)]
        if story.isFileGoneFirst {
            last = list([photo: old], [first: record([secret]), raw: record([secret])], after: last)
            #expect(unknown(last).isEmpty)
            // This hides nothing, also where the photo has another one beside it by now, which is the main file.
            let other = PhotoPath(folder: photo.folder, filename: "a.HEIC")
            let records = [first: record([secret]), raw: record([secret]), other: record(["地點|京都"])]
            let beside = list([photo: old, other: FileStamp(size: 7, modified: 3_000)], records, after: last)
            #expect(unknown(beside).isEmpty && beside.away == last.away)
            // The photo can be in a folder that lists nothing for now.
            let there = PhotoPath("京都/a.jpg")
            let moved = list([there: old], records.merging([there: record([secret], photo: first)]) { $1 }, after: last)
            let known = list([:], records, unlisted: "京都", after: moved).away?.flatMap(\.records).map(\.place)
            #expect(known?.contains(raw.path) == true)
            // Not where the two lose the tag or the photo is gone as well, nor where they had an ordinary tag alone, or the raw
            // a private one of its own.
            let none = record([], changed: 4_000)
            #expect(list([photo: old], [first: none, raw: none], after: last).away == nil)
            #expect(list([:], records, after: last).away == nil)
            for (ofPhoto, ofRaw): ([TagPath], [TagPath]) in [(["地點|京都"], ["地點|京都"]), ([], [secret])] {
                let others = [first: record(ofPhoto), raw: record(ofRaw)]
                #expect(list([photo: old], others, after: list([first: old, raw: new], others)).away == nil)
            }
        }
        let gone = list([photo: old], own, after: last)
        #expect(unknown(gone).isEmpty)

        let place = PhotoPath(folder: "匯出", filename: name)
        let there = list([photo: old, place: new], own, after: gone)
        #expect(unknown(there) == [place.path])
        let all = own.merging([place: record([secret], photo: raw, new)]) { $1 }
        #expect(list([photo: old, place: new], all, after: there).away == nil)

        // It never comes back. The photo shows once somebody takes the tag off it, and the list forgets the record with it.
        let shown = list([photo: old], [photo: record([], photo: first, changed: 4_000)], after: gone)
        #expect(unknown(shown).isEmpty && shown.away?.count == 1)
        #expect(list([:], [:], after: shown).away == nil)
    }

    /// A raw had the tag of its photo, and the tag file has neither record any more. It has one that waits, since it can be
    /// that of this photo or of another one that is like it. That is not the photo's own, so it is not enough.
    @Test func needsThePhotosOwnRecordForOneOfItsRaw() {
        let (photo, raw, place): (PhotoPath, PhotoPath, PhotoPath) = ("旅行/a.jpg", "旅行/a.CR2", "旅行/b.jpg")
        let files: [PhotoPath: FileStamp] = [photo: old, raw: new, "旅行/c.jpg": old]
        let last = list(files, [photo: record([secret], photo: photo), raw: record([secret], photo: raw, new)])
        var waiting = record([secret], photo: place)
        (waiting.record.size, waiting.modified) = (old.size, old.modified)
        let reported = [RecordWithoutFile(record: place, couldTake: [photo, "旅行/c.jpg"])]

        let lost = list(files, [place: waiting], reported: reported, after: last)
        #expect(unknown(lost) == [photo.path])
        let own = record([], photo: photo, changed: 4_000)
        #expect(unknown(list(files, [place: waiting, photo: own], reported: reported, after: lost)).isEmpty)
    }

    /// A run was cut off between a photo and its raw, and another program has changed the raw since. The record that this one
    /// had from its photo is at the place where the run was to take it, and nothing says that the file is another one.
    @Test func takesAChangedRawForTheOneThatARunLeft() {
        let moves = ["a.jpg": old, "a.CR2": old].sorted { $0.key > $1.key }.map { name, stamp in
            var move = LoggedMove(
                from: PhotoPath(folder: "旅行", filename: name), to: PhotoPath(folder: "京都", filename: name),
                size: stamp.size, modified: Date(timeIntervalSince1970: TimeInterval(stamp.modified)))
            move.stored = record([secret], photo: move.from)
            return move
        }
        var tags = TagFile()
        for name in ["a.jpg", "a.CR2"] { tags[name] = record([secret], photo: PhotoPath("旅行/\(name)")) }
        let now = RecordsNow(tags: ["京都": tags, "旅行": TagFile()], reported: [], restricted: [secret], moves: moves)
        let files = KnownFiles(["京都": ["a.jpg": old], "旅行": ["a.CR2": new]], last: nil, thumbnails: thumbnails) { _ in
            false
        }
        #expect(now.filesLeftApart(in: files, of: URL(fileURLWithPath: "/nowhere")) == ["旅行/a.CR2"])
    }
}
