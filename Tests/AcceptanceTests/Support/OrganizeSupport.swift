import Foundation
import PhotocaseCore
import Testing

extension TestFolder {
    /// Opens the folder as a library and undoes a change.
    @discardableResult
    func undo(
        _ id: String, at time: Date = at("11:00"), as device: Device? = macBook, in drive: TestCloudDrive? = nil
    ) throws -> UndoReport {
        var library = try library(as: device, in: drive)
        return try library.undo(id, at: time)
    }

    /// Brings the library up to date on a device.
    @discardableResult
    func bringUpToDate(as device: Device? = macBook, in drive: TestCloudDrive? = nil) throws -> UpToDateReport {
        var library = try library(as: device, in: drive)
        return try library.bringUpToDate()
    }

    /// Gives a new library its tag list.
    func setTags(_ tags: [TagPath], categories: [TagPath] = []) throws {
        var library = try library(as: nil)
        try library.save(makeTagList(tags: tags, categories: categories))
    }
}

// MARK: - The files of a library, and its records

extension TestFolder {
    /// Writes a photo file of this many bytes, which was last modified at this time.
    func photo(_ path: String, bytes: Int, modified: Date) throws {
        try photo(path, bytes: bytes)
        try setModified(path, modified)
    }

    /// Every record that the tag files hold, by the path of its photo.
    func allRecords() throws -> [String: Record] {
        let library = try library(as: nil)
        var result: [String: Record] = [:]
        for file in tagFiles {
            let folder = PhotoPath(file).folder
            for record in try library.records(in: folder) {
                result[PhotoPath(folder: folder, filename: record.filename).path] = record
            }
        }
        return result
    }

    /// What is recorded for each photo, by its path. A record without a value is none.
    func allValues() throws -> [String: RecordValues] {
        try allRecords().mapValues(\.values).filter { $0.value != RecordValues() }
    }

    /// A copy of the whole library as it is at this moment. Its files have the modification times of these.
    func copyOfLibrary() throws -> TestFolder {
        let copy = try TestFolder()
        for name in try FileManager.default.contentsOfDirectory(atPath: url.path) {
            try FileManager.default.copyItem(
                at: url.appendingPathComponent(name), to: copy.url.appendingPathComponent(name))
        }
        return copy
    }

    /// Brings what a device did in another copy of the library, as a cloud drive does: its log, and its version of the tag
    /// files of these folders, also where it has none.
    func take(_ device: Device, from other: TestFolder, tagFilesIn folders: [String] = []) throws {
        try write(try #require(other.text(other.logFile(device))), to: logFile(device))
        for folder in folders {
            if let text = other.text(other.tagFile(in: folder)) {
                try write(text, to: tagFile(in: folder))
            } else {
                try? FileManager.default.removeItem(at: url.appendingPathComponent(tagFile(in: folder)))
            }
        }
    }
}

// MARK: - Runs written by hand

/// One entry of the `moves` in a log line, written by hand. `record` is the photo's record from before.
func loggedMove(
    _ from: PhotoPath, to: PhotoPath, size: Int, modified: Date, record: [String: Any]? = nil,
    photo identifier: String? = nil, copies: Int? = nil
) -> [String: Any] {
    var entry: [String: Any] = [
        "folder": from.folder, "filename": from.filename, "size": size, "modified": stamp(modified),
        "toFolder": to.folder, "toFilename": to.filename,
    ]
    entry["record"] = record
    entry["photo"] = identifier
    entry["copies"] = copies
    return entry
}

/// One line of a log, written by hand: a run, or the undo of one.
func runLine(
    id: String, time: Date, undoes: String? = nil, moves: [[String: Any]], _ records: [[String: Any]] = []
) -> String {
    var line: [String: Any] = ["id": id, "time": stamp(time), "moves": moves, "records": records]
    line["undoes"] = undoes
    return jsonText(line)
}

/// The entries of a line of a log.
func entries(_ line: [String: Any]?) -> [[String: Any]] {
    line?["records"] as? [[String: Any]] ?? []
}
