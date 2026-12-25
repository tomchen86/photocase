import PhotocaseAppModel
import SwiftUI

#if os(macOS)
    typealias PlatformLayout = NSCollectionViewLayout
    typealias PlatformAttributes = NSCollectionViewLayoutAttributes
#else
    typealias PlatformLayout = UICollectionViewLayout
    typealias PlatformAttributes = UICollectionViewLayoutAttributes
#endif

/// Tells the collection view where everything is, from the plan and the zoom.
final class GridPlacing: PlatformLayout {
    static let head = "head"

    var plan = GridPlan()
    var zoom: GridZoom? {
        // The view must not scroll while it is drawn larger or smaller, so its content keeps its height.
        didSet { if zoom == nil { heldHeight = nil } else if heldHeight == nil { heldHeight = plan.height } }
    }
    private var heldHeight: CGFloat?
    /// The part of the view that no bar covers, from the top of its content.
    var visible: () -> (top: CGFloat, clearTop: CGFloat) = { (0, 0) }

    override var collectionViewContentSize: CGSize {
        CGSize(width: plan.width, height: heldHeight ?? plan.height)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        // The labels that stay at the top move against the rest.
        true
    }

    func frame(of place: IndexPath) -> CGRect {
        drawn(plan.parts[place.section].frame(of: place.item))
    }

    private func drawn(_ frame: CGRect) -> CGRect {
        zoom?.place(frame, top: visible().top) ?? frame
    }

    private func item(_ place: IndexPath) -> PlatformAttributes {
        #if os(macOS)
            let attributes = PlatformAttributes(forItemWith: place)
        #else
            let attributes = PlatformAttributes(forCellWith: place)
        #endif
        attributes.frame = frame(of: place)
        return attributes
    }

    private func head(of index: Int) -> PlatformAttributes {
        let part = plan.parts[index]
        let attributes = PlatformAttributes(
            forSupplementaryViewOfKind: Self.head, with: IndexPath(item: 0, section: index))
        var frame = drawn(CGRect(x: 0, y: part.top, width: plan.width, height: part.headHeight))
        if part.isPinned {
            let end = drawn(CGRect(x: 0, y: part.top, width: 1, height: part.bottom - part.top)).maxY
            // It can be read while the grid is wider than the view. The next one pushes it away.
            frame.origin.x = max(frame.minX, 0)
            frame.origin.y = min(max(frame.minY, visible().clearTop), max(frame.minY, end - frame.height))
            attributes.zIndex = 1
        }
        attributes.frame = frame
        return attributes
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [PlatformAttributes] {
        var (top, bottom) = (rect.minY, rect.maxY)
        if let zoom {
            (top, bottom) = (
                zoom.height(inPlan: top, top: visible().top), zoom.height(inPlan: bottom, top: visible().top)
            )
        }
        return plan.parts(from: top, to: bottom).flatMap { index in
            let part = plan.parts[index]
            let items = part.items(from: top, to: bottom).map { item(IndexPath(item: $0, section: index)) }
            return part.headHeight > 0 ? items + [head(of: index)] : items
        }
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> PlatformAttributes? {
        exists(indexPath) ? item(indexPath) : nil
    }

    override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath)
        -> PlatformAttributes?
    {
        plan.parts.indices.contains(indexPath.section) ? head(of: indexPath.section) : nil
    }

    /// The system can still ask for what was there before.
    private func exists(_ place: IndexPath) -> Bool {
        plan.parts.indices.contains(place.section) && place.item < plan.parts[place.section].count
    }
}
