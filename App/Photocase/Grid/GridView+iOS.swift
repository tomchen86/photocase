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
        @Environment(\.dynamicTypeSize) private var typeSize

        func makeCoordinator() -> GridController { GridController(model: model) }
        func makeUIView(context: Context) -> GridView { context.coordinator.view }
        func updateUIView(_ view: GridView, context: Context) {
            view.bars = bars
            context.coordinator.update(index, typeSize)
            view.showRefresh(model.isRefreshing)
        }
    }

    /// The system's collection view, with what the grid needs of it.
    final class GridView: UICollectionView {
        private unowned let controller: GridController
        /// The system draws it above everything else for as long as its menu is open.
        fileprivate(set) var photoOfMenu: PhotoPath?

        init(_ controller: GridController) {
            self.controller = controller
            super.init(frame: .zero, collectionViewLayout: controller.placing)
            backgroundColor = .clear
            alwaysBounceVertical = true
            contentInsetAdjustmentBehavior = .always
            topEdgeEffect.style = .soft
            register(PhotoCell.self, forCellWithReuseIdentifier: "photo")
            register(HostingCell.self, forCellWithReuseIdentifier: "place")
            register(
                HostingCell.self, forSupplementaryViewOfKind: GridPlacing.head, withReuseIdentifier: GridPlacing.head)
            (dataSource, delegate) = (controller, controller)
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch))
            pinch.delegate = controller
            addGestureRecognizer(pinch)
            refreshControl = UIRefreshControl(
                frame: .zero, primaryAction: UIAction { [unowned self] _ in self.controller.model.perform(.refresh) })
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            controller.viewHasSize()
            controller.viewWasLaidOut()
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

        /// What covers the grid. The system tells its scroll views only of its own bars, or of none.
        var bars = EdgeInsets() {
            didSet { stayClearOfBars() }
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            stayClearOfBars()
        }

        private func stayClearOfBars() {
            let more = UIEdgeInsets(
                top: max(0, bars.top - safeAreaInsets.top), left: 0,
                bottom: max(0, bars.bottom - safeAreaInsets.bottom), right: 0)
            guard more != contentInset else { return }
            let isAtTop = contentOffset.y <= 1 - adjustedContentInset.top
            contentInset = more
            if isAtTop { contentOffset.y = -adjustedContentInset.top }
        }

        func layOutNow() {
            collectionViewLayout.invalidateLayout()
            layoutIfNeeded()
        }

        func scroll(to top: CGFloat) {
            contentOffset.y = top
        }

        func stopScrolling() {
            setContentOffset(contentOffset, animated: false)
        }

        /// The sign at the top stays for as long as the refresh runs that a person pulled for. To end it stops a grid
        /// that glides, so that waits until the grid is at rest.
        func showRefresh(_ isRunning: Bool) {
            guard !isRunning, !isDragging, !isDecelerating, let refreshControl, refreshControl.isRefreshing else {
                return
            }
            refreshControl.endRefreshing()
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
                controller.pinch(to: fingers.scale, at: CGPoint(x: place.x, y: place.y - top))
            case .ended, .cancelled, .failed:
                isScrollEnabled = true
                controller.endPinch()
            default: break
            }
        }

        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // The arrow keys go to the photos.
            if window != nil, traitCollection.userInterfaceIdiom == .pad { becomeFirstResponder() }
        }

        override var keyCommands: [UIKeyCommand]? {
            guard traitCollection.userInterfaceIdiom == .pad else { return super.keyCommands }
            return Self.arrows.keys.map { key in
                let command = UIKeyCommand(input: key, modifierFlags: [], action: #selector(pressArrow))
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        private static let arrows: [String: AppModel.Direction] = [
            UIKeyCommand.inputLeftArrow: .left, UIKeyCommand.inputRightArrow: .right,
            UIKeyCommand.inputUpArrow: .up, UIKeyCommand.inputDownArrow: .down,
        ]

        @objc private func pressArrow(_ command: UIKeyCommand) {
            if let direction = command.input.flatMap({ Self.arrows[$0] }) { controller.model.moveSelection(direction) }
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
                            self?.perform(item, on: photo, at: place)
                        }
                    })
            })
        }

        private func perform(_ item: FileMenuItem, on photo: PhotoPath, at place: IndexPath) {
            switch item.action {
            case .copy:
                if let file = NSItemProvider(contentsOf: item.file) { UIPasteboard.general.itemProviders = [file] }
            case .share:
                let sheet = UIActivityViewController(activityItems: [item.file], applicationActivities: nil)
                sheet.popoverPresentationController?.sourceView = view.cellForItem(at: place) ?? view
                var top = view.window?.rootViewController
                while let next = top?.presentedViewController { top = next }
                top?.present(sheet, animated: true)
            case .showInFolder: model.showInFolder(photo)
            case .showInFinder, .open, .openElsewhere: break
            }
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
            contentConfiguration = UIHostingConfiguration { view }.margins(.all, 0)
        }
    }
#endif
