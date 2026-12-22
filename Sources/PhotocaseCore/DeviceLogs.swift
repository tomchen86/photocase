import Foundation

extension Device {
    /// The device of this install. `folder` is where the app or the tool keeps its own data on this device, outside
    /// every library and every cloud drive. The identifier is in its file `device-id`, which the core marks as
    /// excluded from backups; the core makes one, and the folder, where the file is missing or holds anything else.
    /// Refuses, with `RecordsError.invalidDeviceName`, a name that is empty or only white space.
    public static func ofInstall(keptIn folder: URL, name: String) throws -> Device {
        // The app or tool supplies a local folder outside every library and cloud drive.
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RecordsError.invalidDeviceName(name)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var id = UUID().uuidString.lowercased()
        try coordinatedWrite(to: folder.appendingPathComponent("device-id")) { url in
            var kept: String?
            if FileManager.default.fileExists(atPath: url.path) {
                kept = String(data: try Data(contentsOf: url), encoding: .utf8)?.trimmingCharacters(in: .newlines)
            }
            if let kept, UUID(uuidString: kept)?.uuidString.lowercased() == kept {
                id = kept
            } else {
                try Data(id.utf8).write(to: url, options: .atomic)
            }
            var file = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        }
        return Device(id: id, name: name)
    }
}

/// Lines are read in device identifier, day and line order. Swift's stable sorts preserve that tie-break
/// independently for the time of a change, the times it gave its records, and the restricted tags.
struct DeviceLogs {
    static let directory = "_photocase/logs"

    private(set) var lines: [LoggedChange] = []
    private(set) var unreadable: [String] = []
    /// How long each log was when it was read. A log only grows.
    private var sizes: [String: Int] = [:]

    var records: [LoggedRecord] {
        lines.flatMap(\.records).sorted { $0.changed < $1.changed }
    }

    var restrictions: [LoggedRestrictedTags] {
        lines.compactMap(\.restrictedTags).sorted { $0.changed < $1.changed }
    }

    /// The tags that the last of the changes that name them restricted, in the order of those changes, and those that
    /// it stopped restricting.
    var restrictedTags: (restricted: [TagPath], ended: [TagPath]) {
        var seen = Set<[String]>()
        var restricted: [TagPath] = []
        var ended: [TagPath] = []
        for change in restrictions.reversed() {
            for tag in change.added.reversed() where seen.insert(tag.key).inserted { restricted.append(tag) }
            for tag in change.removed where seen.insert(tag.key).inserted { ended.append(tag) }
        }
        return (restricted.reversed(), ended)
    }

    init(in library: Library) throws {
        for (id, path, file) in try Self.files(in: library) {
            let data = try library.readMetadata(path, at: file)
            sizes[path] = data.count
            // Split bytes first so even a torn UTF-8 character cannot hide the rest of the log.
            guard !data.isEmpty else { continue }
            var badLine = false
            let body = data.last == 0x0A ? data.dropLast() : data
            for line in body.split(separator: 0x0A, omittingEmptySubsequences: false) {
                do {
                    try lines.append(LoggedChange(json: JSONObject(data: line), deviceID: id))
                } catch {
                    badLine = true
                }
            }
            if badLine { unreadable.append(path) }
        }
    }

    /// The logs as they are now: these ones where nothing came to them since they were read.
    func current(in library: Library) throws -> DeviceLogs {
        var now: [String: Int] = [:]
        for (_, path, file) in try Self.files(in: library) {
            now[path] = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        }
        return try now == sizes ? self : DeviceLogs(in: library)
    }

    /// Only the lines that came to them since `before` was read.
    func since(_ before: DeviceLogs) -> DeviceLogs {
        var result = self
        result.lines = []
        if lines.count > before.lines.count {
            let known = Set(before.lines.map(\.id))
            result.lines = lines.filter { !known.contains($0.id) }
        }
        return result
    }

    /// Every log, in the order of the devices' identifiers and then of the days.
    private static func files(in library: Library) throws -> [(device: String, path: String, url: URL)] {
        let root = try library.metadataURL(directory)
        let manager = FileManager.default
        guard manager.fileExists(atPath: root.path) else { return [] }
        var files: [(device: String, path: String, url: URL)] = []
        for id in try manager.contentsOfDirectory(atPath: root.path).sorted() {
            guard UUID(uuidString: id)?.uuidString.lowercased() == id else { continue }
            let folder = try library.metadataURL("\(directory)/\(id)")
            for day in try manager.contentsOfDirectory(atPath: folder.path).sorted() {
                guard day.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}\.jsonl/) != nil else { continue }
                let path = "\(directory)/\(id)/\(day)"
                files.append((id, path, try library.metadataURL(path)))
            }
        }
        return files
    }
}

extension Library {
    /// The changes that the logs of every device hold, in the order of their times; those of the same time in the
    /// order of the devices' identifiers, then of the lines.
    public func loggedChanges() throws -> [LoggedChange] {
        // All changes ordered by the device's clock, then identifier and position in the log.
        try DeviceLogs(in: self).lines.sorted { $0.time < $1.time }
    }

    /// The single point at which a user operation is committed. If a subsequent write fails, the next
    /// replay can finish the operation. The log day belongs to the clock, not a record's adjusted time.
    @discardableResult
    func log(
        _ records: [LoggedRecord], tagChanges: [LoggedTagChange] = [], restrictions: LoggedRestrictedTags? = nil,
        undoing: String? = nil, at time: Date
    ) throws -> LoggedChange? {
        guard !records.isEmpty || restrictions != nil else { return nil }
        guard let device else { throw RecordsError.noDevice }
        var change = LoggedChange(
            id: UUID().uuidString.lowercased(), device: device, time: time.atMillisecond, undoes: undoing,
            records: records, restrictedTags: restrictions)
        change.tagChanges = tagChanges
        let day = change.time.timestamp.prefix(10)
        let path = "\(DeviceLogs.directory)/\(device.id)/\(day).jsonl"
        let file = try metadataURL(path)
        let manager = FileManager.default
        try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(to: file) { url in
            let line = Data(change.json.line.utf8)
            guard manager.fileExists(atPath: url.path) else {
                try line.write(to: url, options: .withoutOverwriting)
                return
            }
            // Do not open a log that is also a hard link to another file, possibly a photo.
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else {
                throw LibraryError.unreadable(file: path)
            }
            let handle = try FileHandle(forUpdating: url)
            defer { try? handle.close() }
            let end = try handle.seekToEnd()
            if end > 0 {
                try handle.seek(toOffset: end - 1)
                if try handle.read(upToCount: 1)?.first != 0x0A {
                    // Preserve the previous line, even if an interruption cut it off.
                    try handle.write(contentsOf: [0x0A])
                }
            }
            try handle.write(contentsOf: line)
            try handle.synchronize()
        }
        return change
    }
}

// MARK: - One JSON object per change

extension LoggedChange {
    fileprivate init(json: JSONObject, deviceID: String) throws {
        id = try json.required("id").stringValue()
        device = try Device(id: deviceID, name: json["device"]?.stringValue() ?? "")
        time = try json.required("time").date()
        undoes = try json["undoes"]?.stringValue()
        guard !id.isEmpty, case .array(let entries) = json["records"] else { throw UnexpectedContent() }
        records = try entries.map { try LoggedRecord(json: $0.objectValue()) }
        restrictedTags = try json["restrictedTags"].map { try LoggedRestrictedTags(json: $0.objectValue()) }
        switch json["tagChanges"] {
        case nil: break
        case .array(let changes): tagChanges = try changes.map { try LoggedTagChange(json: $0.objectValue()) }
        default: throw UnexpectedContent()
        }
    }

    fileprivate var json: JSONValue {
        var line = JSONObject([
            ("id", .string(id)), ("device", .string(device.name)), ("time", .string(time.timestamp)),
            ("records", .array(records.map(\.json))),
        ])
        line["undoes"] = undoes.map(JSONValue.string)
        line["restrictedTags"] = restrictedTags?.json
        if !tagChanges.isEmpty { line["tagChanges"] = .array(tagChanges.map(\.json)) }
        return .object(line)
    }
}

extension LoggedTagChange {
    fileprivate init(json: JSONObject) throws {
        from = TagPath(try json.required("from").stringValue())
        to = TagPath(try json.required("to").stringValue())
    }

    fileprivate var json: JSONValue {
        .object(JSONObject([("from", .string(from.text)), ("to", .string(to.text))]))
    }
}

extension LoggedRecord {
    fileprivate init(json: JSONObject) throws {
        photo = try PhotoPath(
            folder: json.required("folder").stringValue(), filename: json.required("filename").stringValue())
        guard photo.isValid else { throw UnexpectedContent() }
        size = try json["size"]?.integer()
        changed = try json.required("changed").date()
        before = try RecordValues(json: json["before"]?.objectValue() ?? JSONObject())
        after = try RecordValues(json: json["after"]?.objectValue() ?? JSONObject())
    }

    fileprivate var json: JSONValue {
        var entry = JSONObject([
            ("folder", .string(photo.folder)), ("filename", .string(photo.filename)),
            ("changed", .string(changed.timestamp)), ("before", .object(before.json)), ("after", .object(after.json)),
        ])
        entry["size"] = size.map { .number(String($0)) }
        return .object(entry)
    }
}

extension LoggedRestrictedTags {
    fileprivate init(json: JSONObject) throws {
        changed = try json.required("changed").date()
        added = try json.required("added").tagPaths()
        removed = try json.required("removed").tagPaths()
    }

    fileprivate var json: JSONValue {
        .object(
            JSONObject([("changed", .string(changed.timestamp)), ("added", .tags(added)), ("removed", .tags(removed))]))
    }
}
