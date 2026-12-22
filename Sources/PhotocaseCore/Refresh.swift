import Foundation

extension Library {
    /// Brings the library up to date, builds the photo list and the thumbnails, and keeps both in the cache.
    /// Afterwards this library has the rules and the tag list that its files hold. `progress` is called when the
    /// items are found, before the library is brought up to date, and after each item, one call at a time. Throws
    /// `LibraryError.notDownloaded` when the photo list is in the cloud and cannot be fetched.
    @discardableResult
    public mutating func refresh(progress: (@Sendable (RefreshProgress) -> Void)? = nil) async throws -> RefreshReport {
        // The list comes first: without it, nothing may be written. The folders are listed once, and what is read
        // later is kept under the size and the time that a file has here. So a file that is replaced meanwhile is
        // read again by the next refresh.
        let last = try storedPhotoList()
        let thumbnails = try Thumbnails(in: self)
        let logs = try DeviceLogs(in: self)
        let folders = try PhotoFolders(in: self)
        var files = KnownFiles(folders.files, last: last, thumbnails: thumbnails)
        let items = folders.files.flatMap { ItemFiles.items(in: $0.key, names: $0.value.keys) }
        progress?(RefreshProgress(done: 0, total: items.count))

        let upToDate = try bringUpToDate(logs: logs, folders: folders, files: &files)
        let mains = try await read(items, files: &files, thumbnails: thumbnails, progress: progress)

        let list = StoredPhotoList(items: mains, files: files, records: folders)
        if list != last { try write(list) }
        cloudDrive.removeOtherVersions(of: try metadataURL(PhotoListCache.list))
        let needed = Set(
            mains.compactMap { main in files[main.photo].map { Thumbnails.name(of: main.photo, $0.stamp) } })
        thumbnails.clean(keeping: needed) {
            Set(
                files.folders.flatMap { folder, files in
                    files.map { Thumbnails.name(of: PhotoPath(folder: folder, filename: $0.key), $0.value.stamp) }
                })
        }
        await thumbnails.removeOtherVersions(of: needed)
        return RefreshReport(list: PhotoList(list), upToDate: upToDate)
    }

    /// Finds the main file of each item, and reads what is not known yet, a few files at a time.
    private func read(
        _ items: [ItemFiles], files: inout KnownFiles, thumbnails: Thumbnails,
        progress: (@Sendable (RefreshProgress) -> Void)?
    ) async throws -> [MainFile] {
        #if os(macOS)
            let width = max(2, ProcessInfo.processInfo.activeProcessorCount / 2)
        #else
            // A large photo takes hundreds of megabytes while it is decoded.
            let width = 2
        #endif
        var mains: [MainFile] = []
        try await withThrowingTaskGroup(of: ItemReader.self) { group in
            var waiting = items.makeIterator()
            func start(_ item: ItemFiles) {
                let reader = ItemReader(item, files: files, library: self, thumbnails: thumbnails)
                group.addTask {
                    var reader = reader
                    try await reader.read()
                    return reader
                }
            }
            for _ in 0..<width { waiting.next().map(start) }
            while let reader = try await group.next() {
                for (name, file) in reader.files { files[reader.photo(name)] = file }
                mains.append(MainFile(photo: reader.photo(reader.main), files: reader.item.files))
                progress?(RefreshProgress(done: mains.count, total: items.count))
                try Task.checkCancellation()
                waiting.next().map(start)
            }
        }
        return mains
    }

    /// The photo list of the last refresh, as the cache holds it, or nil when the cache has none that the core can
    /// read. Fetches a list that is not downloaded. Reads no photo.
    public func photoList() throws -> PhotoList? {
        try storedPhotoList().map(PhotoList.init)
    }

    /// The JPEG file with an item's thumbnail, which may not be downloaded, or nil when the item has none.
    public func thumbnail(of item: PhotoItem) -> URL? {
        // Goes by the photo as it is now: the thumbnail of an older state of it is another photo's.
        let photo = folder.appendingPathComponent(item.photo.path, isDirectory: false)
        guard let values = try? photo.resourceValues(forKeys: FileStamp.keys), let stamp = FileStamp(values),
            stamp.size == item.size
        else { return nil }
        let file = folder.appendingPathComponent(PhotoListCache.thumbnails, isDirectory: true)
            .appendingPathComponent(Thumbnails.name(of: item.photo, stamp), isDirectory: false)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }
}

/// An item once its main file is known.
private struct MainFile {
    var photo: PhotoPath
    var files: [String]
}

extension StoredPhotoList {
    fileprivate init(items: [MainFile], files: KnownFiles, records: PhotoFolders) {
        let items = Dictionary(grouping: items, by: \.photo.folder)
        folders = files.folders.sorted { $0.key < $1.key }.map { path, files in
            Folder(
                path: path,
                files: files.sorted { $0.key < $1.key }.map { name, file in
                    File(
                        name: name, size: file.stamp.size, modified: file.stamp.modified,
                        known: file.known == FileKnowledge() ? nil : file.known)
                },
                items: (items[path] ?? []).sorted { $0.photo.filename < $1.photo.filename }.map { item in
                    Item(item, tags: records.folders[path]?.tags)
                })
        }
    }
}

extension StoredPhotoList.Item {
    /// `tags` is nil when the folder's tag file cannot be read.
    fileprivate init(_ item: MainFile, tags: TagFile?) {
        main = item.photo.filename
        let others = item.files.filter { $0 != item.photo.filename }
        self.others = others.isEmpty ? nil : others
        guard let tags else {
            recordIsUnreadable = true
            return
        }
        let values = tags[main]?.record.values
        record = values.map(StoredPhotoList.Values.init)
        let own = Set((values?.tags ?? []).map(\.key))
        let otherTags = others.flatMap { tags[$0]?.record.values.tags ?? [] }.distinct.filter { !own.contains($0.key) }
        self.otherTags = otherTags.isEmpty ? nil : otherTags.map(\.text)
    }
}

/// Reads what a refresh needs of one item and does not know.
private struct ItemReader: Sendable {
    let item: ItemFiles
    /// The files that can be the main file.
    private(set) var files: [String: KnownFiles.File]
    private(set) var main: String
    private let lastMain: String?
    private let library: Library
    private let thumbnails: Thumbnails
    /// Thumbnails that were made to find out whether a video plays, and are not kept yet.
    private var made: [String: Data] = [:]

    init(_ item: ItemFiles, files: KnownFiles, library: Library, thumbnails: Thumbnails) {
        self.item = item
        self.library = library
        self.thumbnails = thumbnails
        let folder = files.folders[item.folder] ?? [:]
        self.files = Dictionary(
            uniqueKeysWithValues: item.candidates.compactMap { name in folder[name].map { (name, $0) } })
        main = item.candidates[0]
        lastMain = item.candidates.count > 1 ? files.lastMain(of: item) : nil
    }

    func photo(_ name: String) -> PhotoPath {
        PhotoPath(folder: item.folder, filename: name)
    }

    mutating func read() async throws {
        if item.candidates.count > 1 { main = try await chooseVideo() }
        try await complete()
    }

    // MARK: - The main file

    /// The order of 8.1 in the photo list's spec.
    private enum Rank: Int {
        case plays, isNotKnown, doesNotPlay, hasNoSupport
    }

    private func rank(_ name: String) -> Rank {
        guard let format = PhotoFormat(filename: name), let file = files[name] else { return .hasNoSupport }
        return switch Playback(file.known, format: format) {
        case .plays: .plays
        case nil: .isNotKnown
        case .unsupportedCodec, .damaged: .doesNotPlay
        case .unsupportedFormat: .hasNoSupport
        }
    }

    /// Keeps the choice of the last list, also where this device plays another of the videos: all devices share one
    /// record and one thumbnail of an item. Only a video that is read for the first time opens the choice again, and
    /// none is read for that once the main file is.
    private mutating func chooseVideo() async throws -> String {
        if let lastMain, files[lastMain]?.known.isRead == true { return lastMain }
        var hasRead = false
        var best = item.candidates[0]
        for name in item.candidates {
            if rank(name) == .isNotKnown, try await open(name, withThumbnail: true) { hasRead = true }
            if rank(name).rawValue < rank(best).rawValue { best = name }
            // The first one that plays is the one, whatever the others are.
            if rank(best) == .plays { break }
        }
        return hasRead ? best : lastMain ?? best
    }

    // MARK: - Reading

    private mutating func complete() async throws {
        guard let file = files[main], let format = PhotoFormat(filename: main) else { return }
        let photo = photo(main)
        let hasThumbnail =
            thumbnails.has(photo, file.stamp) || thumbnails.bring(to: photo, file.stamp, from: file.origins)
        let canMakeOne =
            !file.known.isRead
            || file.known.facts != nil && file.known.hasNoThumbnail != true
                && file.known.facts?.coding?.hasDecoder != false
        if made[main] == nil, !file.known.isRead || !hasThumbnail && canMakeOne {
            try await open(main, withThumbnail: !hasThumbnail)
        }
        if !hasThumbnail, let jpeg = made[main] { try thumbnails.write(jpeg, of: photo, file.stamp) }
        // A file that cannot be opened has a date all the same: its own.
        if !format.isSupported, files[main]?.known.taken == nil { files[main]?.known.takeOwnTime(of: file.stamp) }
    }

    /// Opens a file and records what it tells. Returns false, and records nothing, where the file is not here, the
    /// system does not support its format, or it cannot be read at the moment.
    @discardableResult
    private mutating func open(_ name: String, withThumbnail: Bool) async throws -> Bool {
        guard var file = files[name], let format = PhotoFormat(filename: name), format.isSupported else { return false }
        let url = library.folder.appendingPathComponent(photo(name).path, isDirectory: false)
        guard library.cloudDrive.isDownloaded(url) else { return false }
        let reading: FileReading
        do {
            reading =
                format.family == .video
                ? try await VideoFile.read(url, withThumbnail: withThumbnail)
                : try await PhotoFile.read(url, as: format, withThumbnail: withThumbnail)
        } catch is CannotReadNow {
            return false
        }
        // The facts that another device recorded stay: read here, a date in UTC could be another one.
        if !file.known.isRead {
            file.known.facts = reading.facts
            file.known.isDamaged = reading.facts == nil ? true : nil
            if let taken = reading.taken {
                file.known.take(taken, isStated: true)
            } else if file.known.taken == nil {
                file.known.takeOwnTime(of: file.stamp)
            }
        }
        switch reading.thumbnail {
        case .jpeg(let data): made[name] = data
        case .impossible: file.known.hasNoThumbnail = true
        case .notMade: break
        }
        files[name] = file
        return true
    }
}

extension FileKnowledge {
    /// Takes the file's modification time as the date.
    fileprivate mutating func takeOwnTime(of stamp: FileStamp) {
        take(LocalTime(Date(timeIntervalSince1970: TimeInterval(stamp.modified))), isStated: false)
    }
}
