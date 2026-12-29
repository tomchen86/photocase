import Foundation

/// The photo list as the cache keeps it (ADR-0010). It holds what every device can use, and no answer that is only this
/// device's: whether the system supports a format, plays a video, or can make a thumbnail of one. `PhotoList` is what
/// a device makes of it. Any change of what is here is another `format`, but for a value that can be missing.
struct StoredPhotoList: Codable, Equatable, Sendable {
    static let format = 1

    /// Each folder that holds a file, in the order of the paths.
    var folders: [Folder]
    /// The same of those folders that list nothing at all for now, and of those inside them, as they were when they last
    /// did (PHOTOLIST-36.1). Nil when there are none.
    var unlisted: [Folder]?
    /// The records that no file has any more. Nil when there are none.
    var away: [Away]?
    /// The restricted tags of the refresh that made the list, in order. Nil when there are none.
    var restricted: [String]?
    /// What files look like photos by beside the files of these (PHOTOLIST-39.2). Nil when there is nothing.
    var looks: [Look]?
    /// When the files came that state no other time (PHOTOLIST-41.1), in milliseconds since 1970. An app without that rule
    /// keeps none of this, nor of what follows, and writes no list for want of it.
    var came: Int?
    /// The photos that are or were missing. Nil when there are none.
    var gone: [Gone]?
    /// The photos that files could be after another program changed them. Nil when there are none.
    var edited: [Edited]?
    /// The folders that are sets, in order (PHOTOLIST-46.1). Nil when there are none, and where the app that made the list does
    /// not know of sets.
    var sets: [String]?

    var allFolders: [Folder] { folders + (unlisted ?? []) }

    struct Folder: Codable, Equatable, Sendable {
        var path: String
        /// Every file that a refresh looks at, in no item too, in the order of the names.
        var files: [File]
        /// In the order of the main files' names.
        var items: [Item]
    }

    struct File: Codable, Equatable, Sendable {
        var name: String
        var size: Int
        var modified: Int
        /// Nil when nothing is known.
        var known: FileKnowledge?
        /// The identifier that the file's record states, where that is not made of the path, the size, and the time here.
        var photo: String?
        /// The tags of the file's record, where the file is not the main one of an item. Nil when it has no record.
        var tags: [String]?
        /// The tags that a raw or a video has from its photo (`docs/specs/records/spec.md`, Purpose). Nil when there are none.
        var fromPhoto: [String]?
        /// When it came. Nil where that is the time of the list.
        var came: Int?

        var stamp: FileStamp { FileStamp(size: size, modified: modified) }
    }

    struct Item: Codable, Equatable, Sendable {
        var main: String
        /// The other files. Nil when there are none.
        var others: [String]?
        /// What the tag file has of the main file. Nil when it has no record of it, or cannot be read.
        var record: Values?
        /// True when nobody knows what is recorded, whatever the tag file has (PHOTOLIST-6.4), or else nil.
        var recordIsUnreadable: Bool?
        /// True when the record states no time of its last change, or else nil.
        var recordIsUndated: Bool?
        /// True when the photo has a heart, or else nil. Not one of the `record`: a photo with nothing but a heart has none, for
        /// this version as for one that does not know of hearts (RECORDS-65.1).
        var favorite: Bool?
        var otherTags: [String]?
        /// The last change that the main file's record states, in milliseconds since 1970, where another file has tags.
        var changed: Int?

        var files: [String] { ((others ?? []) + [main]).inOrder }
    }

    /// Records that are lost, that wait for a person at a place without a file, or whose raw or video is gone while its photo
    /// is there, and whose they are (PHOTOLIST-37.3).
    struct Away: Codable, Equatable, Sendable {
        struct Record: Codable, Equatable, Sendable {
            /// Where the record was at last.
            var place: String
            /// The identifier of its photo.
            var photo: String
            /// What its file was like then. Nil where the identifier says the same.
            var stamp: FileStamp?
            var tags: [String]?
            /// Those of the tags that were restricted at a refresh since a refresh last found the record.
            var restricted: [String]?
            /// Those of the tags that a raw or a video had from its photo then.
            var fromPhoto: [String]?
        }
        struct Item: Codable, Equatable, Sendable {
            /// In the place of a time: any record that the main file has of its own is enough, since the lost one is that of a
            /// raw or a video which had no tag but those of this file.
            static let ownIsEnough = -1

            var main: String
            /// The last change that the main file's record stated when the records were lost, in milliseconds since 1970,
            /// or 0 when it stated none.
            var changed: Int
        }

        var records: [Record]
        /// The files that can be the photo.
        var photos: [String]
        /// The size and the time that the photo had at each place where it is no longer as it was. Nil where there is none.
        var gone: [FileStamp]?
        /// The other items that have or had such a file.
        var items: [Item]?
        /// True when the records wait for a person, or else nil.
        var waits: Bool?
    }

    /// What the library states for a photo, and what of that another file has.
    struct Look: Codable, Equatable, Sendable {
        /// Where the photo is, or was last.
        var photo: String
        /// Nil where the list has the photo's file, and says what tags it has.
        var tags: [String]?
        /// Those of the tags that a raw or a video that is missing has from its photo, or can have had from it.
        var fromPhoto: [String]?
        /// Each size with a time, but for those of the photo's file.
        var stamps: [FileStamp]
    }

    /// What the list keeps of a photo that is missing, or that is back, "for as long as the library states it"
    /// (PHOTOLIST-41.1). All times are in milliseconds since 1970.
    struct Gone: Codable, Equatable, Sendable {
        /// Its identifier, or where its record is, if it has none.
        var photo: String
        /// When it was taken, where its file stated it, and true where only a date of TIFF said so, or else nil.
        var taken: String?
        var takenIsOfTIFF: Bool?
        /// Nil where that is the time of the list.
        var came: Int?
        /// Nil while it is back.
        var went: Int?
        /// When a device found it missing that still had it then. Nil where it went at that time.
        var missed: Int?
        /// The files that came after it or beside it, by lines 3 and 4.
        var after: [PlacedFile]?
        var beside: [PlacedFile]?
        /// True where another file went that could be the photo too, or else nil. The list has no file that is gone.
        var isInDoubt: Bool?

        var stated: FileKnowledge.StatedTime? {
            taken.map { FileKnowledge.StatedTime(second: $0, isOfTIFF: takenIsOfTIFF == true) }
        }
    }

    /// A file as it was at a place.
    struct PlacedFile: Codable, Hashable, Sendable {
        var path: String
        var stamp: FileStamp

        init(_ place: PhotoPath, _ stamp: FileStamp) { (path, self.stamp) = (place.path, stamp) }

        var place: PhotoPath { PhotoPath(path) }
    }

    /// A photo that main files of items could be after another program changed them (PHOTOLIST-41.1). It is not among the
    /// `looks`: an app that does not know this rule would find other ones, and write the list again.
    struct Edited: Codable, Equatable, Sendable {
        /// Where the photo is, or was last.
        var photo: String
        /// Nil where the list has the photo's file, and says what tags it has.
        var tags: [String]?
        var files: [String]
    }

    /// What the library states for photos that the list has, by their paths.
    var statedLooks: [String: [FileStamp]] {
        Dictionary((looks ?? []).filter { $0.tags == nil }.map { ($0.photo, $0.stamps) }, uniquingKeysWith: +)
    }

    /// The main files that could be photos which the list has, by the paths of these.
    var editions: [String: [PhotoPath]] {
        Dictionary(
            (edited ?? []).filter { $0.tags == nil }.map { ($0.photo, $0.files.map { PhotoPath($0) }) },
            uniquingKeysWith: +)
    }

    /// What a record holds. Nil is an empty value.
    struct Values: Codable, Equatable, Sendable {
        var tags: [String]?
        var title: String?
        var description: String?
        var rating: Int?
        var source: String?
        /// True or nil.
        var notRestricted: Bool?

        init(_ values: RecordValues) {
            tags = values.tags.isEmpty ? nil : values.tags.map(\.text)
            title = values.title.isEmpty ? nil : values.title
            description = values.description.isEmpty ? nil : values.description
            rating = values.rating == 0 ? nil : values.rating
            source = values.source.isEmpty ? nil : values.source
            notRestricted = values.isNotRestricted ? true : nil
        }

        var values: RecordValues {
            RecordValues(
                tags: (tags ?? []).map { TagPath($0) }, title: title ?? "", description: description ?? "",
                rating: rating ?? 0, source: source ?? "", isNotRestricted: notRestricted == true)
        }
    }
}

/// What refreshes have recorded of a file, on whichever device, for as long as the file is unchanged. What is nil is not
/// known; the flags are true or nil.
struct FileKnowledge: Codable, Equatable, Sendable {
    /// The file was looked into for a first record and carries nothing.
    var carriesNothing: Bool?
    /// The system opens files of this format, and not this one.
    var isDamaged: Bool?
    /// No thumbnail can be made of the file, though the system of the device that tried has a decoder for it: that is
    /// so on every device.
    var hasNoThumbnail: Bool?
    var facts: FileFacts?
    /// When the photo was taken, as `2026-08-14T23:30:05`. It is recorded once, also for a file that cannot be opened:
    /// read again in another time zone, a time in UTC would give another date.
    var taken: String?
    /// True when the file states the date, or nil when it is the file's modification time.
    var takenIsStated: Bool?
    /// True when it states only a date of TIFF, "which can be that of the last change" (PHOTOLIST-41.1), or else nil. A list of
    /// an app without that rule does not say it.
    var takenIsOfTIFF: Bool?

    /// The second in which a photo was taken, as its file states it.
    struct StatedTime: Equatable, Sendable {
        let second: String
        let isOfTIFF: Bool
    }

    var stated: StatedTime? {
        guard takenIsStated == true, let taken else { return nil }
        return StatedTime(second: taken, isOfTIFF: takenIsOfTIFF == true)
    }

    /// Whether some device has opened the file, or found that it cannot be.
    var isRead: Bool { facts != nil || isDamaged == true }

    mutating func take(_ time: LocalTime, isStated: Bool, isOfTIFF: Bool = false) {
        taken = time.text
        takenIsStated = isStated ? true : nil
        takenIsOfTIFF = isOfTIFF ? true : nil
    }

    var dateTaken: DateTaken? {
        taken.flatMap(LocalTime.init(text:)).map { DateTaken(time: $0, source: takenIsStated == true ? .photo : .file) }
    }
}

/// What a photo or a video tells about itself once it is opened.
struct FileFacts: Codable, Equatable, Sendable {
    /// In pixels, as the photo is shown.
    var width: Int?
    var height: Int?
    var duration: Double?
    var camera: String?
    var latitude: Double?
    var longitude: Double?
    /// True for a photo with more than one frame, or else nil.
    var isAnimated: Bool?
    /// How a video is coded. Nil for a photo, and for a file without a picture.
    var coding: VideoCoding?
}

// MARK: - As a file

extension StoredPhotoList {
    /// Throws for a list that is damaged: anything but what `data()` writes.
    init(data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: data)
        guard Set(allFolders.map(\.path)).count == allFolders.count else { throw UnexpectedContent() }
        for folder in allFolders {
            let names = Set(folder.files.map(\.name))
            guard PhotoPath.isFolder(folder.path), names.count == folder.files.count,
                names.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains("/") && !$0.contains("\0") }),
                folder.items.allSatisfy({ PhotoFormat(filename: $0.main) != nil && names.isSuperset(of: $0.files) }),
                folder.items.allSatisfy({ (0...5).contains($0.record?.rating ?? 0) }),
                folder.files.allSatisfy({ $0.known?.taken == nil || $0.known?.dateTaken != nil })
            else { throw UnexpectedContent() }
        }
        guard (away ?? []).flatMap(\.records).allSatisfy({ PhotoIdentifier($0.photo) != nil }) else {
            throw UnexpectedContent()
        }
    }

    func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

// MARK: - As this device gives it

extension PhotoList {
    /// With `lacksListOfCache`, there is a newer list than `stored`, and only that one could tell that a restricted record is
    /// lost. So none is known that can be in the place of a lost one: a photo has it once its record is gone, or a first record,
    /// which states no time (PHOTOLIST-32.3).
    init(_ stored: StoredPhotoList, lacksListOfCache: Bool = false) {
        var maker = ItemMaker(stored)
        self.init(stored, &maker, lacksListOfCache: lacksListOfCache)
    }

    fileprivate init(_ stored: StoredPhotoList, _ maker: inout ItemMaker, lacksListOfCache: Bool = false) {
        items = stored.folders.flatMap { folder in
            let files = Dictionary(uniqueKeysWithValues: folder.files.map { ($0.name, $0) })
            return folder.items.compactMap { stored -> PhotoItem? in
                var item = maker.item(stored, in: folder.path) { files[$0] }
                if lacksListOfCache, stored.record == nil || stored.recordIsUndated == true {
                    item?.record = .unreadable
                }
                return item
            }
        }
        sets = Set(stored.sets ?? [])
    }
}

/// Makes the items of a list, with what each of them looks like in it.
private struct ItemMaker {
    private var looks: Looks
    private let stated: [String: [FileStamp]]
    private let editions: [String: [PhotoPath]]

    init(_ list: StoredPhotoList) {
        (looks, stated, editions) = (Looks(of: list), list.statedLooks, list.editions)
    }

    mutating func item(
        _ stored: StoredPhotoList.Item, in folder: String, _ file: (String) -> StoredPhotoList.File?
    ) -> PhotoItem? {
        guard let main = file(stored.main), var item = PhotoItem(stored, main: main, in: folder) else { return nil }
        item.tagsOfOthers = PhotoItem.tagsOfOthers(stored.others ?? []) { name in
            file(name)?.tags.map { $0.map { TagPath($0) } }
        }
        item.state.others = (stored.others ?? []).filter { PhotoFormat(filename: $0) != nil }
            .compactMap { file($0)?.stamp }
        if !stated.isEmpty { item.state.stated = stated[item.photo.path] ?? [] }
        if !editions.isEmpty { item.state.editions = editions[item.photo.path] ?? [] }
        item.lookAlikes = looks.lookAlikes(of: item)
        return item
    }
}

/// The list that a first refresh gives before it has read the photos, and each item of it once it is read
/// (PHOTOLIST-42.1). To make the whole list anew for each would take minutes. What an item looks like stays as the list
/// has it.
struct EarlyItems {
    let list: PhotoList
    private var maker: ItemMaker
    private let records: RecordsNow
    /// The main files, as the list has them, whose records are not known.
    private let notKnown: Set<PhotoPath>

    init(_ made: (list: StoredPhotoList, records: RecordsNow)) {
        (maker, records) = (ItemMaker(made.list), made.records)
        list = PhotoList(made.list, &maker)
        notKnown = Set(list.items.filter { $0.record == .unreadable }.map(\.photo))
    }

    /// - Parameter item: The files of which the list has the first candidate as the main one.
    mutating func item(_ main: MainFile, of item: ItemFiles, in files: KnownFiles) -> PhotoItem? {
        let folder = item.folder
        let stored = StoredPhotoList.Item(
            main, records: records, isUnknown: notKnown.contains(item.photo(item.candidates[0])))
        return maker.item(stored, in: folder) { name in
            let place = PhotoPath(folder: folder, filename: name)
            return files[place].map { file in
                StoredPhotoList.File(
                    name: name, size: file.stamp.size, modified: file.stamp.modified, known: file.known,
                    tags: records[place]?.record.values.tags.map(\.text))
            }
        }
    }
}

extension PhotoItem {
    fileprivate init?(_ item: StoredPhotoList.Item, main: StoredPhotoList.File, in folder: String) {
        guard let format = PhotoFormat(filename: main.name) else { return nil }
        let known = main.known ?? FileKnowledge()
        let facts = known.facts
        let contents = ItemContents(known, format: format)
        self.init(
            photo: PhotoPath(folder: folder, filename: main.name),
            files: item.files,
            kind: format.kind(isAnimated: facts?.isAnimated == true),
            format: format.name,
            size: main.size,
            contents: contents,
            // Another device, whose system does not support the format, can have recorded the file's own time.
            taken: contents == .pending ? nil : known.dateTaken,
            width: facts?.width,
            height: facts?.height,
            duration: facts?.duration,
            camera: facts?.camera,
            place: facts.flatMap { facts in
                guard let latitude = facts.latitude, let longitude = facts.longitude else { return nil }
                return Coordinates(latitude: latitude, longitude: longitude)
            },
            playback: format.family == .video ? Playback(known, format: format) : nil,
            record: item.recordIsUnreadable == true ? .unreadable : ItemRecord(item),
            otherTags: (item.otherTags ?? []).map { TagPath($0) })
        state.stamp = main.stamp
    }
}

extension ItemRecord {
    /// "SHALL take a photo of which the list says nothing for one without a heart" (PHOTOLIST-43.1).
    fileprivate init(_ item: StoredPhotoList.Item) {
        guard item.record != nil || item.favorite == true else {
            self = .none
            return
        }
        var values = item.record?.values ?? RecordValues()
        values.favorite = item.favorite
        self = .values(values)
    }
}

extension ItemContents {
    fileprivate init(_ known: FileKnowledge, format: PhotoFormat) {
        if known.facts != nil {
            self = .read
        } else if !format.isSupported {
            self = .unsupportedFormat
        } else {
            self = known.isDamaged == true ? .damaged : .pending
        }
    }
}

extension Playback {
    /// Whether the system of this device plays a video, or nil when nobody knows how it is coded yet.
    init?(_ known: FileKnowledge, format: PhotoFormat) {
        if !format.isSupported {
            self = .unsupportedFormat
        } else if known.isDamaged == true || known.facts?.coding != nil && known.hasNoThumbnail == true {
            // The latter is a video that is broken off or garbled: a device that has a decoder got no picture from it.
            // It is so on a device without one too, where the codec would be the wrong thing to blame.
            self = .damaged
        } else if let facts = known.facts {
            if let coding = facts.coding, !coding.hasDecoder {
                self = .unsupportedCodec(coding.codec)
            } else {
                self = .plays
            }
        } else {
            return nil
        }
    }
}

// MARK: - Times

extension LocalTime {
    /// The date and the time that a clock in a time zone shows at a moment. Nil outside the years 1 to 9999: a video can
    /// state any moment, and `init(text:)` could not read such a date again, nor with it the whole list.
    init?(_ moment: Date, in zone: TimeZone = .current) {
        let shown = moment.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: moment)) + Self.shift)
        let parts = Self.calendar.dateComponents(
            [.era, .year, .month, .day, .hour, .minute, .second], from: shown)
        self.init(
            year: (parts.year ?? 0) - Self.shiftedYears, month: parts.month ?? 0, day: parts.day ?? 0,
            hour: parts.hour ?? 0, minute: parts.minute ?? 0, second: parts.second ?? 0)
        guard parts.era == 1, (1...9999).contains(year) else { return nil }
    }

    /// The moment at which a clock in UTC shows this time.
    var momentInUTC: Date? {
        let parts = DateComponents(
            year: year + Self.shiftedYears, month: month, day: day, hour: hour, minute: minute, second: second)
        return Self.calendar.date(from: parts)?.addingTimeInterval(-Self.shift)
    }

    /// Before October 1582 the system's calendar is the Julian one, whose days have other dates than those that files
    /// state (ISO 8601). The Gregorian one repeats itself every 400 years, so all dates are looked up 2000 years later.
    private static let shiftedYears = 2000
    private static let shift = TimeInterval(5 * 146_097 * 86_400)
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// Reads the first 19 characters of `2026-08-14T23:30:05`, or of `2026:08:14 23:30:05` as EXIF writes it. Nil for
    /// anything that no clock shows, such as the zeros of a camera whose clock was never set.
    init?(text: String) {
        let bytes = Array(text.utf8.prefix(19))
        func number(_ range: Range<Int>) -> Int? {
            bytes[range].reduce(0 as Int?) { value, byte in
                guard let value, (48...57).contains(byte) else { return nil }
                return value * 10 + Int(byte) - 48
            }
        }
        guard bytes.count == 19, bytes[4] == bytes[7], [45, 58].contains(bytes[4]), [32, 84].contains(bytes[10]),
            bytes[13] == 58, bytes[16] == 58,
            let year = number(0..<4), let month = number(5..<7), let day = number(8..<10),
            let hour = number(11..<13), let minute = number(14..<16), let second = number(17..<19),
            year > 0, let days = Self.days(in: month, of: year), (1...days).contains(day), hour < 24, minute < 60,
            second < 60
        else { return nil }
        self.init(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
    }

    /// How many days a month has. Nil where there is no such month.
    static func days(in month: Int, of year: Int) -> Int? {
        guard (1...12).contains(month) else { return nil }
        let isLeapYear = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        return [31, isLeapYear ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
    }

    /// The time as `2026-08-14T23:30:05`.
    public var text: String {
        func digits(_ value: Int, _ count: Int = 2) -> String {
            String(repeating: "0", count: max(0, count - String(value).count)) + String(value)
        }
        return "\(digits(year, 4))-\(digits(month))-\(digits(day))T\(digits(hour)):\(digits(minute)):\(digits(second))"
    }
}
