import Foundation
import Observation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// MARK: - The app

/// The app as a person drives it, without its views, with a place of its own for what it keeps on the device.
@MainActor final class TestApp {
    let device: Surroundings.Device
    /// The app's own folder.
    let own: TestFolder
    let access = TestFolderAccess()
    let drive: AppDrive
    let downloads: TestDownloads
    let clock = TestClock()
    private(set) var model: AppModel
    private let now: Date
    /// Whether the window has the layout of an iPhone that is held upright.
    private(set) var isNarrow: Bool

    /// An iPad refreshes only when it is asked to, and a Mac also watches the files.
    init(_ device: Surroundings.Device = .iPad, now: Date = Date()) throws {
        (self.device, self.now, isNarrow) = (device, now, device == .iPhone)
        own = try TestFolder()
        drive = AppDrive()
        downloads = TestDownloads(from: drive)
        model = Self.model(device, own, access, downloads, clock, now)
        setNarrow(isNarrow)
    }

    /// Gives the window another width.
    func setNarrow(_ isNarrow: Bool) {
        self.isNarrow = isNarrow
        model.fit(width: isNarrow ? 402 : 1000, isCompact: isNarrow)
    }

    private static func model(
        _ device: Surroundings.Device, _ own: TestFolder, _ access: TestFolderAccess, _ downloads: TestDownloads,
        _ clock: TestClock, _ now: Date
    ) -> AppModel {
        AppModel(
            Surroundings(
                device: device, deviceName: "Test", ownFolder: own.url, folderAccess: access,
                cloudDrive: downloads.drive, photoDownloads: downloads, clock: clock,
                locale: Locale(identifier: "zh-Hant-TW"), now: { now }))
    }

    /// Quits the app and starts it again, without waiting for what it then does.
    func startAgain() {
        model = Self.model(device, own, access, downloads, clock, now)
        setNarrow(isNarrow)
        model.start()
    }

    /// Quits the app, starts it again, and waits until it has refreshed the library.
    func restart() async {
        await model.finishWork()
        startAgain()
        await model.finishWork()
    }

    // MARK: What a person does

    /// Chooses a folder, agrees where the app asks, and waits for the photos.
    func add(_ folder: TestFolder) async throws {
        model.choose(folder.url)
        await model.finishWork()
        guard model.question != nil else { return }
        model.answer(agree: true)
        await model.finishWork()
    }

    /// Presses a library in the list, and waits for its photos.
    func open(_ name: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        model.open(try entry(name, sourceLocation: sourceLocation).id)
        await model.finishWork()
    }

    func refresh() async {
        model.perform(.refresh)
        await model.finishWork()
    }

    func perform(_ command: Command) async {
        model.perform(command)
        await model.finishWork()
    }

    func comeToFront() async {
        model.comeToFront()
        await model.finishWork()
    }

    /// Goes from wherever it is to one of the five sizes.
    func setSize(_ size: Int) {
        for _ in 0..<5 { model.perform(.smaller) }
        for _ in 0..<size { model.perform(.larger) }
    }

    /// Opens the settings and waits until they are there.
    func openSettings(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        await perform(.settings)
        try #require(model.settings != nil, "the settings are not open", sourceLocation: sourceLocation)
    }

    func saveSettings() async {
        model.saveSettings()
        await model.finishWork()
    }

    /// Opens a photo of the grid, as a double click does.
    @discardableResult func view(
        _ photo: PhotoPath, sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Viewer {
        model.view(photo)
        let viewer = try viewer(sourceLocation: sourceLocation)
        #expect(viewer.photo == photo, sourceLocation: sourceLocation)
        return viewer
    }

    // MARK: What is on the screen

    func viewer(sourceLocation: SourceLocation = #_sourceLocation) throws -> Viewer {
        try #require(model.viewer, "no photo is open", sourceLocation: sourceLocation)
    }

    /// The path of the photo that is open.
    var viewed: String? { model.viewer?.photo.path }

    /// How the open photo is drawn, once somebody has looked at its file.
    func drawing(sourceLocation: SourceLocation = #_sourceLocation) async throws -> PhotoDrawing {
        let photo = try viewer(sourceLocation: sourceLocation).photo
        _ = try await wait { model.drawing(of: photo).map { $0.kind != .waiting } ?? false }
        return try #require(model.drawing(of: photo), "\(photo) is not drawn", sourceLocation: sourceLocation)
    }

    /// The text of the problem that stands in the place of the open photo.
    func problem(sourceLocation: SourceLocation = #_sourceLocation) async throws -> PhotoDrawing.Problem {
        let drawing = try await drawing(sourceLocation: sourceLocation)
        guard case .problem(let problem) = drawing.kind else {
            throw UnexpectedDrawing(kind: drawing.kind)
        }
        return problem
    }

    struct UnexpectedDrawing: Error {
        var kind: PhotoDrawing.Kind
    }

    /// Opens or closes the details with ⌘I, and gives what they say then.
    func details(sourceLocation: SourceLocation = #_sourceLocation) throws -> [DetailRow.Kind: DetailRow] {
        if try viewer(sourceLocation: sourceLocation).details == nil { model.perform(.details) }
        let rows = try #require(model.viewer?.details, "the details are closed", sourceLocation: sourceLocation)
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.kind, $0) })
    }

    /// The photos in the grid, in order. Empty while the main part shows something else.
    var photos: [String] { Screen(model).photos }

    /// The labels of the sections of the grid, such as `2026年 3 張`. Nil is a section without one.
    var labels: [String?] {
        model.grid.sections.map { section in section.label.map { "\($0.date) \($0.count)" } }
    }

    /// The libraries of the list by name, the open one with `*`, and one that cannot be opened with `?`.
    var libraries: [String] {
        model.libraries.map { "\($0.isOpen ? "*" : "")\($0.name)\($0.isMissing ? "?" : "")" }
    }

    func entry(_ name: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> LibraryEntry {
        try #require(
            model.libraries.first { $0.name == name }, "\(name) is not in the list", sourceLocation: sourceLocation)
    }

    /// The lines of a section of the sidebar, as `outline` writes them.
    func lines(_ kind: SidebarSection.Kind) -> [String] {
        outline(model.sidebar.first { $0.kind == kind }?.rows ?? [])
    }

    /// The cards of a section of `選集`, such as `地點 2 個標籤`, each with the photo that is its picture after a `:`.
    func cards(_ kind: SidebarSection.Kind) -> [String] {
        (model.collections.first { $0.kind == kind }?.rows ?? []).map { row in
            let detail = row.detail.map { " (\($0))" } ?? ""
            return "\(row.title)\(detail) \(row.cardText ?? "?")\(row.cover.map { " : \($0.photo.path)" } ?? "")"
        }
    }

    /// The line of the sidebar, of All Tags, or above the photos that leads to a place.
    func row(_ place: Place) -> PlaceRow? {
        func find(_ rows: [PlaceRow]) -> PlaceRow? {
            rows.lazy.compactMap { $0.place == place ? $0 : find($0.inside) }.first
        }
        return find(model.sidebar.flatMap(\.rows)) ?? find(model.allTags) ?? find(model.grid.inside)
    }

    /// Waits until something holds on the screen, and returns whether it does. Time goes on meanwhile, ten times as fast
    /// as on a clock. The limit is far above what the app needs, and counts turns, not the time: a machine that stands
    /// still for half a minute, as GitHub's did, must not use it up.
    /// - Parameter time: What passes for the app at each look. Zero where the app gives up after a time.
    func wait(
        seconds: Double = 60, passing time: Duration = .milliseconds(200), until condition: () -> Bool
    ) async throws -> Bool {
        for _ in 0..<Int(seconds * 50) {
            if condition() { return true }
            clock.advance(by: time)
            try await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }
}

/// What the drive is asked about in the middle of an update and at the end of a refresh. The core has read the rules and
/// the photos by the end.
let duringTheUpdate = "/_photocase.json"
let endOfTheRefresh = "/_photocase/cache/photo-list-"

extension TestApp {
    /// Lets the drive hold the core, does something that needs the library, and waits until the core is held. No time
    /// passes for the app.
    func hold(_ part: String, _ start: () -> Void, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        drive.hold(part)
        start()
        for _ in 0..<6000 where !drive.isHolding { try await Task.sleep(for: .milliseconds(10)) }
        try #require(drive.isHolding, "the app does not look at the library", sourceLocation: sourceLocation)
    }

    func letGo() async {
        drive.letGo()
        await model.finishWork()
    }
}

/// The lines with their numbers, such as `京都 (地點) 2`. A line inside another has two spaces before it.
func outline(_ rows: [PlaceRow]) -> [String] {
    rows.flatMap { row in
        let detail = row.detail.map { " (\($0))" } ?? ""
        let count = row.count.map { " \($0)" } ?? ""
        return [row.title + detail + count] + outline(row.inside).map { "  " + $0 }
    }
}

/// Everything that is on the screen at a moment.
@MainActor struct Screen {
    var main: MainArea
    var libraries: [LibraryEntry]
    var sidebar: [SidebarSection]
    var collections: [SidebarSection]
    var places: [Place]
    /// Of each place on the way back too: a swipe shows the one below.
    var grids: [Grid]
    var marked: [PhotoPath?]
    var selection: Set<PhotoPath>
    var selectionText: String?
    var handover: Handover?
    var allTags: [PlaceRow]
    var filters: Filters
    var settings: SettingsScreen?
    var activity: Activity?
    var notice: Notice?
    var question: Question?
    var viewer: Viewer?
    var viewedPhotos: [PhotoPath]
    /// The open photo, and those that a swipe shows beside it.
    var drawings: [PhotoDrawing]
    var hasSound: Bool

    init(_ model: AppModel) {
        main = model.main
        libraries = model.libraries
        sidebar = model.sidebar
        collections = model.collections
        places = model.places
        grids = model.grids
        marked = [model.selected, model.inView?.photo]
        selection = model.selection
        selectionText = model.selectionText
        handover = model.handover
        allTags = model.allTags
        filters = Filters(model)
        settings = model.settings
        activity = model.activity
        notice = model.notice
        question = model.question
        viewer = model.viewer
        viewedPhotos = model.viewedPhotos
        drawings = [viewer?.photo, viewer?.previous, viewer?.next].compactMap { $0.flatMap(model.drawing) }
        hasSound = model.hasSound
    }

    var photos: [String] {
        main == .photos ? grids.last?.sections.flatMap(\.items).map(\.photo.path) ?? [] : []
    }

    /// The number beside All Photos.
    var count: Int? {
        sidebar.flatMap(\.rows).first { $0.place == .allPhotos }?.count
    }

    /// Whether anything but the settings, which name every tag, has a text in it.
    func names(_ text: String) -> Bool {
        let shown = (main, sidebar, collections, places, grids, marked, allTags, filters, activity, notice, question)
        return "\((shown, viewer, viewedPhotos, drawings, selection, handover))".contains(text)
    }
}

/// Keeps every state of the screen from its beginning on, also one that is there only for a moment.
@MainActor final class ScreenLog {
    private(set) var screens: [Screen] = []
    private let model: AppModel

    init(_ model: AppModel) {
        self.model = model
        look()
    }

    private func look() {
        withObservationTracking {
            screens.append(Screen(model))
        } onChange: { [weak self] in
            // It is called before the value changes.
            Task { @MainActor in self?.look() }
        }
    }
}

/// Asks for a thumbnail as a view does: again whenever the model tells that the answer changes.
@MainActor final class DrawnCell {
    private(set) var cell: Cell?
    private let model: AppModel
    private let photo: PhotoPath

    init(_ model: AppModel, _ photo: PhotoPath) {
        (self.model, self.photo) = (model, photo)
        draw()
    }

    private func draw() {
        withObservationTracking {
            cell = model.cell(of: photo)
        } onChange: { [weak self] in
            Task { @MainActor in self?.draw() }
        }
    }
}

// MARK: - What is around the app

/// The system's access to folders: it knows them again, also where a test moved them and the system can tell.
final class TestFolderAccess: FolderAccess, @unchecked Sendable {
    private let lock = NSLock()
    private var folders: [String: URL] = [:]
    private var shares: Set<String> = []

    func save(_ folder: URL) throws -> Data {
        let id = UUID().uuidString
        lock.withLock { folders[id] = folder }
        return Data(id.utf8)
    }

    func open(_ saved: Data) throws -> URL {
        let folder = lock.withLock { folders[String(decoding: saved, as: UTF8.self)] }
        guard let folder, FileManager.default.fileExists(atPath: folder.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return folder
    }

    func close(_ folder: URL) {}

    func isOnNetworkShare(_ folder: URL) -> Bool {
        lock.withLock { shares.contains(folder.standardizedFileURL.path) }
    }

    /// Lets the system find a folder that was moved.
    func follow(_ folder: TestFolder, to moved: TestFolder) {
        lock.withLock {
            for (id, url) in folders where url.standardizedFileURL.path == folder.url.standardizedFileURL.path {
                folders[id] = moved.url
            }
        }
    }

    /// Puts a folder on a network share.
    func share(_ folder: TestFolder) {
        lock.withLock { _ = shares.insert(folder.url.standardizedFileURL.path) }
    }
}

/// Stands in for the cloud drives of every library. Files are named by a part of their path. A test can let it hold the
/// core, as a drive does that does not answer.
final class AppDrive: CloudDrive, @unchecked Sendable {
    private let condition = NSCondition()
    private var missing: Set<String> = []
    private var held: String?
    private var waiting = 0
    private var keeps = false
    private var unread: String?
    private var failures: [String: any Error] = [:]
    private var asked = false
    private var questions: [String] = []

    /// Marks files as in the cloud and not downloaded, instead of those before.
    func setNotDownloaded(_ files: Set<String>) {
        condition.withLock { missing = files }
    }

    /// The file is on this device now.
    func bring(_ file: String) {
        condition.withLock { missing = missing.filter { !file.contains($0) } }
    }

    /// Does not answer any more when it is asked about the other versions of files with this in their path, until
    /// `letGo` or until it holds others.
    func hold(_ part: String) {
        condition.withLock {
            held = part
            condition.broadcast()
        }
    }

    /// Does not say either whether such a file is downloaded: a photo stays unread until `letGo`, or until this holds another
    /// one. Nil holds none. The photo needs a record: the update looks into one that has none, and would be held too.
    func hold(reading file: String?) {
        condition.withLock {
            unread = file
            condition.broadcast()
        }
    }

    /// Goes on to hold those that wait now, until `letGo`, and answers all others.
    func holdNoOther() {
        condition.withLock {
            held = nil
            keeps = true
        }
    }

    func letGo() {
        condition.withLock {
            (held, unread) = (nil, nil)
            keeps = false
            condition.broadcast()
        }
    }

    /// Fails whenever it is asked about the other versions of such a file, however often the app looks.
    func fail(_ part: String, _ error: any Error) {
        condition.withLock { failures[part] = error }
    }

    func stopFailing() {
        condition.withLock { failures = [:] }
    }

    /// Whether the core waits for an answer now.
    var isHolding: Bool {
        condition.withLock { waiting > 0 }
    }

    /// How often the core asked about the other versions of such a file.
    func count(of part: String) -> Int {
        condition.withLock { questions.count { $0.contains(part) } }
    }

    var wasAskedOnTheMainThread: Bool {
        condition.withLock { asked }
    }

    func isDownloaded(_ file: URL) -> Bool {
        noteThread()
        let isOnMain = Thread.isMainThread
        return condition.withLock {
            let limit = Date(timeIntervalSinceNow: 60)
            while !isOnMain, unread.map(file.path.hasSuffix) ?? false {
                waiting += 1
                defer { waiting -= 1 }
                guard condition.wait(until: limit) else { break }
            }
            return !missing.contains(where: file.path.contains)
        }
    }

    func otherVersions(of file: URL) throws -> [FileVersion] {
        noteThread()
        let failure = condition.withLock { () -> (any Error)? in
            questions.append(file.path)
            // A test that failed does not let go.
            let limit = Date(timeIntervalSinceNow: 60)
            var isWaiting = false
            while held.map(file.path.contains) ?? false || isWaiting && keeps {
                isWaiting = true
                waiting += 1
                defer { waiting -= 1 }
                guard condition.wait(until: limit) else { break }
            }
            return failures.first { file.path.contains($0.key) }?.value
        }
        if let failure { throw failure }
        return []
    }

    func remove(_ versions: [FileVersion], of file: URL) throws {}

    private func noteThread() {
        guard Thread.isMainThread else { return }
        condition.withLock { asked = true }
    }
}

/// The downloads of a drive. Each goes on until a test ends it, or the app stops it.
final class TestDownloads: PhotoDownloads, @unchecked Sendable {
    let drive: AppDrive
    private let lock = NSLock()
    private var waiting: [UUID: (file: String, continuation: CheckedContinuation<Void, any Error>)] = [:]
    private var stopped: Set<UUID> = []
    private var files: [String] = []

    init(from drive: AppDrive) { self.drive = drive }

    /// The names of the files that were asked for, one after another.
    var asked: [String] { lock.withLock { files } }

    /// The names of those that are on their way now.
    var underWay: [String] { lock.withLock { waiting.values.map(\.file).sorted() } }

    /// Every file that is on its way is on this device now.
    func arrive() {
        for download in takeAll() {
            drive.bring("/" + download.file)
            download.continuation.resume()
        }
    }

    /// The drive cannot fetch any of them.
    func fail() {
        for download in takeAll() { download.continuation.resume(throwing: CocoaError(.ubiquitousFileUnavailable)) }
    }

    private func takeAll() -> [(file: String, continuation: CheckedContinuation<Void, any Error>)] {
        lock.withLock {
            defer { waiting = [:] }
            return Array(waiting.values)
        }
    }

    func download(_ photo: URL) async throws {
        let (id, name) = (UUID(), photo.lastPathComponent)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isStopped = lock.withLock {
                    files.append(name)
                    if stopped.remove(id) != nil { return true }
                    waiting[id] = (name, continuation)
                    return false
                }
                if isStopped { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            let download = lock.withLock {
                let download = waiting.removeValue(forKey: id)
                if download == nil { stopped.insert(id) }
                return download
            }
            download?.continuation.resume(throwing: CancellationError())
        }
    }
}

/// A clock that goes on only when a test says so.
final class TestClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var time = Duration.zero

        func advanced(by duration: Duration) -> Instant { Instant(time: time + duration) }
        func duration(to other: Instant) -> Duration { other.time - time }
        static func < (one: Instant, other: Instant) -> Bool { one.time < other.time }
    }

    private struct Sleeper {
        var deadline: Instant
        var continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var current = Instant()
    private var sleepers: [UUID: Sleeper] = [:]
    private var cancelled: Set<UUID> = []

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let result = lock.withLock { () -> Result<Void, any Error>? in
                    if cancelled.remove(id) != nil { return .failure(CancellationError()) }
                    if deadline <= current { return .success(()) }
                    sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return nil
                }
                if let result { continuation.resume(with: result) }
            }
        } onCancel: {
            let sleeper = lock.withLock { () -> Sleeper? in
                if let sleeper = sleepers.removeValue(forKey: id) { return sleeper }
                cancelled.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) {
        let woken = lock.withLock { () -> [Sleeper] in
            current = current.advanced(by: duration)
            let due = sleepers.filter { $0.value.deadline <= current }
            for id in due.keys { sleepers[id] = nil }
            return due.values.sorted { $0.deadline < $1.deadline }
        }
        for sleeper in woken { sleeper.continuation.resume() }
    }
}

// MARK: - Libraries for the app

extension TestFolder {
    /// Makes the folder a library with settings and a tag list, as another device left it, and gives its photos tags.
    func makeLibrary(
        tags: [TagPath] = [], categories: [TagPath] = [], restricted: [TagPath] = [], pins: [TagPath] = [],
        photos: [PhotoPath: [TagPath]] = [:]
    ) throws {
        try write("{}", to: settingsFile)
        var library = try library(as: macBook)
        var list = try makeTagList(tags: tags, categories: categories)
        try list.setPins(pins)
        try library.save(list, at: at("08:00"))
        if !restricted.isEmpty { try library.restrict(restricted, at: at("08:10")) }
        for (photo, tags) in photos.sorted(by: { $0.key.path < $1.key.path }) {
            try library.set(photo, at: at("08:20")) { $0.tags = tags }
        }
        // The drive is asked about a tag file only where there is one.
        if text(tagFile()) == nil { try writeTagFile([]) }
    }

    /// A photo that states when it was taken, such as `2026:08:14 23:30:05`.
    func photo(_ path: String, taken: String, _ color: TestColor = .red) throws {
        try image(path, color, stating: Stated(original: taken))
    }
}

/// Holds a file of a library as another program does that is writing it, until `letGo`.
final class HeldFile: @unchecked Sendable {
    private let done = DispatchSemaphore(value: 0)

    /// Returns once the file is held. With `othersCanRead`, only who wants to change it waits.
    init(_ file: URL, othersCanRead: Bool = false) async {
        await withCheckedContinuation { (held: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async { [done] in
                var isHeld = false
                let hold = { (_: URL) in
                    isHeld = true
                    held.resume()
                    _ = done.wait(timeout: .now() + 25)
                }
                if othersCanRead {
                    NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: nil, byAccessor: hold)
                } else {
                    NSFileCoordinator().coordinate(writingItemAt: file, options: [], error: nil, byAccessor: hold)
                }
                if !isHeld {
                    Issue.record("the file is not held")
                    held.resume()
                }
            }
        }
    }

    func letGo() {
        done.signal()
    }
}
