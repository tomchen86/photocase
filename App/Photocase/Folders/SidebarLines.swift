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
#endif
