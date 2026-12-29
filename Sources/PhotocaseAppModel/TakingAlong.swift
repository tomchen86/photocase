import Darwin
import Foundation
import PhotocaseCore
import Synchronization

// Copying, sharing, and dragging photos (`docs/specs/selection/spec.md`). Which files are given is decided in `find` alone,
// at the moment at which they are, and nothing waits between the last look at them and that.

/// Files that the view hands to the system. All of them are on this device, and may be given now.
public struct Handover: Equatable, Sendable {
    public enum Use: Sendable {
        case copy
        /// The view opens the system's sharing, and closes it once `AppModel.handover` is nil.
        case share
        case openElsewhere
    }

    public var use: Use
    /// In the order of the grid.
    public var files: [URL]
    /// Another number each time, so that the view also does it again with the same files. A copy that is still being
    /// taken gets another one where it begins anew, and the view gives no file for the old one any more.
    public var request: Int

    public init(use: Use, files: [URL], request: Int) {
        (self.use, self.files, self.request) = (use, files, request)
    }
}

/// Which files may be given at this moment. The system asks for those of a copy or a sharing on threads of its own, while
/// the main one can be waiting for it.
public final class StillGiven: Sendable {
    private let current = Mutex<Int?>(nil)

    var request: Int? {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    /// Whether `AppModel.handover` still has this request.
    public func has(_ request: Int) -> Bool { self.request == request }
}

/// What a person drags out of the grid, until the other app has the files.
public struct DraggedPhotos: Equatable, Sendable {
    /// In the order of the grid.
    public var photos: [PhotoPath]
    /// Another number for each drag, which belongs to the library that was open then.
    public var request: Int

    public init(photos: [PhotoPath], request: Int) {
        (self.photos, self.request) = (photos, request)
    }
}

/// Why a photo is left out (SELECTION-8.1).
private enum Lack: CaseIterable {
    case notFetched, gone, notReadable

    func words(_ count: Int) -> String {
        switch self {
        case .notFetched: text("有 \(count) 張照片沒能下載，所以沒有一起帶走。請連上網路後再試一次。")
        case .gone: text("找不到 \(count) 張照片的檔案，可能是搬走、改了名，或是刪除了。")
        case .notReadable: text("有 \(count) 張照片現在讀不到，所以沒有一起帶走。")
        }
    }
}

/// What the app says of photos that did not go along, until the person goes on.
struct LeftOut {
    var text: String
    /// Those that it is about. Once one of them is hidden, it is over (SELECTION-10.1).
    var items: [PhotoItem]
    var library: OpenLibrary
}

/// Lets a few go on at a time: the system keeps a thread waiting for each file that it downloads.
@MainActor final class Places {
    static let most = 4
    private var free = most
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func take() async {
        if free > 0 { free -= 1 } else { await withCheckedContinuation { waiting.append($0) } }
    }

    func leave() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
    }
}

/// The search for the files of some photos, until each can be given, or cannot.
@MainActor final class FileSearch {
    /// Without those that were hidden since it began.
    fileprivate(set) var items: [PhotoItem]
    /// Those that were not on this device, and those of them that are by now.
    fileprivate(set) var toFetch: Set<PhotoPath> = []
    fileprivate(set) var arrived: Set<PhotoPath> = []
    fileprivate var queue: ArraySlice<PhotoItem> = []
    fileprivate var hasRefreshed = false
    fileprivate(set) var isGivenUp = false
    fileprivate let places: Places
    /// Whoever waits for a download. It ends at once where the photo is not wanted any more, also where the download goes
    /// on for somebody else.
    private var waiting: [PhotoPath: (stop: () -> Void, end: CheckedContinuation<Bool, Never>)] = [:]

    init(_ items: [PhotoItem], _ places: Places) {
        (self.items, self.places) = (items, places)
    }

    /// Whether the file is on this device then.
    fileprivate func wait(for photo: PhotoPath, _ file: URL, in downloads: Downloads) async -> Bool {
        let download = downloads.fetch(file)
        return await withCheckedContinuation { continuation in
            waiting[photo] = ({ downloads.stop(file) }, continuation)
            Task {
                let hasArrived = await download.value
                waiting.removeValue(forKey: photo)?.end.resume(returning: hasArrived)
            }
        }
    }

    private func stop(_ photo: PhotoPath) {
        guard let (stop, end) = waiting.removeValue(forKey: photo) else { return }
        stop()
        end.resume(returning: false)
    }

    func giveUp() {
        isGivenUp = true
        queue = []
        for photo in waiting.keys { stop(photo) }
    }

    fileprivate func leaveOut(_ isHidden: (PhotoItem) -> Bool) {
        let hidden = items.filter(isHidden)
        guard !hidden.isEmpty else { return }
        items.removeAll(where: isHidden)
        for photo in hidden.map(\.photo) {
            toFetch.remove(photo)
            arrived.remove(photo)
            stop(photo)
        }
    }
}

/// What a person copies, shares, or opens in another app, from the command until the system has the files.
@MainActor final class Taking {
    let use: Handover.Use
    /// The right to its folder stays until the end, also where another library is opened.
    let library: OpenLibrary
    /// The open photo, where it is for that.
    let openPhoto: PhotoPath?
    let search: FileSearch
    /// Those whose files the system has now. Nil until then.
    fileprivate(set) var given: [PhotoItem]?
    /// Whether the system takes the files of a copy for longer than a moment.
    fileprivate(set) var isSlow = false

    fileprivate init(_ use: Handover.Use, _ items: [PhotoItem], in library: OpenLibrary, openPhoto: PhotoPath?) {
        (self.use, self.library, self.openPhoto) = (use, library, openPhoto)
        search = FileSearch(items, Places())
    }
}

/// The photos of one drag, with what a drop of them lacked so far.
struct Drag {
    /// What was known of them when it began. Not the list that they are from: a drag is kept for as long as its library is
    /// open, and an iPhone and an iPad begin one with each long press.
    fileprivate let items: [PhotoPath: PhotoItem]
    /// Whether the person still drags them.
    fileprivate var isUnderWay = true
    fileprivate var isDropped = false
    fileprivate var lacks: [PhotoPath: Lack] = [:]
    /// The copies whose addresses the other app may have.
    fileprivate var lent: [PhotoPath: URL] = [:]
}

// MARK: - What a person does

extension AppModel {
    /// How many photos an iPhone and an iPad copy or share at once (SELECTION-13.1).
    private static let most = 1000
    /// Of how many photos `lend` makes copies while the drag waits for them.
    private static let mostLent = 100
    private static let longestToLend = Duration.milliseconds(500)

    /// Does what a line of the menu on a photo says, but for `showInFinder`, which the view does with its files.
    /// `finishWork` waits until `handover` is there, but not for a download.
    public func choose(_ action: FileMenuItem.Action, on photo: PhotoPath) {
        switch action {
        case .open: view(photo)
        case .showInFolder: showInFolder(photo)
        case .showInFinder: break
        case .copy: take(.copy, together(with: photo))
        case .share: take(.share, together(with: photo))
        case .openElsewhere: take(.openElsewhere, together(with: photo))
        case .makePrivate: makePrivate(together(with: photo))
        case .endPrivate: endPrivate(together(with: photo))
        case .endSet: choose(.endSet, on: Place(folderOf: photo))
        case .favorite, .unfavorite: changeHearts(of: together(with: photo), gives: action == .favorite)
        // These are about a folder.
        case .makeSet, .makeSetsInside, .endSetsInside: break
        }
    }

    /// The open photo, or those that are selected.
    func take(_ use: Handover.Use) {
        take(use, viewer.map { [$0.photo] } ?? selectedPhotos)
    }

    /// What the menu on a photo is about: all that are selected where it is one of them, and none is open, or else the
    /// photo with all that is in its stack.
    func together(with photo: PhotoPath) -> [PhotoPath] {
        if viewer != nil { return [photo] }
        return selection.contains(photo) ? selectedPhotos : gridOrder.pages(with: photo)
    }

    private func take(_ use: Handover.Use, _ photos: [PhotoPath]) {
        let items = photos.compactMap { shown?.item($0) }
        guard let open, !items.isEmpty else { return }
        endTaking()
        leftOut = nil
        if surroundings.device != .mac, items.count > Self.most {
            leftOut = LeftOut(text: text("在 iPhone 和 iPad 上，一次最多 1000 張。請分成幾次拷貝或分享。"), items: items, library: open)
        } else {
            let taking = Taking(use, items, in: open, openPhoto: viewer?.photo)
            self.taking = taking
            run {
                await self.find(taking.search) { given, lacks in
                    self.leaveOut(lacks, of: items.filter { lacks[$0.photo] != nil }, in: open)
                    if given.isEmpty { self.endTaking() } else { self.hand(given, of: taking) }
                    self.showTexts()
                }
            }
        }
        showTexts()
    }

    /// The button beside `activity` while it `offersToStop`: gives up the copy or the sharing that is being downloaded.
    public func stopDownloading() {
        giveUpTaking()
        showTexts()
    }

    /// The system has the files of `handover`, or its sharing was closed. An iPhone and an iPad take those of a copy one
    /// after another, and only while the app is awake.
    /// - Parameter count: How many of the files the system did not take.
    public func endHandover(lacking count: Int = 0) {
        guard let taking, let given = taking.given else { return }
        endTaking()
        if count > 0 {
            // Beside what it says of those that the app could not give.
            let texts = [leftOut?.text, text("有 \(count) 張照片沒能拷貝。請再拷貝一次。")]
            leftOut = LeftOut(
                text: texts.compactMap(\.self).joined(separator: "\n"), items: (leftOut?.items ?? []) + given,
                library: taking.library)
        }
        showTexts()
    }

    /// The photos that go along when a person drags this one out of the grid. None for a photo that is not there.
    public func photosToDrag(from photo: PhotoPath) -> DraggedPhotos {
        guard gridOrder.places[photo] != nil, let shown else { return DraggedPhotos(photos: [], request: 0) }
        let photos = together(with: photo)
        lastRequest += 1
        let items = photos.compactMap { photo in shown.item(photo).map { (photo, $0) } }
        drags[lastRequest] = Drag(items: Dictionary(items, uniquingKeysWith: { first, _ in first }))
        return DraggedPhotos(photos: photos, request: lastRequest)
    }

    /// The person let go of the photos. The other app can ask for them only then, and also later.
    public func endDrag(_ dragged: DraggedPhotos, wasDropped: Bool) {
        drags[dragged.request]?.isUnderWay = false
        if !wasDropped { forgetDrag(dragged.request) }
    }

    /// Lets `copy` make the copy of a photo that was dropped on another app. The view asks for each one only once it was
    /// dropped. Throws where the file cannot be given, or may not be given any more.
    /// - Parameter copy: Gets the library's own file, whose address nobody else gets. It runs on a thread of its own, and
    ///   not on one of the few that all tasks share.
    public func copyDropped(
        _ photo: PhotoPath, of dragged: DraggedPhotos, _ copy: @escaping @Sendable (URL) throws -> Void
    ) async throws {
        let file = try await fileToDrop(photo, of: dragged)
        await placesForCopies.take()
        defer { placesForCopies.leave() }
        // Of many photos that were dropped, the last ones wait for minutes, and can have been hidden since.
        guard let open, let item = drags[dragged.request]?.items[photo], !hidden(in: open)(item) else {
            throw CocoaError(.userCancelled)
        }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            DispatchQueue.global(qos: .userInitiated).async { done.resume(with: Result { try copy(file) }) }
        }
    }

    /// The library's own file of a photo that was dropped, for `copyDropped`.
    public func fileToDrop(_ photo: PhotoPath, of dragged: DraggedPhotos) async throws -> URL {
        // Those of another library are gone from `drags`.
        guard let open, let drag = drags[dragged.request], let item = drag.items[photo] else {
            throw CocoaError(.fileNoSuchFile)
        }
        if !drag.isDropped {
            drags[dragged.request]?.isDropped = true
            leftOut = nil
            showTexts()
        }
        let search = FileSearch([item], placesForDrops)
        drops[ObjectIdentifier(search)] = search
        work.begin()
        defer {
            drops[ObjectIdentifier(search)] = nil
            work.end()
        }
        var file: URL?
        await withTaskCancellationHandler {
            await find(search) { given, lacks in
                file = given.isEmpty ? nil : self.file(of: photo)
                guard let lack = lacks[photo], var drag = drags[dragged.request] else { return }
                drag.lacks[photo] = lack
                drags[dragged.request] = drag
                leaveOut(drag.lacks, of: drag.lacks.keys.compactMap { drag.items[$0] }, in: open)
                showTexts()
            }
        } onCancel: {
            Task { @MainActor in search.giveUp() }
        }
        guard let file else { throw CocoaError(.fileReadUnknown) }
        return file
    }

    /// The addresses of copies of the files, for an app on a Mac that takes nothing else. The system wants them when the drag
    /// begins, and nothing can be waited for there. Such an app would not say which photos it lacks, so there are none where
    /// one of the files is not on this device, is on another disk, or could be another one than the list tells of, and none
    /// where iCloud takes long to tell of them.
    public func lend(_ dragged: DraggedPhotos) -> [PhotoPath: URL] {
        guard surroundings.device == .mac, dragged.photos.count <= Self.mostLent, let open, let library = open.library,
            open.folder.map(isOnOwnDisk) == true, let drag = drags[dragged.request], drag.lent.isEmpty
        else { return [:] }
        let isHidden = hidden(in: open)
        let start = ContinuousClock.now
        var lent: [PhotoPath: URL] = [:]
        for photo in dragged.photos {
            guard start.duration(to: .now) < Self.longestToLend, let item = drag.items[photo], !isHidden(item),
                let file = file(of: photo),
                case let place = library.look(at: item), case .file = place, mayGive(item, place),
                let copy = lentCopies.add(file)
            else {
                lentCopies.remove(Array(lent.values))
                return [:]
            }
            lent[photo] = copy
        }
        drags[dragged.request]?.lent = lent
        return lent
    }

    /// The person has looked at the files of `notice` in the Finder, and is not told of them any more (SELECTION-14.1).
    public func endNoticeOfFiles() {
        guard notice?.files.isEmpty == false else { return }
        lentCopies.noteSeen(changedCopies)
        changedCopies = []
        showTexts()
    }

    /// Of copies that another app changed. A name could be that of a private photo.
    var noticeOfCopies: Notice? {
        guard !changedCopies.isEmpty else { return nil }
        if kept.hidesRestricted {
            return Notice(
                text: text("拖到其他 App 後改過的檔案還留著，沒有存進照片庫。關掉「隱藏私密照片」就看得到。"), offersToTryAgain: false)
        }
        return Notice(
            text: text("拖到其他 App 後改過的檔案還留著，沒有存進照片庫：\(changedCopies.map(\.lastPathComponent).sixAtMost())"),
            offersToTryAgain: false, files: changedCopies)
    }

    private func isOnOwnDisk(_ folder: URL) -> Bool {
        func disk(_ folder: URL) -> NSObject? {
            (try? folder.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
        }
        return disk(folder).map { $0 == disk(surroundings.ownFolder) } == true
    }

    /// The copies of the last start are of no use any more, unless they were changed: the apps that got their addresses
    /// have had the time to read them.
    func forgetLent() {
        run { [self] in
            changedCopies = await lentCopies.removeUnchanged().inFinderOrder(surroundings.locale) {
                $0.lastPathComponent
            }
            showTexts()
        }
    }

    /// Nothing of this drag is given any more. What was dropped, the other app may still read.
    private func forgetDrag(_ request: Int) {
        guard let drag = drags.removeValue(forKey: request), !drag.isDropped else { return }
        lentCopies.remove(Array(drag.lent.values))
    }
}

// MARK: - What goes along

extension AppModel {
    /// Finds the files that can be given now: downloads those that are not here, and refreshes the library once where one
    /// could be another file than the list tells of (VIEWER-5.1). Whoever calls it has begun some `work`.
    /// - Parameter give: Gets the photos whose files may be given at this moment, and why others cannot be. It is not
    ///   called where the search is given up.
    private func find(_ search: FileSearch, give: ([PhotoItem], [PhotoPath: Lack]) -> Void) async {
        while true {
            let found = await Self.lookForFiles(of: search.items, in: open?.library)
            if search.isGivenUp { return }
            if let open { search.leaveOut(hidden(in: open)) }

            var (given, missing, lacks) = ([PhotoItem](), [PhotoItem](), [PhotoPath: Lack]())
            var isInDoubt = false
            for item in search.items {
                switch found[item.photo] ?? .nothing {
                case .nothing: lacks[item.photo] = .gone
                case .notDownloaded:
                    // One that arrived and is not there again counts as not fetched, or the app would ask for ever.
                    if search.toFetch.contains(item.photo) {
                        lacks[item.photo] = .notFetched
                    } else {
                        missing.append(item)
                    }
                case .notReadable: lacks[item.photo] = .notReadable
                case .file(let place) where mayGive(item, place): given.append(item)
                case .file:
                    lacks[item.photo] = .notReadable
                    isInDoubt = true
                }
            }
            if !missing.isEmpty {
                // `finishWork` does not wait for the network.
                work.end()
                await fetch(missing, for: search)
                work.begin()
            } else if isInDoubt, !search.hasRefreshed {
                search.hasRefreshed = true
                await refreshOnce()
            } else {
                return give(given, lacks)
            }
            if search.isGivenUp { return }
        }
    }

    /// Whether the file in the place of a photo may leave the app, which is where it may be drawn.
    private func mayGive(_ item: PhotoItem, _ place: FileInPlace) -> Bool {
        !checksFiles || shown?.item(item.photo).map { mayDraw($0, place) } == true
    }

    private enum FoundFile: Sendable {
        case nothing, notDownloaded, notReadable
        case file(FileInPlace)
    }

    @concurrent private static func lookForFiles(
        of items: [PhotoItem], in library: Library?
    ) async -> [PhotoPath: FoundFile] {
        guard let library else { return [:] }
        let found = zip(items, library.look(at: items)).map { item, place -> (PhotoPath, FoundFile) in
            let path = library.folder.appendingPathComponent(item.photo.path, isDirectory: false).path
            return switch place {
            case .nothing: (item.photo, .nothing)
            case .notDownloaded: (item.photo, .notDownloaded)
            case .file where !FileManager.default.isReadableFile(atPath: path): (item.photo, .notReadable)
            case .file: (item.photo, .file(place))
            }
        }
        return Dictionary(found, uniquingKeysWith: { first, _ in first })
    }

    /// Returns once each of these has arrived, cannot be fetched, or is not wanted any more.
    private func fetch(_ items: [PhotoItem], for search: FileSearch) async {
        search.queue = items.filter { search.toFetch.insert($0.photo).inserted }[...]
        showTexts()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<min(Places.most, items.count) { group.addTask { await self.fetchNext(for: search) } }
        }
    }

    private func fetchNext(for search: FileSearch) async {
        await search.places.take()
        defer { search.places.leave() }
        while let photo = search.queue.popFirst()?.photo {
            // It can have been hidden while it waited.
            guard search.toFetch.contains(photo), let file = file(of: photo) else { continue }
            if await search.wait(for: photo, file, in: downloads) { search.arrived.insert(photo) }
            if search === taking?.search { showTexts() }
        }
    }

    /// Refreshes the library, and returns once no refresh is under way any more, or the library was left.
    private func refreshOnce() async {
        guard let open else { return }
        open.refresh()
        await withCheckedContinuation { refreshes.append($0) }
    }

    func goOnAfterRefresh() {
        for refresh in refreshes { refresh.resume() }
        refreshes = []
    }

    /// Tells of a photo whether it is hidden now, or could be restricted (BROWSE-29.2). Of one that is not in the list any
    /// more, that counts which was known last.
    private func hidden(in library: OpenLibrary) -> (PhotoItem) -> Bool {
        guard kept.hidesRestricted else { return { _ in false } }
        guard let shown = library.photos(hiding: true), let all = library.photos?.whileShowing else {
            return { _ in true }
        }
        let filter = PhotoFilter(hiddenTags: library.restrictedTags)
        return { shown.item($0.photo) == nil && (all.item($0.photo) != nil || !filter.matches($0)) }
    }

    /// Takes the photos that are hidden now out of all that is on its way to another app (SELECTION-10.1).
    func leaveOutWhatIsHidden() {
        guard kept.hidesRestricted else { return }
        if let leftOut, leftOut.items.contains(where: hidden(in: leftOut.library)) { self.leftOut = nil }
        if let taking {
            let isHidden = hidden(in: taking.library)
            taking.search.leaveOut(isHidden)
            if let given = taking.given, given.contains(where: isHidden) {
                let others = given.filter { !isHidden($0) }
                if taking.use == .copy, !others.isEmpty { hand(others, of: taking) } else { endTaking() }
            }
        }
        guard let open else { return }
        let isHidden = hidden(in: open)
        for search in drops.values { search.leaveOut(isHidden) }
        for (request, drag) in drags {
            drags[request]?.lacks = drag.lacks.filter { drag.items[$0.key].map(isHidden) == false }
            guard drag.isUnderWay else { continue }
            let lent = drag.lent.filter { drag.items[$0.key].map(isHidden) != false }
            lentCopies.remove(Array(lent.values))
            for photo in lent.keys { drags[request]?.lent[photo] = nil }
        }
    }

    /// Hands the files over, or those that are left of them once more.
    private func hand(_ items: [PhotoItem], of taking: Taking) {
        if taking.given == nil { taking.library.hold() }
        taking.given = items
        lastRequest += 1
        let files = items.compactMap { item in
            taking.library.folder?.appendingPathComponent(item.photo.path, isDirectory: false)
        }
        handover = Handover(use: taking.use, files: files, request: lastRequest)
        // A Mac takes only the addresses, and at once.
        guard taking.use == .copy, surroundings.device != .mac else { return }
        Task { [request = lastRequest] in
            try? await surroundings.clock.sleep(for: .milliseconds(500))
            guard handover?.request == request else { return }
            taking.isSlow = true
            showTexts()
        }
    }

    /// Nothing is handed over any more, whether the files were still looked for or the system had them.
    private func endTaking() {
        taking?.search.giveUp()
        if taking?.given != nil { taking?.library.letGo() }
        (taking, handover) = (nil, nil)
    }

    /// Gives up what is not handed over yet. What the system has, or takes, stays.
    func giveUpTaking() {
        if taking?.given == nil { endTaking() }
    }

    /// Another library is opened, and what is dropped of this one is not given any more.
    func giveUpDrops() {
        for search in drops.values { search.giveUp() }
        drops = [:]
        for (request, drag) in drags { if drag.isUnderWay { forgetDrag(request) } }
        drags = [:]
        goOnAfterRefresh()
    }

    private func leaveOut(_ lacks: [PhotoPath: Lack], of items: [PhotoItem], in library: OpenLibrary) {
        guard !lacks.isEmpty else { return }
        let texts = Lack.allCases.compactMap { lack in
            let count = lacks.values.count { $0 == lack }
            return count > 0 ? lack.words(count) : nil
        }
        leftOut = LeftOut(text: texts.joined(separator: "\n"), items: items, library: library)
    }

    /// What is downloaded to be handed over, or taken by the system. Of a drop, only the other app tells.
    var activityOfTaking: Activity? {
        guard let taking else { return nil }
        if taking.given != nil { return taking.isSlow ? Activity(text: text("正在拷貝…")) : nil }
        let (done, total) = (taking.search.arrived.count, taking.search.toFetch.count)
        guard total > 0 else { return nil }
        return Activity(
            text: text("正在下載照片：\(done)／\(total)"), progress: RefreshProgress(done: done, total: total),
            offersToStop: true)
    }
}
