import Foundation
import PhotocaseCore
import Testing

// MARK: - Times and devices

/// A time on 2026-12-20 in UTC, from `09:00`, `09:00:00`, or `09:00:00.001`.
func at(_ clock: String) -> Date {
    var text = clock
    if text.count == 5 {
        text += ":00"
    }
    if !text.contains(".") {
        text += ".000"
    }
    return utc("2026-12-20T\(text)Z")
}

/// A time written the way the core writes it: `2026-12-20T09:00:00.000Z`.
func utc(_ text: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = formatter.date(from: text) else {
        fatalError("not a time: \(text)")
    }
    return date
}

/// The text the core writes for a time: UTC, to the nearest millisecond. Times are compared as this text wherever
/// they have a fraction of a second, since two ways of reading `09:00:00.001` need not give the same `Date`.
func stamp(_ date: Date) -> String {
    let milliseconds = Int((date.timeIntervalSince1970 * 1000).rounded())
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    formatter.timeZone = TimeZone(identifier: "UTC")
    let seconds = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(milliseconds / 1000)))
    let fraction = String(String(milliseconds % 1000 + 1000).dropFirst())
    return String(seconds.dropLast()) + "." + fraction + "Z"
}

func device(_ name: String) -> Device {
    guard let device = try? Device(name) else {
        fatalError("the core refused the device name \(name)")
    }
    return device
}

let macBook = device("MacBook")
let iPhone = device("iPhone")

// MARK: - Changing records

extension Library {
    /// Changes the values of one photo.
    @discardableResult
    func set(_ photo: PhotoPath, at time: Date, _ edit: (inout RecordValues) -> Void) throws -> LoggedChange? {
        try change([photo], at: time) { _, values in edit(&values) }
    }

    /// The values recorded for a photo, or nil when it has no record.
    func values(of photo: PhotoPath) throws -> RecordValues? {
        try record(of: photo)?.values
    }
}

// MARK: - Files of a test library

/// JSON text for a value made of dictionaries, arrays, texts, numbers, and booleans.
func jsonText(_ value: Any) -> String {
    guard
        let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]),
        let text = String(data: data, encoding: .utf8)
    else {
        fatalError("cannot write as JSON: \(value)")
    }
    return text
}

/// One entry of a log line's `records`, written by hand.
func logged(
    _ photo: PhotoPath,
    size: Int,
    changed: Date,
    before: [String: Any] = [:],
    after: [String: Any]
) -> [String: Any] {
    [
        "folder": photo.folder, "filename": photo.filename, "size": size, "changed": stamp(changed),
        "before": before, "after": after,
    ]
}

/// One line of a log, written by hand: a change with the given entries.
func logLine(id: String, time: Date, undoes: String? = nil, _ records: [[String: Any]]) -> String {
    var line: [String: Any] = ["id": id, "time": stamp(time), "records": records]
    if let undoes {
        line["undoes"] = undoes
    }
    return jsonText(line)
}

extension TestFolder {
    /// Writes a photo file of this many bytes. The bytes are not an image: no test of records reads them.
    func photo(_ path: String, bytes: Int) throws {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: UInt8(ascii: "x"), count: bytes).write(to: file)
    }

    /// Copies one of the committed photo files (`Tests/AcceptanceTests/Fixtures`) into the folder. Returns its size.
    @discardableResult
    func fixture(_ name: String, to path: String) throws -> Int {
        let fixtures = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixtures.appendingPathComponent(name), to: file)
        return try #require(data(path)).count
    }

    /// A file's bytes, or nil when there is no such file.
    func data(_ path: String) -> Data? {
        try? Data(contentsOf: url.appendingPathComponent(path))
    }

    /// Renames or moves a file, as Finder would.
    func move(_ path: String, to newPath: String) throws {
        let target = url.appendingPathComponent(newPath)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url.appendingPathComponent(path), to: target)
    }

    /// Writes a tag file by hand: the records, and any other fields at the top.
    func writeTagFile(in folder: String = "", _ records: [[String: Any]], top: [String: Any] = [:]) throws {
        var object = top
        object["records"] = records
        try write(jsonText(object), to: tagFile(in: folder))
    }

    /// Where a folder's tag file is.
    func tagFile(in folder: String = "") -> String {
        folder.isEmpty ? "_photocase.json" : folder + "/_photocase.json"
    }

    /// The records a folder's tag file holds, as the file writes them. Empty when there is no tag file.
    func writtenRecords(in folder: String = "") -> [[String: Any]] {
        json(tagFile(in: folder))?["records"] as? [[String: Any]] ?? []
    }

    /// A photo's record as its folder's tag file writes it, or nil.
    func writtenRecord(_ photo: PhotoPath) -> [String: Any]? {
        writtenRecords(in: photo.folder).first { $0["filename"] as? String == photo.filename }
    }

    /// Every tag file in the folder, at every depth.
    var tagFiles: Set<String> {
        contents.filter { $0 == "_photocase.json" || $0.hasSuffix("/_photocase.json") }
    }

    /// Where a device's log of a day is.
    func logFile(_ device: Device, day: String = "2026-12-20") -> String {
        "_photocase/logs/\(device.name)/\(day).jsonl"
    }

    /// Appends lines to a device's log of a day, by hand.
    func writeLog(_ device: Device, day: String = "2026-12-20", _ lines: [String]) throws {
        let existing = text(logFile(device, day: day)) ?? ""
        try write(existing + lines.map { $0 + "\n" }.joined(), to: logFile(device, day: day))
    }

    /// The lines of a device's log of a day, each as the JSON object it holds. Empty when there is no such file.
    func logLines(_ device: Device, day: String = "2026-12-20") throws -> [[String: Any]] {
        guard let text = text(logFile(device, day: day)) else { return [] }
        return try text.split(separator: "\n", omittingEmptySubsequences: true).map { line in
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try #require(object as? [String: Any], "a line of the log is not a JSON object: \(line)")
        }
    }

    /// Every file under a folder of the library, with its bytes.
    func files(under path: String) -> [String: Data] {
        var result: [String: Data] = [:]
        for item in contents where item.hasPrefix(path + "/") && !item.hasSuffix("/") {
            result[item] = data(item)
        }
        return result
    }

    /// Every file of the library, with its bytes.
    var allFiles: [String: Data] {
        var result: [String: Data] = [:]
        for item in contents where !item.hasSuffix("/") {
            result[item] = data(item)
        }
        return result
    }

    /// Whether the library has any log.
    var hasLogs: Bool {
        contents.contains { $0.hasPrefix("_photocase/logs") }
    }
}

/// The tags an entry of a log line, or a record of a tag file, writes.
func tagTexts(_ object: Any?) -> [String] {
    (object as? [String: Any])?["tags"] as? [String] ?? []
}

/// A number an entry of a log line, or a record of a tag file, writes, or nil.
func number(_ object: Any?, _ key: String) -> Int? {
    ((object as? [String: Any])?[key] as? NSNumber)?.intValue
}

/// A text an entry of a log line, or a record of a tag file, writes. Empty when it writes none.
func textValue(_ object: Any?, _ key: String) -> String {
    (object as? [String: Any])?[key] as? String ?? ""
}

// MARK: - A cloud drive for the tests

/// Stands in for iCloud Drive and Google Drive: which files are not downloaded, and which other versions of a file
/// the drive keeps. Paths are written from the library's folder.
final class TestCloudDrive: CloudDrive, @unchecked Sendable {
    /// One call that removed other versions of a file.
    struct Removal {
        var file: String
        var ids: [String]
        /// The file's text at the moment the versions were removed.
        var fileThen: String?
    }

    private let root: String
    private let lock = NSLock()
    private var missing: Set<String> = []
    private var kept: [String: [FileVersion]] = [:]
    private var removed: [Removal] = []

    init(_ folder: TestFolder) {
        root = Self.plain(folder.url.path)
    }

    /// Marks files as in the cloud drive and not downloaded. Everything else is downloaded.
    func setNotDownloaded(_ paths: Set<String>) {
        lock.withLock { missing = paths }
    }

    /// Keeps a text as an other version of a file, after the versions already kept of it.
    func keep(_ text: String, asVersion id: String, of path: String) {
        lock.withLock { kept[path, default: []].append(FileVersion(id: id, contents: Data(text.utf8))) }
    }

    /// The `id`s of the other versions the drive still keeps of a file.
    func versions(of path: String) -> [String] {
        lock.withLock { kept[path, default: []].map(\.id) }
    }

    /// Every removal of versions, in order.
    var removals: [Removal] {
        lock.withLock { removed }
    }

    func isDownloaded(_ file: URL) -> Bool {
        let path = relative(file)
        return lock.withLock { !missing.contains(path) }
    }

    func otherVersions(of file: URL) throws -> [FileVersion] {
        let path = relative(file)
        return lock.withLock { kept[path, default: []] }
    }

    func remove(_ versions: [FileVersion], of file: URL) throws {
        let path = relative(file)
        let fileThen = try? String(contentsOf: file, encoding: .utf8)
        lock.withLock {
            let ids = Set(versions.map(\.id))
            kept[path]?.removeAll { ids.contains($0.id) }
            removed.append(Removal(file: path, ids: versions.map(\.id), fileThen: fileThen))
        }
    }

    private func relative(_ file: URL) -> String {
        let path = Self.plain(file.path)
        return path.hasPrefix(root + "/") ? String(path.dropFirst(root.count + 1)) : path
    }

    /// A path without the `/private` that the system puts before `/var` and `/tmp` in some answers.
    private static func plain(_ path: String) -> String {
        path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path
    }
}

// MARK: - `.xmp` files

/// What an `.xmp` file carries, for the two builders below. Nil leaves a field out.
struct Carried {
    var hierarchical: [String] = []
    var subjects: [String] = []
    var title: String?
    var description: String?
    var rating: String?
    var source: String?
}

/// An `.xmp` file as exiftool writes it: every value an element, and `'` around the attributes.
func exiftoolXMP(_ carried: Carried) -> String {
    func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    }
    func bag(_ name: String, _ values: [String]) -> String {
        guard !values.isEmpty else { return "" }
        let items = values.map { "    <rdf:li>\(escaped($0))</rdf:li>\n" }.joined()
        return "  <\(name)>\n   <rdf:Bag>\n\(items)   </rdf:Bag>\n  </\(name)>\n"
    }
    func alt(_ name: String, _ value: String?) -> String {
        guard let value else { return "" }
        return "  <\(name)>\n   <rdf:Alt>\n    <rdf:li xml:lang='x-default'>\(escaped(value))</rdf:li>\n"
            + "   </rdf:Alt>\n  </\(name)>\n"
    }
    func plain(_ name: String, _ value: String?) -> String {
        guard let value else { return "" }
        return "  <\(name)>\(escaped(value))</\(name)>\n"
    }
    func block(_ namespace: String, _ body: String) -> String {
        body.isEmpty ? "" : "\n <rdf:Description rdf:about=''\n  \(namespace)>\n\(body) </rdf:Description>\n"
    }
    return "<?xpacket begin='\u{FEFF}' id='W5M0MpCehiHzreSzNTczkc9d'?>\n"
        + "<x:xmpmeta xmlns:x='adobe:ns:meta/' x:xmptk='Image::ExifTool 13.55'>\n"
        + "<rdf:RDF xmlns:rdf='http://www.w3.org/1999/02/22-rdf-syntax-ns#'>\n"
        + block(
            "xmlns:dc='http://purl.org/dc/elements/1.1/'",
            alt("dc:description", carried.description) + plain("dc:source", carried.source)
                + bag("dc:subject", carried.subjects) + alt("dc:title", carried.title))
        + block(
            "xmlns:lr='http://ns.adobe.com/lightroom/1.0/'", bag("lr:hierarchicalSubject", carried.hierarchical))
        + block("xmlns:xmp='http://ns.adobe.com/xap/1.0/'", plain("xmp:Rating", carried.rating))
        + "</rdf:RDF>\n</x:xmpmeta>\n<?xpacket end='w'?>\n"
}

/// An `.xmp` file as Lightroom writes it: one description, `"` around the attributes, and the rating as an
/// attribute.
func lightroomXMP(_ carried: Carried) -> String {
    func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    }
    func bag(_ name: String, _ values: [String]) -> String {
        guard !values.isEmpty else { return "" }
        let items = values.map { "     <rdf:li>\(escaped($0))</rdf:li>\n" }.joined()
        return "   <\(name)>\n    <rdf:Bag>\n\(items)    </rdf:Bag>\n   </\(name)>\n"
    }
    func alt(_ name: String, _ value: String?) -> String {
        guard let value else { return "" }
        return "   <\(name)>\n    <rdf:Alt>\n     <rdf:li xml:lang=\"x-default\">\(escaped(value))</rdf:li>\n"
            + "    </rdf:Alt>\n   </\(name)>\n"
    }
    let rating = carried.rating.map { "\n    xmp:Rating=\"\($0)\"" } ?? ""
    let source = carried.source.map { "\n    dc:source=\"\(escaped($0))\"" } ?? ""
    return "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\" x:xmptk=\"Adobe XMP Core 7.0-c000 1.000000, 0000/00/00-00:00:00\">\n"
        + " <rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">\n"
        + "  <rdf:Description rdf:about=\"\"\n"
        + "    xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"\n"
        + "    xmlns:dc=\"http://purl.org/dc/elements/1.1/\"\n"
        + "    xmlns:lr=\"http://ns.adobe.com/lightroom/1.0/\"\(rating)\(source)>\n"
        + alt("dc:title", carried.title) + alt("dc:description", carried.description)
        + bag("dc:subject", carried.subjects) + bag("lr:hierarchicalSubject", carried.hierarchical)
        + "  </rdf:Description>\n </rdf:RDF>\n</x:xmpmeta>\n"
}

/// What every `tagged.*` file in `Fixtures` carries, as its first record in a library with an empty tag list.
let carriedByTaggedFiles = RecordValues(
    tags: ["角色|原神|雷電將軍", "海邊"],
    title: "稻妻的雷",
    description: "官方插畫",
    rating: 4,
    source: "https://example.com/art/1"
)

// MARK: - Libraries and records written by hand

extension TestFolder {
    /// Opens the folder as a library on a device, in a cloud drive of the test's when one is given.
    func library(as device: Device? = macBook, in drive: TestCloudDrive? = nil) throws -> Library {
        if let drive {
            return try Library.open(url, as: device, cloudDrive: drive)
        }
        return try Library.open(url, as: device)
    }
}

/// A record as a tag file writes it, by hand. `values` are its other fields, such as `["rating": 4]`.
func written(_ filename: String, size: Int? = nil, changed: Date? = nil, _ values: [String: Any] = [:])
    -> [String: Any]
{
    var record = values
    record["filename"] = filename
    if let size {
        record["size"] = size
    }
    if let changed {
        record["changed"] = stamp(changed)
    }
    return record
}
