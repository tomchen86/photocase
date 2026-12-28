/// Which file each photo is. "The core finds out for all photos together which file each of them is, in the steps below":
/// those of the Purpose of `docs/specs/records/spec.md`. Each step is one function here, with its number and its text.
struct WhichFile {
    private(set) var stated: StatedPhotos
    /// The file of each photo and the photo of each file, by their numbers in the lists of `stated`. A photo without a
    /// file is missing.
    private(set) var file: [Int?] = []
    private(set) var photo: [Int?] = []
    /// The record at the place of each file.
    let recordAt: [Int?]
    private let alike: [Look: Alike]
    /// How many files that have a size and a time in common, or a size, are no photo's yet, and how many of them are photos
    /// or videos by their names.
    private var free: [Look: (files: Int, photos: Int)] = [:]
    /// The photos that a file in a folder whose tag file cannot be read fits (RECORDS-46.1).
    private var canBeUnknown: Set<Int> = []
    /// The photos of which a person has said that they are not restricted, "by the newest that the library holds for" each.
    private var answered: Set<Int> = []
    /// Where a tag file or a log states it.
    private var places: [Int: [PhotoPath]] = [:]
    /// Those of which nobody has said it from now on: their files could be other photos, or copies of them (RECORDS-49.1).
    private(set) var answersLost: Set<Int> = []
    /// The files that step 9 could give to a photo once somebody has read them.
    private(set) var unread: Set<Int> = []

    /// What many files can have in common.
    private enum Look: Hashable {
        case stamp(FileStamp)
        case size(Int)
        case folder(String, size: Int)
        case filename(String, size: Int)
    }

    /// Files that have something in common. Those that are photos or videos by their names come first.
    private struct Alike {
        private(set) var files: [Int] = []
        private(set) var photos = 0
        /// How many of them are in folders whose tag files cannot be read, and how many of these are photos by their names.
        private(set) var unknown = (files: 0, photos: 0)

        mutating func add(_ index: Int, _ file: ListedFile) {
            files.append(index)
            if file.isNamedAsPhoto { photos += 1 }
            guard file.isUnknown else { return }
            unknown.files += 1
            if file.isNamedAsPhoto { unknown.photos += 1 }
        }
    }

    /// - Parameter lists: What the photo lists know, "where the core goes by one", and what is known of the files here.
    init(_ stated: StatedPhotos, _ lists: (comings: Comings, files: KnownFiles)? = nil) {
        self.stated = stated
        var recordAt = [Int?](repeating: nil, count: stated.files.count)
        for (index, record) in stated.records.enumerated() { record.file.map { recordAt[$0] = index } }
        self.recordAt = recordAt
        var alike: [Look: Alike] = [:]
        let needsNames = stated.photos.contains { $0.stamps.isEmpty && !$0.records.isEmpty }
        for isPhoto in [true, false] {
            for (index, file) in stated.files.enumerated() where file.isNamedAsPhoto == isPhoto {
                let size = file.stamp.size
                alike[.stamp(file.stamp), default: Alike()].add(index, file)
                alike[.size(size), default: Alike()].add(index, file)
                guard needsNames else { continue }
                alike[.folder(file.place.folder, size: size), default: Alike()].add(index, file)
                alike[.filename(file.place.filename, size: size), default: Alike()].add(index, file)
            }
        }
        self.alike = alike
        let hasUnknown = stated.files.contains(where: \.isUnknown)
        var stating: [Look: [Int]]

        repeat {
            file = Array(repeating: nil, count: stated.photos.count)
            photo = Array(repeating: nil, count: stated.files.count)
            free = alike.mapValues { ($0.files.count, $0.photos) }
            // Once for each photo, and not in each step: thousands of raw files can have one size.
            if hasUnknown { canBeUnknown = Set(photos.indices.filter { isFit($0, onlyByUnknown: true) }) }
            (places, stating, answersLost) = (self.stated.placesOfAnswers, [:], [])
            answered = Set(places.keys.filter(self.stated.isNotRestricted))
            // "Steps 1 to 5 are taken once with times that are equal, and then once with times that are the same."
            for seconds in [0, FileStamp.sameTime] {
                take(find { step1($0, seconds) })
                take(find { step2($0, seconds) })
                take(find { step3($0, &stating) })
                take(find { step4($0, seconds) })
                var groups = Groups()
                take(byStep5: find { step5($0, seconds, &groups) }, &stating)
            }
        } while step6()
        take(find(step7))
        take(find(step8))
        if let lists { takeStep9(lists.comings, lists.files) }
        // "SHALL state it only if a tag file or a log states it at the place of this file, or under its filename and no such
        // other one had this filename last."
        for (photo, places) in places {
            guard let file = file[photo], case let place = files[file].place, !places.contains(place) else { continue }
            let isNamed = places.contains { $0.filename == place.filename }
            if doubt(about: file, as: photo, isNamed: isNamed, &stating) != nil { answersLost.insert(photo) }
        }
    }

    // MARK: - The steps

    /// 1. "The file where the last move about the photo ends, if it fits, unless a move of a later line has brought
    /// another photo there that it fits too. An identifier that is another name by a move (step 6) is no other photo
    /// here."
    private func step1(_ photo: Int, _ seconds: Int) -> Int? {
        guard let last = photos[photo].moves.last, let end = stated.move(last)?.to, let file = free(at: end),
            fits(file, photo, seconds)
        else { return nil }
        let hasCome = (stated.arrivals[end] ?? []).contains { arrival in
            let other = stated.photo(named: arrival.photo)
            return arrival.turn > stated.mentions[last].turn && other != photo
                && stated.photo(namedByMove: other) == nil && fits(file, other, seconds)
        }
        return hasCome ? nil : file
    }

    /// 2. "A file that fits at a place where a record states the photo."
    private func step2(_ photo: Int, _ seconds: Int) -> Int? {
        for record in photos[photo].records {
            if let file = freeFile(of: record), fits(file, photo, seconds) { return file }
        }
        return nil
    }

    /// 3. "Where a record of the photo that is not out of date states `copies`, the file at the place of this record, if
    /// another program has changed it since (RECORDS-23.5), it fits no other photo, and no more files of the library fit
    /// the photo than the record says. Those that fit are then the copies. In this step, times that are the same count the
    /// first time too."
    private func step3(_ photo: Int, _ stating: inout [Look: [Int]]) -> Int? {
        for record in photos[photo].records where !isOutOfDate(record) {
            let stored = stated.records[record].stored
            guard let copies = stored.stated.copies, let modified = stored.modified, let file = freeFile(of: record),
                files[file].stamp.isChanged(since: stored.record.size, modified),
                count(fitting: photos[photo].stamps, isNamedAsPhoto: photos[photo].isNamedAsPhoto) <= copies,
                !photos(fittedBy: file, &stating).contains(where: { $0 != photo })
            else { continue }
            return file
        }
        return nil
    }

    /// 4. "A file that fits at another place that the logs name for the photo, the last first, and of a move its end
    /// before its start, or else at the path of the identifier." For a photo that can be in a folder whose tag file cannot
    /// be read, only at the last place that the logs name.
    private func step4(_ photo: Int, _ seconds: Int) -> Int? {
        // Another one than in step 1.
        let end = photos[photo].moves.last.flatMap(stated.move)?.to
        func isIt(_ file: Int?) -> Bool {
            file.map { fits($0, photo, seconds) && counts($0, for: photo, seconds) } ?? false
        }
        let isUnknown = canBeUnknown.contains(photo)
        var last: PhotoPath?
        for place in photos[photo].mentions.reversed().lazy.flatMap(stated.places).prefix(isUnknown ? 1 : .max)
        where place != end && place != last {
            last = place
            if let file = free(at: place), isIt(file) { return file }
        }
        guard !isUnknown, let place = photos[photo].identifier?.place, place != end, let file = free(at: place),
            isIt(file)
        else { return nil }
        return file
    }

    /// 5. "The only other file of the library that fits the photo, but none for an identifier that is another name by a
    /// move (step 6). A file that fits a record at its own place is not given to another photo here. […] Of several files
    /// whose time fits too, it is the only one with the filename that the photo had last, by its last move or else by a
    /// record." None for a photo that can be in a folder whose tag file cannot be read.
    private func step5(_ photo: Int, _ seconds: Int, _ groups: inout Groups) -> Int? {
        guard !canBeUnknown.contains(photo) else { return nil }
        let counting = filesThatCount(for: photo, seconds, &groups)
        // Two of each group say as much as all of them.
        var found = Set(counting.flatMap { $0.files.prefix(2) })
        if found.count > 1, !photos[photo].stamps.isEmpty, let name = lastFilename(of: photo) {
            found = Set(counting.flatMap { $0.named[name]?.prefix(2) ?? [] })
        }
        guard found.count == 1, let file = found.first, self.photo[file] == nil,
            !fitsItsRecord(file, seconds, isUntimed: photos[photo].stamps.isEmpty)
        else {
            return nil
        }
        return file
    }

    /// 6. "An identifier that still has no file can be another name of another photo […]. It is one by a move […]. Else it
    /// names the photo whose file fits it too, where no other file of the library does, unless a person has said of only one
    /// of the two that it is not restricted (RECORDS-49.1). A record or a log that states the identifier with `copies` rules
    /// out this second case […]. After this all steps begin again, as long as they find such a name." Returns whether it
    /// found one.
    private mutating func step6() -> Bool {
        var names: [(name: Int, photo: Int?, record: Int?)] = []
        // A record that states no identifier is about a photo of its own here. A line that states none can come from a
        // device that has not heard of a move.
        for name in photos.indices
        where file[name] == nil && photos[name].identifier != nil
            && (photos[name].isIdentified || photos[name].origin != nil)
        {
            if let photo = stated.photo(namedByMove: name) {
                names.append((name, photo, nil))
            } else if !photos[name].hasCopies {
                let found = files(fitting: photos[name].stamps, isNamedAsPhoto: photos[name].isNamedAsPhoto)
                guard found.count == 1, found[0].count == 1, let file = found[0].first else { continue }
                if let photo = photo[file] {
                    if answered.contains(name) == answered.contains(photo) { names.append((name, photo, nil)) }
                } else if let record = recordAt[file], stated.records[record].photo == nil,
                    answered.contains(name) == stated.records[record].stored.record.values.isNotRestricted
                {
                    names.append((name, nil, record))
                }
            }
        }
        var isFound = false
        for (name, photo, record) in names.inOrder(of: { photos[$0.name].identifier?.text ?? "" }) {
            // A record that states no identifier is about a photo all the same. The first of its names is its identifier.
            if let other = (photo ?? record.flatMap { stated.records[$0].photo }).map(stated.photo(named:)) {
                guard other != name else { continue }
                stated.join(name, to: other)
            } else if let record {
                stated.join(record: record, to: name)
            }
            isFound = true
        }
        return isFound
    }

    /// 7. "The file at the place of a record of the photo that is not out of date, whatever its size and time are now:
    /// another program can change a photo."
    private func step7(_ photo: Int) -> Int? {
        photos[photo].records.lazy.filter { !isOutOfDate($0) }.compactMap(freeFile).first
    }

    /// 8. "In the same way, the file where the last move about the photo ends, or else one at the place of any other
    /// record of the photo."
    private func step8(_ photo: Int) -> Int? {
        photos[photo].moves.last.flatMap(stated.move).flatMap { free(at: $0.to) }
            ?? photos[photo].records.lazy.compactMap(freeFile).first
    }

    /// 9. "The only file with the filename that the photo had last, by its last move, or else by a record or a line of the logs,
    /// that is no photo's yet, came after the photo […], and was taken in the same second, where both state this second
    /// themselves: somebody can edit a photo in another program and then move it. The step finds none where the file has a
    /// record, or where another one with this filename and this second is gone too, a photo that still has no file or a file
    /// that one of the two photo lists has."
    ///
    /// One that nobody has read yet could be the one, or another one. And as long as a file which is no photo's fits the photo,
    /// that one is more likely to be it.
    private mutating func takeStep9(_ comings: Comings, _ known: KnownFiles) {
        let new = files.indices.filter { photo[$0] == nil && !files[$0].isUnknown && comings.isNew(files[$0].place) }
        if new.isEmpty { return }
        let named = Dictionary(grouping: new) { files[$0].place.filename }
        var missing: [String: [(photo: Int, listed: Comings.Photo)]] = [:]
        for photo in photos.indices where file[photo] == nil {
            guard let name = stated.lastFilename(of: photo), named[name] != nil,
                let listed = stated.name(of: photo).flatMap(comings.photo)
            else { continue }
            missing[name, default: []].append((photo, listed))
        }
        /// The second that a photo states itself: a date of TIFF can be that of the last change.
        func second(_ time: FileKnowledge.StatedTime?) -> String? { time.flatMap { $0.isOfTIFF ? nil : $0.second } }
        var found: [Int: [Int]] = [:]
        for (name, photos) in missing {
            for (photo, listed) in photos where listed.isGone && !listed.isInDoubt && !canBeUnknown.contains(photo) {
                guard let taken = second(listed.taken),
                    !photos.contains(where: { $0.photo != photo && second($0.listed.taken) == taken }),
                    !isAnotherGone(named: name, takenAt: taken, besides: listed, comings),
                    !files(fitting: self.photos[photo].stamps, isNamedAsPhoto: false).joined()
                        .contains(where: { self.photo[$0] == nil })
                else { continue }
                let after = (named[name] ?? []).filter { comings.cameAfter(files[$0].place, files[$0].stamp, listed) }
                let unread = after.filter { known.isToBeRead(files[$0].place) && known.canBeMain(files[$0].place) }
                self.unread.formUnion(unread)
                let same = after.filter { second(known[files[$0].place]?.known.stated) == taken }
                if unread.isEmpty, same.count == 1, !hasRecord(same[0]) { found[same[0], default: []].append(photo) }
            }
        }
        take(found)
    }

    /// Whether a file has a record. One at its place can be that of a photo which has another file now.
    private func hasRecord(_ file: Int) -> Bool {
        guard let record = recordAt[file] else { return false }
        return fitsItsRecord(file) || stated.records[record].photo.map { self.file[$0] == nil } ?? true
    }

    /// Whether a file of a photo list is gone that could be the photo as well (step 9).
    func isAnotherGone(
        named name: String, takenAt second: String, besides photo: Comings.Photo, forGood: Bool = false,
        _ comings: Comings
    ) -> Bool {
        comings.isAnotherGone(named: name, takenAt: second, besides: photo, forGood: forGood) { place, file in
            let identifier =
                file.photo.flatMap(PhotoIdentifier.init) ?? PhotoIdentifier(place: place, stamp: file.stamp)
            return stated.photo(identifiedBy: identifier).map { self.file[$0] != nil } ?? false
        }
    }

    // MARK: - All steps

    private var photos: [StatedPhoto] { stated.photos }
    private var files: [ListedFile] { stated.files }

    /// "Each step looks only for photos that have no file yet, and only among files that are no photo's yet." Returns the
    /// photos for which the step finds each file.
    private func find(_ step: (Int) -> Int?) -> [Int: [Int]] {
        var found: [Int: [Int]] = [:]
        for photo in photos.indices where file[photo] == nil {
            if let file = step(photo) { found[file, default: []].append(photo) }
        }
        return found
    }

    /// "A file that a step finds for two photos is that of the one that a later line of the logs is about, or else of the
    /// one whose identifier comes first in the order of its code points, but neither's where nothing states a time for
    /// either. A photo of which a person has said that it is not restricted […] gives way there to one of which nobody has."
    private mutating func take(_ found: [Int: [Int]]) {
        for (file, all) in found where photo[file] == nil {
            let others = all.filter { !answered.contains($0) }
            let found = others.isEmpty ? all : others
            var photo = found[0]
            if found.count > 1 {
                let turns = found.map { photos[$0].mentions.last.map { stated.mentions[$0].turn } ?? -1 }
                let last = zip(found, turns).filter { $0.1 == turns.max() }.map(\.0)
                photo = last.inOrder { photos[$0].identifier?.text ?? "\u{10FFFF}" }[0]
                let untimed = found.filter { photos[$0].stamps.isEmpty }
                if untimed.count > 1, untimed.contains(photo) { continue }
            }
            give(file, to: photo)
        }
    }

    /// "In step 5, where a file also fits such another one […], only its filename can say that it is the first one's: where it
    /// is the one that the first one had last, and not the one that the other one had last, the first one gets the file, also
    /// where the step finds it for both. Otherwise, while the other one has no file, the file can be that one, and the first
    /// one does not get it. Where the other one has its file, the file can be a new copy of that one: the first one gets it,
    /// but from then on nobody has said of the first one that it is not restricted."
    private mutating func take(byStep5 found: [Int: [Int]], _ stating: inout [Look: [Int]]) {
        guard !answered.isEmpty else { return take(found) }
        func doubt(_ file: Int, _ photo: Int) -> Doubt? {
            let isNamed = files[file].place.filename == lastFilename(of: photo)
            return self.doubt(about: file, as: photo, isNamed: isNamed, &stating)
        }
        take(found.filter { answered.contains($1) && doubt($0, $1) == nil })
        take(found.filter { !answered.contains($1) })
        // Which of the others have no file is known only now.
        let copies = found.filter { answered.contains($1) && doubt($0, $1) == .copyOfAnother }
        take(copies)
        answersLost.formUnion(copies.flatMap { file, photos in photos.filter { self.file[$0] == file } })
    }

    private mutating func give(_ file: Int, to photo: Int) {
        self.file[photo] = file
        self.photo[file] = photo
        let stamp = files[file].stamp
        for look in [Look.stamp(stamp), .size(stamp.size)] {
            free[look]?.files -= 1
            if files[file].isNamedAsPhoto { free[look]?.photos -= 1 }
        }
    }

    private func free(at place: PhotoPath) -> Int? {
        stated.fileAt[place].flatMap { photo[$0] == nil && !files[$0].isUnknown ? $0 : nil }
    }

    private func freeFile(of record: Int) -> Int? {
        stated.records[record].file.flatMap { photo[$0] == nil ? $0 : nil }
    }

    // MARK: - What fits

    /// "A file fits a photo when it has the size and the modification time that a record, a change, a move, or the
    /// identifier states for this photo. Where nothing states a time for the photo, the size is enough, but only for a
    /// file at a place that is stated for the photo, or, where a record of it has no file at its place, for one in the
    /// folder of this record or with its filename. A file that is no photo or video by its name […] fits no photo that has
    /// the name of one at any place that is stated for it, nor a record of such a photo."
    private func fits(_ file: Int, _ photo: Int, _ seconds: Int) -> Bool {
        let (place, stamp, photo) = (files[file].place, files[file].stamp, photos[photo])
        guard files[file].isNamedAsPhoto || !photo.isNamedAsPhoto else { return false }
        guard photo.stamps.isEmpty else { return photo.stamps.contains { $0.isSame(as: stamp, within: seconds) } }
        guard photo.sizes.contains(stamp.size) else { return false }
        return photo.records.contains {
            let record = stated.records[$0]
            return record.place == place
                || record.file == nil
                    && (record.place.folder == place.folder || record.place.filename == place.filename)
        }
            || photo.mentions.contains { stated.places($0).contains(place) }
    }

    /// The photos that a file fits by times that are the same. `stating` has the photos by what is stated for them, once
    /// this was asked for the first time.
    private func photos(fittedBy file: Int, _ stating: inout [Look: [Int]]) -> some Sequence<Int> {
        if stating.isEmpty {
            for (index, other) in photos.enumerated() {
                let looks = other.stamps.isEmpty ? other.sizes.map(Look.size) : other.stamps.map(Look.stamp)
                for look in looks { stating[look, default: []].append(index) }
            }
        }
        let (stating, stamp) = (stating, files[file].stamp)
        let near = (stamp.modified - FileStamp.sameTime...stamp.modified + FileStamp.sameTime)
            .map { Look.stamp(FileStamp(size: stamp.size, modified: $0)) }
        return (near + [.size(stamp.size)]).lazy.flatMap { stating[$0] ?? [] }
            .filter { fits(file, $0, FileStamp.sameTime) }
    }

    /// What a file could be, by its size and its time, instead of the photo that has it or would get it, where a person has
    /// said of this photo that it is not restricted, and nobody has said it of that other one (RECORDS-49.1).
    private enum Doubt { case another, copyOfAnother }

    /// - Parameter isNamed: Whether the filename says that the file is this photo's. It does not say so where another one had
    ///   it last.
    private func doubt(about file: Int, as photo: Int, isNamed: Bool, _ stating: inout [Look: [Int]]) -> Doubt? {
        let (name, stamp) = (files[file].place.filename, files[file].stamp)
        var doubt: Doubt?
        for other in photos(fittedBy: file, &stating)
        where other != photo && !answered.contains(other) && !(isNamed && !hadLast(name, other)) {
            if self.file[other] == nil { return .another }
            doubt = .copyOfAnother
        }
        if doubt != nil { return doubt }
        // The file of such a photo can have another look than the library states for it, or a record of another program that
        // states none.
        let isAlike = files(fitting: [stamp], isNamedAsPhoto: false).joined().contains { other in
            guard other != file, !(isNamed && files[other].place.filename != name) else { return false }
            if let other = self.photo[other] { return other != photo && !answered.contains(other) }
            return recordAt[other].map { !stated.records[$0].stored.record.values.isNotRestricted } ?? false
        }
        return isAlike ? .copyOfAnother : nil
    }

    /// Whether a person has said it of a photo that is missing for the place of one of its records, too: by the rule for a
    /// file there, which has yet to come.
    func isAnswered(_ photo: Int, at place: PhotoPath) -> Bool {
        let (places, stamps) = (places[photo] ?? [], photos[photo].stamps)
        if places.contains(place) { return true }
        return places.contains { $0.filename == place.filename }
            && !photos.indices.contains { other in
                photos[other].stamps.contains { stamp in stamps.contains { $0.isSame(as: stamp) } }
                    && other != photo && !answered.contains(other) && hadLast(place.filename, other)
            }
    }

    /// Whether a photo had this filename last, or can have had it: a move, a record, and a later line can say different
    /// things.
    private func hadLast(_ filename: String, _ photo: Int) -> Bool {
        let (photo, file) = (photos[photo], file[photo])
        let logged = [photo.mentions.last, photo.moves.last].compactMap { $0.flatMap { stated.places($0).first } }
        return (logged + photo.records.map { stated.records[$0].place } + (file.map { [files[$0].place] } ?? []))
            .contains { $0.filename == filename }
    }

    /// "A file fits a record that states no time by its size alone."
    private func fits(_ file: Int, record: Int, _ seconds: Int) -> Bool {
        stated.records[record].statement.isFit(by: files[file].stamp, within: seconds)
    }

    /// Whether a file fits the record at its own place. Where nothing states a time for the other photo, as `isUntimed`
    /// says, one that states no size counts as such a record, and so does one that the file fits by times that are the same
    /// (RECORDS-50.1): the size alone says less than the place does.
    func fitsItsRecord(_ file: Int, _ seconds: Int = FileStamp.sameTime, isUntimed: Bool = false) -> Bool {
        recordAt[file].map {
            fits(file, record: $0, isUntimed ? FileStamp.sameTime : seconds)
                || isUntimed && stated.records[$0].statement.size == nil
        } ?? false
    }

    /// "A record of a photo is out of date where the last logged move about the photo that names the record's place took
    /// the photo away from there, and the photo has a record at another place too."
    private func isOutOfDate(_ record: Int) -> Bool {
        let place = stated.records[record].place
        guard let photo = stated.records[record].photo, photos[photo].records.count > 1 else { return false }
        let last = photos[photo].moves.reversed().lazy.compactMap(stated.move).first {
            $0.from == place || $0.to == place
        }
        return last.map { $0.to != place } ?? false
    }

    /// "In steps 4 and 5, a file that fits no record of the photo, but only what else the library states, does not count
    /// where another one that is no photo's yet fits a record of it, or is at the place of a record of it that is not out
    /// of date: it is like what the photo was before another program changed it."
    private func counts(_ file: Int, for photo: Int, _ seconds: Int) -> Bool {
        let (records, isNamedAsPhoto) = (photos[photo].records, photos[photo].isNamedAsPhoto)
        return records.contains { fits(file, record: $0, seconds) }
            || !records.contains { record in
                let statement = stated.records[record].statement
                let looks =
                    statement.stamp.map { listed([$0], seconds).map(Look.stamp) }
                    ?? statement.size.map { [.size($0)] } ?? []
                return looks.contains { free[$0].map { isNamedAsPhoto ? $0.photos : $0.files } ?? 0 > 0 }
                    || !isOutOfDate(record) && freeFile(of: record) != nil
            }
    }

    /// The sizes with a time that files of the library have, of those that fit one of these.
    private func listed(_ stamps: [FileStamp], _ seconds: Int) -> [FileStamp] {
        var found: [FileStamp] = []
        for stamp in stamps {
            for modified in stamp.modified - seconds...stamp.modified + seconds {
                let near = FileStamp(size: stamp.size, modified: modified)
                if alike[.stamp(near)] != nil, !found.contains(near) { found.append(near) }
            }
        }
        return found
    }

    /// The files that have something in common, of those that can fit a photo by their names.
    private func files(_ look: Look, isNamedAsPhoto: Bool) -> ArraySlice<Int> {
        guard let alike = alike[look] else { return [] }
        return isNamedAsPhoto ? alike.files[..<alike.photos] : alike.files[...]
    }

    /// The files of the library that fit a photo of which this is stated, those with the same time together.
    private func files(fitting stamps: [FileStamp], isNamedAsPhoto: Bool) -> [ArraySlice<Int>] {
        listed(stamps, FileStamp.sameTime).map { files(.stamp($0), isNamedAsPhoto: isNamedAsPhoto) }
            .filter { !$0.isEmpty }
    }

    /// Where the library has photos and videos with this size and time.
    func places(ofPhotosFitting stamp: FileStamp) -> [PhotoPath] {
        files(fitting: [stamp], isNamedAsPhoto: true).flatMap { $0.map { stated.files[$0].place } }
    }

    /// How many files of the library fit a photo of which this is stated.
    func count(fitting stamps: [FileStamp], isNamedAsPhoto: Bool) -> Int {
        files(fitting: stamps, isNamedAsPhoto: isNamedAsPhoto).reduce(0) { $0 + $1.count }
    }

    /// What the files that fit a photo have in common, and beside these the ones that fit it by their places.
    private func looks(of photo: Int, _ seconds: Int) -> (looks: [Look], placed: [Int]) {
        let stated = photos[photo]
        guard stated.stamps.isEmpty else { return (listed(stated.stamps, seconds).map { .stamp($0) }, []) }
        let missing = stated.records.map { self.stated.records[$0] }.filter { $0.file == nil }
        let looks = stated.sizes.flatMap { size in
            missing.flatMap { record -> [Look] in
                [.folder(record.place.folder, size: size), .filename(record.place.filename, size: size)]
            }
        }
        let places = stated.records.map { self.stated.records[$0].place } + stated.mentions.flatMap(self.stated.places)
        return (looks, places.compactMap { self.stated.fileAt[$0] }.filter { fits($0, photo, seconds) })
    }

    /// Whether a file of the library fits a photo, and where `onlyByUnknown`, whether one does that is in a folder whose tag
    /// file cannot be read.
    func isFit(_ photo: Int, onlyByUnknown: Bool = false) -> Bool {
        let (looks, placed) = looks(of: photo, FileStamp.sameTime)
        return placed.contains { !onlyByUnknown || files[$0].isUnknown }
            || looks.compactMap { alike[$0] }.contains { alike in
                let count = onlyByUnknown ? alike.unknown : (alike.files.count, alike.photos)
                return (photos[photo].isNamedAsPhoto ? count.photos : count.files) > 0
            }
    }

    // MARK: - The files that count in step 5

    /// Files with something in common that count, and those of each filename among them.
    private struct Group {
        /// Nil for files that count for one photo only.
        var key: GroupKey?
        var files: [Int] = []
        var named: [String: [Int]] = [:]
    }

    /// What the files of a group have in common, and whether they count for photos that are photos by their names.
    private struct GroupKey: Hashable {
        let look: Look
        let isNamedAsPhoto: Bool
    }

    private typealias Groups = [GroupKey: Group]

    /// The files that fit a photo and count for it in step 5, in groups that many photos share.
    private func filesThatCount(for photo: Int, _ seconds: Int, _ groups: inout Groups) -> [Group] {
        let stated = photos[photo]
        guard self.stated.photo(namedByMove: photo) == nil else { return [] }
        let (looks, placed) = looks(of: photo, seconds)
        let others = placed.filter { isCounting($0, seconds, isUntimed: true) }
        return looks.compactMap { look in
            let key = GroupKey(look: look, isNamedAsPhoto: stated.isNamedAsPhoto)
            let found = files(look, isNamedAsPhoto: key.isNamedAsPhoto)
            guard let first = found.first, counts(first, for: photo, seconds) else { return nil }
            if let known = groups[key] { return known }
            var group = Group(
                key: key, files: found.filter { isCounting($0, seconds, isUntimed: stated.stamps.isEmpty) })
            group.named = Dictionary(grouping: group.files) { files[$0].place.filename }
            groups[key] = group
            return group
        } + [Group(files: others.filter { counts($0, for: photo, seconds) })]
    }

    /// Of the files that fit a record at their own place, such a one "counts where this record states no time of its last
    /// change, as a first record does, no log is about its photo, and the file is no photo's yet or that photo's already;
    /// else it does not count". Of the others, those that are no photo's yet, but none in a folder whose tag file cannot be
    /// read.
    private func isCounting(_ file: Int, _ seconds: Int, isUntimed: Bool) -> Bool {
        guard !files[file].isUnknown else { return false }
        guard let record = recordAt[file], fitsItsRecord(file, seconds, isUntimed: isUntimed) else {
            return photo[file] == nil
        }
        let about = stated.records[record].photo ?? photo[file]
        return stated.records[record].stored.record.changed == nil && about.map { photos[$0].mentions.isEmpty } ?? true
            && (photo[file] == nil || photo[file] == about)
    }

    /// The files that count in step 5 for photos that are missing in the end, each in the order of their paths. Many
    /// photos can have the same ones, so these are put in order once.
    func filesThatCount(for missing: [Int]) -> [Int: [PhotoPath]] {
        var groups = Groups()
        var ordered: [[GroupKey]: [PhotoPath]] = [:]
        var result: [Int: [PhotoPath]] = [:]
        for photo in missing {
            let found = filesThatCount(for: photo, FileStamp.sameTime, &groups).filter { !$0.files.isEmpty }
            guard !found.isEmpty else { continue }
            let keys = found.compactMap(\.key)
            let isShared = keys.count == found.count
            let places =
                (isShared ? ordered[keys] : nil)
                ?? Set(found.flatMap(\.files)).map { files[$0].place }.inOrder(of: \.path)
            if isShared { ordered[keys] = places }
            result[photo] = places
        }
        return result
    }

    private func lastFilename(of photo: Int) -> String? {
        photos[photo].moves.isEmpty && photos[photo].records.isEmpty ? nil : stated.lastFilename(of: photo)
    }

    // MARK: - Photos about which the core writes

    /// The photo of a file, which has an identifier from now on.
    mutating func identify(_ file: Int) -> Int {
        let photo = self.photo[file] ?? stated.addPhoto()
        if self.photo[file] == nil {
            self.file.append(nil)
            give(file, to: photo)
        }
        stated.identify(photo, as: files[file])
        return photo
    }
}

extension [Int: [Int]] {
    /// Those of the photos that are found for each file of which this is so.
    fileprivate func filter(_ isIncluded: (_ file: Int, _ photo: Int) -> Bool) -> Self {
        reduce(into: [:]) { included, found in
            let photos = found.value.filter { isIncluded(found.key, $0) }
            if !photos.isEmpty { included[found.key] = photos }
        }
    }
}
