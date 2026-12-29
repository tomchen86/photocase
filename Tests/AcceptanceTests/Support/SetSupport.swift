import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// MARK: - Folders that are sets

/// What a tag file, or an entry of a log, says of a folder.
struct Mark: Equatable {
    var isSet: Bool?
    var folder: String?
    var changed: String?

    init(_ isSet: Bool, _ folder: String, _ changed: Date) {
        (self.isSet, self.folder, self.changed) = (isSet, folder, stamp(changed))
    }

    /// Nil where nothing is said.
    init?(_ json: Any?) {
        guard let json = json as? [String: Any] else { return nil }
        isSet = json["is"] as? Bool
        folder = json["folder"] as? String
        changed = json["changed"] as? String
    }

    var json: [String: Any] {
        let fields: [String: Any?] = ["is": isSet, "folder": folder, "changed": changed]
        return fields.compactMapValues(\.self)
    }
}

/// What a line of a log says of folders: the mark that each gets, and the one from before.
func marks(_ line: [String: Any]?) -> [(new: Mark?, before: Mark?)] {
    (line?["pictureSets"] as? [[String: Any]] ?? []).map { (Mark($0), Mark($0["before"])) }
}

extension TestFolder {
    /// What the tag file of a folder says of the folder, or nil.
    func mark(of folder: String) -> Mark? {
        Mark(json(tagFile(in: folder))?["pictureSet"])
    }

    /// The folders of the library whose tag files say that they are sets.
    var markedFolders: Set<String> {
        Set(tagFiles.map { PhotoPath($0).folder }.filter { mark(of: $0)?.isSet == true })
    }

    /// Makes folders sets on a device, or ends that.
    @discardableResult
    func mark(_ folders: [String], asSets areSets: Bool = true, at time: Date, as device: Device = macBook) throws
        -> LoggedChange?
    {
        try library(as: device).mark(folders, asSets: areSets, at: time)
    }

    /// Lets two folders, or two files, have each other's names.
    func exchange(_ one: String, _ other: String) throws {
        try move(one, to: one + " 暫時")
        try move(other, to: one)
        try move(one + " 暫時", to: other)
    }

    /// All lines of all logs.
    var logs: [String: Data] { files(under: "_photocase/logs") }
}

// MARK: - Sets in the app

extension TestApp {
    /// The app with `漫畫/第一話` and `漫畫/第二話`, each with a page, and with `漫畫` on the screen, which has none of its own.
    static func withComics(
        _ device: Surroundings.Device = .iPad, in folder: TestFolder, tags: [TagPath] = [],
        photos: [PhotoPath: [TagPath]] = [:]
    ) async throws -> TestApp {
        let app = try TestApp(device)
        try folder.image("漫畫/第一話/1.png")
        try folder.image("漫畫/第二話/1.png", .blue)
        try folder.makeLibrary(tags: tags, photos: photos)
        try await app.add(folder)
        app.model.show(.folder("漫畫"))
        return app
    }

    /// Whether the line of a folder in the sidebar and the one above the photos say that it is a set, or neither does. Nil where
    /// they do not say the same.
    func saysSet(_ place: Place, sourceLocation: SourceLocation = #_sourceLocation) -> Bool? {
        func find(_ rows: [PlaceRow]) -> [PlaceRow] {
            rows.flatMap { ($0.place == place ? [$0] : []) + find($0.inside) }
        }
        let lines = find(model.sidebar.flatMap(\.rows)) + find(model.grid.inside)
        #expect(lines.count == 2, sourceLocation: sourceLocation)
        #expect(lines.allSatisfy { !$0.symbol.isEmpty && $0.help.contains($0.title) }, sourceLocation: sourceLocation)
        let answers = Set(lines.map { $0.symbol != "folder" }).union(lines.map { $0.help.contains("套圖") })
        return answers.count == 1 ? answers.first : nil
    }

    /// What the menu on a place offers, but for the Finder.
    func setLines(of place: Place) -> [String] {
        model.menu(on: place).map(\.title).filter { $0 != "在 Finder 中顯示" }
    }

    /// Chooses the line of the menu on a place that has these words.
    func choose(_ title: String, on place: Place, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let line = model.menu(on: place).first { $0.title == title }
        let action = try #require(line, "the menu has no \(title)", sourceLocation: sourceLocation).action
        model.choose(action, on: place)
    }

    /// The folders that the sidebar says are sets. Of those in `漫畫`, which is shown, the ones above the photos have to say
    /// the same.
    func sets(sourceLocation: SourceLocation = #_sourceLocation) -> Set<String> {
        func sets(_ rows: [PlaceRow]) -> Set<String> {
            rows.reduce(into: []) { result, row in
                result.formUnion(sets(row.inside))
                #expect((row.symbol != "folder") == row.help.contains("套圖"), sourceLocation: sourceLocation)
                if case .folder(let path) = row.place, row.symbol != "folder" { result.insert(path) }
            }
        }
        let all = sets(model.sidebar.first { $0.kind == .folders }?.rows ?? [])
        #expect(
            sets(model.grid.inside).filter { PhotoPath($0).folder == "漫畫" }
                == all.filter { PhotoPath($0).folder == "漫畫" }, sourceLocation: sourceLocation)
        return all
    }
}

/// The two lines for all folders in a folder (BROWSE-65.1).
let makeSetsInside = "將裡面的資料夾設為套圖"
let endSetsInside = "取消裡面的套圖"

extension TestFolder {
    /// The lines that the app has written into the logs, in their order.
    @MainActor func logLines(ofApp app: TestApp) throws -> [[String: Any]] {
        let id = try #require(app.own.text(deviceIdentifierFile)).trimmingCharacters(in: .whitespacesAndNewlines)
        let files = contents.filter { $0.hasPrefix("_photocase/logs/\(id)/") && $0.hasSuffix(".jsonl") }.sorted()
        return try files.flatMap { file in
            try (text(file) ?? "").split(separator: "\n").map { line in
                try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            }
        }
    }
}
