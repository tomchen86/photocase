#if os(iOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI

    typealias HostingController = UIHostingController

    /// The grid of the photos of a place.
    struct PhotoGrid: UIViewRepresentable {
        let model: AppModel
        let index: Int
        /// What covers it.
        let bars: EdgeInsets
        let behind: GridBehind
        var inset: CGFloat = 0
        @Environment(\.dynamicTypeSize) private var typeSize

        func makeCoordinator() -> GridController { GridController(model: model, behind: behind) }
        func makeUIView(context: Context) -> GridView { context.coordinator.view }
        func updateUIView(_ view: GridView, context: Context) {
            view.bars = bars
            context.coordinator.update(index, typeSize, inset)
            view.showRefresh(model.isRefreshing)
        }
    }

    /// The system's collection view, with what the grid needs of it.
    final class GridView: UICollectionView {
        /// Gone before the grid is, which the system still lays out while it leaves the screen.
        private weak var controller: GridController?
        /// The system draws it above everything else for as long as its menu is open.
        fileprivate(set) var photoOfMenu: PhotoPath?
        /// Of a refresh that a person pulls for.
        private let sign = UIRefreshControl()

        init(_ controller: GridController) {
            self.controller = controller
            super.init(frame: .zero, collectionViewLayout: controller.placing)
            backgroundColor = .clear
            alwaysBounceVertical = true
            // It knows itself what covers it, and the photos reach under the camera at the side.
            contentInsetAdjustmentBehavior = .never
            topEdgeEffect.style = .soft
            register(PhotoCell.self, forCellWithReuseIdentifier: "photo")
            register(HostingCell.self, forCellWithReuseIdentifier: "place")
            register(
                HostingCell.self, forSupplementaryViewOfKind: GridPlacing.head, withReuseIdentifier: GridPlacing.head)
            (dataSource, delegate) = (controller, controller)
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch))
            pinch.delegate = controller
            addGestureRecognizer(pinch)
            sign.addAction(
                UIAction { [unowned self] _ in self.controller?.model.perform(.refresh) }, for: .valueChanged)
            refreshControl = sign
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            controller?.viewHasSize()
            controller?.viewWasLaidOut()
            controller?.watch()
            showSign()
        }

        /// The sign is seen while the refresh runs, and before that only while a person pulls and it stands above the
        /// photos: on an iPhone it is where the row is, which makes room only once the refresh runs.
        private func showSign() {
            let isUnderRow = sign.superview !== self && controller?.model.filterBar != nil
            let isPulled = top < -insets.top && !isUnderRow
            if sign.isHidden == (sign.isRefreshing || isPulled) { sign.isHidden.toggle() }
        }

        // MARK: For the controller

        var top: CGFloat { bounds.minY }
        var viewport: CGSize { bounds.size }
        var insets: UIEdgeInsets { adjustedContentInset }
        var pixels: CGFloat { traitCollection.displayScale }
        var pictures: CALayer { layer }
        var isOnScreen: Bool { window != nil }

        var faces: [(IndexPath, PhotoFace)] {
            indexPathsForVisibleItems.compactMap { place in
                (cellForItem(at: place) as? PhotoCell).map { (place, $0.face) }
            }
        }

        /// What covers the grid. The system tells its scroll views only of its own bars, or of none. It adds the room of the
        /// sign to the inset while a refresh runs that was pulled for, and takes as much away at the end.
        var bars = EdgeInsets() {
            didSet {
                guard bars != oldValue else { return }
                let top = contentOffset
                var inset = contentInset
                inset.top += bars.top - oldValue.top
                inset.bottom += bars.bottom - oldValue.bottom
                contentInset = inset
                // Under a finger the system would put it at its top for a moment.
                if isDragging { contentOffset = top }
                setNeedsLayout()
            }
        }

        func layOutNow() {
            collectionViewLayout.invalidateLayout()
            layoutIfNeeded()
        }

        func scroll(to top: CGFloat) {
            // The system lays the grid out within its own animation when a refresh ends that was pulled for.
            UIView.performWithoutAnimation { contentOffset.y = top }
        }

        func stopScrolling() {
            setContentOffset(contentOffset, animated: false)
        }

        /// The sign at the top stays for as long as the refresh runs that a person pulled for. To end it stops a grid
        /// that glides, so that waits until the grid is at rest.
        func showRefresh(_ isRunning: Bool) {
            guard !isRunning, !isDragging, !isDecelerating, sign.isRefreshing else { return }
            sign.endRefreshing()
        }

        func closeMenu() {
            contextMenuInteraction?.dismissMenu()
            photoOfMenu = nil
        }

        // MARK: Fingers and keys

        @objc private func pinch(_ fingers: UIPinchGestureRecognizer) {
            switch fingers.state {
            case .began, .changed:
                // The same two fingers would scroll it, too.
                isScrollEnabled = false
                let place = fingers.location(in: self)
                controller?.pinch(to: fingers.scale, at: CGPoint(x: place.x, y: place.y - top))
            case .ended, .cancelled, .failed:
                isScrollEnabled = true
                controller?.endPinch()
            default: break
            }
        }

        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { takeKeys() }
        }

        /// The arrow keys of an iPad go to the photos.
        func takeKeys() {
            if traitCollection.userInterfaceIdiom == .pad { becomeFirstResponder() }
        }

        /// Without a view of its own the system would show its keyboard with every menu that is opened over the grid.
        override var inputView: UIView? { noInput }
        private let noInput = UIView()

        override var keyCommands: [UIKeyCommand]? {
            guard traitCollection.userInterfaceIdiom == .pad else { return super.keyCommands }
            let arrows = Self.arrows.keys.map { key in
                let command = UIKeyCommand(input: key, modifierFlags: [], action: #selector(pressArrow))
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
            return arrows + [UIKeyCommand(input: " ", modifierFlags: [], action: #selector(pressSpace))]
        }

        @objc private func pressSpace() { controller?.model.press(.space) }

        private static let arrows: [String: AppModel.Direction] = [
            UIKeyCommand.inputLeftArrow: .left, UIKeyCommand.inputRightArrow: .right,
            UIKeyCommand.inputUpArrow: .up, UIKeyCommand.inputDownArrow: .down,
        ]

        @objc private func pressArrow(_ command: UIKeyCommand) {
            if let direction = command.input.flatMap({ Self.arrows[$0] }) { controller?.model.moveSelection(direction) }
        }
    }

    extension GridController: UIGestureRecognizerDelegate {
        /// While the grid still glides, a scroll begins with the first finger, and alone it would keep both.
        func gestureRecognizer(
            _ pinch: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        )
            -> Bool
        {
            other === view.panGestureRecognizer
        }
    }

    extension GridController: UICollectionViewDataSource, UICollectionViewDelegate {
        func numberOfSections(in collectionView: UICollectionView) -> Int { parts.count }

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            parts[section].count
        }

        func collectionView(_ collectionView: UICollectionView, cellForItemAt place: IndexPath) -> UICollectionViewCell
        {
            let isPhoto = isPhoto(place)
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: isPhoto ? "photo" : "place", for: place)
            if let cell = cell as? PhotoCell { show(place, in: cell.face) }
            if let cell = cell as? HostingCell { cell.show(tile(at: place)) }
            return cell
        }

        func collectionView(
            _ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at place: IndexPath
        ) -> UICollectionReusableView {
            let head = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind, withReuseIdentifier: kind, for: place)
            // It lies over the photos, which can be pressed through it.
            head.isUserInteractionEnabled = false
            (head as? HostingCell)?.show(self.head(of: place.section))
            return head
        }

        func collectionView(
            _ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt place: IndexPath
        ) {
            if let cell = cell as? PhotoCell { show(place, in: cell.face) }
        }

        func collectionView(
            _ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt place: IndexPath
        ) {
            (cell as? PhotoCell)?.face.rest()
        }

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt place: IndexPath) {
            collectionView.deselectItem(at: place, animated: false)
            if let photo = photo(at: place) { model.press(photo) }
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            endZoom()
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) {
            view.showRefresh(model.isRefreshing)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            view.showRefresh(model.isRefreshing)
        }

        func collectionView(
            _ collectionView: UICollectionView, contextMenuConfigurationForItemsAt places: [IndexPath], point: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard let place = places.first, let photo = photo(at: place) else { return nil }
            let items = model.menu(on: photo)
            guard !items.isEmpty else { return nil }
            view.photoOfMenu = photo
            return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
                UIMenu(
                    children: items.map { item in
                        UIAction(title: item.title, image: UIImage(systemName: item.action.symbol)) { _ in
                            guard let self else { return }
                            self.model.perform(item, on: photo, from: self.view.cellForItem(at: place) ?? self.view)
                        }
                    })
            })
        }
    }

    private final class PhotoCell: UICollectionViewCell {
        let face = PhotoFace()

        override init(frame: CGRect) {
            super.init(frame: frame)
            contentView.layer.addSublayer(face.layer)
            isAccessibilityElement = true
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            face.layOut(in: bounds.size)
        }

        override var accessibilityLabel: String? {
            get { face.cell?.name }
            set {}
        }

        override var accessibilityTraits: UIAccessibilityTraits {
            get { face.isSelected ? [.image, .selected] : .image }
            set {}
        }
    }

    /// A text or a place of the grid.
    private final class HostingCell: UICollectionViewCell {
        func show(_ view: some View) {
            // The grid has given it its margins. The system would add the room beside the camera once more.
            contentConfiguration = UIHostingConfiguration { view.ignoresSafeArea() }.margins(.all, 0)
        }
    }
#endif
