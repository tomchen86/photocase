import PhotocaseAppModel
import SwiftUI

/// Everything in the list of the sidebar, as the system's own list has it.
struct SidebarLines: Equatable {
    var sections: [SidebarSection]
    /// The folders that a person opened.
    var open: Set<Place>
    var order: FolderOrder

    /// The lines of each section, below its name.
    var all: [[PlaceRow]] {
        sections.map { section in
            if section.isFolded { return [] }
            return section.kind == .folders ? section.rows.seen(open: open).map(\.row) : section.rows
        }
    }

    /// Whether the person did nothing between the two, so that only the library can have changed. The lines from before it can be
    /// shown have no numbers, and are nothing to hold on to: they would take the sidebar along at each start.
    func isSameLook(as other: SidebarLines) -> Bool {
        func folded(_ lines: SidebarLines) -> [SidebarSection.Kind] { lines.sections.filter(\.isFolded).map(\.kind) }
        return other.sections.first?.rows.first?.count != nil && open == other.open && order == other.order
            && folded(self) == folded(other)
    }

    /// Where the lines are that say the same in both, by where they were.
    fileprivate func places(since old: SidebarLines) -> [IndexPath: IndexPath] {
        let all = all
        var now: [Place: IndexPath] = [:]
        for (section, rows) in all.enumerated() {
            for (item, row) in rows.enumerated() { now[row.place] = [section, item] }
        }
        var places: [IndexPath: IndexPath] = [:]
        for (section, rows) in old.all.enumerated() {
            for (item, row) in rows.enumerated() {
                guard let index = now[row.place], all[index[0]][index[1]].says(theSameAs: row) else { continue }
                places[[section, item]] = index
            }
        }
        return places
    }
}

extension PlatformView {
    /// The nearest view of a kind in the sidebar, which has no other list. Where a later system has another view there, nil,
    /// and not a list or the grid beside the sidebar.
    fileprivate func nearest<Wanted>(_ type: Wanted.Type) -> Wanted? {
        func first(in view: PlatformView) -> Wanted? { view as? Wanted ?? view.subviews.lazy.compactMap(first).first }
        return sequence(first: self, next: \.superview).lazy.prefix { !$0.hasColumns }.compactMap(first).first
    }

    private var hasColumns: Bool {
        #if os(macOS)
            self is NSSplitView
        #else
            next is UISplitViewController
        #endif
    }
}

#if os(macOS)
    /// The system's list behind that of SwiftUI, for what the latter does not do.
    @MainActor final class SidebarList {
        fileprivate weak var anchor: NSView?
        private weak var known: NSTableView?
        /// The line that this marks, for as long as the list can still say that a person chose it.
        private var marked: Place?

        private var table: NSTableView? {
            if let known, known.window != nil { return known }
            known = anchor?.nearest(NSTableView.self)
            return known
        }

        /// Leaves at its height the first line that is seen and says the same as before (BROWSE-72.2). The system's list has the
        /// new lines already when this is called, and is as far from its top as it was, so a line more above moves all others.
        func keep(_ old: SidebarLines, _ new: SidebarLines) {
            let (before, now) = (old.all.places, new.all.places)
            guard let table, let scroller = table.enclosingScrollView, table.numberOfRows == now.count else { return }
            let clip = scroller.contentView
            // At its very top it stays there.
            guard clip.bounds.minY > 1 - clip.contentInsets.top else { return }
            let seen = clip.bounds.minY + clip.contentInsets.top..<clip.bounds.maxY
            let places = new.places(since: old)
            for index in before.indices.prefix(now.count).dropFirst(max(0, table.rows(in: clip.bounds).location)) {
                let height = table.rect(ofRow: index)
                if height.minY >= seen.upperBound { return }
                guard height.midY >= seen.lowerBound, let place = before[index].flatMap({ places[$0] }),
                    let row = now.firstIndex(of: place)
                else { continue }
                let step = table.rect(ofRow: row).minY - height.minY
                guard step != 0 else { return }
                clip.scroll(to: clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: step)).origin)
                return scroller.reflectScrolledClipView(clip)
            }
        }

        /// Marks the line of the place that is shown. SwiftUI marks only a line that it has drawn: one far down has no mark
        /// where the app itself shows its folder, not even once a person scrolls there.
        func mark(_ place: Place?, in lines: SidebarLines) {
            // One that the list never told of must not take the place of a press later.
            if place != marked { marked = nil }
            let all = lines.all
            let places = all.places
            // Under a button that is down the list has the pressed line already, and tells of it once the button is up.
            guard let place, NSEvent.pressedMouseButtons == 0, let table, table.numberOfRows == places.count,
                let row = places.firstIndex(where: { $0.map { all[$0[0]][$0[1]].place == place } ?? false }),
                row != table.selectedRow
            else { return }
            marked = place
            table.selectRowIndexes([row], byExtendingSelection: false)
        }

        /// Whether the list says only what `mark` did. Taken for a press, it would lead back to that folder from one inside it.
        func isMarking(_ place: Place?) -> Bool {
            defer { marked = nil }
            return place != nil && place == marked
        }
    }

    extension [[PlaceRow]] {
        /// What each line of the system's list is, in which the name of a section is a line, too: that is nil.
        fileprivate var places: [IndexPath?] {
            enumerated().flatMap { section, rows in [nil] + rows.indices.map { [section, $0] as IndexPath } }
        }
    }

    /// Tells a `SidebarList` where it is.
    struct SidebarAnchor: NSViewRepresentable {
        let list: SidebarList

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            list.anchor = view
            return view
        }

        func updateNSView(_ view: NSView, context: Context) {}
    }
#else
    /// The system's list behind that of SwiftUI, for what the latter does not do.
    @MainActor final class SidebarList {
        fileprivate weak var anchor: UIView?
        private weak var known: UICollectionView?

        private var list: UICollectionView? {
            if let known, known.window != nil { return known }
            known = anchor?.nearest(UICollectionView.self)
            return known
        }

        /// Leaves at its height the first line that is seen and says the same as before (BROWSE-72.2). The system's list has the
        /// new lines already when this is called, but is still laid out as before.
        func keep(_ old: SidebarLines, _ new: SidebarLines) {
            guard let list,
                (0..<list.numberOfSections).map(list.numberOfItems(inSection:)) == new.all.map(\.count)
            else { return }
            let top = list.bounds.minY + list.adjustedContentInset.top
            // At its very top it stays there.
            guard top > 1 else { return }
            let seen = (list.collectionViewLayout.layoutAttributesForElements(in: list.bounds) ?? [])
                .filter { $0.representedElementCategory == .cell && $0.frame.midY >= top }
                .map { (index: $0.indexPath, height: $0.frame.minY) }
                .sorted { $0.height < $1.height }
            let places = new.places(since: old)
            guard let line = seen.first(where: { places[$0.index] != nil }), let place = places[line.index] else {
                return
            }
            list.layoutIfNeeded()
            guard let now = list.layoutAttributesForItem(at: place)?.frame.minY, now != line.height else { return }
            let lowest = -list.adjustedContentInset.top
            let highest = max(lowest, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height)
            list.contentOffset.y = min(max(list.contentOffset.y + now - line.height, lowest), highest)
        }
    }

    /// Tells a `SidebarList` where it is.
    struct SidebarAnchor: UIViewRepresentable {
        let list: SidebarList

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            list.anchor = view
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {}
    }
#endif
