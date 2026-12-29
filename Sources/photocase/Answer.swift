import Foundation
import PhotocaseCore

/// What the tool prints, and how it ends.
///
/// Everything that is said of a photo is put into words in this file and nowhere else, and only from what the core gives
/// for that: a listing, a dry run, and the reports. Of a restricted photo they hold no more than ORGANIZE-19.1 allows. No record
/// and no log is read for it, but for the changes of `history`, of which only four fields are used.
struct Answer {
    enum End: Int32 {
        case done = 0
        /// Something was left as it was.
        case leftAPart = 1
        case refused = 2
    }

    /// For the standard output.
    var output = ""
    /// For the standard error.
    var errors = ""
    var end = End.done

    init(_ lines: [String] = [], errors: [String] = [], end: End = .done) {
        output = lines.map { $0 + "\n" }.joined()
        self.errors = errors.map { $0 + "\n" }.joined()
        self.end = end
    }

    func print() {
        FileHandle.standardOutput.write(Data(output.utf8))
        FileHandle.standardError.write(Data(errors.utf8))
    }
}

// MARK: - As JSON

extension Answer {
    /// What an agent has to know first comes first, and then each item in a line of its own.
    static func listing(_ listing: Listing, of library: Library, isLimited: Bool) throws -> Answer {
        let items = try listing.items.map { try json(ItemFields(item: $0)) }.joined(separator: ",\n")
        var fields = [
            "\"library\":\(try json(library.folder.path))", "\"rules\":\(try json(RuleFields(library.rules)))",
            "\"tags\":\(try json(library.tagList.tags.map(\.text)))", "\"items\":[\n\(items)\n]",
        ]
        if isLimited { fields.append("\"more\":\(listing.more)") }
        if !listing.sets.isEmpty { fields.append("\"sets\":\(try json(listing.sets))") }
        return Answer(["{" + fields.joined(separator: ",\n") + "}"])
    }

    static func record(of item: ListedItem) throws -> Answer {
        Answer([try json(ItemFields(item: item, isOnlyRecord: true))])
    }

    private static func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}

/// An item of `list` and `show` (ORGANIZE-29.2). What is not known, or not there, is left out.
private struct ItemFields: Encodable {
    let item: ListedItem
    var isOnlyRecord = false

    enum Field: String, CodingKey {
        case path, restricted, downloaded, taken, takenFrom, place, coordinates, camera, record, preview, noPreview
        case latitude, longitude
        case tags, title, description, rating, source, favorite
    }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(item.photo.path, forKey: .path)
        try fields.encode(item.isRestricted, forKey: .restricted)
        if !isOnlyRecord { try fields.encode(item.isDownloaded, forKey: .downloaded) }
        guard let details = item.details else { return }

        switch details.item.record {
        case .none: try fields.encodeNil(forKey: .record)
        case .unreadable: break
        case .values(let values):
            var record = fields.nestedContainer(keyedBy: Field.self, forKey: .record)
            try record.encode(values.tags.map(\.text), forKey: .tags)
            try record.encode(values.title, forKey: .title)
            try record.encode(values.description, forKey: .description)
            try record.encode(values.rating, forKey: .rating)
            try record.encode(values.source, forKey: .source)
            if values.isFavorite { try record.encode(true, forKey: .favorite) }
        }
        if isOnlyRecord { return }
        if let taken = details.item.taken {
            try fields.encode(taken.time.text, forKey: .taken)
            try fields.encode(taken.source == .photo ? "photo" : "file", forKey: .takenFrom)
        }
        try fields.encodeIfPresent(details.placeName, forKey: .place)
        if let place = details.item.place {
            var coordinates = fields.nestedContainer(keyedBy: Field.self, forKey: .coordinates)
            try coordinates.encode(place.latitude, forKey: .latitude)
            try coordinates.encode(place.longitude, forKey: .longitude)
        }
        try fields.encodeIfPresent(details.item.camera, forKey: .camera)
        switch details.preview {
        case .file(let file): try fields.encode(file.path, forKey: .preview)
        case .notAskedFor: try fields.encode("沒有要求預覽圖", forKey: .noPreview)
        case .notDownloaded: try fields.encode("檔案還在雲端硬碟，沒有下載", forKey: .noPreview)
        case .cannotOpen: try fields.encode("這台 Mac 打不開這個檔案", forKey: .noPreview)
        }
    }
}

/// The organizing rules, by the names that the settings give them.
private struct RuleFields: Encodable {
    let folderRule, screenshotsFolderRule, filenameRule, agentInstructions: String
    let renaming: Bool
    let restrictedTags: [String]

    init(_ rules: OrganizingRules) {
        folderRule = rules.folderRule
        screenshotsFolderRule = rules.screenshotsFolderRule
        filenameRule = rules.filenameRule
        agentInstructions = rules.agentInstructions
        renaming = rules.renaming
        restrictedTags = rules.restrictedTags.map(\.text)
    }
}

// MARK: - As text

extension Answer {
    static func dryRun(_ preview: OrganizingPreview) -> Answer {
        var lines = ["試算 \(preview.items.count) 張照片，什麼都還沒有動："]
        for item in preview.items {
            let isMoved = item.files.contains { $0.from != $0.to }
            var changes: [String] = []
            if let before = item.before, let after = item.after {
                changes = self.changes(from: before, to: after, new: Set(item.newTags))
            }
            for (number, file) in item.files.enumerated() where number == 0 || isMoved {
                let place = isMoved ? " → " + name(file.to) : ""
                let note = number > 0 ? "（同一張照片的檔案）" : item.isRestricted ? "（受限制）" : ""
                lines.append(name(file.from) + place + note)
            }
            lines += changes.map { "    " + $0 }
            if !isMoved, changes.isEmpty { lines.append("    沒有要改的") }
        }
        var seen = Set<TagPath>()
        let newTags = preview.items.flatMap(\.newTags).filter { seen.insert($0).inserted }
        if !newTags.isEmpty {
            lines.append("標籤清單還沒有這些新標籤，要先加上才能整理：" + newTags.map { oneLine($0.text) }.joined(separator: "、"))
        }
        if !preview.removedFolders.isEmpty {
            lines.append("搬完會空掉而移除的資料夾：" + preview.removedFolders.map(oneLine).joined(separator: "、"))
        }
        lines += preview.newSets.map { "會變成套圖：" + oneLine($0) }
        return Answer(lines)
    }

    /// What a run would change in a record.
    private static func changes(from old: RecordValues, to new: RecordValues, new newTags: Set<TagPath>) -> [String] {
        func tags(_ tags: [TagPath]) -> String {
            tags.map { $0.text + (newTags.contains($0) ? "（新標籤）" : "") }.joined(separator: "、")
        }
        let fields = [
            ("標籤", tags(old.tags), tags(new.tags)), ("標題", old.title, new.title),
            ("說明", old.description, new.description),
            ("評分", "\(old.rating)", "\(new.rating)"), ("來源", old.source, new.source),
        ]
        return fields.filter { $0.1 != $0.2 }.map { field, old, new in
            "\(field)：\(old.isEmpty ? "（沒有）" : oneLine(old)) → \(new.isEmpty ? "（沒有）" : oneLine(new))"
        }
    }

    /// Before a run moves anything, since one that is stopped from outside says nothing more.
    static func hasBegun(_ run: String) -> Answer { Answer(["開始整理，代號：\(run)"]) }

    static func run(_ report: OrganizingReport, of library: Library) -> Answer {
        guard let run = report.run else { return Answer(["照片已經是計畫要的樣子，什麼都沒有動"]) }
        var lines = ["整理好了：" + counts(of: run, without: report.left.map(\.photo))]
        lines += report.newSets.map { "變成套圖：" + oneLine($0) }
        lines.append("要復原：" + command("undo \(run.id)", in: library))
        if !report.left.isEmpty {
            lines.append("這些照片沒有整理好：")
            lines += report.left.map { left in
                let reason =
                    switch left.reason {
                    case .changed: "檢查計畫以後，它的檔案或記錄又變了"
                    case .nameTaken: "那個名稱已經有別的檔案或記錄在用"
                    case .failed: "檔案、記錄或資料夾沒辦法搬、寫或建立，例如檔案被鎖住"
                    }
                return "- \(name(left.photo))：\(reason)"
            }
        }
        return Answer(lines, end: report.left.isEmpty ? .done : .leftAPart)
    }

    static func undo(_ report: UndoReport, in library: Library) -> Answer {
        var lines: [String] = []
        if let undo = report.undo {
            lines = ["復原好了：" + summary(of: undo, without: report.left), "這次復原的代號：\(undo.id)"]
            lines.append("要取消這次復原：" + command("undo \(undo.id)", in: library))
        } else {
            lines = ["沒有復原任何東西"]
        }
        if !report.left.isEmpty {
            lines.append("這些照片沒有復原，它們或它們的記錄後來又變了，或沒辦法回到原來的地方：")
            lines += report.left.map { "- " + name($0) }
        }
        if !report.leftFolders.isEmpty {
            lines.append("這些資料夾的套圖設定沒有復原，後來又改過，或裡面的照片已經不一樣了：")
            lines += report.leftFolders.map { "- " + oneLine($0) }
        }
        return Answer(lines, end: report.left.isEmpty && report.leftFolders.isEmpty ? .done : .leftAPart)
    }

    static func marked(_ marked: MarkedFolders, asSets areSets: Bool, in library: Library) -> Answer {
        guard let change = marked.change else {
            return Answer([areSets ? "這些資料夾已經是套圖，什麼都沒有動" : "這些資料夾本來就不是套圖，什麼都沒有動"])
        }
        var lines = [
            "改好了：" + summary(of: change), "這次修改的代號：\(change.id)",
            "要復原：" + command("undo \(change.id)", in: library),
        ]
        if !marked.unsaved.isEmpty {
            lines.append("這些資料夾的 _photocase.json 還沒有寫進去，下次更新照片清單時會補寫：")
            lines += marked.unsaved.map { "- \(oneLine($0.folder))：\(text(of: $0.error))" }
        }
        return Answer(lines, end: marked.unsaved.isEmpty ? .done : .leftAPart)
    }

    /// What a change did to photos, or, where it is about nothing but sets, to how many folders.
    private static func summary(of change: LoggedChange, without left: [PhotoPath] = []) -> String {
        guard !change.sets.isEmpty, change.moves.isEmpty, change.records.isEmpty else {
            return counts(of: change, without: left)
        }
        let count = "\(change.sets.count) 個資料夾"
        if change.sets.allSatisfy(\.isSet) { return count + "設成套圖" }
        return count + (change.sets.contains(where: \.isSet) ? "改了套圖設定" : "取消套圖")
    }

    private static func counts(of change: LoggedChange, without left: [PhotoPath] = []) -> String {
        let counts = change.counts(without: left)
        return "搬移或改名 \(counts.moved) 張，改記錄 \(counts.changed) 張"
    }

    /// The last of all changes, the newest first.
    static func history(_ changes: [LoggedChange]) -> Answer {
        let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
            .dateTimeSeparator(.space).time(includingFractionalSeconds: false)
        let lines = changes.suffix(20).reversed().map { change in
            // Another program can have written the identifier too.
            oneLine("\(change.id)  \(change.time.formatted(format))  \(change.device.name)：")
                + summary(of: change)
                + (change.undoes == nil ? "" : "（復原）")
        }
        return Answer(lines.isEmpty ? ["還沒有任何修改"] : lines)
    }

    static func added(_ tags: [TagPath], _ report: TagListReport) -> Answer {
        var lines = ["加好了：" + tags.map { oneLine($0.text) }.joined(separator: "、")]
        if !report.sameNameElsewhere.isEmpty {
            lines.append("別的地方也有同樣的名稱：" + report.sameNameElsewhere.map { oneLine($0.path.text) }.joined(separator: "、"))
        }
        return Answer(lines)
    }

    static func refreshed(_ report: RefreshReport) -> Answer {
        let count = "照片清單更新好了，一共 \(report.list.items.count) 張照片和影片"
        guard !report.upToDate.unreadable.isEmpty else { return Answer([count]) }
        return Answer(
            [count, "這些檔案讀不出來，裡面的記錄這次沒有算進去："] + report.upToDate.unreadable.map { "- " + oneLine($0) },
            end: .leftAPart)
    }

    static func videos(_ videos: [CheckedVideo]) -> Answer {
        let lines = videos.map { video in
            let finding =
                switch video.finding {
                case .plays: "可以播放"
                case .needs(.container): "不能播放，轉檔只要換容器，畫面和聲音都不變"
                case .needs(.sound): "不能播放，轉檔要換容器和聲音，畫面不變"
                case .needs(.picture): "不能播放，轉檔要重新壓縮畫面，畫質會變差一點（convert 要加 --reencode）"
                case .needsConverter: "不能播放，要先裝 ffmpeg 才知道怎麼轉（brew install ffmpeg）"
                case .damaged: "檔案壞了"
                case .notDownloaded: "還沒有下載，看不出來"
                }
            return "\(name(video.video))：\(finding)"
        }
        return Answer(lines.isEmpty ? ["沒有影片"] : lines)
    }

    /// Each video with the copy that was made of it, or with why there is none.
    static func converted(_ videos: [(video: PhotoPath, copy: Result<PhotoPath, any Error>)]) -> Answer {
        var answer = Answer()
        for (video, copy) in videos {
            switch copy {
            case .success(let copy): answer.output += "轉好了：\(name(video)) → \(name(copy))\n"
            case .failure(ConversionError.noConverter):
                answer.errors += "\(name(video)) 沒有轉檔：這台 Mac 沒有 ffmpeg，先執行 brew install ffmpeg\n"
            case .failure(ConversionError.needsNewPicture):
                answer.errors += "\(text(of: ConversionError.needsNewPicture(video)))（加上 --reencode）\n"
            case .failure(let error): answer.errors += text(of: error) + "\n"
            }
        }
        if !answer.errors.isEmpty { answer.end = answer.output.isEmpty ? .refused : .leftAPart }
        return answer
    }

    static func created(_ library: Library) -> Answer {
        Answer(["圖庫建好了：\(library.folder.path)", "要設成預設圖庫：photocase use \(quoted(library.folder.path))"])
    }

    static func isDefault(_ library: Library) -> Answer { Answer(["預設圖庫是 \(library.folder.path)"]) }

    // MARK: Refusals

    static func refused(_ error: any Error) -> Answer { Answer(errors: [text(of: error)], end: .refused) }

    /// For an error in the middle of a run.
    static func brokenOff(_ error: any Error, run: String, of library: Library) -> Answer {
        let next = "做到一半停住了，已經搬好的還在新的地方。使用者同意的話，可以復原：" + command("undo \(run)", in: library)
        return Answer(errors: [text(of: error), next], end: .leftAPart)
    }

    /// For an error in the middle of an undo.
    static func brokenOff(_ error: any Error, undoOf change: String, in library: Library) -> Answer {
        let next = "復原到一半停住了。再執行一次，就會接著做完：" + command("undo \(change)", in: library)
        return Answer(errors: [text(of: error), next], end: .leftAPart)
    }

    private static func text(of error: any Error) -> String {
        if let refusal = error as? Refusal { return refusal.text }
        if let text = (error as? any LocalizedError)?.errorDescription {
            // These have a line for each photo, tag, or item that they name.
            let isList = error is PlanError || error is OpeningUndoError || error is AddingTagsError
            return isList ? text : oneLine(text)
        }
        // What is left are the errors of the system, which name a file and no more.
        let error = error as NSError
        let file = (error.userInfo[NSFilePathErrorKey] as? String) ?? (error.userInfo[NSURLErrorKey] as? URL)?.path
        if let file, (error as? CocoaError)?.code == .fileReadNoSuchFile { return oneLine("找不到「\(file)」") }
        return oneLine("系統不讓 photocase 讀寫\(file.map { "「\($0)」" } ?? "檔案")：\(error.localizedDescription)")
    }

    // MARK: Words

    private static func name(_ photo: PhotoPath) -> String { oneLine(photo.path) }

    /// A name or a text of a record cannot add a line of its own to an answer.
    private static func oneLine(_ text: String) -> String { text.inOneLine }

    private static func command(_ command: String, in library: Library) -> String {
        "photocase \(command) --library \(quoted(library.folder.path))"
    }

    /// A path as a shell takes it.
    private static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
