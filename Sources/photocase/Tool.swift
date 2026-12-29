import Foundation
import PhotocaseCore
import Synchronization
import SystemConfiguration

/// Reads a call, has the core do it, and gives what to print (ADR-0002).
struct Tool {
    /// What is this Mac's own: which library is the default one, and which device the tool is.
    private let support: URL
    /// What can be made again: previews, and the names of places.
    private let caches: URL

    init() {
        func folder(_ directory: FileManager.SearchPathDirectory) -> URL {
            FileManager.default.urls(for: directory, in: .userDomainMask)[0]
                .appendingPathComponent("photocase", isDirectory: true)
        }
        support = folder(.applicationSupportDirectory)
        caches = folder(.cachesDirectory)
    }

    func answer(to arguments: [String]) async -> Answer {
        if arguments.isEmpty || arguments.contains("--help") { return Answer([help]) }
        if arguments == ["--version"] { return Answer([Photocase.version]) }
        do {
            return try await answer(to: Arguments(arguments))
        } catch {
            return .refused(error)
        }
    }

    private func answer(to call: Arguments) async throws -> Answer {
        let names = call.names
        let restricted: RestrictedPhotos = call.has(.restricted) ? .everything : .placesOnly
        switch call.command {
        case .create:
            return .created(try .create(in: URL(fileURLWithPath: names[0]), from: template(call[.template] ?? "")))
        case .use:
            let library = try open(URL(fileURLWithPath: names[0]).standardizedFileURL)
            try Data(library.folder.path.utf8).write(to: defaultLibrary, options: .atomic)
            return .isDefault(library)
        default: break
        }

        let limit = try call.limit()
        var library = try open(call[.library].map { URL(fileURLWithPath: $0) } ?? defaultFolder())
        switch call.command {
        case .create, .use: preconditionFailure()
        case .list:
            let path = names.first.map(folderPath)
            let part: LibraryPart =
                call.has(.untagged) ? .untagged(in: path ?? "") : path.map { .path($0) } ?? .unfiled
            let listing = try await library.list(
                part, first: limit, restricted: restricted, previews: !call.has(.noPreviews),
                places: call.has(.noPlaces) ? nil : AppleMaps(), cache: caches)
            return try .listing(listing, of: library, isLimited: limit != nil)
        case .show:
            let items = try await library.list(.path(names[0]), restricted: restricted, previews: false, cache: caches)
            guard let item = items.first, item.photo == PhotoPath(names[0]) else {
                throw RecordsError.notAPhoto(PhotoPath(names[0]))
            }
            return try .record(of: item)
        case .apply:
            guard let plan = try? Data(contentsOf: URL(fileURLWithPath: names[0])) else {
                throw Refusal("讀不到計畫檔「\(names[0])」")
            }
            if call.has(.dryRun) { return .dryRun(try await library.dryRun(of: plan, restricted: restricted)) }
            let begun = Mutex<String?>(nil)
            do {
                let report = try await library.organize(
                    by: plan, restricted: restricted,
                    onLogged: { run in
                        begun.withLock { $0 = run }
                        Answer.hasBegun(run).print()
                    })
                return .run(report, of: library)
            } catch {
                guard let run = begun.withLock({ $0 }) else { throw error }
                return .brokenOff(error, run: run, of: library)
            }
        case .undo:
            let hasBegun = Mutex(false)
            do {
                let report = try library.undo(names[0], restricted: restricted) { step in
                    // An undo that cannot be logged is refused, and has changed nothing.
                    if step != .log { hasBegun.withLock { $0 = true } }
                }
                return .undo(report, in: library)
            } catch  where hasBegun.withLock({ $0 }) {
                return .brokenOff(error, undoOf: names[0], in: library)
            }
        case .history: return .history(try library.loggedChanges())
        case .addTags:
            var tagList = library.tagList
            let tags = names.map { TagPath($0) }
            let report = try tagList.addTags(tags)
            try library.save(tagList)
            return .added(tags, report)
        case .markSets, .unmarkSets:
            let areSets = call.command == .markSets
            let marked = try library.mark(names.map(folderPath), asSets: areSets, refusing: true)
            return .marked(marked, asSets: areSets, in: library)
        case .refresh: return .refreshed(try await library.refresh())
        case .videos:
            return .videos(try await library.checkVideos(in: names.first.map(folderPath) ?? "", with: FFmpeg()))
        case .convert:
            var videos: [(PhotoPath, Result<PhotoPath, any Error>)] = []
            for video in names.map({ PhotoPath($0) }) {
                do {
                    let copy = try await library.convert(video, newPicture: call.has(.reencode), with: FFmpeg())
                    videos.append((video, .success(copy)))
                } catch {
                    videos.append((video, .failure(error)))
                }
            }
            return .converted(videos)
        }
    }

    /// A shell completes the name of a folder with a slash.
    private func folderPath(_ text: String) -> String { text.hasSuffix("/") ? String(text.dropLast()) : text }

    private func template(_ text: String) throws -> Template {
        if let template = Template.builtIn.first(where: { $0.name == text }) { return template }
        guard FileManager.default.fileExists(atPath: text) else { throw LibraryError.noTemplate(named: text) }
        return try Template(contentsOf: URL(fileURLWithPath: text))
    }

    // MARK: - The library

    private var defaultLibrary: URL { support.appendingPathComponent("library", isDirectory: false) }

    private func defaultFolder() throws -> URL {
        guard let data = try? Data(contentsOf: defaultLibrary) else {
            throw Refusal("沒有說是哪個圖庫：用 --library 寫圖庫的資料夾，或先用 photocase use <資料夾> 設定預設圖庫")
        }
        return URL(fileURLWithPath: String(decoding: data, as: UTF8.self), isDirectory: true)
    }

    /// Opens a library, and refuses a folder without the files that say what the library restricts: until a drive has brought
    /// them, it looks like a library that restricts nothing (ORGANIZE-27.1).
    private func open(_ folder: URL) throws -> Library {
        let name = SCDynamicStoreCopyComputerName(nil, nil).map { $0 as String } ?? "Mac"
        let library = try Library.open(folder, as: .ofInstall(keptIn: support, name: name.isEmpty ? "Mac" : name))
        let missing = library.missingFiles
        guard missing.isEmpty else {
            let files = missing.joined(separator: " 和 ")
            throw Refusal(
                "「\(folder.path)」不是完整的圖庫，少了 \(files)。雲端硬碟可能還沒把它們抓下來"
                    + (missing.count > 1 ? "。這裡如果還不是圖庫，用 photocase create 建立" : ""))
        }
        return library
    }
}
