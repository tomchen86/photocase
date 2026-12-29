/// A file that can be a photo.
struct ListedFile {
    let place: PhotoPath
    let stamp: FileStamp
    /// Nil where it is no photo or video by its name.
    let family: PhotoFormat.Family?
    /// Whether it is in a folder whose tag file cannot be read. It then "becomes no photo's", and "can be each photo that it
    /// fits" (RECORDS-46.1).
    let isUnknown: Bool

    init(place: PhotoPath, stamp: FileStamp, isUnknown: Bool = false) {
        self.place = place
        self.stamp = stamp
        self.isUnknown = isUnknown
        family = place.family
    }

    var isNamedAsPhoto: Bool { family != nil }
}

/// A record in a tag file.
struct ListedRecord {
    let place: PhotoPath
    let stored: StoredRecord
    /// The file at its place, by its number in the list of files.
    let file: Int?
    /// The photo that it is about, by its number in the list of photos. Nil where it states no identifier and the file at
    /// its place fits it: then it is about that file, whichever photo that is.
    fileprivate(set) var photo: Int?
    fileprivate(set) var statesIdentifier = false

    var statement: Statement {
        Statement(place: place, size: stored.record.size, modified: stored.modified, identifier: stored.stated)
    }
}

/// What a record, an entry of a log, or a move says of the photo that it is about.
struct Statement {
    let place: PhotoPath
    let size: Int?
    /// In whole seconds since 1970.
    let modified: Int?
    let identifier: StatedIdentifier

    /// Nil where it does not state both.
    var stamp: FileStamp? {
        guard let size, let modified else { return nil }
        return FileStamp(size: size, modified: modified)
    }

    /// The size with the time that it states, and those in the identifier.
    var stamps: [FileStamp] {
        [stamp, identifier.photo.flatMap(PhotoIdentifier.init)?.stamp].compactMap(\.self)
    }

    /// Whether a file fits it: by its size alone where it states no time.
    func isFit(by stamp: FileStamp, within seconds: Int = FileStamp.sameTime) -> Bool {
        size == stamp.size && (modified.map { abs($0 - stamp.modified) <= seconds } ?? true)
    }
}

/// An entry of a line in the logs, or one of its moves.
struct Mention {
    /// The place of its line in the order in which the changes come one after another.
    let turn: Int
    /// The place of its line in the logs, and its own in the line.
    let line: Int
    let index: Int
    let isMove: Bool
}

/// A photo that the library states, and everything that states it.
struct StatedPhoto {
    /// Nil where only a line or a record of another program is about it, which states no time either.
    var identifier: PhotoIdentifier?
    /// Whether something states this identifier. It is else what such a line or record says.
    var isIdentified = false
    /// The first line of another program that is about it, where nothing states an identifier.
    var origin: Statement?
    /// Its records, in the order of their paths, by their numbers in the list of them all.
    var records: [Int] = []
    /// What the logs say about it, in the order of the changes, by its numbers in the list of all that they say, and
    /// which of that are moves.
    var mentions: [Int] = []
    var moves: [Int] = []
    /// Each size with a time that something states for it.
    var stamps: [FileStamp] = []
    /// Each size that something states without a time.
    var sizes: [Int] = []
    /// Whether a record or a log states it with `copies`.
    var hasCopies = false
    /// Whether it is a photo or a video by its name at any place that is stated for it.
    var isNamedAsPhoto = false

    fileprivate mutating func add(_ place: PhotoPath) {
        if !isNamedAsPhoto { isNamedAsPhoto = place.isNamedAsPhoto }
    }

    fileprivate mutating func add(_ identifier: PhotoIdentifier) {
        add(identifier.place)
        add(identifier.stamp)
    }

    fileprivate mutating func add(_ stamp: FileStamp) {
        if !stamps.contains(stamp) { stamps.append(stamp) }
    }

    fileprivate mutating func add(size: Int) {
        if !sizes.contains(size) { sizes.append(size) }
    }

    fileprivate mutating func add(_ statement: Statement) {
        add(statement.place)
        if let stamp = statement.stamp { add(stamp) } else if let size = statement.size { add(size: size) }
        if statement.identifier.copies != nil { hasCopies = true }
    }
}

extension LoggedRecord {
    fileprivate var statement: Statement {
        Statement(place: photo, size: size, modified: modified?.wholeSecond, identifier: stated)
    }
}

extension LoggedMove {
    fileprivate var statement: Statement {
        Statement(place: from, size: size, modified: modified?.wholeSecond, identifier: stated)
    }
}

/// What the logs, the tag files, and the folders of a library say, and which photo each part of it is about, in the words
/// of the Purpose of `docs/specs/records/spec.md`.
struct StatedPhotos {
    let lines: [LoggedChange]
    /// What each line that undoes another one goes back to, by its number.
    let undos: [Int: (change: Int, isUndone: Bool)]
    let files: [ListedFile]
    /// The file at each place, by its number.
    let fileAt: [PhotoPath: Int]
    private(set) var records: [ListedRecord]
    /// The records that gave way to that of a place where the versions of a tag file were joined (RECORDS-13.1).
    let versions: [PhotoPath: [StoredRecord]]
    /// The record of each place that has no file, by its number.
    let recordAt: [PhotoPath: Int]
    /// What the logs say, in the order of the changes. The moves of a line come before its entries, which name a photo
    /// that the line moves by its new place.
    private(set) var mentions: [Mention] = []
    private(set) var photos: [StatedPhoto] = []
    /// The photo that each of these is about.
    private var photoOfMention: [Int] = []
    /// The moves that end at a place, in the order of the changes.
    private(set) var arrivals: [PhotoPath: [Arrival]] = [:]
    /// The identifiers with a path and a size, in the order of their code points, and the photo of each.
    private var identifiers: [PlaceAndSize: [(identifier: PhotoIdentifier, photo: Int)]] = [:]
    /// The photos of other programs' lines and records that state no time.
    private var untimed: [PlaceAndSize: Int] = [:]
    /// For each identifier that is another name by a move (step 6), the photo of the last such move.
    private var names: [Int: Int] = [:]
    /// For each identifier that step 6 found to be another name, the photo that it names.
    private var joined: [Int: Int] = [:]

    struct Arrival {
        let turn: Int
        let statement: Statement
        let photo: Int
    }

    private struct PlaceAndSize: Hashable {
        let place: PhotoPath
        let size: Int?
    }

    /// `lines` are those of all logs, in the order of the devices, the days, and the lines.
    init(
        lines: [LoggedChange], records: [(place: PhotoPath, stored: StoredRecord)],
        versions: [PhotoPath: [StoredRecord]] = [:], files: [ListedFile]
    ) {
        self.lines = lines
        undos = lines.undos
        self.versions = versions
        self.files = files
        let fileAt = Dictionary(zip(files.lazy.map(\.place), files.indices), uniquingKeysWith: { first, _ in first })
        self.fileAt = fileAt
        let listed = records.map { ListedRecord(place: $0.place, stored: $0.stored, file: fileAt[$0.place]) }
        self.records = listed
        recordAt = Dictionary(
            uniqueKeysWithValues: listed.indices.filter { listed[$0].file == nil }.map { (listed[$0].place, $0) })
        for (turn, line) in lines.inOrderOfChanges.enumerated() {
            // An `.xmp` file that a run moves with its photo is no photo.
            for (index, move) in lines[line].moves.enumerated() where move.from.isValid && move.to.isValid {
                mentions.append(Mention(turn: turn, line: line, index: index, isMove: true))
            }
            for index in lines[line].records.indices {
                mentions.append(Mention(turn: turn, line: line, index: index, isMove: false))
            }
        }
        let statements = mentions.map(statement)
        let identified = addIdentifiers(statedIn: statements + self.records.map(\.statement))
        addLines(statements, identified: identified.prefix(statements.count))
        addRecords(identified: identified.dropFirst(statements.count))
        findNamesByMoves()
    }

    func file(at place: PhotoPath) -> ListedFile? { fileAt[place].map { files[$0] } }

    func statement(_ mention: Mention) -> Statement {
        if mention.isMove { return lines[mention.line].moves[mention.index].statement }
        return lines[mention.line].records[mention.index].statement
    }

    func move(_ mention: Int) -> LoggedMove? {
        let mention = mentions[mention]
        return mention.isMove ? lines[mention.line].moves[mention.index] : nil
    }

    func entry(_ mention: Int) -> LoggedRecord? {
        let mention = mentions[mention]
        return mention.isMove ? nil : lines[mention.line].records[mention.index]
    }

    /// The filename that an entry gives as the one that its photo had before (RECORDS-54.1).
    func givenName(_ mention: Int) -> String? {
        let mention = mentions[mention]
        return mention.isMove ? nil : lines[mention.line].records[mention.index].state.originalFilename
    }

    /// The places that an entry or a move names for its photo: of a move its end before its start.
    func places(_ mention: Int) -> [PhotoPath] {
        move(mention).map { [$0.to, $0.from] } ?? entry(mention).map { [$0.photo] } ?? []
    }

    /// Whether a move is that of the main file of its item, which its line states first.
    func isOfMainFile(_ move: Int) -> Bool {
        let (index, moves) = (mentions[move].index, lines[mentions[move].line].moves)
        return index == 0 || !moves[index].isOfTheItem(of: moves[index - 1])
    }

    /// The move of the main file in the item of a move.
    func moveOfMainFile(_ move: Int) -> Int {
        var main = move
        while !isOfMainFile(main), main > 0, mentions[main - 1].line == mentions[move].line { main -= 1 }
        return main
    }

    /// The photo that an entry or a move is about.
    func photo(of mention: Int) -> Int { photo(named: photoOfMention[mention]) }

    /// The first name that a file beside the main file has in its record, where a line moves the main file with it. That one
    /// can have come later.
    func firstName(besideMainFile move: Int) -> String? {
        let moves = lines[mentions[move].line].moves[mentions[move].index...]
        let others = zip(moves.dropFirst(), moves).prefix { $0.isOfTheItem(of: $1) }
        return others.lazy.compactMap { $0.0.stored?.originalFilename }.first
    }

    /// The filename that a photo had last, "by its last move, or else by a record or a line of the logs".
    func lastFilename(of photo: Int) -> String? {
        let photo = photos[photo]
        return photo.moves.last.flatMap(move)?.to.filename ?? photo.records.first.map { records[$0].place.filename }
            ?? photo.mentions.last.flatMap { places($0).first?.filename }
    }

    /// Each filename that the library states for a photo.
    func filenames(of photo: Int) -> [String] {
        let photo = photos[photo]
        var names: [String] = []
        func add(_ name: String?) { if let name, !names.contains(name) { names.append(name) } }
        add(photo.identifier?.place.filename)
        for record in photo.records {
            add(records[record].place.filename)
            add(records[record].stored.originalFilename)
        }
        for mention in photo.mentions {
            for place in places(mention) { add(place.filename) }
            add(givenName(mention) ?? move(mention)?.stored?.originalFilename)
        }
        return names
    }

    /// What tells a photo from others in a photo list. Nil where nothing is stated of one any more.
    func name(of photo: Int) -> Comings.Name? {
        let photo = photos[photo]
        // One that has only just got its first record is where its identifier says.
        let place =
            photo.records.first.map { records[$0].place } ?? photo.mentions.last.flatMap { places($0).first }
            ?? photo.identifier?.place
        return place.map {
            Comings.Name(
                text: photo.identifier?.text ?? $0.path, identifier: photo.identifier,
                place: photo.isIdentified ? nil : $0)
        }
    }

    /// The photo that has an identifier.
    func photo(identifiedBy identifier: PhotoIdentifier) -> Int? {
        identifiers[PlaceAndSize(place: identifier.place, size: identifier.stamp.size)]?
            .first { $0.identifier.isSame(identifier) }.map { photo(named: $0.photo) }
    }

    /// The photo that each entry of a line is about, in the order of the entries.
    func photos(ofEntriesIn line: Int) -> [Int] {
        mentions.indices.filter { mentions[$0].line == line && !mentions[$0].isMove }
            .map { photo(named: photoOfMention[$0]) }
    }

    /// The photo that each move of a line is about, by its number in the line. An `.xmp` file is none.
    func photos(ofMovesIn line: Int) -> [Int: Int] {
        var photos: [Int: Int] = [:]
        for (number, mention) in mentions.enumerated() where mention.line == line && mention.isMove {
            photos[mention.index] = photo(named: photoOfMention[number])
        }
        return photos
    }

    /// Where a tag file or a log states of a photo that a person has said that it is not restricted: at the place of a record,
    /// at that of an entry which leaves it so, and at both ends of a move whose photo had such a record.
    var placesOfAnswers: [Int: [PhotoPath]] {
        var places: [Int: [PhotoPath]] = [:]
        for record in records where record.stored.record.values.isNotRestricted {
            if let photo = record.photo { places[photo, default: []].append(record.place) }
        }
        for (index, mention) in mentions.enumerated() {
            let line = lines[mention.line]
            let isSaid =
                mention.isMove
                ? line.moves[mention.index].stored?.record.values.isNotRestricted == true
                : line.records[mention.index].after.isNotRestricted
            if isSaid { places[photo(named: photoOfMention[index]), default: []] += self.places(index) }
        }
        return places
    }

    // MARK: - Whose each statement is

    /// Makes a photo of each identifier. Those that differ only by times that are the same, or only in the composition of
    /// their characters, are one. Returns the photo of each statement that states an identifier.
    private mutating func addIdentifiers(statedIn statements: [Statement]) -> [Int?] {
        var numbers: [String: Int] = [:]
        var found: [PlaceAndSize: [(identifier: PhotoIdentifier, number: Int)]] = [:]
        var places: [PlaceAndSize] = []
        let stated = statements.map { statement in
            statement.identifier.photo.map { text in
                if let known = numbers[text] { return known }
                let number = numbers.count
                numbers[text] = number
                if let identifier = PhotoIdentifier(text) {
                    let place = PlaceAndSize(place: identifier.place, size: identifier.stamp.size)
                    if found[place] == nil { places.append(place) }
                    found[place, default: []].append((identifier, number))
                }
                return number
            }
        }
        var photoOf = [Int?](repeating: nil, count: numbers.count)
        for place in places {
            var last: PhotoIdentifier?
            let ordered = found[place, default: []].sorted {
                ($0.identifier.number, $0.identifier.stamp.modified) < (
                    $1.identifier.number, $1.identifier.stamp.modified
                )
            }
            for (identifier, number) in ordered {
                if last?.number != identifier.number || last?.stamp.isSame(as: identifier.stamp) != true {
                    photos.append(StatedPhoto(identifier: identifier, isIdentified: true))
                }
                photos[photos.count - 1].add(identifier)
                add(identifier, of: photos.count - 1)
                photoOf[number] = photos.count - 1
                last = identifier
            }
        }
        return stated.map { $0.flatMap { photoOf[$0] } }
    }

    private mutating func add(_ identifier: PhotoIdentifier, of photo: Int) {
        let place = PlaceAndSize(place: identifier.place, size: identifier.stamp.size)
        let next = identifiers[place]?.firstIndex {
            (identifier.stamp.modified, identifier.number) < ($0.identifier.stamp.modified, $0.identifier.number)
        }
        identifiers[place, default: []].insert((identifier, photo), at: next ?? identifiers[place]?.count ?? 0)
    }

    /// The photo that a line is about, or a record that the file at its place does not fit, where it states no
    /// identifier: "the photo whose identifier has this path and size, and this time where it states one, or else about
    /// the photo that the last earlier move with this size and time has brought to this path, or else about one of its
    /// own".
    private mutating func photo(of statement: Statement, isLine: Bool) -> Int {
        let place = PlaceAndSize(place: statement.place, size: statement.size)
        if let known = identifiers[place]?.first(where: { statement.isFit(by: $0.identifier.stamp) }) {
            return known.photo
        }
        let arrival = arrivals[statement.place]?.last {
            $0.statement.stamp.map { statement.isFit(by: $0) }
                ?? (statement.modified == nil && statement.size == $0.statement.size)
        }
        if let arrival { return arrival.photo }
        if statement.stamp == nil, let own = untimed[place] { return own }

        var photo = StatedPhoto()
        photo.identifier = statement.stamp.map { PhotoIdentifier(place: statement.place, stamp: $0) }
        if isLine { photo.origin = statement }
        photos.append(photo)
        if let identifier = photo.identifier {
            add(identifier, of: photos.count - 1)
        } else {
            untimed[place] = photos.count - 1
        }
        return photos.count - 1
    }

    private mutating func addLines(_ statements: [Statement], identified: some Sequence<Int?>) {
        var photoOf = Array(identified)
        // Those that state a time come first, since one that states none can be about the photo of one that does.
        for isTimed in [true, false] {
            arrivals = [:]
            for (index, statement) in statements.enumerated() {
                if photoOf[index] == nil, isTimed == (statement.stamp != nil) {
                    photoOf[index] = photo(of: statement, isLine: true)
                }
                guard let move = move(index), let photo = photoOf[index] else { continue }
                arrivals[move.to, default: []].append(
                    Arrival(turn: mentions[index].turn, statement: statement, photo: photo))
            }
        }
        photoOfMention = photoOf.compactMap(\.self)
        for (index, photo) in photoOfMention.enumerated() {
            photos[photo].mentions.append(index)
            photos[photo].add(statements[index])
            guard let move = move(index) else { continue }
            photos[photo].moves.append(index)
            photos[photo].add(move.to)
        }
    }

    private mutating func addRecords(identified: some Sequence<Int?>) {
        var photoOf = Array(identified)
        for (index, photo) in photoOf.enumerated() { records[index].statesIdentifier = photo != nil }
        for isTimed in [true, false] {
            for index in records.indices where photoOf[index] == nil {
                let statement = records[index].statement
                guard isTimed == (statement.stamp != nil), !isAboutItsFile(records[index]) else { continue }
                photoOf[index] = photo(of: statement, isLine: false)
            }
        }
        for (index, photo) in photoOf.enumerated() {
            guard let photo else { continue }
            records[index].photo = photo
            photos[photo].records.append(index)
            photos[photo].add(records[index].statement)
        }
        for photo in photos.indices { sortRecords(of: photo) }
    }

    /// Whether the file at the place of a record without an identifier fits it.
    private func isAboutItsFile(_ record: ListedRecord) -> Bool {
        guard let file = record.file else { return false }
        return record.stored.record.size == nil || record.statement.isFit(by: files[file].stamp)
    }

    private mutating func sortRecords(of photo: Int) {
        guard photos[photo].records.count > 1 else { return }
        photos[photo].records = photos[photo].records.inOrder { records[$0].place.path }
    }

    // MARK: - Identifiers that are other names

    /// An identifier "is one by a move, if it has no number after it and a move that comes before the first line about it
    /// had brought another photo with its size and its time to its path […]. It then names the photo of the last such
    /// move." One that no line is about, but only a record, is none by a move: no line shows that its writer had not heard
    /// of the move.
    private mutating func findNamesByMoves() {
        for (place, arrivals) in arrivals {
            for arrival in arrivals {
                guard let stamp = arrival.statement.stamp else { continue }
                for known in identifiers[PlaceAndSize(place: place, size: stamp.size)] ?? [] {
                    guard let first = photos[known.photo].mentions.first, arrival.turn < mentions[first].turn,
                        known.identifier.number == 1, known.identifier.stamp.isSame(as: stamp),
                        known.photo != arrival.photo
                    else { continue }
                    names[known.photo] = arrival.photo
                }
            }
        }
    }

    /// The photo that an identifier is about, once step 6 has found that it is another name.
    func photo(named photo: Int) -> Int {
        var photo = photo
        while let next = joined[photo] { photo = next }
        return photo
    }

    /// The photo of which an identifier is another name by a move, or nil.
    func photo(namedByMove identifier: Int) -> Int? {
        names[identifier].map(photo(named:)).flatMap { $0 == identifier ? nil : $0 }
    }

    /// Takes all that states an identifier for what it states of the photo that the identifier names. Where nothing
    /// states an identifier of this photo, it has that one then.
    mutating func join(_ name: Int, to photo: Int) {
        let other = photos[name]
        joined[name] = photo
        photos[name] = StatedPhoto()
        if !photos[photo].isIdentified, other.isIdentified {
            photos[photo].identifier = other.identifier
            photos[photo].isIdentified = true
        }
        for record in other.records { records[record].photo = photo }
        photos[photo].records += other.records
        sortRecords(of: photo)
        photos[photo].mentions = (photos[photo].mentions + other.mentions).sorted()
        photos[photo].moves = (photos[photo].moves + other.moves).sorted()
        for stamp in other.stamps { photos[photo].add(stamp) }
        for size in other.sizes { photos[photo].add(size: size) }
        photos[photo].hasCopies = photos[photo].hasCopies || other.hasCopies
        photos[photo].isNamedAsPhoto = photos[photo].isNamedAsPhoto || other.isNamedAsPhoto
    }

    /// Takes a record that states no identifier for one of the photo whose file it is about.
    mutating func join(record: Int, to photo: Int) {
        records[record].photo = photo
        photos[photo].records.append(record)
        photos[photo].add(records[record].statement)
        sortRecords(of: photo)
    }

    // MARK: - New identifiers

    /// Adds a photo about which nothing is stated.
    mutating func addPhoto() -> Int {
        photos.append(StatedPhoto())
        return photos.count - 1
    }

    /// Gives a photo its identifier when the core first writes about it, "with `/2`, `/3`, and so on after it where
    /// another photo has this identifier, with such a number or without one, or a logged move has brought another one with
    /// that size and time to that path".
    /// Where a line of another program is about it already, this has the path, the size, and the time of that line.
    mutating func identify(_ photo: Int, as file: ListedFile) {
        guard !photos[photo].isIdentified else { return }
        let origin = photos[photo].origin
        let place = origin?.place ?? file.place
        let stamp = FileStamp(size: origin?.size ?? file.stamp.size, modified: origin?.modified ?? file.stamp.modified)
        let others = (identifiers[PlaceAndSize(place: place, size: stamp.size)] ?? [])
            .filter { $0.identifier.stamp.isSame(as: stamp) && self.photo(named: $0.photo) != photo }
        let isMovedThere = (arrivals[place] ?? []).contains {
            $0.statement.stamp?.isSame(as: stamp) == true && self.photo(named: $0.photo) != photo
        }
        let taken = Set(others.map(\.identifier.number))
        let number = others.isEmpty && !isMovedThere ? 1 : (2...).first { !taken.contains($0) }
        let identifier = PhotoIdentifier(place: place, stamp: stamp, number: number ?? 1)
        add(identifier, of: photo)
        photos[photo].identifier = identifier
        photos[photo].isIdentified = true
        photos[photo].add(identifier)
    }
}
