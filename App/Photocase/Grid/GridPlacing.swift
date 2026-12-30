import PhotocaseAppModel
import SwiftUI

#if os(macOS)
    typealias PlatformLayout = NSCollectionViewLayout
    typealias PlatformAttributes = NSCollectionViewLayoutAttributes
#else
    typealias PlatformLayout = UICollectionViewLayout
    typealias PlatformAttributes = UICollectionViewLayoutAttributes
#endif

/// Tells the collection view where everything is, from the plan.
final class GridPlacing: PlatformLayout {
    static let head = "head"

    var plan = GridPlan()
    /// Down to which height of the plan photos have cells, while these are made. Nil once all have.
    var made: CGFloat?

    override var collectionViewContentSize: CGSize { CGSize(width: plan.width, height: plan.height) }

    func frame(of place: IndexPath) -> CGRect { plan.parts[place.section].frame(of: place.item) }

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
        attributes.frame = CGRect(x: 0, y: part.top, width: plan.width, height: part.headHeight)
        return attributes
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [PlatformAttributes] {
        plan.parts(from: rect.minY, to: rect.maxY).flatMap { index in
            let part = plan.parts[index]
            let items = part.items(from: rect.minY, to: min(rect.maxY, made ?? rect.maxY))
                .map { item(IndexPath(item: $0, section: index)) }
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
