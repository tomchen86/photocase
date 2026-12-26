import Foundation
import PhotocaseCore

/// The library that is open: what the app knows of it, and the work that goes on in its files.
///
/// Whatever takes time runs away from the main actor, and what it found is taken here. Each opening has an object of its
/// own, and the app shows only the one that it holds: what ends late in another one reaches nobody (BROWSE-25.1). Of
/// one opening, a refresh that began before a save ended is dropped (`isOutOfDate`).
@MainActor final class OpenLibrary {
    enum Event {
        /// Something else is to be shown.
        case changed
        /// Only `activity` and `isRefreshing` can have changed.
        case progressed
        /// A refresh has ended, and something else is to be shown.
        case refreshed
        /// The library was left, and nothing is under way any more in this folder.
        case closed(URL)
    }

    let id: KeptLibrary.ID
    /// Nil until the library could be opened, and once its folder is gone.
    private(set) var library: Library?
    private(set) var photos: PhotosToShow?
    private(set) var files = CellFileTable()
    private(set) var settings: SettingsEditing?
    /// What was wrong with the last opening or refresh.
    private(set) var problem: Problem?
    /// Why the settings could not be opened.
    private(set) var settingsProblem: Problem?
    /// The files that the last refresh could not read.
    private(set) var unreadable: [String] = []

    private(set) var isSaving = false
    private(set) var isSaveSlow = false
    private(set) var isRefreshSlow = false
    private(set) var progress: RefreshProgress?

    private let surroundings: Surroundings
    private let work: Work
    private let tell: (OpenLibrary, Event) -> Void
    /// Is told where the folder is before the library is opened there.
    private let noteFolder: @MainActor (URL) async -> Void

    /// What finds the folder again.
    private(set) var access: Data
    /// The folder that the system lets the app into, until it is closed.
    var folder: URL? { found?.url }
    private var found: FoundFolder?
    private var isOnNetworkShare: Bool { found?.isOnNetworkShare ?? false }
    /// The file without which a person wants to open the library, until it was opened.
    private var agreed: [String] = []
    private var known: KnownPhotos?
    /// The files of `known`, which get to `files` together with the photos.
    private var knownFiles = CellFileTable()
    /// What the last save restricted, or tried to, until a refresh that began after it succeeds (BROWSE-32.1).
    private var restrictedBySave: [TagPath] = []

    private var isLeft = false
    /// How much is under way in the library's folder.
    private var running = 0

    init(
        _ kept: KeptLibrary, _ surroundings: Surroundings, _ work: Work,
        noteFolder: @escaping @MainActor (URL) async -> Void, tell: @escaping (OpenLibrary, Event) -> Void
    ) {
        (id, access) = (kept.id, kept.access)
        (self.surroundings, self.work, self.noteFolder, self.tell) = (surroundings, work, noteFolder, tell)
    }

    /// Whether it cannot be opened, whatever the switch for restricted photos says. A share that lists nothing yet is
    /// still being read.
    var isMissing: Bool {
        if case .listsNothing = problem { return false }
        return known == nil && problem != nil
    }

    /// Whether it cannot be opened only since one of its two files is not there.
    var lacksOneFile: Bool { library == nil && missingFile != nil }

    private var missingFile: String? {
        if case .failed(LibraryError.missing(let file)) = problem { file } else { nil }
    }

    var restrictedTags: [TagPath] { known?.restrictedTags ?? [] }

    // MARK: - What a person does

    /// Another library is opened. A save goes on until its end.
    func leave() {
        isLeft = true
        refreshing?.cancel()
        waiting?.cancel()
        closeFolder()
    }

    func comeToFront() {
        let hearsOfChanges = surroundings.device == .mac && !isOnNetworkShare
        if hearsOfChanges, problem == nil, library != nil { lookForTheFolder() } else { refresh() }
    }

    func hidingWasTurnedOn() {
        if surroundings.device != .mac || isOnNetworkShare { refresh() }
    }

    /// Does the save once more that failed, or else refreshes.
    func tryAgain() {
        if settings?.problem != nil { save() } else { refresh() }
    }

    /// Opens the library without the file that it lacks (BROWSE-38.2).
    func openWithoutFile() {
        guard lacksOneFile, let missingFile else { return }
        agreed = [missingFile]
        refresh()
    }

    // MARK: - Work

    private func begin() {
        running += 1
        work.begin()
    }

    private func end() {
        running -= 1
        closeFolder()
        work.end()
    }

    /// Runs a piece of work that `Work.finish` waits for.
    private func run(_ body: @escaping @MainActor () async -> Void) {
        begin()
        Task {
            await body()
            end()
        }
    }

    /// Gives back the right to the folder of a library that was left, once nothing is under way there.
    private func closeFolder() {
        guard isLeft, running == 0, let folder else { return }
        surroundings.folderAccess.close(folder)
        found = nil
        tell(self, .closed(folder))
    }

    /// Looks where the folder is now, and keeps the right to it instead of the one before. Throws where it is gone.
    private func findFolder() async throws -> URL {
        let found = try await FoundFolder.find(access, surroundings.folderAccess)
        if let folder { surroundings.folderAccess.close(folder) }
        self.found = found
        // What one that was left finds can be older than what the list says.
        if !isLeft { await noteFolder(found.url) }
        return found.url
    }

    private func isOpen(at folder: URL) -> Bool {
        library?.folder.path == folder.path
    }

    /// The files that the library can lack when it is opened anew: those that a person agreed to, for as long as it did
    /// not have them (BROWSE-38.2). What an open library lacks, it knows itself, and the core refuses to work in it.
    private var canLack: [String] { library?.filesNotHad ?? agreed }

    /// The library where its folder is now: the open one, unless the folder was moved.
    private func findLibrary() async throws -> Library {
        let folder = try await findFolder()
        if let library, isOpen(at: folder) { return library }
        return try await Self.open(folder, without: canLack, surroundings).library
    }

    /// What is wrong after an error of the core, which names one of the two files also where both are gone.
    private func problem(_ error: any Error) -> Problem {
        switch error {
        case LibraryError.missing:
            return found?.problem ?? Problem(error)
        // The system says the same of a folder in it that went just now.
        case let error as CocoaError
        where error.code == .fileReadNoSuchFile && (error.filePath ?? error.url?.path) == folder?.path:
            return .folderNotFound
        default:
            return Problem(error)
        }
    }

    private func note(_ problem: Problem) {
        self.problem = problem
        if isOnNetworkShare, problem.isPartNotListed { refresh(after: .seconds(5)) }
    }

    /// The Mac came to the front. Where all is as before, there is nothing to do: a Mac hears of every other change.
    private func lookForTheFolder() {
        run { [self] in
            if let folder = try? await findFolder(), isOpen(at: folder) { return }
            if !isLeft { refresh() }
        }
    }

    // MARK: - Which photos are shown

    private var version = 0
    private var shownVersion = 0

    /// Makes what is shown from `known`, which has just changed. Returns once `photos` has that change, or a later one.
    private func makePhotos() async {
        version += 1
        let change = version
        while shownVersion < change, let known, let tagList = library?.tagList {
            let version = version
            let photos = await Self.photos(known, tagList, last: photos, surroundings.locale)
            // Otherwise it has changed again meanwhile.
            if version == self.version { (self.photos, files, shownVersion) = (photos, knownFiles, version) }
        }
    }

    /// The same as `last` where nothing has changed, so that nothing is drawn again.
    @concurrent private static func photos(
        _ known: KnownPhotos, _ tagList: TagList, last: PhotosToShow?, _ locale: Locale
    ) async -> PhotosToShow {
        if let last, last.areMade(from: known, tagList: tagList) { return last }
        return PhotosToShow(known, tagList: tagList, locale: locale)
    }

    /// Nothing of the library can be shown, since its folder is gone or its own files cannot be read.
    private func forget() {
        version += 1
        (library, known, photos, settingsProblem, unreadable) = (nil, nil, nil, nil, [])
        (files, knownFiles) = (CellFileTable(), CellFileTable())
    }

    // MARK: - Refreshing

    /// The refresh, or, on a Mac, the watching, which refreshes again and again.
    private var refreshing: Task<Void, Never>?
    /// Tells them apart.
    private var number = 0
    private(set) var isRefreshing = false
    private var isAskedAgain = false
    /// Whether the refresh that runs began before a save that has ended.
    private var isOutOfDate = false
    /// How often in a row another program held a file.
    private var locks = 0
    /// Waits until it is time to refresh by itself.
    private var waiting: Task<Void, Never>?
    private var slowRefresh: Task<Void, Never>?

    /// Refreshes the library where its folder is now, or once more after the refresh that runs (BROWSE-22.1).
    func refresh() {
        if isRefreshing { isAskedAgain = true } else { beginRefresh() }
    }

    private func refresh(after duration: Duration) {
        waiting?.cancel()
        waiting = Task {
            try? await surroundings.clock.sleep(for: duration)
            if !Task.isCancelled { refresh() }
        }
    }

    private func beginRefresh() {
        waiting?.cancel()
        // The watching that waits for a change: the one that begins now refreshes at once.
        refreshing?.cancel()
        number += 1
        let number = number
        noteRefreshBegins()
        Task {
            do {
                try await openAndRefresh(number)
            } catch {
                if !isLeft { refreshCannotBegin(problem(error)) }
            }
            if number == self.number, isRefreshing { noteRefreshEnds() }
        }
    }

    private func noteRefreshBegins() {
        begin()
        (isRefreshing, isAskedAgain, isOutOfDate, progress) = (true, false, false, nil)
        slowRefresh = Task {
            try? await surroundings.clock.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            isRefreshSlow = true
            tell(self, .progressed)
        }
        if !isLeft { tell(self, .progressed) }
    }

    private func noteRefreshEnds() {
        slowRefresh?.cancel()
        (isRefreshing, isRefreshSlow, progress) = (false, false, nil)
        end()
    }

    /// Opens the library where its folder is now, if it is not open there, and refreshes it. On a Mac it then goes on
    /// until another one begins. Throws where no refresh could begin.
    private func openAndRefresh(_ number: Int) async throws {
        let folder = try await findFolder()
        if isLeft { return }
        if !isOpen(at: folder) {
            let (library, newAccess) = try await Self.open(folder, without: canLack, surroundings)
            if isLeft { return }
            (self.library, problem, agreed) = (library, nil, [])
            if let newAccess { access = newAccess }
        }
        await showLastList()
        guard !isLeft, let library else { return }

        let (events, task) = Self.refresh(library, watches: surroundings.device == .mac)
        refreshing = task
        for await event in events where number == self.number && !isLeft {
            // On a Mac, one begins by itself when a file has changed.
            if !isRefreshing { noteRefreshBegins() }
            switch event {
            case .progress(let progress):
                self.progress = progress
                if isRefreshSlow { tell(self, .progressed) }
            case .ended(let result):
                await take(result)
            }
        }
    }

    /// Shows the list of the last refresh of a library that was just opened: at once where restricted photos are shown,
    /// and once the library is up to date where they are hidden.
    private func showLastList() async {
        guard var library, known?.isUpToDate != true else { return }
        if known == nil {
            guard let (list, files) = await Self.lastList(of: library, surroundings), !isLeft else { return }
            known = KnownPhotos(last: list, restrictedTags: library.rules.restrictedTags + restrictedBySave)
            knownFiles = files
            await makePhotos()
            if isLeft { return }
            tell(self, .changed)
        }
        // Where this fails, the refresh fails too, and tells why.
        guard let before = known, let found = try? await Self.bringUpToDate(&library, comparedWith: before), !isLeft
        else { return }
        if isOutOfDate { return }
        self.library = library
        known?.hideToo(found)
        await makePhotos()
        if !isLeft { tell(self, .changed) }
    }

    /// The folder is gone, before a refresh or after one, or the library cannot be opened where it is now.
    private func refreshCannotBegin(_ problem: Problem) {
        // There is nothing left to watch.
        refreshing?.cancel()
        let isTriedAgain = isTriedAgain(after: problem)
        if !isTriedAgain {
            forget()
            // A person can have agreed while this refresh ran.
            if !isAskedAgain { agreed = [] }
            note(problem)
        }
        refreshEnded(isTriedAgain: isTriedAgain)
    }

    /// Whether the app refreshes again in a second, since another program held a file: twice in a row (BROWSE-26.2).
    private func isTriedAgain(after problem: Problem) -> Bool {
        locks = problem.isLock ? locks + 1 : 0
        guard locks == 1 || locks == 2 else { return false }
        refresh(after: .seconds(1))
        return true
    }

    /// Takes what a refresh found, unless the library was moved or saved meanwhile.
    private func take(_ result: Result<WatchedRefresh, any Error>) async {
        do {
            let folder = try await findFolder()
            if isLeft { return }
            guard isOpen(at: folder) else {
                isAskedAgain = true
                return refreshEnded(isTriedAgain: true)
            }
        } catch {
            if !isLeft { refreshCannotBegin(problem(error)) }
            return
        }
        var isTriedAgain = false
        switch result {
        case .success(let refreshed):
            let (list, files, found) = await Self.contents(of: refreshed, last: known?.all, surroundings)
            if isLeft { return }
            if !isOutOfDate {
                (library, known) = (refreshed.library, KnownPhotos(refreshed: list, found))
                (knownFiles, unreadable) = (files, refreshed.report.upToDate.unreadable)
                (problem, settingsProblem, locks, restrictedBySave) = (nil, nil, 0, [])
            }
        case .failure(let error):
            let problem = problem(error)
            if !isOutOfDate { isTriedAgain = self.isTriedAgain(after: problem) }
            await hideWhatTheFilesRestrict(isTriedAgain: isTriedAgain)
            if isLeft { return }
            if !isOutOfDate, !isTriedAgain { note(problem) }
        }
        await makePhotos()
        if !isLeft { refreshEnded(isTriedAgain: isTriedAgain) }
    }

    /// After a refresh that failed: the photos stay, but for those that the library's files restrict by now, or for all
    /// of them where that cannot be told. It is the same while restricted photos are shown, since the switch can be
    /// turned on at any moment.
    private func hideWhatTheFilesRestrict(isTriedAgain: Bool) async {
        guard var library, let before = known else { return }
        do {
            let found = try await Self.bringUpToDate(&library, comparedWith: before)
            if isOutOfDate { return }
            self.library = library
            known?.hideToo(found)
        } catch {
            if !isOutOfDate, !isTriedAgain { known?.cannotTell() }
        }
    }

    /// - Parameter isTriedAgain: Whether another refresh takes the place of this one.
    private func refreshEnded(isTriedAgain: Bool) {
        var toSave: OrganizingRules?
        if !isTriedAgain, !isOutOfDate {
            if problem == nil { toSave = settings?.savedAfterRefresh }
            settings?.isRefreshed = true
            settings?.savedAfterRefresh = nil
        }
        let isAskedAgain = isAskedAgain
        // Without a moment in which nothing seems to be under way.
        begin()
        noteRefreshEnds()
        if isAskedAgain { beginRefresh() }
        if let toSave { save(toSave) }
        tell(self, .refreshed)
        end()
    }

    // MARK: - The settings

    private var isOpeningSettings = false
    private var slowSave: Task<Void, Never>?

    func openSettings() {
        guard library != nil, settings == nil, !isOpeningSettings else { return }
        isOpeningSettings = true
        run { [self] in
            do {
                let editing = try await Self.settings(in: try await findLibrary())
                (settings, settingsProblem) = (editing, nil)
            } catch {
                settingsProblem = problem(error)
            }
            isOpeningSettings = false
            if !isLeft { tell(self, .changed) }
        }
    }

    /// Takes what a person enters, but not while it is saved.
    func enter(_ change: (inout SettingsEditing) -> Void) {
        if !isSaving { changeSettings(change) }
    }

    private func changeSettings(_ change: (inout SettingsEditing) -> Void) {
        guard var editing = settings else { return }
        change(&editing)
        settings = editing
    }

    func closeSettings() {
        settings = nil
        tell(self, .changed)
    }

    /// Saves what was entered. After a save that failed, a refresh has to find out first what is in the files
    /// (BROWSE-32.1).
    /// - Parameter entered: What was entered when the person asked for it, unless that is now.
    func save(_ entered: OrganizingRules? = nil) {
        guard var editing = settings, !isSaving, editing.savedAfterRefresh == nil else { return }
        if let entered { editing.entered = entered }
        if editing.problem != nil {
            guard editing.isRefreshed else { return }
            if problem != nil {
                changeSettings { ($0.isRefreshed, $0.savedAfterRefresh) = (false, $0.entered) }
                refresh()
                return tell(self, .changed)
            }
        }
        isSaving = true
        slowSave = Task {
            try? await surroundings.clock.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            isSaveSlow = true
            tell(self, .progressed)
        }
        tell(self, .changed)
        run { [self, editing] in
            let result: Result<Library, Problem>
            do {
                result = .success(try await Self.save(editing, in: try await findLibrary()))
            } catch {
                result = .failure(problem(error))
            }
            slowSave?.cancel()
            if !isLeft { await saveEnded(result, of: editing) }
        }
    }

    private func saveEnded(_ result: Result<Library, Problem>, of editing: SettingsEditing) async {
        // The refresh that runs read the files before this, also where the save failed: it can have changed some.
        if isRefreshing {
            (isOutOfDate, isAskedAgain) = (true, true)
        } else {
            // Nor is anything taken that a watching found before this.
            refreshing?.cancel()
            number += 1
        }
        switch result {
        case .success(let library):
            self.library = library
            restrictedBySave = library.rules.restrictedTags
            known?.saved(restricting: restrictedBySave, takingOff: editing.removedTags)
        case .failure:
            restrictedBySave = editing.entered.restrictedTags
            known?.saved(restricting: restrictedBySave)
        }
        await makePhotos()
        if isLeft { return }

        (isSaving, isSaveSlow) = (false, false)
        // The person can have closed them meanwhile, and opened them again.
        if settings?.id == editing.id {
            switch result {
            case .success where settings?.entered == editing.entered: settings = nil
            // They entered more while the refresh ran that came before the save.
            case .success: changeSettings { ($0.opened, $0.tried, $0.problem) = (editing.entered, [], nil) }
            case .failure(let problem):
                changeSettings {
                    ($0.problem, $0.isRefreshed) = (problem, false)
                    $0.tried.append(editing.entered)
                }
            }
        }
        if !isRefreshing { beginRefresh() }
        tell(self, .changed)
    }
}

// MARK: - In the library's files

extension OpenLibrary {
    private enum RefreshEvent: Sendable {
        case progress(RefreshProgress)
        case ended(Result<WatchedRefresh, any Error>)
    }

    /// Opens a folder as a library, and saves the access to it again, which is out of date where it was moved. Throws
    /// `LibraryError.missing` where it lacks one of its two files that is not among `files`: the opened library tells it,
    /// since a file can go just before the core reads it.
    @concurrent private static func open(
        _ folder: URL, without files: [String], _ surroundings: Surroundings
    ) async throws -> (library: Library, access: Data?) {
        let device = try Device.ofInstall(keptIn: surroundings.ownFolder, name: surroundings.deviceName)
        var library = try Library.open(
            folder, as: device, cloudDrive: surroundings.cloudDrive, keptIn: surroundings.ownFolder)
        if let file = library.filesNotHad.first(where: { !files.contains($0) }) {
            throw LibraryError.missing(file: file)
        }
        library.makesNoSettings = true
        return (library, try? surroundings.folderAccess.save(folder))
    }

    /// The list of the last refresh, or nil where there is none that can be read.
    @concurrent private static func lastList(of library: Library, _ surroundings: Surroundings) async
        -> (list: SortedPhotos, files: CellFileTable)?
    {
        guard let list = try? library.photoList() else { return nil }
        let photos = SortedPhotos(list, locale: surroundings.locale)
        return (photos, CellFileTable(for: photos.items, in: library, surroundings.cloudDrive))
    }

    @concurrent private static func bringUpToDate(_ library: inout Library, comparedWith known: KnownPhotos)
        async throws -> Restrictions
    {
        try Restrictions(bringingUpToDate: &library, comparedWith: known)
    }

    /// Refreshes a library once, or, on a Mac, watches it, and tells how far each refresh is and how it ended.
    private static func refresh(_ library: Library, watches: Bool)
        -> (events: AsyncStream<RefreshEvent>, task: Task<Void, Never>)
    {
        let (events, continuation) = AsyncStream.makeStream(of: RefreshEvent.self)
        let progress: @Sendable (RefreshProgress) -> Void = { progress in
            // The screen need not hear of each of 30,000 photos.
            if progress.done.isMultiple(of: max(1, progress.total / 100)) { continuation.yield(.progress(progress)) }
        }
        let task = Task.detached {
            defer { continuation.finish() }
            #if os(macOS)
                if watches {
                    for await result in library.watch(progress: progress) { continuation.yield(.ended(result)) }
                    return
                }
            #endif
            var library = library
            do {
                let report = try await library.refresh(progress: progress)
                continuation.yield(.ended(.success(WatchedRefresh(library: library, report: report))))
            } catch {
                continuation.yield(.ended(.failure(error)))
            }
        }
        return (events, task)
    }

    /// - Parameter last: The photos so far, which mostly are the same.
    @concurrent private static func contents(
        of refreshed: WatchedRefresh, last: SortedPhotos?, _ surroundings: Surroundings
    ) async -> (list: SortedPhotos, files: CellFileTable, found: Restrictions) {
        let list = refreshed.report.list
        let same = last.flatMap { $0.list == list ? $0 : nil }
        let photos = same ?? SortedPhotos(list, locale: surroundings.locale)
        return (
            // Not of `photos`: a file of which only the time has changed has a thumbnail of another name.
            photos, CellFileTable(for: list.items, in: refreshed.library, surroundings.cloudDrive),
            Restrictions(in: refreshed.library, notMoved: refreshed.report.upToDate.notMoved)
        )
    }

    @concurrent private static func settings(in library: Library) async throws -> SettingsEditing {
        var library = library
        try library.readAgain()
        return try SettingsEditing(of: library)
    }

    /// Changes only what the person changed, in the library as it is now. A copy of the open library knows which files it
    /// had, and makes none of them anew.
    @concurrent private static func save(_ editing: SettingsEditing, in library: Library) async throws -> Library {
        var library = library
        // A save that failed can have changed what is as it was when the settings were opened.
        for old in [editing.opened] + editing.tried { try library.save(editing.entered, changedFrom: old) }
        return library
    }
}
