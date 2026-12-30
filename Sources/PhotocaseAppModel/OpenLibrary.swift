import Foundation
import PhotocaseCore
import Synchronization

/// The library that is open: what the app knows of it, and the work that goes on in its files.
///
/// Whatever takes time runs away from the main actor, and what it found is taken here. Each opening has an object of its
/// own, and the app shows only the one that it holds: what ends late in another one reaches nobody (BROWSE-25.2). Of
/// one opening, a refresh that began before the settings or the tag list were saved is dropped (`isOutOfDate`), none is
/// taken or begins while a change of the categories and tags is being written, and the records that were changed since
/// are read again after each (`take`).
@MainActor final class OpenLibrary {
    enum Event {
        /// Something else is to be shown.
        case changed
        /// Only `activity`, `isRefreshing`, and what the app says of changes can have changed.
        case progressed
        /// A photo is not there any more that had a change.
        case lost(LostPhoto)
        /// The same of folders that a person made sets.
        case lostFolders(LostFolders)
        /// A refresh has ended, and something else is to be shown.
        case refreshed
        /// These changes of the categories and tags are in the photos from now on.
        case followed([TagEdit])
        /// How a change of the categories and tags ended.
        case ended(UnsavedTagChange, TagEnd)
        /// These categories and tags are there again that the person had changed.
        case cameBack([TagPath])
        /// The library was left, and nothing is under way any more in this folder.
        case closed(URL)
    }

    enum TagEnd {
        /// With the tag files that could not be read, so that their photos did not get it (RECORDS-5.1).
        case saved(unreadable: [String])
        /// The app has to ask first.
        case asks(Question, naming: [TagPath])
        /// Nothing was changed, for this reason.
        case refused(TagRefusal)
        /// It was begun and is not finished (TAGMANAGER-12.1).
        case failed
    }

    enum TagRefusal {
        case cannotBe(String, naming: [TagPath])
        /// The library could not be brought up to date.
        case notUpToDate(Problem)
    }

    let id: KeptLibrary.ID
    /// Nil until the library could be opened, and once its folder is gone.
    private(set) var library: Library?
    private(set) var photos: PhotosToShow?
    /// What a person changed of the photos.
    let changes: PhotoChanges
    private(set) var files = CellFileTable()
    private var findingAnimations: (thumbnails: ThumbnailTable, task: Task<CellFileTable, Never>)? {
        didSet { oldValue?.task.cancel() }
    }
    var playsAnimated = false {
        didSet {
            findingAnimations = nil
            guard playsAnimated, !files.hasLooked, let photos, let library else { return }
            let before = files
            let task = findAnimations(before.thumbnails, photos.whileShowing.items, in: library)
            run { [self] in
                let new = await task.value
                guard !isLeft, !task.isCancelled, files === before else { return }
                files = new
                tell(self, .changed)
            }
        }
    }
    private(set) var settings: SettingsEditing?
    /// What was wrong with the last opening or refresh.
    private(set) var problem: Problem?
    /// Why the settings could not be opened.
    private(set) var settingsProblem: Problem?
    /// The files that the last refresh could not read.
    private(set) var unreadable: [String] = []

    private(set) var isSaving = false
    private(set) var isSaveSlow = false
    /// The same of a save of what was said of folders, which can go on beside one of the settings.
    private(set) var isSaveOfSetsSlow = false
    private(set) var isRefreshSlow = false
    /// Nil until the refresh that runs knows how many photos there are.
    private(set) var progress: RefreshProgress?
    /// How many files it has found so far.
    private(set) var filesFound = 0
    /// Whether no device has ever given the library a photo list (BROWSE-24.3).
    private(set) var isFirstTime = false

    private let surroundings: Surroundings
    private let downloads: Downloads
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
    /// The thumbnails of `known`, which get to `files` together with the photos.
    private var knownThumbnails = ThumbnailTable()
    /// What the last save restricted, or tried to, until a refresh that began after it succeeds (BROWSE-32.1).
    private var restrictedBySave: [TagPath] = []

    /// What the refresh that runs has given so far, if it is a first one. Each has its own: one that was given up can go on
    /// for a while. Nil until one has begun to look at the files.
    private var early: EarlyReading?
    /// Whether the app hides restricted photos now. Before it has said so, nobody knows.
    var isHiding = true

    private var isLeft = false
    /// How much is under way in the library's folder.
    private var running = 0

    init(
        _ kept: KeptLibrary, _ changes: PhotoChanges, _ surroundings: Surroundings, _ downloads: Downloads,
        _ work: Work, noteFolder: @escaping @MainActor (URL) async -> Void,
        tell: @escaping (OpenLibrary, Event) -> Void
    ) {
        (id, access, self.changes) = (kept.id, kept.access, changes)
        (self.surroundings, self.downloads, self.work) = (surroundings, downloads, work)
        (self.noteFolder, self.tell) = (noteFolder, tell)
        changes.library = self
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

    /// Whether the photos are those that a first refresh has given before its end. Nothing can be changed until one has
    /// succeeded (BROWSE-50.3).
    var isPartlyRead: Bool { known?.read != nil }

    // MARK: - What a person does

    /// Another library is opened. A save goes on until its end, and so do the changes of photos.
    func leave() {
        isLeft = true
        findingAnimations = nil
        changes.remove { $0.stage != .unsaved }
        changes.ofTags?.mayAsk = false
        refreshing?.cancel()
        takingEarly?.cancel()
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

    /// The system still takes files of the library, so that the right to its folder stays until `letGo`.
    func hold() { running += 1 }

    func letGo() {
        running -= 1
        closeFolder()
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

    /// A new list replaces the whole answer, even when the refresh has only read part of it.
    private func findAnimations(_ thumbnails: ThumbnailTable, _ photos: [PhotoItem], in library: Library)
        -> Task<CellFileTable, Never>
    {
        if let findingAnimations, findingAnimations.thumbnails === thumbnails { return findingAnimations.task }
        let task = Task { [drive = surroundings.cloudDrive] in
            await CellFileTable.looking(thumbnails, for: photos, in: library, drive)
        }
        findingAnimations = (thumbnails, task)
        return task
    }

    private var version = 0
    private var shownVersion = 0

    /// Makes what is shown from `known`, which has just changed. Returns once `photos` has that change, or a later one.
    private func makePhotos() async {
        version += 1
        let change = version
        while shownVersion < change, let known, let tagList = library?.tagList {
            let version = version
            let last = self.photos
            let waiting = changes.all.filter { $0.stage != .known }.compactMap { $0.following(toFollow, in: last) }
            let (settled, photos) = await Self.photos(known, waiting, tagList, last: last, surroundings.locale)
            // Otherwise it has changed again meanwhile.
            guard version == self.version else { continue }
            if files.thumbnails !== knownThumbnails {
                if playsAnimated, !isLeft, let library {
                    let task = findAnimations(knownThumbnails, settled.all.items, in: library)
                    let new = await task.value
                    guard version == self.version, !task.isCancelled else { continue }
                    files = new
                } else {
                    files = CellFileTable(knownThumbnails)
                }
            }
            (self.known, self.photos, shownVersion) = (settled, photos, version)
            changes.remove { $0.stage == .known }
            // At the same moment, so that no list and no change of a photo has one name while another has the other.
            changes.follow(toFollow, in: last)
            toFollow = []
            // Whoever agreed to a new record did so for as long as nobody knew the old one.
            changes.agreed = changes.agreed.filter { photos.whileShowing.item($0)?.record == .unreadable }
            noteHidden()
            if !madeTags.isEmpty, !isLeft { tell(self, .followed(madeTags)) }
            madeTags = []
        }
    }

    /// What `photos(hiding:)` gave last, and from what, while hearts are not saved yet.
    private var withHearts: (made: ShownPhotos, from: ShownPhotos, hearts: [PhotoPath: Bool])?

    /// The photos to show at one side of the switch, without those that a change makes private which is not saved yet, and
    /// with the hearts that are not saved yet (BROWSE-58.1).
    func photos(hiding: Bool) -> ShownPhotos? {
        if hiding { photos?.take(changes.all) }
        let (shown, hearts) = (hiding ? photos?.whileHiding : photos?.whileShowing, changes.hearts)
        guard let shown, !hearts.isEmpty else {
            withHearts = nil
            return shown
        }
        if let last = withHearts, last.from === shown, last.hearts == hearts { return last.made }
        let made = shown.giving(hearts)
        withHearts = (made, shown, hearts)
        return made
    }

    /// The same as `last` where nothing has changed, so that nothing is drawn again.
    @concurrent private static func photos(
        _ known: KnownPhotos, _ changes: [UnsavedChange], _ tagList: TagList, last: PhotosToShow?, _ locale: Locale
    ) async -> (KnownPhotos, PhotosToShow) {
        let known = known.settled(locale)
        if let last, last.areMade(from: known, changes, tagList: tagList) { return (known, last) }
        return (known, PhotosToShow(known, changes, tagList: tagList, locale: locale))
    }

    /// Nothing of the library can be shown, since its folder is gone or its own files cannot be read.
    private func forget() {
        findingAnimations = nil
        version += 1
        (library, known, photos, settingsProblem, unreadable) = (nil, nil, nil, nil, [])
        (files, knownThumbnails) = (CellFileTable(), ThumbnailTable())
        noteHidden()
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
    private var takingEarly: Task<Void, Never>?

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
        // One begins once that is written. Without any photo on the screen, the last list is shown meanwhile.
        if isWritingTags, known != nil { return }
        waiting?.cancel()
        // The watching that waits for a change: the one that begins now refreshes at once.
        refreshing?.cancel()
        number += 1
        early = nil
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
        (isRefreshing, isAskedAgain, isOutOfDate) = (true, isWritingTags, isWritingTags)
        (progress, filesFound) = (nil, 0)
        slowRefresh = Task {
            try? await surroundings.clock.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            isRefreshSlow = true
            tell(self, .progressed)
        }
        takingEarly = Task {
            try? await surroundings.clock.sleep(for: .seconds(2))
            await takeEarlyPhotos()
        }
        if !isLeft { tell(self, .progressed) }
    }

    private func noteRefreshEnds() {
        slowRefresh?.cancel()
        takingEarly?.cancel()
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

        let early = EarlyReading(surroundings.locale)
        let (events, task) = Self.refresh(library, watches: surroundings.device == .mac, early)
        (refreshing, self.early) = (task, early)
        for await event in events where number == self.number && !isLeft {
            // On a Mac, one begins by itself when a file has changed.
            if !isRefreshing { noteRefreshBegins() }
            switch event {
            case .found(let files):
                filesFound = files
                if isRefreshSlow { tell(self, .progressed) }
            case .progress(let progress):
                self.progress = progress
                if isRefreshSlow { tell(self, .progressed) }
            case .ended(let result):
                // What it still makes is not shown any more.
                takingEarly?.cancel()
                await take(result)
            }
        }
    }

    /// Shows the list of the last refresh of a library that was just opened: at once where restricted photos are shown,
    /// and once the library is up to date where they are hidden.
    private func showLastList() async {
        // The refresh itself gives what a first one has not read yet, and brings the library up to date for it.
        guard var library, known?.isUpToDate != true, !isPartlyRead else { return }
        if known == nil {
            let last = await Self.lastList(of: library, surroundings)
            isFirstTime = last.isFirstTime
            if isLeft { return }
            guard let (list, thumbnails) = last.photos else {
                // The app can still say why the library could not be opened before.
                return tell(self, .changed)
            }
            known = KnownPhotos(last: list, restrictedTags: library.rules.restrictedTags + restrictedBySave)
            listedSets = list.list.sets
            knownThumbnails = thumbnails
            await makePhotos()
            if isLeft { return }
            tell(self, .changed)
            takeSaved()
        }
        // Where this fails, the refresh fails too, and tells why.
        guard let before = known, let found = try? await Self.bringUpToDate(&library, comparedWith: before), !isLeft
        else { return }
        if isOutOfDate { return }
        self.library = library
        known?.hideToo(found)
        // The last list knows nothing of a set that was made after it.
        listedSets = found.sets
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
            let (list, thumbnails, found) = await Self.contents(of: refreshed, last: known?.all, surroundings)
            let (library, records, sets) = await foundNow(in: list, refreshed.library, found.tags)
            if isLeft { return }
            if !isOutOfDate {
                (self.library, known) = (library, KnownPhotos(refreshed: list, found))
                known?.saved(restricting: library.rules.restrictedTags)
                known?.take(records)
                take(sets, after: refreshed.report.list.sets)
                (saved, savedChanges) = (Saved(), [:])
                changes.update(where: { $0.stage == .saved }, to: { $0.stage = .known })
                (knownThumbnails, unreadable) = (thumbnails, refreshed.report.upToDate.unreadable)
                (problem, settingsProblem, locks, restrictedBySave) = (nil, nil, 0, [])
                isFirstTime = false
                // The refresh has given the photos what a change lacked that failed.
                if let change = changes.ofTags, !change.isUnderWay, Self.has(change, library) {
                    noteMade(change.edit)
                    changes.ofTags = nil
                }
            }
        case .failure(let error):
            let problem = problem(error)
            if !isOutOfDate { isTriedAgain = self.isTriedAgain(after: problem) }
            await hideWhatTheFilesRestrict(isTriedAgain: isTriedAgain)
            if isLeft { return }
            if !isOutOfDate, !isTriedAgain { note(problem) }
        }
        await makePhotos()
        if isLeft { return }
        if case .success = result, !isOutOfDate, let items = photos?.whileShowing.tagItems {
            let back = fates.comeBack(among: items)
            if !back.isEmpty { tell(self, .cameBack(back)) }
        }
        refreshEnded(isTriedAgain: isTriedAgain)
    }

    /// The records of the photos that were changed, and which of the changed folders are sets: a refresh can have read one
    /// before the app changed it, or before another device did after that.
    private func foundNow(
        in list: SortedPhotos, _ library: Library, _ restricted: [TagPath]
    ) async -> (Library, [PhotoItem], sets: [String: Bool]) {
        var (library, records, sets) = (library, [PhotoItem](), [String: Bool]())
        var number = -1
        while !isLeft, !changedPhotos.isEmpty || !savedSets.isEmpty, number != numberOfSaves {
            number = numberOfSaves
            sets = await Self.setsNow(of: Set(savedSets.keys), in: library)
            (library, records) = await Self.recordsNow(
                of: changedPhotos, in: list, library, restricted, after: savedChanges)
        }
        return (library, records, sets)
    }

    /// After a refresh that failed: the photos stay, but for those that the library's files restrict by now, or for all
    /// of them where that cannot be told. It is the same while restricted photos are shown, since the switch can be
    /// turned on at any moment.
    private func hideWhatTheFilesRestrict(isTriedAgain: Bool) async {
        guard var library, let before = known else { return }
        // To bring it up to date takes as long as the refresh did that has failed. Nothing shows meanwhile that is hidden.
        if isPartlyRead, !before.isUpToDate { return }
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
            changes.ofTags?.isRefreshed = true
        }
        let isAskedAgain = isAskedAgain
        // Without a moment in which nothing seems to be under way.
        begin()
        noteRefreshEnds()
        if isAskedAgain { beginRefresh() }
        if let toSave { save(toSave) }
        tell(self, .refreshed)
        if !isTriedAgain, problem == nil { saveChangesAgain() }
        end()
    }

    // MARK: - Photos before the end of the first refresh

    /// Shows what the first refresh of a library gives, until it ends: new photos at most every 2 seconds, and less often
    /// where they take long to sort, so that the reading is not kept waiting (BROWSE-49.1, BROWSE-51.2).
    private func takeEarlyPhotos() async {
        while !Task.isCancelled, !isLeft, known == nil || isPartlyRead {
            let start = ContinuousClock.now
            let hasNew = await takeEarly()
            let pause = hasNew ? max(.seconds(2), (ContinuousClock.now - start) * 10) : .milliseconds(200)
            try? await surroundings.clock.sleep(for: pause)
        }
    }

    /// Whether photos may be shown that a refresh gives before its end: only in a library of which no refresh has succeeded.
    /// Not after a save of the settings, of which this refresh can know nothing, nor while they are open: they could not
    /// be changed then.
    private var takesEarly: Bool {
        !isLeft && !isOutOfDate && restrictedBySave.isEmpty && settings == nil && !isOpeningSettings && !isSaving
            && (known == nil || isPartlyRead)
    }

    /// - Returns: Whether more photos are shown.
    private func takeEarly() async -> Bool {
        guard takesEarly, let early, let given = early.now else { return false }
        if case .begun = given.list {
            // Before the library is up to date, any photo could be one to hide. And where another refresh, or the same one
            // before it started over, has shown photos, they stay until this one is as far.
            guard !isHiding, known == nil else { return false }
        }
        let (before, library) = (known, library)
        guard let library, var made = await Self.known(after: given, before, knownThumbnails, library, surroundings)
        else { return false }
        if made.isUpToDateNow {
            let (library, records, _) = await foundNow(in: made.known.all, made.library, made.known.restrictedTags)
            made.library = library
            made.known.saved(restricting: library.rules.restrictedTags)
            made.known.take(records)
        }
        // Otherwise it stays there for the next time.
        guard !Task.isCancelled, takesEarly, known == before else { return false }
        early.taken(given)
        if made.isUpToDateNow { self.library = made.library }
        switch given.list {
        case .begun(let refreshed, _), .found(let refreshed): listedSets = refreshed.report.list.sets
        case nil: break
        }
        (known, knownThumbnails) = (made.known, made.thumbnails)
        await makePhotos()
        if Task.isCancelled || isLeft { return false }
        tell(self, .changed)
        takeSaved()
        return !given.read.isEmpty
    }

    // MARK: - The settings

    private var isOpeningSettings = false
    private var slowSave: Task<Void, Never>?

    func openSettings() {
        guard library != nil, !isPartlyRead, settings == nil, !isOpeningSettings else { return }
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

    /// Lets nothing be taken that a refresh or a watching found before a save of the settings or of the tag list, also
    /// where the save failed: it can have changed some files. A refresh has to follow.
    private func dropRefresh() {
        if isRefreshing {
            (isOutOfDate, isAskedAgain) = (true, true)
        } else {
            refreshing?.cancel()
            number += 1
        }
    }

    private func saveEnded(_ result: Result<Library, Problem>, of editing: SettingsEditing) async {
        dropRefresh()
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

    // MARK: - The changes of photos

    /// What was saved and is not in `known` yet: the photos with their records after that, and what the library
    /// restricted by then.
    private struct Saved {
        var items: [PhotoPath: PhotoItem] = [:]
        var restrictedTags: [TagPath] = []
    }

    private var saved = Saved()
    private var isTakingSaved = false
    /// The photos that were changed since the library was opened.
    private var changedPhotos: Set<PhotoPath> = []
    /// What was saved of each since the last refresh.
    private var savedChanges: [PhotoPath: [PhotoChange]] = [:]
    private var numberOfSaves = 0

    /// Whether the open photo's record can be changed: not where the tag file of its folder cannot be read.
    func canChange(_ photo: PhotoPath) -> Bool {
        library != nil && !isPartlyRead && !unreadable.contains { Library.folder(ofTagFile: $0) == photo.folder }
    }

    /// A person changed a photo.
    func change(_ photo: PhotoPath, _ change: PhotoChange) {
        changes.add(change, to: photo)
        if case .add(let tag) = change { fates.noteAdded(tag) }
        if case .addNew(let tag) = change { fates.noteAdded(tag) }
        noteHidden()
        // How the download for the open photo ends, counts for the change too.
        if needsDownload(of: photo), file(of: photo).map(downloads.isUnderWay) == true { download(photo) }
        saveChanges()
    }

    /// A person made several photos private at once, or ended that.
    func change(together new: [(photo: PhotoPath, changes: [PhotoChange])]) {
        changes.add(together: new)
        noteHidden()
        for photo in new.map(\.photo) where file(of: photo).map(downloads.isUnderWay) == true {
            if needsDownload(of: photo) { download(photo) }
        }
        saveChanges()
    }

    /// Whether a change of a photo waits, or will wait, until the photo is downloaded (EDITING-10.1).
    private func needsDownload(of photo: PhotoPath) -> Bool {
        changes.unsaved.contains { $0.isOf(photo) } && photos?.whileShowing.item(photo)?.isUnread != false
    }

    /// No text names one of these while restricted photos are hidden.
    private func noteHidden() {
        var unsaved = changes.unsavedPhotos
        // Of one that is not there any more, nothing new is known.
        if let photos { unsaved = unsaved.filter { photos.whileShowing.item($0) != nil } }
        changes.hidden.subtract(unsaved)
        changes.hidden.formUnion(photos?.hidden(of: unsaved, with: changes.all) ?? unsaved)
    }

    /// Tries once more to save every change of a photo that is kept, also one that waits.
    func saveChangesAgain() {
        changes.update(where: { $0.stage == .unsaved }, to: { $0.waits = nil })
        changes.updateSets(where: { _ in true }, to: { $0.waitsASecond = false })
        saveChanges()
    }

    /// Saves the changes, one after another. No refresh and no other library has to wait for it.
    private func saveChanges() {
        let isAny = !changes.unsaved.isEmpty || Self.tagChange(of: changes) != nil || !changes.sets.isEmpty
        guard isAny else { return }
        changes.isAskedAgain = true
        if changes.isSaving { return }
        changes.isSaving = true
        run { [changes] in
            while changes.isAskedAgain {
                changes.isAskedAgain = false
                await Self.saveAll(changes)
            }
            changes.isSaving = false
            if let library = changes.library { library.tell(library, .progressed) }
        }
    }

    /// The change of the categories and tags that can be saved now.
    private static func tagChange(of changes: PhotoChanges) -> UnsavedTagChange? {
        changes.ofTags.flatMap { $0.isUnderWay && !$0.waitsASecond ? $0 : nil }
    }

    /// Tries each change once: that of the categories and tags first, then those that no failed one stands before, and
    /// then what was said of folders.
    private static func saveAll(_ changes: PhotoChanges) async {
        if let change = tagChange(of: changes) { await changes.library?.save(change) }
        let failed = Set(changes.unsaved.filter(\.hasFailed).map(\.photo))
        let (others, new) = (
            changes.unsaved.filter { failed.contains($0.photo) }, changes.unsaved.filter { !failed.contains($0.photo) }
        )
        // Those of one photo are saved in the order in which they were made.
        var waiting = Set<PhotoPath>()
        /// Those that were tried together with another one.
        var tried = Set<Int>()
        var list: PhotoList?
        for id in (new + others).map(\.id) where !tried.contains(id) {
            if tagChange(of: changes) != nil {
                changes.isAskedAgain = true
                return
            }
            // The library can have been opened again meanwhile, or taken from the list.
            guard let library = changes.library, let change = changes[id], !waiting.contains(change.photo) else {
                continue
            }
            if change.waits != nil {
                waiting.insert(change.photo)
            } else if change.group != nil {
                let group = changes.group(of: change, without: waiting)
                tried.formUnion(group.map(\.id))
                await library.save(group)
                // It has made the look of an earlier change old.
                list = nil
                // A photo of which another change waits, that a person made later, goes on.
                let unsaved = Set(changes.unsaved.map(\.id))
                waiting.formUnion(group.filter { unsaved.contains($0.id) }.map(\.photo))
            } else if await !library.save(change, &list) {
                waiting.insert(change.photo)
            }
        }
        for id in changes.sets.map(\.id) {
            // The person can have said something else of these folders meanwhile, or have agreed to lose this.
            guard let sets = changes.sets.first(where: { $0.id == id }), !sets.waitsASecond else { continue }
            await changes.library?.save(sets)
        }
    }

    /// - Parameter list: What the one look at the library's files found in this round.
    /// - Returns: Whether the change is saved.
    private func save(_ change: UnsavedChange, _ list: inout PhotoList?) async -> Bool {
        begin()
        defer { end() }
        let result: Result<PhotoItem, any Error>
        var library: Library?
        do {
            var found = try await findLibrary()
            let saving = ChangeSaving(
                change: change, item: saved.items[change.photo], known: known,
                mayBeginRecord: changes.agreed.contains(change.photo))
            result = await Self.save(saving, in: &found, &list)
            library = found
        } catch {
            result = .failure(error)
        }
        guard changes[change.id] != nil else { return false }
        if changes.library !== self {
            // It was opened again, maybe at another place, where the change has to be too.
            changes.isAskedAgain = true
            return false
        }
        switch result {
        case .success(let item):
            changes.update(where: { $0.id == change.id }, to: { $0.stage = .saved })
            changes.arrived.remove(item.photo)
            savedChanges[item.photo, default: []].append(change.change)
            if let library { note([item], savedIn: library) }
            if change.change.isOfTagList { refreshAfterTagList() }
            if !isLeft, changesOthers(change) { refresh() }
        case .failure(let error):
            note([change.photo: error], of: [change])
        }
        tell(self, .progressed)
        return changes[change.id]?.stage != .unsaved
    }

    /// Saves as one change what a person did to several photos at once (EDITING-15.1).
    private func save(_ group: [UnsavedChange]) async {
        begin()
        defer { end() }
        var saving = GroupSaving(group, saved.items, known, agreed: changes.agreed)
        var library: Library?
        var failed: [PhotoPath: any Error]
        do {
            var found = try await findLibrary()
            saving = await Self.save(saving, in: &found)
            (library, failed) = (found, saving.failed)
        } catch {
            failed = Dictionary(group.map { ($0.photo, error) }, uniquingKeysWith: { first, _ in first })
        }
        if changes.library !== self {
            changes.isAskedAgain = true
            return
        }
        let ids = Set(group.map(\.id))
        // Also where it is not saved: the settings can have it already, and nothing is shown that is restricted then.
        if let tag = saving.privateTags.first {
            changes.makePrivate(ids, with: tag)
            fates.noteAdded(tag)
        }
        // Without those that a person agreed to lose meanwhile.
        let there = changes.all.filter { ids.contains($0.id) }
        changes.update(where: { ids.contains($0.id) && saving.saved[$0.photo] != nil }, to: { $0.stage = .saved })
        for change in there where saving.saved[change.photo] != nil {
            changes.arrived.remove(change.photo)
            savedChanges[change.photo, default: []].append(change.change)
        }
        if let library {
            let restricted = (library.rules.restrictedTags + saving.privateTags).distinct
            known?.saved(restricting: restricted, privateTags: saving.privateTags)
            if saving.changedTagList { restrictedBySave = restricted }
            note(Array(saving.saved.values), savedIn: library)
        }
        // Each refresh tries again what failed, so that one after each try would go on for ever.
        let isFirstTry = !there.contains(where: \.hasFailed)
        note(failed, of: there.filter { failed[$0.photo] != nil })
        if saving.changedTagList, !saving.saved.isEmpty || isFirstTry {
            refreshAfterTagList()
        } else if !isLeft, !saving.saved.isEmpty, there.contains(where: changesOthers) {
            refresh()
        }
        if !isLeft, !failed.isEmpty {
            await makePhotos()
            if !isLeft { tell(self, .changed) }
        }
        tell(self, .progressed)
    }

    /// Whether a saved change of a photo can change what others look like or have, which only a refresh tells: a record that
    /// waits can have found its file once a person said that this one is not restricted, and what looked like a photo, or
    /// like a file beside one, with a restricted tag may look like none, also where the app is only about to show that it
    /// looks like that one.
    private func changesOthers(_ change: UnsavedChange) -> Bool {
        change.change.isOfHiding || change.change.takenOff.contains(where: TagSet(restrictedTags).covers)
    }

    /// The tag list was saved, or maybe a part of that (BROWSE-25.2).
    private func refreshAfterTagList() {
        if isLeft { return }
        dropRefresh()
        if !isRefreshing { beginRefresh() }
    }

    private func note(_ items: [PhotoItem], savedIn library: Library) {
        if isLeft { return changes.remove { $0.stage == .saved } }
        numberOfSaves += 1
        for item in items {
            changedPhotos.insert(item.photo)
            saved.items[item.photo] = item
        }
        saved.restrictedTags = library.rules.restrictedTags
        if isOpen(at: library.folder) { self.library = library }
        takeSaved()
    }

    /// Shows what was saved. What is saved meanwhile comes after that, all at once.
    private func takeSaved() {
        guard !isTakingSaved, known != nil, !saved.items.isEmpty else { return }
        isTakingSaved = true
        run { [self] in
            while !isLeft, known != nil, !saved.items.isEmpty {
                known?.saved(restricting: saved.restrictedTags)
                known?.take(Array(saved.items.values))
                saved = Saved()
                changes.update(where: { $0.stage == .saved }, to: { $0.stage = .known })
                await makePhotos()
                if !isLeft { tell(self, .changed) }
            }
            isTakingSaved = false
        }
    }

    /// - Parameter errors: Why each photo is not saved.
    private func note(_ errors: [PhotoPath: any Error], of failed: [UnsavedChange]) {
        var problems: [PhotoPath: Problem] = [:]
        for (photo, error) in errors.sorted(by: { $0.key.path < $1.key.path }) {
            switch error {
            case RecordsError.notAPhoto: lose(photo)
            case ChangeSaving.Failure.isNotDownloaded: download(photo)
            default: problems[photo] = problem(error)
            }
        }
        let failed = failed.filter { problems[$0.photo] != nil }
        if failed.isEmpty { return }
        // It can have changed a file that the refresh has read already (BROWSE-25.2). Once is enough, since each refresh
        // tries it again.
        if !failed.contains(where: \.hasFailed) {
            if isRefreshing { isAskedAgain = true }
            if failed.contains(where: \.change.isOfTagList) { refreshAfterTagList() }
        }
        let ids = Set(failed.map(\.id))
        var isTriedAgain = false
        changes.update(
            where: { ids.contains($0.id) },
            to: { change in
                change.hasFailed = true
                if let problem = problems[change.photo], !problem.isOfAnotherProgram || change.tries >= 2 {
                    change.problem = problem
                } else {
                    (change.tries, change.waits, isTriedAgain) = (change.tries + 1, .aSecond, true)
                }
            })
        guard isTriedAgain else { return }
        Task { [changes, surroundings] in
            try? await surroundings.clock.sleep(for: .seconds(1))
            changes.update(where: { ids.contains($0.id) && $0.waits == .aSecond }, to: { $0.waits = nil })
            changes.library?.saveChanges()
        }
    }

    /// The photo is not there any more, so no change of it is kept (EDITING-11.1).
    private func lose(_ photo: PhotoPath) {
        var texts: [(field: EditedText, text: String)] = []
        for case .text(let field, let text) in changes.unsaved.filter({ $0.photo == photo }).map(\.change) {
            texts.removeAll { $0.field == field }
            if !text.isEmpty { texts.append((field, text)) }
        }
        if changes.hidden.contains(photo) { known?.lose(photo) }
        changes.remove { $0.photo == photo && $0.stage == .unsaved }
        if changes.downloading.contains(photo), let file = file(of: photo) { downloads.stop(file) }
        tell(
            self, .lost(LostPhoto(library: id, photo: photo, texts: texts, isHidden: changes.hidden.contains(photo))))
    }

    private func file(of photo: PhotoPath) -> URL? {
        library?.folder.appendingPathComponent(photo.path, isDirectory: false)
    }

    /// Fetches a photo of which nobody has read what it carries, and saves its changes then (EDITING-10.1).
    private func download(_ photo: PhotoPath) {
        // One that arrived and is not there again counts as not fetched, or the app would ask for it for ever.
        guard changes.arrived.remove(photo) == nil else { return noteNotFetched(photo) }
        changes.update(
            where: { $0.isOf(photo) && $0.stage == .unsaved }, to: { ($0.waits, $0.problem) = (.download, nil) })
        guard let file = file(of: photo), changes.downloading.insert(photo).inserted else { return }
        // The right to the folder stays until then, and `Work.finish` does not wait for the network.
        running += 1
        let download = downloads.fetch(file)
        Task {
            let hasArrived = await download.value
            running -= 1
            closeFolder()
            changes.downloading.remove(photo)
            if hasArrived {
                changes.arrived.insert(photo)
                changes.update(where: { $0.photo == photo && $0.waits == .download }, to: { $0.waits = nil })
                changes.library?.saveChanges()
            } else {
                noteNotFetched(photo)
            }
            if let library = changes.library { library.tell(library, .progressed) }
        }
    }

    private func noteNotFetched(_ photo: PhotoPath) {
        changes.update(
            where: { $0.isOf(photo) && $0.stage == .unsaved },
            to: {
                ($0.waits, $0.hasFailed) = (nil, true)
                $0.problem = .failed(LibraryError.notDownloaded(file: photo.path))
            })
    }

    /// The library is taken from the list, and a person agreed to lose what is not saved.
    func forgetChanges() {
        for photo in changes.downloading { file(of: photo).map(downloads.stop) }
        changes.remove { _ in true }
        changes.updateSets(where: { _ in true }, to: { $0.folders = [] })
        changes.ofTags = nil
    }

    // MARK: - Folders that are sets

    /// Those of the last list.
    private var listedSets: Set<String> = []
    /// What was saved of folders, also before that list came, until a refresh finds the same.
    private var savedSets: [String: Bool] = [:]

    /// The folders that are sets, also by what is not saved yet (BROWSE-66.1).
    var sets: Set<String> {
        let saved = listedSets.filter { savedSets[$0] == nil }.union(savedSets.filter { $0.value }.keys)
        return changes.sets.reduce(into: saved) { sets, new in
            if new.areSets { sets.formUnion(new.folders) } else { sets.subtract(new.folders) }
        }
    }

    /// A person says at once of these folders that they are sets, or are none any more.
    func change(_ folders: [String], areSets: Bool) {
        changes.add(folders, areSets: areSets)
        saveChanges()
    }

    /// - Parameter now: What the tag files of those in `savedSets` say after the refresh that has found `sets`: it can have
    ///   read one before that was changed.
    private func take(_ now: [String: Bool], after sets: Set<String>) {
        (listedSets, savedSets) = (sets, now.filter { sets.contains($0.key) != $0.value })
    }

    private func save(_ new: UnsavedSets) async {
        begin()
        defer { end() }
        let slow = Task {
            try? await surroundings.clock.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            isSaveOfSetsSlow = true
            tell(self, .progressed)
        }
        let result: Result<(MarkedFolders, now: [String: Bool]), any Error>
        do {
            result = .success(try await Self.save(new, in: try await findLibrary()))
        } catch {
            result = .failure(error)
        }
        slow.cancel()
        isSaveOfSetsSlow = false
        guard changes.sets.contains(where: { $0.id == new.id }) else { return }
        if changes.library !== self {
            // It was opened again, maybe at another place, where this has to be too.
            changes.isAskedAgain = true
            return
        }
        var problem: Problem?
        switch result {
        case .success((let marked, let now)):
            let left = marked.unsaved.map(\.folder)
            for folder in Set(new.folders).subtracting(left + marked.gone) {
                savedSets[folder] = now[folder] ?? new.areSets
            }
            numberOfSaves += 1
            changes.updateSets(where: { $0.id == new.id }, to: { ($0.folders, $0.isLogged) = (left, true) })
            problem = marked.unsaved.first.map { self.problem($0.error) }
            if !marked.gone.isEmpty { lose(marked.gone) }
        case .failure(let error):
            problem = self.problem(error)
        }
        if let problem { note(problem, ofSets: new.id) }
        tell(self, isLeft ? .progressed : .changed)
    }

    private func note(_ problem: Problem, ofSets id: Int) {
        var isTriedAgain = false
        changes.updateSets(
            where: { $0.id == id },
            to: { sets in
                if !problem.isOfAnotherProgram || sets.tries >= 2 {
                    sets.problem = problem
                } else {
                    (sets.tries, sets.waitsASecond, isTriedAgain) = (sets.tries + 1, true, true)
                }
            })
        guard isTriedAgain else { return }
        Task { [changes, surroundings] in
            try? await surroundings.clock.sleep(for: .seconds(1))
            changes.updateSets(where: { $0.id == id }, to: { $0.waitsASecond = false })
            changes.library?.saveChanges()
        }
    }

    /// The folders are gone, or have no photo any more, which the list does not say yet.
    private func lose(_ folders: [String]) {
        let shown = photos(hiding: true)
        let isHidden = !folders.allSatisfy { shown?.hasPhotos(inFolder: $0) == true }
        tell(self, .lostFolders(LostFolders(library: id, folders: folders, isHidden: isHidden)))
        if !isLeft { refresh() }
    }

    // MARK: - The categories and tags

    /// The changes that `known` has and the changes of photos do not follow yet.
    private var toFollow: [TagEdit] = []
    /// Those of them that are saved, of which the app has not heard yet.
    private var madeTags: [TagEdit] = []
    private var fates = TagFates()
    private(set) var tagProgress: RefreshProgress?
    private(set) var isTagChangeSlow = false
    private var slowTagChange: Task<Void, Never>?

    /// Whether the files can have a part of a change of the categories and tags.
    var isWritingTags: Bool { changes.ofTags?.isSaving == true }

    /// Whether a person can change a category or a tag: not while another such change is saved.
    var canChangeTags: Bool { library != nil && !isPartlyRead && changes.ofTags?.isUnderWay != true }

    /// Where a category or a tag is now that the person changed a moment ago, so that a line can still have the old one.
    /// Nil where it is gone. One that is there again is itself.
    func now(_ tag: TagPath) -> TagPath? {
        photos?.whileShowing.kind(of: tag) == nil ? fates.now(tag) : tag
    }

    /// A person changes the categories and tags.
    /// - Parameter agreed: The question to which they agreed, or nil where there was none.
    func change(_ edit: TagEdit, agreed: Question?, hides: Bool) {
        guard canChangeTags else { return }
        changes.begin(edit, agreed: agreed, hides: hides)
        saveTags()
    }

    /// Does once more what the app says is not finished, once a refresh has told what is in the files.
    func tryTagsAgain() {
        guard let change = changes.ofTags, !change.isUnderWay, change.isRefreshed else { return }
        changes.updateTags { ($0.problem, $0.tries) = (nil, 0) }
        saveTags()
    }

    /// The person does not want the change any more, or begins another one. One that is being written goes on.
    func dropTagChange() {
        if !isWritingTags { changes.ofTags = nil }
        endSlowTagChange()
    }

    private func saveTags() {
        (tagProgress, isTagChangeSlow) = (nil, false)
        slowTagChange?.cancel()
        slowTagChange = Task {
            try? await surroundings.clock.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            isTagChangeSlow = true
            tell(self, .progressed)
        }
        saveChanges()
    }

    private func endSlowTagChange() {
        slowTagChange?.cancel()
        (tagProgress, isTagChangeSlow) = (nil, false)
    }

    /// Finds out what a change does by now, and saves it where nothing is left to ask or to say (TAGMANAGER-10.1).
    private func save(_ change: UnsavedTagChange) async {
        begin()
        defer { end() }
        do {
            var library = try await findLibrary()
            var tagList = change.tagList
            // One that is in the log already ends as it began.
            if tagList?.hasBegunToBeSaved != true {
                let (answer, found) = try await Self.answer(
                    to: change, in: &library, known, changes.all, surroundings.locale)
                guard changes.ofTags?.id == change.id else { return }
                // What another device restricted meanwhile is hidden with the change, and not only by a refresh after it.
                if !isLeft, known?.isUpToDate == true { known?.hideToo(found) }
                switch answer {
                case .asks(let question, let names): return end(change, .asks(question, naming: names))
                case .refused(let text, let names):
                    // Before anything is said, so that what is hidden by now is named no more (TAGMANAGER-10.1).
                    await makePhotos()
                    guard changes.ofTags?.id == change.id else { return }
                    return end(change, .refused(.cannotBe(text, naming: names)))
                case .goes(let new, let restricted):
                    tagList = new
                    // Whatever comes of it, nothing is shown that is restricted then.
                    known?.saved(restricting: restricted)
                }
            }
            guard changes.ofTags?.id == change.id, let tagList else { return }
            changes.updateTags { ($0.tagList, $0.isSaving) = (tagList, true) }
            dropRefresh()
            let (events, progress) = AsyncStream.makeStream(
                of: RefreshProgress.self, bufferingPolicy: .bufferingNewest(1))
            Task { for await progress in events { note(progress, of: change) } }
            defer { progress.finish() }
            let saved = try await Self.save(tagList, after: change.edit, in: library, comparedWith: known) {
                progress.yield($0)
            }
            guard changes.ofTags?.id == change.id else { return }
            await (changes.library ?? self).take(saved, of: change)
        } catch {
            await (changes.library ?? self).note(error, of: change)
        }
    }

    private func note(_ progress: RefreshProgress, of change: UnsavedTagChange) {
        guard changes.ofTags?.id == change.id, isWritingTags else { return }
        tagProgress = progress
        if isTagChangeSlow { tell(self, .progressed) }
    }

    /// Shows a change that was saved, in every list at once.
    private func take(_ saved: SavedTags, of change: UnsavedTagChange) async {
        endSlowTagChange()
        if isOpen(at: saved.library.folder) { library = saved.library }
        let restricted = saved.library.rules.restrictedTags + saved.found.tags
        // Only the rules of a template take off some, of which the person was told.
        let takenOff =
            if case .apply(_, .everything) = change.edit { restrictedTags.without(restricted) } else { [TagPath]() }
        known?.saved(restricting: restricted, takingOff: takenOff)
        // Where the library was opened again, another list can be on the screen, and the refresh of that tells the rest.
        if !isLeft, known?.isUpToDate == true { known?.hideToo(saved.found) }
        if change.edit.isOfPhotos {
            known?.take(saved.items)
            self.saved = Saved()
            changes.update(where: { $0.stage == .saved }, to: { $0.stage = .known })
        }
        noteMade(change.edit)
        await makePhotos()
        guard changes.ofTags?.id == change.id else { return }
        changes.ofTags = nil
        refreshAfterTagList()
        tell(self, .ended(change, .saved(unreadable: saved.unreadable)))
    }

    /// Has what waits for the photos follow a change that is saved, or that is in the log and will be.
    private func follow(_ edit: TagEdit) {
        // Without photos on the screen, there is no moment to wait for.
        if isLeft || photos == nil { changes.follow([edit], in: photos) } else { toFollow.append(edit) }
    }

    private func noteMade(_ edit: TagEdit) {
        fates.note(edit, of: photos?.whileShowing.tagItems ?? [])
        follow(edit)
        madeTags.append(edit)
    }

    private func end(_ change: UnsavedTagChange, _ end: TagEnd) {
        endSlowTagChange()
        let (mayAsk, wasWriting) = (changes.ofTags?.mayAsk == true, isWritingTags)
        changes.ofTags = nil
        if wasWriting {
            refreshAfterTagList()
        } else if case .refused(.cannotBe) = end, !isLeft {
            // The lists are older than what was found just now.
            refresh()
        }
        if mayAsk { tell(self, .ended(change, end)) } else { tell(self, .progressed) }
    }

    private func note(_ error: any Error, of change: UnsavedTagChange) async {
        guard let now = changes.ofTags, now.id == change.id else { return }
        let problem = problem(error)
        // Another program can have changed the tag list since the app looked at it, so the app looks again.
        let isOtherList = error is TagListError
        if (problem.isOfAnotherProgram || isOtherList) && now.tries < 2 {
            if isOtherList {
                changes.updateTags { ($0.tries, $0.tagList) = ($0.tries + 1, nil) }
                changes.isAskedAgain = true
                return
            }
            changes.updateTags { ($0.tries, $0.waitsASecond) = ($0.tries + 1, true) }
            Task { [changes, surroundings] in
                try? await surroundings.clock.sleep(for: .seconds(1))
                guard changes.ofTags?.id == change.id else { return }
                changes.updateTags { $0.waitsASecond = false }
                changes.library?.saveChanges()
            }
            return
        }
        guard now.tagList != nil else { return end(change, .refused(.notUpToDate(problem))) }
        changes.updateTags { ($0.isSaving, $0.isRefreshed, $0.problem) = (false, false, problem) }
        endSlowTagChange()
        if now.tagList?.hasBegunToBeSaved == true {
            follow(change.edit)
            await makePhotos()
        }
        refreshAfterTagList()
        tell(self, .ended(change, .failed))
    }
}

// MARK: - Templates

extension OpenLibrary {
    /// Brings the library up to date, and saves it as a template (TEMPLATES-3.1).
    /// - Parameter replaced: The template of this name, maybe in another case, of which the person was told.
    /// - Returns: False where there is another one, which nobody told them. Throws a `Problem`.
    func saveAsTemplate(_ name: String, replacing replaced: String?) async throws -> Bool {
        begin()
        defer { end() }
        do {
            let library = try await findLibrary()
            let (isSaved, found) = try await Self.save(
                library, asTemplate: name, replacing: replaced,
                comparedWith: known ?? KnownPhotos(last: SortedPhotos(unsorted: []), restrictedTags: []))
            // What another device restricted meanwhile, a tag or a photo, is hidden at once.
            if !isLeft, known?.isUpToDate == true {
                known?.hideToo(found)
                await makePhotos()
                if !isLeft { tell(self, .changed) }
            }
            return isSaved
        } catch {
            throw problem(error)
        }
    }

    /// Adds a template from elsewhere to those of the library, and gives the name that it has here (TEMPLATES-4.1). Throws a
    /// `Problem`.
    func add(_ template: Template) async throws -> String {
        begin()
        defer { end() }
        do {
            return try await Self.add(template, to: try await findLibrary())
        } catch {
            throw problem(error)
        }
    }

    /// Throws a `Problem` (TEMPLATES-9.1).
    func renameTemplate(_ name: String, to newName: String) async throws {
        try await changeTemplates { try $0.renameTemplate(name, to: newName) }
    }

    /// Throws a `Problem` (TEMPLATES-9.1).
    func deleteTemplate(_ name: String) async throws {
        try await changeTemplates { try $0.deleteTemplate(name) }
    }

    private func changeTemplates(_ change: @escaping @Sendable (Library) throws -> Void) async throws {
        begin()
        defer { end() }
        do {
            try await Self.changeTemplates(of: try await findLibrary(), change)
        } catch {
            throw problem(error)
        }
    }

    @concurrent private static func changeTemplates(
        of library: Library, _ change: @Sendable (Library) throws -> Void
    ) async throws {
        try change(library)
    }

    @concurrent private static func save(
        _ library: Library, asTemplate name: String, replacing replaced: String?, comparedWith known: KnownPhotos
    ) async throws -> (isSaved: Bool, found: Restrictions) {
        var library = library
        let found = try Restrictions(bringingUpToDate: &library, comparedWith: known)
        let there = try library.templateNames().first { $0.isTemplateName(name) }
        guard there == nil || there == replaced else { return (false, found) }
        try library.saveAsTemplate(named: there ?? name)
        return (true, found)
    }

    @concurrent private static func add(_ template: Template, to library: Library) async throws -> String {
        try library.add(template)
    }
}

// MARK: - In the library's files

extension OpenLibrary {
    private enum RefreshEvent: Sendable {
        case found(Int)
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

    /// The list of the last refresh, or nil where there is none that can be read, and whether there never was one.
    @concurrent private static func lastList(of library: Library, _ surroundings: Surroundings) async
        -> (photos: (list: SortedPhotos, thumbnails: ThumbnailTable)?, isFirstTime: Bool)
    {
        guard let list = try? library.photoList() else { return (nil, !library.hasPhotoList) }
        let photos = SortedPhotos(list, locale: surroundings.locale)
        return ((photos, ThumbnailTable(for: photos.items, in: library)), false)
    }

    @concurrent private static func bringUpToDate(_ library: inout Library, comparedWith known: KnownPhotos)
        async throws -> Restrictions
    {
        try Restrictions(bringingUpToDate: &library, comparedWith: known)
    }

    /// Refreshes a library once, or, on a Mac, watches it, and tells how far each refresh is and how it ended.
    private static func refresh(_ library: Library, watches: Bool, _ early: EarlyReading)
        -> (events: AsyncStream<RefreshEvent>, task: Task<Void, Never>)
    {
        let (events, continuation) = AsyncStream.makeStream(of: RefreshEvent.self)
        let progress: @Sendable (RefreshProgress) -> Void = { progress in
            if progress.isTold { continuation.yield(.progress(progress)) }
        }
        let last = Mutex(0)
        let found: @Sendable (Int) -> Void = { files in
            // Nor of each of as many folders. A smaller number is that of another refresh.
            let isTold = last.withLock { last in
                guard files < last || files >= last + max(1, last / 100) else { return false }
                last = files
                return true
            }
            if isTold { continuation.yield(.found(files)) }
        }
        let task = Task.detached {
            defer { continuation.finish() }
            #if os(macOS)
                if watches {
                    for await result in library.watch(progress: progress, found: found, early: early.add) {
                        early.end()
                        continuation.yield(.ended(result))
                    }
                    return
                }
            #endif
            var library = library
            do {
                let report = try await library.refresh(progress: progress, found: found, early: early.add)
                early.end()
                continuation.yield(.ended(.success(WatchedRefresh(library: library, report: report))))
            } catch {
                early.end()
                continuation.yield(.ended(.failure(error)))
            }
        }
        return (events, task)
    }

    /// What is known once the app has taken what a first refresh gave.
    private struct KnownEarly: Sendable {
        var known: KnownPhotos
        var thumbnails: ThumbnailTable
        /// As it was brought up to date, where it was just now.
        var library: Library
        var isUpToDateNow = false
    }

    /// - Parameter last: What was known before, or nil where that was nothing.
    /// - Returns: Nil where there is nothing to add to, or once the task is cancelled.
    @concurrent private static func known(
        after given: EarlyReading.Given, _ last: KnownPhotos?, _ thumbnails: ThumbnailTable, _ library: Library,
        _ surroundings: Surroundings
    ) async -> KnownEarly? {
        let locale = surroundings.locale
        var made: KnownEarly
        switch given.list {
        case .begun(let refreshed, let sorted):
            let known = KnownPhotos(
                begun: await sorted.value, restrictedTags: refreshed.library.rules.restrictedTags)
            made = KnownEarly(known: known, thumbnails: thumbnails, library: refreshed.library)
        case .found(let refreshed):
            let list = refreshed.report.list
            let found = Restrictions(in: refreshed.library, notMoved: refreshed.report.upToDate.notMoved)
            let known = KnownPhotos(found: list, found, read: given.read, after: last, locale)
            let table = ThumbnailTable(ThumbnailTable(for: list.items, in: refreshed.library), after: thumbnails)
            made = KnownEarly(known: known, thumbnails: table, library: refreshed.library, isUpToDateNow: true)
        case nil:
            guard let last else { return nil }
            made = KnownEarly(known: last, thumbnails: thumbnails, library: library)
        }
        if Task.isCancelled { return nil }
        made.known = made.known.reading(given.items, locale)
        made.thumbnails = ThumbnailTable(made.thumbnails, adding: given.items, in: library)
        return Task.isCancelled ? nil : made
    }

    /// - Parameter last: The photos so far, which mostly are the same, or in almost the same order.
    @concurrent private static func contents(
        of refreshed: WatchedRefresh, last: SortedPhotos?, _ surroundings: Surroundings
    ) async -> (list: SortedPhotos, thumbnails: ThumbnailTable, found: Restrictions) {
        let list = refreshed.report.list
        // Which folders are sets changes nothing of the photos.
        let same = last.flatMap { $0.list.items == list.items && $0.list.hasFiles(of: list) ? $0 : nil }
        let photos =
            same ?? last.map { SortedPhotos(list, after: $0, locale: surroundings.locale) }
            ?? SortedPhotos(list, locale: surroundings.locale)
        return (
            photos, ThumbnailTable(for: photos.items, in: refreshed.library),
            Restrictions(in: refreshed.library, notMoved: refreshed.report.upToDate.notMoved)
        )
    }

    /// What is so by now of a change of the categories and tags, and what is restricted. `library` then has the tag list
    /// and the rules of that moment.
    @concurrent private static func answer(
        to change: UnsavedTagChange, in library: inout Library, _ known: KnownPhotos?, _ waiting: [UnsavedChange],
        _ locale: Locale
    ) async throws -> (TagAnswer, Restrictions) {
        let now = try library.bringUpToDateWithList()
        var known = known ?? KnownPhotos(last: SortedPhotos(unsorted: []), restrictedTags: [])
        let found = Restrictions(in: library, broughtUpToDate: now, comparedWith: known)
        known.hideToo(found)
        known.take(allOf: now.list)
        let photos = PhotosToShow(known, waiting, tagList: library.tagList, locale: locale)
        guard let scene = TagScene(photos, rules: library.rules, hides: change.hides) else {
            throw Problem.recordNotKnown
        }
        return (scene.answer(change.edit, agreedTo: change.agreed), found)
    }

    private struct SavedTags: Sendable {
        var library: Library
        /// The known photos that changed, with their records after that.
        var items: [PhotoItem]
        var found: Restrictions
        var unreadable: [String]
    }

    /// Whether a library has all of a change that was begun.
    private static func has(_ change: UnsavedTagChange, _ library: Library) -> Bool {
        guard let tagList = change.tagList else { return false }
        // The core does that at once, and the tag list tells nothing of it.
        if case .apply(let template, let use) = change.edit { return template.isIn(library, use) }
        return tagList.isInLibrary
    }

    /// Saves a tag list, or applies the template with which it was made, and gives what the library's files have after that.
    /// `library` was brought up to date before.
    @concurrent private static func save(
        _ tagList: TagList, after edit: TagEdit, in library: Library, comparedWith known: KnownPhotos?,
        progress: @escaping @Sendable (RefreshProgress) -> Void
    ) async throws -> SavedTags {
        var library = library
        var unreadable: [String] = []
        if case .apply(let applied, let use) = edit {
            try library.apply(applied.template, replacingRules: use == .everything)
        } else {
            unreadable = try library.save(tagList, progress: progress).unreadable
        }
        // Where no photo changes with it, no look at all of them is worth the wait.
        guard edit.isOfPhotos else {
            return SavedTags(
                library: library, items: [], found: Restrictions(in: library, notMoved: []), unreadable: unreadable)
        }
        let known = known ?? KnownPhotos(last: SortedPhotos(unsorted: []), restrictedTags: [])
        // What a log restricts is in the rules only after an update, where the library has no settings. The change is saved
        // also where that fails, and then the refresh tells why.
        guard let now = try? library.bringUpToDateWithList() else {
            return SavedTags(
                library: library, items: library.withRecordsNow(known.all.items),
                found: Restrictions(in: library, notMoved: []), unreadable: unreadable)
        }
        return SavedTags(
            library: library, items: known.changed(in: now.list),
            found: Restrictions(in: library, broughtUpToDate: now, comparedWith: known), unreadable: unreadable)
    }

    @concurrent private static func settings(in library: Library) async throws -> SettingsEditing {
        var library = library
        try library.readAgain()
        return try SettingsEditing(of: library)
    }

    @concurrent private static func save(
        _ saving: ChangeSaving, in library: inout Library, _ list: inout PhotoList?
    ) async -> Result<PhotoItem, any Error> {
        Result { try saving.run(in: &library, &list) }
    }

    @concurrent private static func save(_ saving: GroupSaving, in library: inout Library) async -> GroupSaving {
        var saving = saving
        saving.run(in: &library)
        return saving
    }

    /// Gives what the tag files say then, too, where the log has had it since an earlier try: another device can have said
    /// something else of a folder since.
    @concurrent private static func save(
        _ sets: UnsavedSets, in library: Library
    ) async throws -> (MarkedFolders, now: [String: Bool]) {
        let marked = try library.markThose(of: sets.folders, asSets: sets.isLogged ? nil : sets.areSets)
        return (marked, sets.isLogged ? library.setsNow(of: sets.folders) : [:])
    }

    @concurrent private static func setsNow(of folders: Set<String>, in library: Library) async -> [String: Bool] {
        library.setsNow(of: folders)
    }

    /// Those of the photos that are in a list, with their records as the tag files have them now, and the library with
    /// its tag list and its rules.
    @concurrent private static func recordsNow(
        of photos: Set<PhotoPath>, in list: SortedPhotos, _ library: Library, _ restricted: [TagPath],
        after changes: [PhotoPath: [PhotoChange]]
    ) async -> (Library, [PhotoItem]) {
        // What is restricted is never older than the records: a photo can get a tag just after that was restricted.
        var library = library
        let listed = list.items.filter { photos.contains($0.photo) }
        let records = library.withRecordsNow(listed)
        try? library.readAgain()
        let restricted = restricted + library.rules.restrictedTags
        let kept = zip(records, listed).map { now, old in
            now.keepingRestricted(restricted, of: old, after: changes[old.photo] ?? [])
        }
        return (library, kept)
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

extension RefreshProgress {
    /// Whether the screen hears of it, which need not hear of each of 30,000 photos. It does of the first 100, which are on it
    /// long before the next one is done (PHOTOLIST-42.1), and of the last one, after which it says something else
    /// (BROWSE-24.3).
    var isTold: Bool { done == 100 || done == total || done.isMultiple(of: max(1, total / 100)) }
}
