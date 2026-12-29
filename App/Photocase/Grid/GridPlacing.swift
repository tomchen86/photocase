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
    /// From where on the view shows its content.
    var top: () -> CGFloat = { 0 }

    override var collectionViewContentSize: CGSize {
        CGSize(width: plan.width, height: heldHeight ?? plan.height)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        // What is drawn larger or smaller stands where it does on the screen, not in the content.
        true
    }

    func frame(of place: IndexPath) -> CGRect {
        drawn(plan.parts[place.section].frame(of: place.item))
    }

    private func drawn(_ frame: CGRect) -> CGRect {
        zoom?.place(frame, top: top()) ?? frame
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
        attributes.frame = drawn(CGRect(x: 0, y: part.top, width: plan.width, height: part.headHeight))
        return attributes
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [PlatformAttributes] {
        var (top, bottom) = (rect.minY, rect.maxY)
        if let zoom {
            (top, bottom) = (zoom.height(inPlan: top, top: self.top()), zoom.height(inPlan: bottom, top: self.top()))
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
