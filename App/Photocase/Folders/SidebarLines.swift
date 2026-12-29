import PhotocaseAppModel
import SwiftUI

/// Everything in the list of the sidebar, one thing after another, as the system's own list has it.
struct SidebarLines: Equatable {
    var sections: [SidebarSection]
    /// The folders that a person opened.
    var open: Set<Place>
    var order: FolderOrder

    /// Nil for the name of a section.
    var all: [PlaceRow?] {
        sections.flatMap { section -> [PlaceRow?] in
            if section.isFolded { return [nil] }
            return [nil] + (section.kind == .folders ? section.rows.seen(open: open).map(\.row) : section.rows)
        }
    }

    /// Whether the person did nothing between the two, so that only the library can have changed.
    func isSameLook(as other: SidebarLines) -> Bool {
        func folded(_ lines: SidebarLines) -> [SidebarSection.Kind] { lines.sections.filter(\.isFolded).map(\.kind) }
        return open == other.open && order == other.order && folded(self) == folded(other)
    }
}

#if os(macOS)
    /// The system's list behind that of SwiftUI, for what the latter does not do.
    @MainActor final class SidebarList {
        fileprivate weak var anchor: NSView?
        private weak var known: NSTableView?
        /// The line that this marks, for as long as the list can still say that a person chose it.
        private var marked: Place?

        /// The nearest one: no other list is in the sidebar.
        private var table: NSTableView? {
            if let known, known.window != nil { return known }
            func table(in view: NSView) -> NSTableView? {
                view as? NSTableView ?? view.subviews.lazy.compactMap(table).first
            }
            var view = anchor?.superview
            while let around = view {
                if let found = table(in: around) {
                    known = found
                    return found
                }
                view = around.superview
            }
            return nil
        }

        /// Leaves at its height the first line that is seen and says the same as before (BROWSE-72.1). The system's list has the
        /// new lines already when this is called, and is as far from its top as it was, so a line more above moves all others.
        func keep(_ old: [PlaceRow?], _ new: [PlaceRow?]) {
            guard let table, let scroller = table.enclosingScrollView, table.numberOfRows == new.count else { return }
            let clip = scroller.contentView
            let seen = clip.bounds.minY + clip.contentInsets.top..<clip.bounds.maxY
            var places: [Place: Int] = [:]
            for (index, row) in new.enumerated() { if let row { places[row.place] = index } }
            for index in table.rows(in: clip.bounds).lowerBound..<min(old.count, new.count) {
                let before = table.rect(ofRow: index)
                if before.minY >= seen.upperBound { return }
                guard before.midY >= seen.lowerBound, let row = old[index], let now = places[row.place],
                    new[now]?.says(theSameAs: row) == true
                else { continue }
                let step = table.rect(ofRow: now).minY - before.minY
                guard step != 0 else { return }
                let moved = clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: step))
                clip.scroll(to: moved.origin)
                return scroller.reflectScrolledClipView(clip)
            }
        }
    }

    extension SidebarList {
        /// Marks the line of the place that is shown. SwiftUI marks only a line that it has drawn: one far down has no mark
        /// where the app itself shows its folder, not even once a person scrolls there.
        func mark(_ place: Place?, in lines: [PlaceRow?]) {
            guard let place, let table, table.numberOfRows == lines.count,
                let row = lines.firstIndex(where: { $0?.place == place }), row != table.selectedRow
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

    extension NSRange {
        fileprivate var lowerBound: Int { location == NSNotFound ? 0 : location }
    }
#else
    /// The system's list behind that of SwiftUI, for what the latter does not do.
    @MainActor final class SidebarList {
        fileprivate weak var anchor: UIView?
        private weak var known: UICollectionView?

        /// The nearest one: no other list is in the sidebar.
        private var list: UICollectionView? {
            if let known, known.window != nil { return known }
            func list(in view: UIView) -> UICollectionView? {
                view as? UICollectionView ?? view.subviews.lazy.compactMap(list).first
            }
            var view = anchor?.superview
            while let around = view {
                if let found = list(in: around) {
                    known = found
                    return found
                }
                view = around.superview
            }
            return nil
        }

        /// Leaves at its height the first line that is seen and says the same as before (BROWSE-72.1).
        func keep(_ old: [PlaceRow?], _ new: [PlaceRow?]) {
            guard let list else { return }
            var starts = [0]
            for section in 0..<list.numberOfSections {
                starts.append(starts[section] + list.numberOfItems(inSection: section))
            }
            // Here the names of the sections are not among the lines.
            let new = new.compactMap(\.self)
            guard starts.last == new.count else { return }
            let before = Dictionary(old.compactMap { $0.map { ($0.place, $0) } }) { first, _ in first }
            let top = list.bounds.minY + list.adjustedContentInset.top
            for cell in list.visibleCells.sorted(by: { $0.frame.minY < $1.frame.minY }) where cell.frame.midY >= top {
                guard let index = list.indexPath(for: cell), let now = list.layoutAttributesForItem(at: index)
                else { continue }
                let row = new[starts[index.section] + index.item]
                guard before[row.place].map(row.says) == true else { continue }
                let lowest = -list.adjustedContentInset.top
                let highest = max(
                    lowest, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height)
                let height = list.contentOffset.y + now.frame.minY - cell.frame.minY
                list.contentOffset.y = min(max(height, lowest), highest)
                return
            }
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
