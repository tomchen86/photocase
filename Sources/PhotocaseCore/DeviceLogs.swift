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

    var restrictions: [LoggedRestrictedTags] {
        lines.compactMap(\.restrictedTags).sorted { $0.changed < $1.changed }
    }

    /// The tags that the last of the changes that name them restricted, in the order of those changes, and, by the keys of
    /// those that it stopped restricting, the time that it gave.
    var restrictedTags: (restricted: [TagPath], ended: [[String]: Date]) {
        var seen = Set<[String]>()
        var restricted: [TagPath] = []
        var ended: [[String]: Date] = [:]
        for change in restrictions.reversed() {
            for tag in change.added.reversed() where seen.insert(tag.key).inserted { restricted.append(tag) }
            for tag in change.removed where seen.insert(tag.key).inserted { ended[tag.key] = change.changed }
        }
        return (restricted.reversed(), ended)
    }

    /// The time of the last change that names each tag, by the tag's key: one to the restricted tags, or one that put it in
    /// the place of another tag, or another in its place.
    var lastChanges: [[String]: Date] {
        var times: [[String]: Date] = [:]
        func add(_ tags: [TagPath], _ time: Date) {
            for tag in tags { times[tag.key] = max(times[tag.key] ?? time, time) }
        }
        for line in lines {
            if let change = line.restrictedTags { add(change.added + change.removed, change.changed) }
            for change in line.tagChanges { add([change.from, change.to], line.time) }
        }
        return times
    }

    /// The log in which a device puts what it changes at a time. The day belongs to the clock, not to the time that a record
    /// gets.
    static func file(of device: Device, at time: Date) -> String {
        "\(directory)/\(device.id)/\(time.timestamp.prefix(10)).jsonl"
    }

    /// The logs that were read.
    var files: [String] { Array(sizes.keys) }

    /// With a line that this device has just written.
    mutating func append(_ line: LoggedChange) { lines.append(line) }

    init(in library: Library) throws {
        for (id, path, file) in try Self.all(in: library) {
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
        for (_, path, file) in try Self.all(in: library) {
            now[path] = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        }
        return try now == sizes ? self : DeviceLogs(in: library)
    }

    /// What runs and their undos moved, in the order of the changes. It may not have come to every move.
    var moves: [LoggedMove] { lines.inOrderOfChanges.flatMap { lines[$0].moves } }

    /// Only the lines that came to them since `before` was read.
    func since(_ before: DeviceLogs) -> DeviceLogs {
        var result = self
        let known = Set(before.lines.map(\.id))
        result.lines = lines.filter { !known.contains($0.id) }
        return result
    }

    /// Every log, in the order of the devices' identifiers and then of the days.
    private static func all(in library: Library) throws -> [(device: String, path: String, url: URL)] {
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

extension [LoggedChange] {
    /// The lines of all logs, by their numbers in the order of the devices, the days, and the lines, as their changes come
    /// one after another: in the order of RECORDS-35.1, but an undo that this puts before the change that it undoes comes
    /// right after that change, as does an undo of that undo which would then come before it.
    var inOrderOfChanges: [Int] {
        let byTime = indices.sorted { self[$0].time < self[$1].time }
        var places: [String: Int] = [:]
        for (place, line) in byTime.enumerated() where places[self[line].id] == nil { places[self[line].id] = place }
        /// The undos that come right after a change, by their places in `byTime`.
        var following: [Int: [Int]] = [:]
        var isMoved = [Bool](repeating: false, count: count)
        func undone(by place: Int) -> Int? { self[byTime[place]].undoes.flatMap { places[$0] } }
        for place in byTime.indices {
            guard let first = undone(by: place) else { continue }
            var (next, chain): (Int?, Set<Int>) = (first, [])
            // Another program can have written lines that undo each other.
            while let undo = next, undo <= place, chain.insert(undo).inserted { next = undone(by: undo) }
            guard let next, next > place else { continue }
            following[first, default: []].append(place)
            isMoved[place] = true
        }
        guard !following.isEmpty else { return byTime }
        var result: [Int] = []
        for place in byTime.indices where !isMoved[place] {
            var next = [place]
            while let place = next.popLast() {
                result.append(byTime[place])
                next += (following[place] ?? []).reversed()
            }
        }
        return result
    }
}

extension Library {
    /// The changes that the logs of every device hold, in the order of their times; those of the same time in the
    /// order of the devices' identifiers, then of the lines.
    public func loggedChanges() throws -> [LoggedChange] {
        // All changes ordered by the device's clock, then identifier and position in the log.
        try DeviceLogs(in: self).lines.sorted { $0.time < $1.time }
    }

    /// The line with which this device logs a change, or nil where that changes nothing.
    func line(
        _ records: [LoggedRecord], moves: [LoggedMove] = [], sets: [LoggedSet] = [],
        tagChanges: [LoggedTagChange] = [], restrictions: LoggedRestrictedTags? = nil, undoing: String? = nil,
        at time: Date
    ) throws -> LoggedChange? {
        guard !records.isEmpty || !moves.isEmpty || !sets.isEmpty || restrictions != nil else { return nil }
        guard let device else { throw RecordsError.noDevice }
        var change = LoggedChange(
            id: UUID().uuidString.lowercased(), device: device, time: time.atMillisecond, undoes: undoing,
            records: records, restrictedTags: restrictions)
        change.moves = moves
        change.sets = sets
        change.tagChanges = tagChanges
        return change
    }

    /// The single point at which a user operation is committed. If a subsequent write fails, the next
    /// replay can finish the operation.
    @discardableResult
    func log(_ change: LoggedChange?) throws -> LoggedChange? {
        guard let change else { return nil }
        let path = DeviceLogs.file(of: change.device, at: change.time)
        try fetch([path])
        try write(to: path) { url in
            let line = Data(change.json.line.utf8)
            if !FileManager.default.fileExists(atPath: url.path) {
                try Data().write(to: url, options: .withoutOverwriting)
            }
            let handle = try FileHandle(forUpdating: url)
            defer { try? handle.close() }
            // Do not write to a log that is also a link to another file, possibly a photo. What was opened is asked: the
            // path can have become such a link just before.
            var (opened, listed) = (stat(), stat())
            guard fstat(handle.fileDescriptor, &opened) == 0, lstat(url.path, &listed) == 0,
                opened.st_mode & S_IFMT == S_IFREG, opened.st_nlink == 1,
                opened.st_dev == listed.st_dev, opened.st_ino == listed.st_ino
            else { throw LibraryError.unreadable(file: path) }
            let end = try handle.seekToEnd()
            do {
                if end > 0 {
                    try handle.seek(toOffset: end - 1)
                    if try handle.read(upToCount: 1)?.first != 0x0A {
                        // Preserve the previous line, even if an interruption cut it off.
                        try handle.write(contentsOf: [0x0A])
                    }
                }
                try handle.write(contentsOf: line)
                try handle.synchronize()
            } catch {
                // The change is refused then, so nothing of its line may count later.
                try? handle.truncate(atOffset: end)
                throw error
            }
            // Where the power goes while a run moves photos, the line has to be there and not only in the disk's memory.
            if !change.moves.isEmpty { _ = fcntl(handle.fileDescriptor, F_FULLFSYNC) }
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
        tagChanges = try json.objects("tagChanges").map(LoggedTagChange.init)
        moves = try json.objects("moves").map(LoggedMove.init)
        sets = try json.objects("pictureSets").map(LoggedSet.init)
    }

    fileprivate var json: JSONValue {
        var line = JSONObject([
            ("id", .string(id)), ("device", .string(device.name)), ("time", .string(time.timestamp)),
            ("records", .array(records.map(\.json))),
        ])
        line["undoes"] = undoes.map(JSONValue.string)
        if !moves.isEmpty { line["moves"] = .array(moves.map(\.json)) }
        if !sets.isEmpty { line["pictureSets"] = .array(sets.map(\.json)) }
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

extension LoggedMove {
    fileprivate init(json: JSONObject) throws {
        // A run moves an `.xmp` file with its photo too, though it is no photo itself.
        from = try json.place("folder", "filename", PhotoPath.canBeMoved)
        to = try json.place("toFolder", "toFilename", PhotoPath.canBeMoved)
        size = try json["size"]?.integer()
        modified = try json["modified"]?.wholeSecond()
        stated = try StatedIdentifier(json: json)
        stored = try json["record"].map { try StoredRecord(json: $0.objectValue()) }
    }

    fileprivate var json: JSONValue {
        var move = JSONObject([("folder", .string(from.folder)), ("filename", .string(from.filename))])
        move["size"] = size.map { .number(String($0)) }
        move["modified"] = modified.map { .string($0.timestamp) }
        move["photo"] = stated.photo.map(JSONValue.string)
        move["copies"] = stated.copies.map { .number(String($0)) }
        move["toFolder"] = .string(to.folder)
        move["toFilename"] = .string(to.filename)
        move["record"] = stored?.json
        return .object(move)
    }
}

extension JSONObject {
    /// The objects of an array, or none where the key is not there.
    fileprivate func objects(_ key: String) throws -> [JSONObject] {
        guard let value = self[key] else { return [] }
        guard case .array(let values) = value else { throw UnexpectedContent() }
        return try values.map { try $0.objectValue() }
    }

    fileprivate func place(
        _ folder: String, _ filename: String, _ isFilename: (String) -> Bool = PhotoPath.isFilename
    ) throws -> PhotoPath {
        let photo = try PhotoPath(folder: required(folder).stringValue(), filename: required(filename).stringValue())
        guard PhotoPath.isFolder(photo.folder), isFilename(photo.filename) else { throw UnexpectedContent() }
        return photo
    }
}

extension LoggedRecord {
    fileprivate init(json: JSONObject) throws {
        photo = try json.place("folder", "filename")
        size = try json["size"]?.integer()
        modified = try json["modified"]?.wholeSecond()
        changed = try json.required("changed").date()
        let (old, new) = (try json["before"]?.objectValue(), try json["after"]?.objectValue())
        before = try RecordValues(json: old ?? JSONObject())
        after = try RecordValues(json: new ?? JSONObject())
        stated = try StatedIdentifier(json: json)
        state.since = try old?["changed"]?.date()
        state.hadNone = try old?[StoredRecord.noRecord]?.boolean() == true && before.isNothingButAHeart
        state.hasNone = try new?[StoredRecord.noRecord]?.boolean() == true && after.isNothingButAHeart
        state.originalFilename = try new?["originalFilename"]?.stringValue()
        if let new { state.unrecognized = new.removingKeys(StoredRecord.fields) }
    }

    fileprivate var json: JSONValue {
        var entry = JSONObject([("folder", .string(photo.folder)), ("filename", .string(photo.filename))])
        entry["size"] = size.map { .number(String($0)) }
        entry["modified"] = modified.map { .string($0.timestamp) }
        entry["photo"] = stated.photo.map(JSONValue.string)
        entry["copies"] = stated.copies.map { .number(String($0)) }
        entry["changed"] = .string(changed.timestamp)
        var (before, after) = (before.json, after.json)
        before["changed"] = state.since.map { .string($0.timestamp) }
        if state.hadNone { before[StoredRecord.noRecord] = .bool(true) }
        after["originalFilename"] = state.originalFilename.map(JSONValue.string)
        if state.hasNone { after[StoredRecord.noRecord] = .bool(true) }
        entry["before"] = .object(before)
        entry["after"] = .object(after)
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
