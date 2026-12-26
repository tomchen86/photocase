import Foundation

// Which folders go once a run or an undo has moved everything out of them (ORGANIZE-10.1).

/// Goes through folders, each of them first and then those that it was in, as long as `isGone` says that one is no longer
/// there. That can remove it.
private func goThrough(_ folders: Set<String>, isGone: (String) throws -> Bool) rethrows {
    // A folder comes before the one that it is in.
    for folder in folders.sorted(by: >) {
        var folder = folder
        while !folder.isEmpty, try isGone(folder) { folder = PhotoPath(folder).folder }
    }
}

extension UpdatedLibrary {
    /// The folders that go where files go to other places, each before the one that it is in.
    func removedFolders(by files: [PlannedFile], in library: Library) -> [String] {
        let files = files.filter { $0.from != $0.to }
        let moved = Set(files.map(\.from.path))
        let movedKeys = Set(moved.map(FileName.key))
        let targets = Set(files.map(\.to.folder))
        var gone: [String] = []
        goThrough(Set(files.map(\.from.folder))) { folder in
            if gone.contains(folder) { return true }
            guard let tags = folders.folders[folder]?.tags, tags.hasNoField,
                !targets.contains(where: { $0 == folder || $0.hasPrefix(folder + "/") }),
                tags.names.allSatisfy({ moved.contains(PhotoPath(folder: folder, filename: $0).path) }),
                (folders.entries[folder] ?? [:]).keys.allSatisfy({ name in
                    let path = PhotoPath(folder: folder, filename: name).path
                    return moved.contains(path) || gone.contains(path) || [".DS_Store", TagFile.name].contains(name)
                }),
                !library.hasOtherVersions(ofTagFileIn: folder), !missing.isAny(in: folder, but: movedKeys)
            else { return false }
            gone.append(folder)
            return true
        }
        return gone
    }
}

extension Library {
    /// Also true where the drive does not say it.
    fileprivate func hasOtherVersions(ofTagFileIn folder: String) -> Bool {
        do {
            let file = try metadataURL(TagFile.path(in: folder))
            guard FileManager.default.fileExists(atPath: file.path) else { return false }
            return try !cloudDrive.otherVersions(of: file).isEmpty
        } catch {
            return true
        }
    }
}

extension Mover {
    /// Removes the folders in which nothing is left: those that items have left, and those that were made for items that
    /// did not come. `others` are those of an undone run, which can have gone already.
    func removeEmptiedFolders(_ others: Set<String> = [], but misses: (String) -> Bool) throws {
        let targets = Set(left.flatMap { $0.item.files.filter(\.isMoved).map(\.to.folder) })
        let folders = Set(moved.map(\.folder)).union(others).union(madeFolders).union(targets.filter(isThere))
        try goThrough(folders) { try removeWhereEmpty($0, but: misses) }
    }

    /// Whether a folder is gone, which this can have removed.
    private func removeWhereEmpty(_ folder: String, but misses: (String) -> Bool) throws -> Bool {
        guard isThere(folder) else { return true }
        do {
            let url = try url(of: folder)
            func isEmpty() throws -> Bool {
                let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
                guard names.allSatisfy({ [".DS_Store", TagFile.name].contains($0) }) else { return false }
                return try tags(in: folder).isEmpty && !library.hasOtherVersions(ofTagFileIn: folder)
            }
            guard try isEmpty(), !misses(folder) else { return false }
            onStep(.removeFolder(folder))
            // A drive can bring a photo with its record at this moment. While the tag file is held, it does not change.
            let tagFile = url.appendingPathComponent(TagFile.name)
            if FileManager.default.fileExists(atPath: tagFile.path) {
                var isGone = false
                try coordinatedWrite(to: tagFile) { file in
                    try fetchTags(in: folder)
                    isGone = try isEmpty() && unlink(file.path) == 0
                }
                guard isGone else { return false }
            }
            unlink(url.appendingPathComponent(".DS_Store").path)
            // This removes nothing that holds anything.
            return rmdir(url.path) == 0
        } catch {
            try library.checkIsThere()
            return false
        }
    }
}

/// The files that the last photo list has, also of folders that listed nothing then, and that are not there when a run or an
/// undo begins: "A drive can list a folder without what it holds" (Purpose of `docs/specs/organize/spec.md`).
struct MissingFiles {
    /// The files of the list in each folder, by the names of the folder as a volume compares them.
    private var files: [String: [PhotoPath]] = [:]
    /// The folders in each folder, at any depth, and that one itself.
    private var folders: [String: [String]] = [:]
    /// The files that were gone already, and whether they "had been put elsewhere".
    private var gone: [PhotoPath: Bool] = [:]

    init(_ last: StoredPhotoList?, _ now: PhotoFolders) {
        var stamps: [PhotoPath: FileStamp] = [:]
        for folder in last?.allFolders ?? [] {
            let key = FileName.key(folder.path)
            if files[key] == nil {
                var above = key
                while true {
                    folders[above, default: []].append(key)
                    if above.isEmpty { break }
                    above = PhotoPath(above).folder
                }
            }
            for file in folder.files {
                let place = PhotoPath(folder: folder.path, filename: file.name)
                files[key, default: []].append(place)
                stamps[place] = file.stamp
            }
        }
        var left = stamps.filter { now.files[$0.key.folder]?[$0.key.filename] == nil }
        guard !left.isEmpty else { return }

        var appeared: [String: FileStamp] = [:]
        for (folder, files) in now.files {
            for (name, stamp) in files {
                let place = PhotoPath(folder: folder, filename: name)
                if stamps[place] == nil { appeared[FileName.key(place.path)] = stamp }
            }
        }
        // One whose folder is only written in other letters now is still there.
        for place in left.keys where appeared.removeValue(forKey: FileName.key(place.path)) != nil {
            left[place] = nil
        }
        let numbers = [appeared.values.map(\.self), left.values.map(\.self)].map { stamps in
            Dictionary(stamps.map { ($0, 1) }, uniquingKeysWith: +)
        }
        for (place, stamp) in left {
            let found = numbers.map { numbers in
                (stamp.modified - FileStamp.sameTime...stamp.modified + FileStamp.sameTime)
                    .reduce(0) { $0 + (numbers[FileStamp(size: stamp.size, modified: $1)] ?? 0) }
            }
            gone[place] = found[0] >= found[1]
        }
    }

    /// Whether a folder in which nothing is left misses a file. `moved` has the files that a run or an undo has moved, by
    /// what volumes compare of their paths, or nil where that is only about to begin.
    func isAny(in folder: String, but moved: Set<String>?) -> Bool {
        (folders[FileName.key(folder)] ?? []).contains { folder in
            (files[folder] ?? []).contains { file in
                gone[file].map { !$0 } ?? moved.map { !$0.contains(FileName.key(file.path)) } ?? false
            }
        }
    }
}
