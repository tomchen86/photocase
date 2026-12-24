/// The one identifier that a photo has for good, whatever becomes of its name and its folder: the path, the size, and the
/// modification time that its file had when the core first wrote about it, with a number where another photo has these
/// too. Records and logs state it as `photo` (Purpose of `docs/specs/records/spec.md`).
struct PhotoIdentifier: Equatable, Sendable {
    let place: PhotoPath
    let stamp: FileStamp
    /// The number after it, or 1 where it has none.
    let number: Int
    let text: String

    init(place: PhotoPath, stamp: FileStamp, number: Int = 1) {
        self.place = place
        self.stamp = stamp
        self.number = number
        text = "\(place.path)/\(stamp.size)/\(stamp.modified.timestamp)" + (number == 1 ? "" : "/\(number)")
    }

    /// Nil for a text that is no identifier.
    init?(_ text: String) {
        var rest = text[...]
        /// Takes what comes after the last `/` off the end.
        func last() -> Substring {
            guard let slash = rest.utf8.lastIndex(of: UInt8(ascii: "/")) else { return "" }
            defer { rest = rest[..<slash] }
            return rest[rest.utf8.index(after: slash)...]
        }
        func wholeNumber(_ text: Substring) -> Int? { Int(text).flatMap { String($0) == text ? $0 : nil } }
        var time = last()
        let number = wholeNumber(time)
        if number != nil { time = last() }
        guard number ?? 2 > 1, let milliseconds = Int(timestamp: time), milliseconds.isMultiple(of: 1000),
            let size = wholeNumber(last()), size >= 0
        else { return nil }
        let filename = rest.utf8.contains(UInt8(ascii: "/")) ? last() : rest
        let isInFolder = filename.startIndex != rest.startIndex
        let place = PhotoPath(folder: isInFolder ? String(rest) : "", filename: String(filename))
        guard place.isValid, isInFolder != place.folder.isEmpty else { return nil }
        self.place = place
        stamp = FileStamp(size: size, modified: milliseconds / 1000)
        self.number = number ?? 1
        self.text = text
    }

    /// Whether the two name one photo, also where a volume cut the time of one of them.
    func isSame(_ other: PhotoIdentifier) -> Bool {
        place == other.place && number == other.number && stamp.isSame(as: other.stamp)
    }
}

extension FileStamp {
    /// Some volumes cut a time to two seconds. So two modification times are the same up to this many seconds apart.
    static let sameTime = 2

    /// Whether this is the size and the time, up to so many seconds.
    func isSame(as other: FileStamp, within seconds: Int = sameTime) -> Bool {
        size == other.size && abs(modified - other.modified) <= seconds
    }

    /// Whether another program has changed a file, which has this size and time now, since it had those: that shows in a
    /// later time, or in another size at a time that is not earlier (RECORDS-23.4).
    func isChanged(since size: Int?, _ modified: Int) -> Bool {
        self.modified > modified + Self.sameTime
            || self.size != size && self.modified >= modified - Self.sameTime
    }
}
