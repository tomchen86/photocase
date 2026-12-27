import Foundation

/// A run, the library that it is undone in, what that does, or nil where it is nothing, and the items that stay as they are.
private typealias UndoOfRun = (run: LoggedChange, now: UpdatedLibrary, work: WorkedOut?, left: [PhotoPath])

extension Library {
    /// Undoes a run, or the undo of one, as a run backwards (ADR-0012): what is still where the change put it goes back,
    /// with what it changed as it was before (ORGANIZE-12.2).
    mutating func undoMoves(
        of id: String, at time: Date, restricted: RestrictedPhotos, onStep: @escaping (OrganizingStep) -> Void
    ) throws -> UndoReport {
        while true {
            // An undo that is refused changes nothing at all, so the first look writes nothing.
            var library = asDraft
            var undo = try library.checkedUndo(of: id, at: time)
            if let line = undo.work?.line { try library.checkTags(line.records, line.moves, undo.now.logs, restricted) }
            // As before a run (LIBRARY-31.2).
            if try fetch(undo.work?.files ?? []) { continue }
            if library.draft?.hasChanges == true {
                undo = try checkedUndo(of: id, at: time)
                if try fetch(undo.work?.files ?? []) { continue }
            } else {
                (rules, tagList) = (library.rules, library.tagList)
            }
            return try self.undo(undo, at: time, restricted: restricted, onStep: onStep)
        }
    }

    private mutating func undo(
        _ undo: UndoOfRun, at time: Date, restricted: RestrictedPhotos, onStep: @escaping (OrganizingStep) -> Void
    ) throws -> UndoReport {
        let (run, now) = (undo.run, undo.now)
        let line = try undo.work.flatMap { work in
            try logUndo(
                of: run, now.logs, work.line.records, moves: work.line.moves, before: work.tags, at: time,
                restricted: restricted, onStep: onStep)
        }
        let mover = Mover(line, in: self, now.folders, onStep: onStep)
        if let work = undo.work { try mover.move(work.items) }

        let moved = Set(mover.moved.map { FileName.key($0.path) })
        try mover.removeEmptiedFolders(Set(run.moves.map(\.to.folder))) { folder in
            // "In an undo, a folder also misses a file that the run was to move there, or to a folder inside it, when that is
            // at neither of its two places" (Purpose of `docs/specs/organize/spec.md`).
            now.missing.isAny(in: folder, but: moved)
                || run.moves.contains { move in
                    guard (FileName.key(move.to.folder) + "/").hasPrefix(FileName.key(folder) + "/") else {
                        return false
                    }
                    let oldFolder = now.names.folder(move.from.folder) ?? move.from.folder
                    return ![move.to, PhotoPath(folder: oldFolder, filename: move.from.filename)].contains { place in
                        FileStamp(of: self.folder.appendingPathComponent(place.path)).map(move.isFit) ?? false
                    }
                }
        }
        return UndoReport(undo: line, left: undo.left + mover.left.map(\.item.name))
    }

    /// Brings the library up to date, and finds what the undo of a run does.
    private mutating func checkedUndo(of id: String, at time: Date) throws -> UndoOfRun {
        var now = try updated()
        guard let run = now.logs.lines.first(where: { $0.id == id }) else { throw RecordsError.noLoggedChange(id: id) }
        let check = CheckedUndo(of: run, now)
        let items = try check.items.compactMap { item in
            let (undone, old) = (
                item.undone, now.records.record(at: item.files[0].from, after: RecordChanges())?.record
            )
            return try now.log(
                item.files, undone.flatMap { old?.values.changed(from: $0.after, to: $0.before) },
                leavesNone: undone?.state.hadNone == true, as: item.name, at: time)
        }
        return (run, now, try workedOut(items, now, undoing: id, at: time), check.left)
    }

    /// Throws where an undo would take a restricted tag off a photo and nobody has asked for that.
    private func checkTags(
        _ entries: [LoggedRecord], _ moves: [LoggedMove], _ logs: DeviceLogs, _ restricted: RestrictedPhotos
    ) throws {
        guard restricted == .placesOnly else { return }
        // Also those that the settings get only once the library is brought up to date.
        let tags = TagSet(rules.restrictedTags + (try Settings(in: self).restrictedTags(after: logs)))
        let opened = entries.filter { entry in
            let kept = TagSet(entry.after.tags)
            return entry.before.tags.contains { tags.covers($0) && !kept.contains($0) }
        }.map { entry in moves.first { $0.to == entry.photo }?.from ?? entry.photo }
        guard opened.isEmpty else { throw OpeningUndoError(photos: opened) }
    }

    /// Logs an undo, and then restricts what it gives back, and what only the logs restrict of `tags`, which records are
    /// about to get (LIBRARY-25.1, LIBRARY-26.2). Returns nil where there is nothing to log.
    mutating func logUndo(
        of undone: LoggedChange, _ logs: DeviceLogs, _ entries: [LoggedRecord], moves: [LoggedMove] = [],
        tagChanges: [LoggedTagChange] = [], before tags: [TagPath], at time: Date, restricted: RestrictedPhotos,
        onStep: (OrganizingStep) -> Void
    ) throws -> LoggedChange? {
        try checkTags(entries, moves, logs, restricted)
        guard logs.canRestrict(tags) else {
            let line = try line(entries, moves: moves, undoing: undone.id, at: time)
            if let line {
                onStep(.log)
                try log(line)
            }
            return line
        }
        return try logAndRestrict(
            entries, moves: moves, tagChanges: tagChanges, undoing: undone.id, at: time, before: tags, after: logs,
            own: { _, logs, restricted in
                // The tags in whose place the undone change, or a later one, had put a restricted one (LIBRARY-25.1).
                let names = TagNames(logs)
                return entries.flatMap(\.after.tags).distinct.filter {
                    names.replacements(of: $0, since: undone.time).contains(where: restricted.covers)
                }
            }, onStep: onStep)
    }
}

extension LoggedMove {
    /// Whether a file has the size and, within two seconds, the time that this states.
    func isFit(by stamp: FileStamp) -> Bool { self.stamp?.isSame(as: stamp) == true }
}

/// What the undo of a run puts back, and what it leaves. All of this is found before anything is logged: "SHALL state nothing
/// of the item in the log where it finds this before it logs the undo" (ORGANIZE-13.2).
struct CheckedUndo {
    struct Item {
        /// The main file, where the run had put it.
        let name: PhotoPath
        /// Where each file is, and where it goes, the main file first. It stays where the run never came to it.
        let files: [PlannedFile]
        /// What gave the record of the main file what it is to lose, or nil where it keeps that.
        let undone: LoggedRecord?
    }

    private(set) var items: [Item] = []
    /// The main files of the items that stay as they are, where the run had put them.
    private(set) var left: [PhotoPath] = []

    private let now: UpdatedLibrary
    private let run: LoggedChange
    /// The photo of each move and of each entry of the run, by its number in the line. An `.xmp` file is none.
    private let photos: (moves: [Int: Int], entries: [Int])
    /// What undos of the run have put back already, and have not taken back since: the paths of a file, and a photo with what
    /// its record got.
    private var movedBack: Set<[String]> = []
    private var givenBack: [Int: [LoggedRecord]] = [:]
    /// The times that a photo's record has got where an undo of the run was taken back, or undone.
    private var givenAgain: [Int: [Date]] = [:]

    init(of run: LoggedChange, _ now: UpdatedLibrary) {
        (self.now, self.run) = (now, run)
        let (lines, stated) = (now.logs.lines, now.records.which.stated)
        func numbers(undoing id: String) -> [Int] { lines.indices.filter { lines[$0].undoes == id } }
        let number = lines.firstIndex { $0.id == run.id } ?? 0
        photos = (stated.photos(ofMovesIn: number), stated.photos(ofEntriesIn: number))
        for undo in numbers(undoing: run.id) {
            let takenBack = numbers(undoing: lines[undo].id)
            let moves = Set(takenBack.flatMap { lines[$0].moves.map { Self.key($0.from, $0.to) } })
            movedBack.formUnion(lines[undo].moves.map { Self.key($0.to, $0.from) }.filter { !moves.contains($0) })
            for line in takenBack {
                for (entry, photo) in zip(lines[line].records, stated.photos(ofEntriesIn: line)) {
                    givenAgain[photo, default: []].append(entry.changed)
                }
            }
            let photos = Set(takenBack.flatMap(stated.photos(ofEntriesIn:)))
            for (entry, photo) in zip(lines[undo].records, stated.photos(ofEntriesIn: undo))
            where !photos.contains(photo) {
                givenBack[photo, default: []].append(entry)
            }
        }

        for item in run.movesOfItems { check(item) }
        let targets = Set(run.moves.map(\.to))
        for (entry, photo) in zip(run.records, photos.entries) where !targets.contains(entry.photo) {
            check(entry, of: photo)
        }
    }

    private static func key(_ from: PhotoPath, _ to: PhotoPath) -> [String] {
        [from, to].map { FileName.key($0.path) }
    }

    /// Checks an item that the run did not move (RECORDS-21.2).
    private mutating func check(_ entry: LoggedRecord, of photo: Int) {
        if now.records.place(of: photo) == entry.photo, now.stamp(of: entry.photo).size == entry.size,
            isGiven(entry, to: photo, recordAt: entry.photo)
        {
            let file = PlannedFile(from: entry.photo, to: entry.photo)
            items.append(Item(name: entry.photo, files: [file], undone: entry))
        } else if givenBack[photo] == nil {
            left.append(entry.photo)
        }
    }

    /// Whether a record still has what the run gave it, or got again.
    private func isGiven(_ entry: LoggedRecord, to photo: Int?, recordAt place: PhotoPath) -> Bool {
        isGiven(entry, at: [entry.changed] + (photo.flatMap { givenAgain[$0] } ?? []), recordAt: place)
    }

    private func isGiven(_ entry: LoggedRecord, at times: [Date], recordAt place: PhotoPath) -> Bool {
        guard let record = now.folders.folders[place.folder]?.tags[place.filename]?.record else { return false }
        return times.contains { $0 == record.changed } && entry.isStill(in: record.values)
    }

    /// Checks an item of which the run was to move these files, given by the numbers of their moves.
    private mutating func check(_ item: [Int]) {
        let moves = item.map { run.moves[$0] }
        let (main, places) = (moves[0], item.map(place))
        let entry = run.records.first { $0.photo == main.to }
        let photo = photos.moves[item[0]]
        guard let place = places[0], !places.contains(where: { $0 == nil }) else {
            // An undo states no move of a file that the run never came to, only the values that it gives back.
            let isBack = moves.allSatisfy { movedBack.contains(Self.key($0.from, $0.to)) }
            if !isBack, photo.flatMap({ givenBack[$0] }) == nil { left.append(main.to) }
            return
        }
        let hasGivenValues = entry.map { isGiven($0, to: photo, recordAt: place.path) } ?? false
        let files = zip(moves, places).compactMap { move, place in place.map { (move, $0.path, isMoved: $0.isMoved) } }
        guard files.contains(where: \.isMoved) else {
            // The run never came to it, or an undo has put it back already.
            if let entry, hasGivenValues {
                items.append(
                    Item(name: main.to, files: [PlannedFile(from: place.path, to: place.path)], undone: entry))
            }
            return
        }
        let hasOtherValues = photo.flatMap { givenBack[$0] }?.contains {
            isGiven($0, at: [$0.changed], recordAt: place.path)
        }
        let own = Set(files.filter(\.isMoved).map(\.1))
        guard entry == nil || hasGivenValues || hasOtherValues == true, let folder = oldFolder(of: main),
            files.allSatisfy({ !$0.isMoved || canGoBack($0.0, to: folder, own) })
        else { return left.append(main.to) }
        items.append(
            Item(
                name: main.to,
                files: files.map { move, path, isMoved in
                    let old = PhotoPath(folder: folder, filename: move.from.filename)
                    return PlannedFile(from: path, to: isMoved ? old : path)
                }, undone: hasGivenValues ? entry : nil))
    }

    /// Where the file of a move is: where the run put it, or where the run found it. Nil where it is at neither, or has
    /// another size or time.
    private func place(of number: Int) -> (path: PhotoPath, isMoved: Bool)? {
        let move = run.moves[number]
        let (new, old) = (now.names.file(at: move.to), now.names.file(at: move.from))
        let places = [new, old].compactMap(\.self).filter { move.isFit(by: now.stamp(of: $0)) }
        // A copy of it can be at the other place.
        let own = photos.moves[number].flatMap(now.records.place)
        guard let place = places.first(where: { $0 == own }) ?? places.first else { return nil }
        // A run can have changed only the letters of a name.
        return (place, isMoved: place == new && (new != old || place.filename == move.to.filename))
    }

    /// The folder in which an item was, as it is written now where it is there. Nil where the item cannot go there.
    private func oldFolder(of main: LoggedMove) -> String? {
        guard let folder = now.names.folder(main.from.folder) else { return nil }
        let isReadable = [folder, main.to.folder].allSatisfy {
            !now.folders.unreadable.contains(TagFile.path(in: $0))
        }
        return isReadable ? folder : nil
    }

    /// Whether nothing else has the name that a file had, and nothing has joined the file where it is. `own` are the files
    /// of its item that the run has moved.
    private func canGoBack(_ move: LoggedMove, to folder: String, _ own: Set<PhotoPath>) -> Bool {
        let old = PhotoPath(folder: folder, filename: move.from.filename)
        let isTaken = now.names.names(like: old.filename, in: folder).contains {
            !own.contains(PhotoPath(folder: folder, filename: $0))
        }
        guard !isTaken, now.folders.folders[folder]?.tags[old.filename] == nil || own.contains(old),
            let place = now.names.file(at: move.to)
        else { return false }
        return now.item(of: place)?.files.allSatisfy { own.contains(PhotoPath(folder: place.folder, filename: $0)) }
            ?? true
    }
}
