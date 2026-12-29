import Foundation
import PhotocaseCore
import Synchronization

/// What the first refresh of a library gives before it ends (PHOTOLIST-42.1), until the app takes it. The refresh fills it
/// while it runs, so that the main actor need not hear of each of 30,000 photos.
final class EarlyReading: Sendable {
    /// What nobody has taken yet.
    struct Given: Sendable {
        enum List: Sendable {
            /// Nothing is up to date yet. Its photos are sorted meanwhile, which can take a while.
            case begun(WatchedRefresh, Task<SortedPhotos, Never>)
            case found(WatchedRefresh)
        }
        /// Nil once it was taken.
        fileprivate(set) var list: List?
        /// The photos that were read since that list was given.
        fileprivate(set) var items: [PhotoItem] = []
        /// All that were read since the refresh began.
        fileprivate(set) var read: Set<PhotoPath> = []
        /// Tells the lists apart. Zero while no refresh gives any.
        fileprivate var number = 0
    }

    private let given = Mutex((now: Given(), lists: 0))
    private let locale: Locale

    init(_ locale: Locale) { self.locale = locale }

    func add(_ photos: EarlyPhotos) {
        given.withLock { given in
            switch photos {
            case .begun(let refreshed):
                let sorted = Task.detached(priority: .userInitiated) { [locale] in
                    SortedPhotos(refreshed.report.list, locale: locale)
                }
                given.lists += 1
                given.now = Given(list: .begun(refreshed, sorted), number: given.lists)
            case .found(let refreshed):
                given.lists += 1
                (given.now.list, given.now.items, given.now.number) = (.found(refreshed), [], given.lists)
            case .read(let item):
                given.now.items.append(item)
                given.now.read.insert(item.photo)
            }
        }
    }

    /// The refresh has ended, and tells all of this itself.
    func end() { given.withLock { $0.now = Given() } }

    /// What is there now, or nil where nothing new is. `taken` has to follow once it is shown.
    var now: Given? {
        given.withLock { $0.now.number == 0 || $0.now.list == nil && $0.now.items.isEmpty ? nil : $0.now }
    }

    /// Leaves what has come since.
    func taken(_ taken: Given) {
        given.withLock { given in
            guard given.now.number == taken.number else { return }
            given.now.list = nil
            given.now.items.removeFirst(taken.items.count)
        }
    }
}
