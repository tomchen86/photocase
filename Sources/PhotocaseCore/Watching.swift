#if os(macOS)
    import CoreServices
    import Foundation
    import Synchronization

    extension Library {
        /// Refreshes the library once, and again after another program or a cloud drive changed its files. A refresh
        /// that failed is given as its error, and the watching goes on. `progress`, `found`, and `early` are told about each
        /// refresh.
        ///
        /// It does not refresh for what this program writes, such as a tag that the app gives: show that yourself, or
        /// refresh. On a network share the system does not tell what another computer changes.
        ///
        /// The watching ends when the task that iterates is cancelled, or the stream is let go. Until then it goes on,
        /// also while nobody reads the stream, which then keeps only the newest result.
        /// Where the folder cannot be watched, the one result is an error that names it.
        public func watch(
            progress: (@Sendable (RefreshProgress) -> Void)? = nil, found: (@Sendable (Int) -> Void)? = nil,
            early: (@Sendable (EarlyPhotos) -> Void)? = nil
        ) -> AsyncStream<Result<WatchedRefresh, any Error>> {
            AsyncStream(bufferingPolicy: .bufferingNewest(1)) { results in
                let task = Task {
                    await watch(giving: results, progress: progress, found: found, early: early)
                    results.finish()
                }
                results.onTermination = { _ in task.cancel() }
            }
        }

        private func watch(
            giving results: AsyncStream<Result<WatchedRefresh, any Error>>.Continuation,
            progress: (@Sendable (RefreshProgress) -> Void)?, found: (@Sendable (Int) -> Void)?,
            early: (@Sendable (EarlyPhotos) -> Void)?
        ) async {
            // From before the first refresh, so that no change during it is missed.
            guard let changes = FolderChanges(of: folder) else {
                results.yield(
                    Result {
                        try checkIsThere()
                        throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: folder.path])
                    })
                return
            }
            var library = self
            while !Task.isCancelled {
                changes.forget()
                // This clock stands still while the Mac sleeps.
                let begin = SuspendingClock.now
                var missing: String?
                do {
                    let refreshed = try await library.refreshed(progress: progress, found: found, early: early)
                    results.yield(.success(WatchedRefresh(library: library, report: refreshed.report)))
                    if refreshed.lacksListOfCache { missing = PhotoListCache.list }
                } catch {
                    if Task.isCancelled { return }
                    results.yield(.failure(error))
                    if case .notDownloaded(let file, _)? = error as? LibraryError { missing = file }
                }
                let lookout = missing.map { library.lookOut(for: $0, telling: changes) }
                defer { lookout?.cancel() }
                // Only while somebody is at work in the folder, and for a file that was missing nothing waits longer than for it.
                let rests = missing == nil && changes.hasAny
                let rest = rests ? FolderChanges.pause(after: SuspendingClock.now - begin) : .zero
                guard await changes.haveSettled(notBefore: .now + rest) else { return }
            }
        }

        /// Looks for a file after a refresh that failed for want of it, or went without it: at once, since it can have come
        /// while the refresh still ran, and then every second. A drive that brings a file need not change the folder in a way
        /// that the system reports, and the attempt to fetch the file can itself be reported as a change of it.
        private func lookOut(for file: String, telling changes: FolderChanges) -> Task<Void, Never> {
            Task { [cloudDrive, file = folder.appendingPathComponent(file)] in
                while !Task.isCancelled {
                    if cloudDrive.isDownloaded(file) { return changes.note() }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }

    /// Notices what other programs and cloud drives change in a library.
    final class FolderChanges: Sendable {
        /// A burst of changes is over once this much time went by without another. Changes that follow each other by less
        /// than a second belong together, and the system tells of them with some delay.
        private static let quiet = Duration.seconds(1.5)

        /// How long the core rests after a refresh that took `time`. While another program sorts a large library for an
        /// hour, one refresh would otherwise follow the other all the time.
        static func pause(after time: Duration) -> Duration { min(time, .seconds(60)) }

        private let latest: Latest
        private let stream: Stream

        /// Nil when the system cannot watch the folder.
        init?(of folder: URL) {
            guard let path = realpath(folder.path, nil) else { return nil }
            defer { free(path) }
            let latest = Latest()
            guard let stream = Stream(of: String(cString: path), telling: latest) else { return nil }
            self.latest = latest
            self.stream = stream
        }

        func note() { latest.note() }

        /// Forgets the changes so far. The refresh that starts now finds them.
        func forget() { latest.time.withLock { $0 = nil } }

        /// Whether one came since.
        var hasAny: Bool { latest.time.withLock { $0 != nil } }

        /// Waits for a change, then until a burst of them is over, and at least until `next`. Returns false when the task is
        /// cancelled.
        func haveSettled(notBefore next: ContinuousClock.Instant) async -> Bool {
            var signals = latest.signals.makeAsyncIterator()
            while !Task.isCancelled {
                guard let time = latest.time.withLock({ $0 }) else {
                    await signals.next()
                    continue
                }
                let rest = max(time + Self.quiet, next) - .now
                if rest <= .zero { return true }
                try? await Task.sleep(for: rest)
            }
            return false
        }

        /// Whether a change at a path, written from the library's folder, can change the photo list.
        static func matters(_ path: String) -> Bool {
            let names = path.split(separator: "/")
            guard !names.contains(where: { $0.hasPrefix(".") }), !Library.isOfPrototype(path) else { return false }
            guard let first = names.first, Library.isOwnFolder(first) else {
                // The files of a library inside this one are its own affair.
                return !names.contains(where: Library.isOwnFolder)
            }
            let path = path.lowercased()
            // Of the library's own files: not the cache, which is the core's, nor the templates.
            return names.count == 1 || path == Library.settingsFile || path == Library.tagListFile
                || path == DeviceLogs.directory || path.hasPrefix(DeviceLogs.directory + "/")
        }

        /// When the last change came that matters.
        fileprivate final class Latest: Sendable {
            let time = Mutex<ContinuousClock.Instant?>(nil)
            let signals: AsyncStream<Void>
            private let signal: AsyncStream<Void>.Continuation

            init() {
                (signals, signal) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
            }

            func note() {
                time.withLock { $0 = .now }
                signal.yield()
            }
        }

        /// The system's file events for a folder and everything in it, without those of this program's own writes.
        private final class Stream: @unchecked Sendable {
            private let events: FSEventStreamRef

            private final class Listener {
                let root: String
                let latest: Latest

                init(root: String, latest: Latest) {
                    self.root = root
                    self.latest = latest
                }

                func hear(_ paths: [String]) {
                    let folder = URL(fileURLWithPath: root)
                    let isRelevant = paths.contains { path in
                        // A path that is not under the folder as it is written here: better a refresh too many.
                        guard path.hasPrefix(root) else { return true }
                        let inside = String(path.dropFirst(root.count).drop { $0 == "/" })
                        return FolderChanges.matters(inside) && !Package.holds(inside, in: folder)
                    }
                    if isRelevant { latest.note() }
                }
            }

            init?(of root: String, telling latest: Latest) {
                let listener = Listener(root: root, latest: latest)
                var context = FSEventStreamContext(
                    version: 0, info: Unmanaged.passUnretained(listener).toOpaque(),
                    retain: { info in
                        info.map { UnsafeRawPointer(Unmanaged<Listener>.fromOpaque($0).retain().toOpaque()) }
                    },
                    release: { info in
                        if let info { Unmanaged<Listener>.fromOpaque(info).release() }
                    },
                    copyDescription: nil)
                let flags =
                    kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                    | kFSEventStreamCreateFlagIgnoreSelf
                guard
                    let events = FSEventStreamCreate(
                        nil,
                        { _, info, _, paths, _, _ in
                            guard let info else { return }
                            let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
                            Unmanaged<Listener>.fromOpaque(info).takeUnretainedValue().hear(paths)
                        }, &context, [root] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.1,
                        FSEventStreamCreateFlags(flags))
                else { return nil }
                FSEventStreamSetDispatchQueue(events, DispatchQueue(label: "photocase.watch"))
                self.events = events
                guard FSEventStreamStart(events) else { return nil }
            }

            deinit {
                FSEventStreamStop(events)
                FSEventStreamInvalidate(events)
                FSEventStreamRelease(events)
            }
        }
    }
#endif
