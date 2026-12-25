import Foundation

/// A plan that was checked against a library: what a run does with each item, in the plan's order.
struct CheckedPlan {
    struct Item {
        /// Each file of the item, where it is and where the run puts it, the main file first.
        let files: [PlannedFile]
        let isRestricted: Bool
        /// What the main file's record holds, and what it is to hold.
        let before: RecordValues
        let after: RecordValues
        /// The tags of `after` that neither the tag list nor the photo has.
        let newTags: [TagPath]

        var isMoved: Bool { files[0].from != files[0].to }
    }

    fileprivate(set) var items: [Item] = []

    /// Checks a plan. Throws `PlanError` with every mistake in it (ORGANIZE-2.1). `takesNewTags` is true for a dry run.
    init(
        _ plan: Data, of library: Library, _ now: inout UpdatedLibrary, restricted: RestrictedPhotos, takesNewTags: Bool
    ) async throws {
        let stated = try StatedPlan(plan)
        let paths = Set(stated.items.compactMap(\.photo))
        let needsDate = library.rules.renaming && library.rules.filenameRule.contains("{date}")
        let dated = stated.items.filter { needsDate && $0["keywords"] != nil && $0["date"] == nil }.compactMap(\.photo)
        try await now.read(paths, dated: Set(dated), in: library)

        var check = PlanCheck(library, now, restricted, takesNewTags: takesNewTags, mistakes: stated.mistakes)
        items = stated.items.compactMap { check.check($0) }
        if items.contains(where: \.isMoved), !library.canRenameWithoutReplacing {
            check.mistakes.append(
                PlanMistake(
                    item: nil, path: nil, field: nil,
                    explanation: "這個圖庫所在的磁碟搬動或改名檔案時，可能會蓋掉同名的檔案，所以不能照這份計畫整理。"
                        + "磁碟的格式要是 APFS 或 Mac OS 擴充格式才行（APFS、Mac OS Extended）"))
        }
        guard check.mistakes.isEmpty else { throw PlanError(mistakes: check.mistakes.inOrderOfItems) }
    }
}

extension Library {
    /// Whether the library's volume can rename a file and fail where the new name is there already.
    fileprivate var canRenameWithoutReplacing: Bool {
        let values = try? folder.resourceValues(forKeys: [.volumeSupportsExclusiveRenamingKey])
        return values?.volumeSupportsExclusiveRenaming != false
    }
}

extension [PlanMistake] {
    /// Those of the plan itself come first. Swift's sort keeps the order of those of one item.
    fileprivate var inOrderOfItems: [PlanMistake] { sorted { ($0.item ?? -1) < ($1.item ?? -1) } }
}

/// A plan as its JSON states it.
private struct StatedPlan {
    struct Item {
        let number: Int
        let fields: JSONObject

        subscript(field: String) -> JSONValue? { fields[field] }
        var path: String? { if case .string(let path)? = fields["path"] { path } else { nil } }
        var photo: PhotoPath? { path.map { PhotoPath($0) } }
    }

    private(set) var items: [Item] = []
    private(set) var mistakes: [PlanMistake] = []

    init(_ data: Data) throws {
        func refuse(_ explanation: String) -> PlanError {
            PlanError(mistakes: [PlanMistake(item: nil, path: nil, field: nil, explanation: explanation)])
        }
        guard let text = String(data: data, encoding: .utf8), let value = try? JSONValue.parse(text) else {
            throw refuse("計畫不是完整的 JSON")
        }
        guard case .object(let plan) = value else { throw refuse(#"計畫要是一個 JSON 物件，像 {"items": […]}"#) }
        for key in plan.keys where key != "items" {
            mistakes.append(
                PlanMistake(item: nil, path: nil, field: key, explanation: "計畫沒有「\(key)」這個欄位，只有「items」"))
        }
        guard case .array(let values)? = plan["items"] else {
            mistakes.append(
                PlanMistake(item: nil, path: nil, field: "items", explanation: "計畫的「items」要是一個清單，每張照片一個物件"))
            throw PlanError(mistakes: mistakes)
        }
        for (number, value) in values.enumerated() {
            if case .object(let fields) = value {
                items.append(Item(number: number, fields: fields))
            } else {
                mistakes.append(
                    PlanMistake(
                        item: number, path: nil, field: nil,
                        explanation: #"「items」裡的每一項都要是一個物件，像 {"path": "IMG_0001.jpg"}"#))
            }
        }
    }
}

/// What is wrong with a value of a plan, in words for whoever wrote the plan.
private struct Mistake: Error {
    let explanation: String

    init(_ explanation: String) { self.explanation = explanation }
}

private struct PlanCheck {
    private static let values = ["tags", "title", "description", "rating", "source"]
    private static let fields = ["path", "folder", "keywords", "date"] + values

    private let library: Library
    private let now: UpdatedLibrary
    private let restricted: RestrictedPhotos
    private let takesNewTags: Bool
    private let restrictedTags: TagSet
    private let records: RecordsNow
    /// The main files whose records are lost.
    private let filesWithout: Set<PhotoPath>
    /// What a run or an undo has left apart from a private photo (PHOTOLIST-38.1).
    private let filesLeftApart: Set<PhotoPath>
    private let filesOfPrivateRecords: Set<PhotoPath>
    /// The places of the records that wait for each file.
    private var waiting: [PhotoPath: [PhotoPath]] = [:]
    var mistakes: [PlanMistake]

    /// The items of the plan so far, by their main files.
    private var known: Set<PhotoPath> = []
    /// The folders that the plan makes in each folder, by what volumes compare of their names, as it first writes them.
    private var newFolders: [String: [String: String]] = [:]
    private var takenNames: [String: TakenNames] = [:]

    init(
        _ library: Library, _ now: UpdatedLibrary, _ restricted: RestrictedPhotos, takesNewTags: Bool,
        mistakes: [PlanMistake]
    ) {
        self.library = library
        self.now = now
        self.restricted = restricted
        self.takesNewTags = takesNewTags
        self.mistakes = mistakes
        restrictedTags = TagSet(library.rules.restrictedTags)
        (records, filesWithout) = now.knownRecords()
        filesLeftApart = records.filesLeftApart(in: now.files, of: library.folder)
        filesOfPrivateRecords = records.filesOfPrivateRecords
        for record in now.waiting {
            for file in record.couldTake { waiting[file, default: []].append(record.record) }
        }
    }

    /// Checks one item, and says what a run does with it, or nil where that cannot be said.
    mutating func check(_ item: StatedPlan.Item) -> CheckedPlan.Item? {
        for field in item.fields.keys where !Self.fields.contains(field) {
            add(Mistake("沒有「\(field)」這個欄位。可以用的欄位：\(Self.fields.joined(separator: "、"))"), field, of: item)
        }
        let found = attempt("path", of: item) { try $0.find(item) }
        let isRestricted = found.map { self.isRestricted($0.main, $0.files) } ?? false
        let isRefused = isRestricted && restricted == .placesOnly
        if let found {
            checkIsKnown(found.main, found.files, givenValues: Self.values.contains { item[$0] != nil }, item)
        }

        var folder: String?
        if item["folder"] == nil {
            folder = found?.main.folder
        } else {
            folder = attempt("folder", of: item) { try $0.folder(try item.text("folder")) }
        }
        let keywords = item["keywords"] == nil ? nil : attempt("keywords", of: item) { _ in try item.text("keywords") }
        let date = item["date"] == nil ? nil : attempt("date", of: item) { _ in try item.day("date") }

        let before = found.flatMap { records[$0.main]?.record.values } ?? RecordValues()
        var after = before
        var newTags: [TagPath] = []
        for field in Self.values where item[field] != nil {
            attempt(field, of: item) { check in
                guard !isRefused else {
                    throw Mistake("這張照片受限制，它的「\(field)」要先問過使用者，使用者同意後，再加上 --restricted 執行一次")
                }
                switch field {
                case "tags": (after.tags, newTags) = try check.tags(item, of: before)
                case "title": after.title = try item.text(field)
                case "description": after.description = try item.text(field)
                case "source": after.source = try item.text(field)
                default: after.rating = try item.rating(field)
                }
            }
        }
        guard let found else { return nil }
        let name = attempt("keywords", of: item) { try $0.name(of: found.main, found.files, keywords, date) }
        guard let folder, let name else { return nil }
        let files = placed(found.main, found.files, in: folder, named: name)
        return CheckedPlan.Item(
            files: files, isRestricted: isRestricted, before: before, after: after, newTags: newTags)
    }

    private mutating func add(_ mistake: Mistake, _ field: String, of item: StatedPlan.Item) {
        mistakes.append(
            PlanMistake(item: item.number, path: item.path, field: field, explanation: mistake.explanation))
    }

    /// Nil where the value of a field is a mistake, which is then in the list of them.
    @discardableResult
    private mutating func attempt<Value>(
        _ field: String, of item: StatedPlan.Item, _ body: (inout PlanCheck) throws -> Value
    ) -> Value? {
        do {
            return try body(&self)
        } catch {
            if let mistake = error as? Mistake { add(mistake, field, of: item) }
            return nil
        }
    }

    // MARK: - The photo

    private mutating func find(_ item: StatedPlan.Item) throws -> (main: PhotoPath, files: [String]) {
        guard let value = item["path"] else { throw Mistake("缺少「path」，也就是照片在圖庫裡的路徑") }
        guard case .string(let path) = value else { throw Mistake("「path」要是文字，不能是 \(value.line)") }
        guard let found = now.item(of: PhotoPath(path)) else { throw Mistake("圖庫裡沒有「\(path)」這張照片") }
        let photo = found.main
        guard photo == PhotoPath(path) else {
            throw Mistake("「\(path)」是「\(photo.path)」的檔案，請改寫「\(photo.path)」，這兩個檔案會一起搬")
        }
        guard known.insert(photo).inserted else { throw Mistake("計畫裡有兩項都是「\(path)」") }
        let tagFile = TagFile.path(in: photo.folder)
        guard !now.folders.unreadable.contains(tagFile) else {
            throw Mistake("「\(tagFile)」讀不出來，所以不能動這個資料夾裡的照片")
        }
        return found
    }

    /// Whether "the app does not find it while restricted items are hidden (SEARCH-16.1)", or "one of its files could be
    /// that of a record that waits for its file and has a restricted tag (RECORDS-25.4)".
    private func isRestricted(_ main: PhotoPath, _ files: [String]) -> Bool {
        let places = files.map { PhotoPath(folder: main.folder, filename: $0) }
        return places.contains { place in
            filesOfPrivateRecords.contains(place)
                || records[place]?.record.values.tags.contains(where: restrictedTags.covers) == true
        } || !library.rules.restrictedTags.isEmpty && !isKnown(main, files)
    }

    /// Whether a refresh at this moment would know the record of an item (PHOTOLIST-6.3).
    private func isKnown(_ main: PhotoPath, _ files: [String]) -> Bool {
        guard !filesWithout.contains(main), !now.folders.unreadable.contains(TagFile.path(in: main.folder)) else {
            return false
        }
        return !files.contains { name in
            let photo = PhotoPath(folder: main.folder, filename: name)
            return filesLeftApart.contains(photo)
                || records[photo] == nil && photo.isNamedAsPhoto && hasSidecarToRead(photo)
        }
    }

    private func hasSidecarToRead(_ photo: PhotoPath) -> Bool {
        (now.folders.folders[photo.folder]?.sidecars(of: photo.filename) ?? []).contains {
            now.files[PhotoPath(folder: photo.folder, filename: $0)]?.known.carriesNothing != true
        }
    }

    /// Finds what is wrong with giving an item values, or with doing anything with it, before its record is found.
    private mutating func checkIsKnown(
        _ main: PhotoPath, _ files: [String], givenValues: Bool, _ item: StatedPlan.Item
    ) {
        let records = files.flatMap { waiting[PhotoPath(folder: main.folder, filename: $0)] ?? [] }
        if !records.isEmpty {
            let names = Set(records).inOrder(of: \.path).map { "「\($0.path)」" }.joined(separator: "、")
            add(
                Mistake("\(names)的記錄還在等它的照片，而「\(main.path)」可能就是那一張。請先在 Finder 把那張照片改回記錄上的名字"),
                "path", of: item)
        }
        guard givenValues, !now.folders.unreadable.contains(TagFile.path(in: main.folder)) else { return }
        let isRead = self.records[main] != nil || now.files[main]?.known.carriesNothing == true
        if !isKnown(main, files) {
            add(Mistake("現在不知道「\(main.path)」原本記錄了什麼，所以不能給它新的內容；只搬動或改名就可以"), "path", of: item)
        } else if !isRead {
            add(Mistake("「\(main.path)」還沒下載，不知道裡面帶了什麼內容，所以要先下載才能給它新的內容；只搬動或改名就可以"), "path", of: item)
        }
    }

    // MARK: - The folder

    /// The folder that a plan names, "as that one is written" where it is there (ORGANIZE-4.1).
    private mutating func folder(_ text: String) throws -> String {
        var path = ""
        for name in text.isEmpty ? [] : text.split(separator: "/", omittingEmptySubsequences: false).map(String.init) {
            guard !name.isEmpty, !name.contains("\0") else { throw Mistake("資料夾「\(text)」裡有一個名稱是空的") }
            guard !name.hasPrefix(".") else { throw Mistake("資料夾「\(text)」裡有一個名稱是「.」開頭") }
            guard !Library.isOwnFolder(name) else { throw Mistake("資料夾「\(text)」是圖庫自己用的") }
            let above = path
            let found = now.names.names(like: name, in: above).first
            switch found.flatMap({ now.folders.entries[above]?[$0] }) {
            case .folder?: path = PhotoPath(folder: above, filename: found ?? name).path
            case .closedFolder?: throw Mistake("「\(text)」在另一個程式的檔案套件裡，不能放照片")
            case .link?: throw Mistake("「\(text)」經過一個替身或連結，不是圖庫裡的資料夾")
            case .file?: throw Mistake("「\(text)」是一個檔案，不是資料夾")
            case nil:
                guard !Package.isPackage(named: name) else { throw Mistake("「\(text)」這種名字會變成檔案套件，不能放照片") }
                let name = newFolders[above]?[FileName.key(name)] ?? name
                newFolders[above, default: [:]][FileName.key(name)] = name
                path = PhotoPath(folder: above, filename: name).path
            }
        }
        let tagFile = TagFile.path(in: path)
        guard !now.folders.unreadable.contains(tagFile) else {
            throw Mistake("「\(tagFile)」讀不出來，所以不能把照片放進「\(text)」")
        }
        var nearest = path
        while now.folders.entries[nearest] == nil, !nearest.isEmpty { nearest = PhotoPath(nearest).folder }
        guard !now.folders.isEmpty(nearest) || !now.missing.isAny(in: path, but: nil) else {
            throw Mistake(
                "「\(text)」以前有照片，現在卻是空的，可能是雲端硬碟還沒把檔案列出來。"
                    + "等檔案出現再試；如果是你自己清空的，請先刪掉「\(nearest)」這個空資料夾")
        }
        return path
    }

    // MARK: - The name

    /// The name of an item by the filename rule, without the extension, or the one that it has (ORGANIZE-7.1).
    private func name(of main: PhotoPath, _ files: [String], _ keywords: String?, _ date: String?) throws -> String {
        guard library.rules.renaming, let keywords else { return main.stem }
        let rule = library.rules.filenameRule
        var day = date ?? ""
        if date == nil, rule.contains("{date}"), let known = now.files[main]?.known {
            let isPending = !known.isRead && PhotoFormat(filename: main.filename)?.isSupported == true
            guard !isPending else {
                throw Mistake("「\(main.path)」還沒下載，不知道拍攝日期，而檔名規則要用到它。請在計畫裡加上「date」，或先下載這張照片")
            }
            if let taken = known.dateTaken, taken.source == .photo { day = String(taken.time.text.prefix(10)) }
        }
        let tags = now.folders.folders[main.folder]?.tags
        let first = ([main.filename] + files).lazy.compactMap { tags?[$0]?.originalFilename }.first
        return FileName.name(
            by: rule, date: day, keywords: keywords, original: first.map(PhotoPath.stem) ?? main.stem,
            unless: main.stem)
    }

    /// Where the files of an item go, with a number after a name that is taken (ORGANIZE-6.1).
    private mutating func placed(_ main: PhotoPath, _ files: [String], in folder: String, named name: String)
        -> [PlannedFile]
    {
        let endings = ([main.filename] + files.filter { $0 != main.filename }).map {
            ($0, $0.dropFirst(main.stem.count))
        }
        var new = name
        let isSame = folder == main.folder && name.unicodeScalars.elementsEqual(main.stem.unicodeScalars)
        if !isSame {
            var taken = takenNames[folder] ?? TakenNames(in: folder, now.folders)
            let own = folder == main.folder ? files : []
            var number = 1
            while taken.has(new, endings.map(\.1), besides: own) {
                number += 1
                new = "\(name) (\(number))"
            }
            taken.give(new)
            takenNames[folder] = taken
        }
        return endings.map { filename, ending in
            PlannedFile(
                from: PhotoPath(folder: main.folder, filename: filename),
                to: PhotoPath(folder: folder, filename: isSame ? filename : new + ending))
        }
    }

    // MARK: - The tags

    /// The tags that a plan gives a photo, as the tag list writes them, or else as its record does, and which of them are
    /// new. "SHALL keep" a restricted one of the record "after those of the plan" (ORGANIZE-33.1).
    private func tags(_ item: StatedPlan.Item, of before: RecordValues) throws -> (all: [TagPath], new: [TagPath]) {
        guard case .array(let values)? = item["tags"] else {
            throw Mistake(#"「tags」要是一個清單，像 ["地點|京都"]，不能是 \#(item["tags"]?.line ?? "")"#)
        }
        let own = Dictionary(before.tags.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var (all, new): ([TagPath], [TagPath]) = ([], [])
        var (unknown, wrong): ([String], [String]) = ([], [])
        for value in values {
            guard case .string(let text) = value else {
                wrong.append("「tags」裡的標籤要是文字，不能是 \(value.line)")
                continue
            }
            guard let names = try? TagPath(text).names.map(Names.valid) else {
                wrong.append("標籤「\(text)」裡有一個名稱是空的")
                continue
            }
            let tag = TagPath(names: names)
            switch library.tagList.find(tag) {
            case .category: wrong.append("「\(text)」是一個分類，不是標籤")
            case .tag(let parent, let index)?:
                all.append(TagPath(names: library.tagList.names(of: .tag(parent: parent, index: index))))
            case nil:
                if let own = own[tag.key] {
                    all.append(own)
                } else if takesNewTags {
                    all.append(tag)
                    new.append(tag)
                } else {
                    unknown.append("「\(text)」")
                }
            }
        }
        if !unknown.isEmpty {
            wrong.append("標籤清單沒有\(unknown.joined(separator: "、"))，要先用 photocase add-tags 加上")
        }
        guard wrong.isEmpty else { throw Mistake(wrong.joined(separator: "；")) }
        return ((all + before.tags.filter(restrictedTags.covers)).distinct, new.distinct)
    }
}

extension StatedPlan.Item {
    fileprivate func text(_ field: String) throws -> String {
        guard case .string(let text)? = fields[field] else {
            throw Mistake("「\(field)」要是文字，不能是 \(fields[field]?.line ?? "")")
        }
        return text
    }

    fileprivate func rating(_ field: String) throws -> Int {
        let line = fields[field]?.line ?? ""
        guard case .number(let text)? = fields[field], let rating = Int(text) else {
            throw Mistake("評分要是 0 到 5 的整數，不能是 \(line)")
        }
        guard (0...5).contains(rating) else { throw Mistake("評分只能是 0 到 5，不能是 \(line)") }
        return rating
    }

    fileprivate func day(_ field: String) throws -> String {
        let text = try text(field)
        guard text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil, LocalTime(text: text + "T00:00:00") != nil
        else {
            throw Mistake("「\(text)」不是一個日期，要寫成像 2026-08-14 這樣")
        }
        return text
    }
}

/// The names that something has in a folder (Purpose of `docs/specs/organize/spec.md`): without the extensions those of the
/// files, and whole those of the folders.
private struct TakenNames {
    /// The files of each such name.
    private var files: [String: [String]] = [:]
    private var folders: Set<String> = []
    private var others: Set<String> = [FileName.key(PhotoPath.stem(of: TagFile.name))]

    init(in folder: String, _ now: PhotoFolders) {
        for (name, entry) in now.entries[folder] ?? [:] {
            switch entry {
            case .folder, .closedFolder: folders.insert(FileName.key(name))
            case .file, .link: files[FileName.key(PhotoPath.stem(of: name)), default: []].append(name)
            }
        }
        for name in now.folders[folder]?.tags.names ?? [] where now.files[folder]?[name] == nil {
            others.insert(FileName.key(PhotoPath.stem(of: name)))
        }
    }

    /// Whether a name, with these endings, is taken by something else than `own` files.
    func has(_ name: String, _ endings: [Substring], besides own: [String]) -> Bool {
        let key = FileName.key(name)
        return others.contains(key) || (files[key] ?? []).contains { !own.contains($0) }
            || endings.contains { folders.contains(FileName.key(name + $0)) }
    }

    mutating func give(_ name: String) { others.insert(FileName.key(name)) }
}
