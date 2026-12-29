import Foundation
import Testing

@testable import PhotocaseCore

/// A record of a raw that only follows its photo (`docs/specs/records/spec.md`, RECORDS-62.1), where another device or another
/// program leaves less than usual to know it by. `分級|限制級` and `私人` are private, and the raw lies alone in `匯出`.
@Suite struct FollowingRecordsTests {
    private static let (photo, raw, video): (PhotoPath, PhotoPath, PhotoPath) = ("旅行/a.jpg", "匯出/a.CR2", "旅行/a.MOV")
    private static let otherRaw: PhotoPath = "旅行/a.ARW"
    /// The raw under the name of a photo.
    private static let renamed: PhotoPath = "匯出/b.jpg"
    private static let (secret, own): (TagPath, TagPath) = ("分級|限制級", "私人")
    private static let time = 1_780_000_000
    /// What the raw has of its own.
    private let values = RecordValues(tags: ["相機|RAW"], title: "清水寺")
    private let isPrivate = RecordValues(tags: [secret])

    private static func size(_ place: PhotoPath) -> Int {
        ["jpg": 700, "CR2": 2100][(place == renamed ? raw : place).filename.suffix(3)] ?? 3000
    }
    private static func identifier(_ place: PhotoPath) -> String {
        PhotoIdentifier(place: place, stamp: FileStamp(size: size(place), modified: time)).text
    }

    /// The record of a file, which had its identifier from this place. `minutes` is the time that the record states.
    private func record(_ values: RecordValues, at minutes: Double?, from place: PhotoPath?, _ field: String? = nil)
        -> StoredRecord
    {
        let place = place ?? Self.photo
        var record = StoredRecord(
            Record(filename: place.filename, size: Self.size(place), values: values, changed: minutes.map { at($0) }))
        (record.modified, record.stated.photo) = (Self.time, Self.identifier(place))
        if let field { record.add(JSONObject([(field, .bool(true))])) }
        return record
    }

    /// A change of a photo that had its identifier from this place. `old` and `new` are nil where it has no record.
    private func line(
        _ place: PhotoPath, at minutes: Double, undoes: String? = nil, _ old: RecordValues?, since: Double? = nil,
        _ new: RecordValues?
    ) -> LoggedChange {
        var entry = LoggedRecord(
            photo: place, size: Self.size(place), changed: at(minutes), before: old ?? RecordValues(),
            after: new ?? RecordValues())
        entry.modified = Date(timeIntervalSince1970: Double(Self.time))
        (entry.stated.photo, entry.state.since) = (Self.identifier(place), since.map { at($0) })
        (entry.state.hadNone, entry.state.hasNone) = (old == nil, new == nil)
        return LoggedChange(
            id: "\(place.path) \(minutes)", device: DeviceFolder.mac, time: at(minutes), undoes: undoes,
            records: [entry])
    }

    /// The record that the raw has once the library is up to date, where the tag files hold these records, the one at `gone`
    /// without its file, and other versions of them had those of the raw, which is at `part`, and of `others`.
    private func upToDate(
        _ records: [PhotoPath: StoredRecord], versions: [StoredRecord] = [], others: [PhotoPath: StoredRecord] = [:],
        gone: PhotoPath? = nil, part: PhotoPath = Self.raw, _ lines: [LoggedChange] = []
    ) -> StoredRecord? {
        var folders: [String: PhotoFolder] = [:]
        for (place, record) in records {
            let folder = folders[place.folder] ?? PhotoFolder(path: place.folder, tags: TagFile())
            folder.tags[place.filename] = record
            if place != gone { folder.photos[place.filename] = FileStamp(size: Self.size(place), modified: Self.time) }
            folder.outdone[place.filename] = place == part ? versions : others[place].map { [$0] }
            folders[place.folder] = folder
        }
        var upToDate = UpToDateRecords(
            PhotoFolders(folders: folders, files: [:], unreadable: []), lines, restricted: [Self.secret, Self.own])
        return upToDate.changesOfAll().at[part]?.record ?? records[part]
    }

    /// What alone says that the photo had the tag, and a record of the time that the raw's has.
    enum Statement: CaseIterable { case itsRecordUnderAnotherName, oneWithoutAnIdentifier, aBefore, aMove, aVersion }

    @Test(arguments: Statement.allCases) func keepsItsValuesWhereOnlyOneThingSaysSo(statement: Statement) {
        let rated = RecordValues(rating: 3)
        var (place, ofPhoto) = (Self.photo, record(rated, at: 70, from: Self.photo))
        var (others, lines): ([PhotoPath: StoredRecord], [LoggedChange]) = ([:], [])
        switch statement {
        case .itsRecordUnderAnotherName:
            (place, ofPhoto) = ("旅行/b.jpg", record(isPrivate, at: 60, from: Self.photo))
        case .oneWithoutAnIdentifier:
            lines = [line(Self.photo, at: 5, nil, rated)]
            ofPhoto = record(isPrivate, at: 60, from: Self.photo)
            (ofPhoto.modified, ofPhoto.stated.photo) = (nil, nil)
        case .aBefore: lines = [line(Self.photo, at: 70, isPrivate, since: 60, rated)]
        case .aMove:
            place = "京都/a.jpg"
            var move = LoggedMove(
                from: Self.photo, to: place, size: 700, modified: Date(timeIntervalSince1970: Double(Self.time)))
            move.stated.photo = Self.identifier(Self.photo)
            move.stored = record(isPrivate, at: 60, from: Self.photo)
            var run = LoggedChange(id: "run", device: DeviceFolder.mac, time: at(65), undoes: nil, records: [])
            run.moves = [move]
            lines = [run]
        case .aVersion: others = [place: record(isPrivate, at: 60, from: Self.photo)]
        }
        let found = upToDate(
            [place: ofPhoto, Self.raw: record(isPrivate, at: 60, from: Self.raw)],
            versions: [record(values, at: 10, from: Self.raw)], others: others, lines)
        #expect(found?.record.values == RecordValues(tags: values.tags + [Self.secret], title: "清水寺"))
        #expect(found?.record.changed == at(60))
    }

    /// What is the raw's own can be in any of its records: at its place, in the folder where it was, or in another version of
    /// the tag file. One that only followed the photo before is later than that.
    @Test func takesWhatIsItsOwnFromAnyRecord() {
        let rated = RecordValues(tags: [Self.secret], rating: 3)
        let lines = [line(Self.photo, at: 30, nil, isPrivate), line(Self.photo, at: 60, isPrivate, since: 30, rated)]
        let (own, older) = (record(values, at: 20, from: Self.raw), record(RecordValues(), at: 5, from: Self.raw))
        let (last, now) = (record(isPrivate, at: 30, from: Self.raw), record(isPrivate, at: 60, from: Self.raw))
        for (here, there, versions) in [(now, last, [own]), (now, own, [last, older]), (own, now, [last])] {
            let found = upToDate(
                [Self.photo: record(rated, at: 60, from: Self.photo), Self.raw: here, "旅行/a.CR2": there],
                versions: versions, gone: "旅行/a.CR2", lines)
            #expect(found?.record.values == RecordValues(tags: values.tags + [Self.secret], title: "清水寺"))
            #expect(found?.record.changed == at(60))
        }

        // Another program left the raw the tag alone, at a time that no record of the photo has. So this is no such record.
        let left = record(isPrivate, at: 45, from: Self.raw, "x-agent")
        let found = upToDate(
            [Self.photo: record(rated, at: 60, from: Self.photo), Self.raw: now], versions: [left],
            lines + [line(Self.raw, at: 20, nil, values)])
        #expect(found?.record.values == isPrivate)
        #expect(found?.unrecognized["x-agent"] == .bool(true))
    }

    /// Beside the private tag, the record has one thing that no line of the raw states: a person gave it that, and the log has not
    /// come.
    @Test(arguments: [
        RecordValues(tags: ["地點|京都"]), RecordValues(title: "音羽山"), RecordValues(description: "參道"),
        RecordValues(rating: 4), RecordValues(source: "https://example.com"), RecordValues(isNotRestricted: true),
    ])
    func keepsWhatNoLineStatesYet(given: RecordValues) {
        var given = given
        given.tags.append(Self.secret)
        let found = upToDate(
            [Self.photo: record(isPrivate, at: 60, from: Self.photo), Self.raw: record(given, at: 60, from: Self.raw)],
            versions: [record(values, at: 10, from: Self.raw)], [line(Self.photo, at: 60, nil, isPrivate)])
        #expect(found?.record.values == given)
    }

    /// The device that made the photo private had not heard that a person gave the raw a heart, or took it away.
    @Test(arguments: [false, true]) func keepsWhatAPersonDidWithItsHeart(hadOne: Bool) {
        var (old, new) = (values, values)
        (old.favorite, new.favorite) = (hadOne ? true : nil, !hadOne)
        var following = old
        following.tags.append(Self.secret)
        let found = upToDate(
            [
                Self.photo: record(isPrivate, at: 60, from: Self.photo),
                Self.raw: record(following, at: 60, from: Self.raw),
            ],
            [
                line(Self.raw, at: 10, nil, old), line(Self.raw, at: 30, old, since: 10, new),
                line(Self.photo, at: 60, nil, isPrivate),
            ])
        new.tags.append(Self.secret)
        #expect(found?.record.values == new)
        #expect(found?.record.changed == at(60))
    }

    /// The log with the heart has not come. The heart says nothing about the rest, which the raw gets back.
    @Test func keepsAHeartThatNoLineStatesYet() {
        let given = RecordValues(tags: [Self.secret], favorite: true)
        let found = upToDate(
            [Self.photo: record(isPrivate, at: 60, from: Self.photo), Self.raw: record(given, at: 60, from: Self.raw)],
            versions: [record(values, at: 10, from: Self.raw)], [line(Self.photo, at: 60, nil, isPrivate)])
        #expect(
            found?.record.values
                == RecordValues(tags: values.tags + [Self.secret], title: values.title, favorite: true))
    }

    /// What became of the private tag of the photo, since the raw got it at 10.
    enum OfThePhoto: CaseIterable {
        case isThere, wentBefore, wentSince, wentSinceByItsRecord, wentSinceByABefore, wentWithoutALog, wentLater
    }

    /// A person gave the raw the private tag that the photo has or had too. A record that follows the photo lacks it: the device
    /// had not heard of the raw's, or a person has deleted the tag in the tag list. The log can come after the tag files. Another
    /// photo of the name was changed at the same time, and never had the tag.
    @Test(arguments: OfThePhoto.allCases) func keepsAPrivateTagUnlessThePhotoLostItSince(tag: OfThePhoto) {
        var tagged = values
        tagged.tags.append(Self.secret)
        let (none, rated) = (RecordValues(), RecordValues(rating: 3))
        let both = RecordValues(tags: [Self.secret], rating: 3)
        var (now, time) = (rated, 60.0)
        var lines = [line(Self.raw, at: 10, nil, tagged)]
        if tag == .wentBefore {
            lines += [line(Self.photo, at: 2, nil, isPrivate), line(Self.photo, at: 5, isPrivate, since: 2, none)]
            lines.append(line(Self.photo, at: 60, none, since: 5, rated))
        } else if tag != .wentWithoutALog {
            lines.append(line(Self.photo, at: 20, nil, isPrivate))
        }
        switch tag {
        case .isThere:
            now = both
            lines.append(line(Self.photo, at: 60, isPrivate, since: 20, both))
        case .wentSince: lines.append(line(Self.photo, at: 60, isPrivate, since: 20, rated))
        case .wentSinceByABefore:
            time = 70
            lines.append(line(Self.photo, at: 70, rated, since: 60, rated))
        case .wentLater:
            time = 70
            lines.append(line(Self.photo, at: 60, isPrivate, since: 20, both))
            lines.append(line(Self.photo, at: 70, both, since: 60, rated))
        case .wentBefore, .wentSinceByItsRecord, .wentWithoutALog: break
        }
        let another: PhotoPath = "旅行/a.HEIC"
        let found = upToDate(
            [
                Self.photo: record(now, at: time, from: Self.photo), another: record(rated, at: 60, from: another),
                Self.raw: record(none, at: 60, from: Self.raw),
            ], others: tag == .wentWithoutALog ? [Self.photo: record(isPrivate, at: 20, from: Self.photo)] : [:], lines)
        let isGone = [.wentSince, .wentSinceByItsRecord, .wentSinceByABefore, .wentWithoutALog].contains(tag)
        #expect(found?.record.values == (isGone ? values : tagged))
        #expect(found?.record.changed == at(60))
    }

    /// A person took off a private tag of the raw's own, which a person or another program had given it, or took back that it is
    /// not private. A device that has not heard of it made the photo private. The video beside the photo has a tag like the
    /// raw's, and is no photo that the raw follows.
    @Test func bringsNothingBackThatAPersonTookBack() {
        var (before, answered) = (values, values)
        before.tags.append(Self.own)
        answered.isNotRestricted = true
        for (old, isLogged) in [(before, true), (before, false), (answered, true)] {
            var following = old
            following.tags.append(Self.secret)
            let found = upToDate(
                [
                    Self.photo: record(isPrivate, at: 60, from: Self.photo),
                    Self.video: record(RecordValues(tags: [Self.own, Self.secret]), at: 60, from: Self.video),
                    Self.raw: record(following, at: 60, from: Self.raw),
                ],
                (isLogged ? [line(Self.raw, at: 10, nil, old)] : [])
                    + [line(Self.raw, at: 20, old, since: 10, values)])
            #expect(found?.record.values == RecordValues(tags: values.tags + [Self.secret], title: "清水寺"))
        }
    }

    /// The device that made the photo private knew that a person had said of the raw that it is not private, and not its title.
    @Test func keepsWhatBothSayOfIt() {
        var (answered, titled) = (RecordValues(), values)
        (answered.isNotRestricted, titled.isNotRestricted) = (true, true)
        var following = answered
        following.tags = [Self.secret]
        let found = upToDate(
            [
                Self.photo: record(isPrivate, at: 60, from: Self.photo),
                Self.raw: record(following, at: 60, from: Self.raw),
            ], [line(Self.raw, at: 10, nil, answered), line(Self.raw, at: 20, answered, since: 10, titled)])
        titled.tags.append(Self.secret)
        #expect(found?.record.values == titled)
    }

    /// A record of another device lacks a private tag of the raw's own, and its log has not come: a person can have taken the tag
    /// off there, or that device had not heard of it. Until a line tells, the raw stays private, also without its photo's tag.
    @Test func keepsItsOwnPrivateTagUntilALineTakesItOff() {
        let (isOwn, rated) = (RecordValues(tags: [Self.own]), RecordValues(rating: 3))
        func found(
            _ lines: [LoggedChange], isGone: Bool = false, tags: [TagPath] = [Self.own], other: StoredRecord? = nil,
            isElsewhere: Bool = false
        ) -> RecordValues? {
            var ofPhoto = [line(Self.photo, at: 60, nil, isPrivate)]
            if isGone { ofPhoto.append(line(Self.photo, at: 70, isPrivate, since: 60, RecordValues())) }
            let (time, given): (Double, [TagPath]) = isGone ? (70, []) : (60, [Self.secret])
            var records = [
                Self.photo: record(RecordValues(tags: given), at: time, from: Self.photo),
                Self.raw: record(RecordValues(tags: tags + given), at: time, from: Self.raw),
            ]
            let other = other ?? record(rated, at: 20, from: Self.raw)
            if isElsewhere { records["旅行/a.CR2"] = other }
            return upToDate(
                records, versions: isElsewhere ? [] : [other], gone: isElsewhere ? "旅行/a.CR2" : nil, ofPhoto + lines)?
                .record.values
        }
        let given = line(Self.raw, at: 10, nil, isOwn)
        #expect(found([given]) == RecordValues(tags: [Self.own, Self.secret]))
        #expect(found([given], isGone: true) == isOwn)
        // Also where that record is in the folder where the raw was, or has another private tag.
        let hasTheOther = record(RecordValues(tags: [Self.secret], rating: 3), at: 20, from: Self.raw)
        #expect(found([given], isElsewhere: true) == RecordValues(tags: [Self.own, Self.secret]))
        #expect(found([given], other: hasTheOther) == RecordValues(tags: [Self.own, Self.secret]))
        let unheard = line(Self.raw, at: 20, nil, rated)
        #expect(found([given, unheard]).map { Set($0.tags) } == [Self.own, Self.secret])
        #expect(found([given, unheard])?.rating == 3)
        #expect(found([given, unheard], isGone: true) == RecordValues(tags: [Self.own], rating: 3))

        // A person took it off: by the line of that record, or before it, and a third device had not heard of this either.
        let followed = RecordValues(tags: [Self.secret], rating: 3)
        let takenOff = line(Self.raw, at: 14, isOwn, since: 10, RecordValues())
        let titled = line(Self.raw, at: 16, isOwn, since: 10, RecordValues(tags: [Self.own], title: "夜景"))
        #expect(found([given, line(Self.raw, at: 20, isOwn, since: 10, rated)]) == followed)
        #expect(found([given, takenOff]) == followed)
        #expect(
            found([given, takenOff, titled, line(Self.raw, at: 20, RecordValues(), since: 14, rated)])
                == RecordValues(tags: [Self.secret], title: "夜景", rating: 3))
        // A record from before the tag says nothing about it, and has what is the raw's own too.
        let older = found([given], other: record(values, at: 8, from: Self.raw))
        #expect(older.map { Set($0.tags) } == Set(values.tags + [Self.own, Self.secret]))
        // Any other tag goes with the newer record.
        #expect(found([line(Self.raw, at: 10, nil, RecordValues(tags: values.tags))], tags: values.tags) == followed)
    }

    /// One change gave the raw and a photo of its name a rating, on a device that had no record of the raw where it lies now. An
    /// older one has a private tag, from this photo or from another one of that name, and no line took it off.
    @Test(arguments: [true, false]) func keepsThePrivateTagOfAnOlderRecord(isOfThisPhoto: Bool) {
        let (rated, tag) = (RecordValues(rating: 3), isOfThisPhoto ? Self.secret : Self.own)
        let ofPhoto = RecordValues(tags: [Self.secret], rating: 3)
        let other: PhotoPath = "京都/a.jpg"
        let given = [
            line(Self.photo, at: 5, nil, isPrivate), line(other, at: 6, nil, RecordValues(tags: [tag])),
            line(Self.photo, at: 60, isPrivate, since: 5, ofPhoto), line(Self.raw, at: 60, nil, rated),
        ]
        let found = upToDate(
            [
                Self.photo: record(ofPhoto, at: 60, from: Self.photo),
                other: record(RecordValues(tags: [tag]), at: 6, from: other),
                Self.raw: record(rated, at: 60, from: Self.raw),
                "旅行/a.CR2": record(RecordValues(tags: [tag]), at: isOfThisPhoto ? 5 : 6, from: Self.raw),
            ], gone: "旅行/a.CR2", given)
        #expect(found?.record.values == RecordValues(tags: [tag], rating: 3))
    }

    @Test func keepsItsValuesUnderTheNameOfAPhoto() {
        let ofPhoto = record(isPrivate, at: 60, from: Self.photo)
        let found = upToDate(
            [Self.photo: ofPhoto, Self.renamed: record(isPrivate, at: 60, from: Self.raw)],
            versions: [record(values, at: 10, from: Self.raw)], part: Self.renamed,
            [line(Self.raw, at: 10, nil, values), line(Self.photo, at: 60, nil, isPrivate)])
        #expect(found?.record.values.title == values.title)
        #expect(found.map { Set($0.record.values.tags) } == Set(values.tags + [Self.secret]))
    }

    /// Another raw with the same private tag of its own followed the photo when that lost its tag, and the raw seems to follow
    /// that one.
    @Test func losesWhatThePhotoOfAnotherRawLost() {
        let both = RecordValues(tags: [Self.secret, Self.own])
        let ofRaw = record(RecordValues(tags: ["相機|RAW", Self.own]), at: 60, from: Self.raw)
        let lines = [
            line(Self.photo, at: 5, nil, isPrivate),
            line(Self.raw, at: 10, isPrivate, RecordValues(tags: [Self.secret, "相機|RAW"])),
            line(Self.otherRaw, at: 30, isPrivate, both), line(Self.raw, at: 40, isPrivate, both),
            line(Self.photo, at: 60, isPrivate, since: 5, RecordValues(rating: 2)),
        ]
        let found = upToDate(
            [
                Self.photo: record(RecordValues(rating: 2), at: 60, from: Self.photo),
                Self.otherRaw: record(RecordValues(tags: [Self.own]), at: 60, from: Self.otherRaw), Self.raw: ofRaw,
            ], versions: [record(both, at: 40, from: Self.raw)], lines)
        #expect(found == ofRaw)
    }

    /// Another raw lost the private tag that the raw has of its own, at the moment at which the photo got its tag.
    @Test func keepsItsOwnPrivateTagThatAnotherRawLost() {
        let first = RecordValues(tags: [Self.own])
        let tagged = RecordValues(tags: [Self.own, "相機|RAW"])
        let rated = RecordValues(rating: 3)
        let lines = [
            line(Self.raw, at: 10, nil, first), line(Self.otherRaw, at: 20, nil, first),
            line(Self.raw, at: 40, first, since: 10, tagged), line(Self.otherRaw, at: 60, first, since: 20, rated),
            line(Self.photo, at: 60, nil, isPrivate),
        ]
        let found = upToDate(
            [
                Self.photo: record(isPrivate, at: 60, from: Self.photo),
                Self.otherRaw: record(rated, at: 60, from: Self.otherRaw),
                Self.raw: record(RecordValues(tags: [Self.own, Self.secret]), at: 60, from: Self.raw),
            ], versions: [record(tagged, at: 40, from: Self.raw)], lines)
        #expect(found.map { Set($0.record.values.tags) } == Set(tagged.tags + [Self.secret]))
    }

    /// The photo lost its tag, and got it back on another device, so the raw has it last in its record. The line of the raw has it
    /// first.
    @Test func isNotWrittenForTheOrderOfItsTags() {
        let own = RecordValues(tags: [Self.secret, Self.own], title: "清水寺")
        let ofRaw = record(RecordValues(tags: [Self.own, Self.secret], title: "清水寺"), at: 60, from: Self.raw)
        let lines = [
            line(Self.photo, at: 5, nil, isPrivate), line(Self.raw, at: 10, nil, own),
            line(Self.photo, at: 60, isPrivate, since: 5, RecordValues(tags: [Self.secret], rating: 3)),
        ]
        let ofPhoto = record(RecordValues(tags: [Self.secret], rating: 3), at: 60, from: Self.photo)
        #expect(upToDate([Self.photo: ofPhoto, Self.raw: ofRaw], lines) == ofRaw)
    }

    /// Its record repeats all that the raw has, but for a field of another program.
    @Test func getsAFieldWhereItLacksNothingElse() {
        let following = RecordValues(tags: values.tags + [Self.secret], title: values.title)
        let found = upToDate(
            [
                Self.photo: record(isPrivate, at: 60, from: Self.photo),
                Self.raw: record(following, at: 60, from: Self.raw),
            ], versions: [record(values, at: nil, from: "旅行/a.CR2", "x-agent")], [line(Self.raw, at: 10, nil, values)])
        #expect(found?.record.values == following && found?.unrecognized["x-agent"] == .bool(true))
    }

    /// The raw was in the folder of its photo, where the tag file of another device still names it by that place. What this has
    /// beside the values that the core knows comes along. A version that only has the first name of the raw says nothing.
    @Test func getsAllThatARecordFromItsOldPlaceHas() {
        var name = record(RecordValues(), at: nil, from: Self.raw)
        name.originalFilename = "IMG_1.CR2"
        let found = upToDate(
            [
                Self.photo: record(isPrivate, at: 60, from: Self.photo),
                Self.raw: record(isPrivate, at: 60, from: Self.raw, "x-people"),
            ], versions: [name, record(values, at: nil, from: "旅行/a.CR2", "x-agent")])
        #expect(found?.record.values == RecordValues(tags: values.tags + [Self.secret], title: "清水寺"))
        #expect(found?.unrecognized["x-people"] == .bool(true) && found?.unrecognized["x-agent"] == .bool(true))
    }

    /// One change gave the photo the tag and the raw its first record, and was undone. The raw has a record all the same, by a
    /// version of the tag file that names it by its old place.
    @Test func hasARecordWhereOnlyAVersionHasOne() {
        var none = record(RecordValues(), at: 60, from: Self.raw)
        none.saysNone = true
        let title = RecordValues(title: "音羽山")
        let change = [line(Self.photo, at: 50, RecordValues(), isPrivate), line(Self.raw, at: 50, nil, title)]
        let undo = [
            line(Self.photo, at: 60, undoes: change[0].id, isPrivate, since: 50, RecordValues()),
            line(Self.raw, at: 60, undoes: change[1].id, title, since: 50, nil),
        ]
        let found = upToDate(
            [Self.photo: record(RecordValues(), at: 60, from: Self.photo), Self.raw: none],
            versions: [record(values, at: 5, from: "旅行/a.CR2")], change + undo)
        #expect(found?.record.values == values)
        #expect(found?.saysNone == false)
    }
}
