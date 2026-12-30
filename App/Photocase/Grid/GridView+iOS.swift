#if os(iOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI

    typealias HostingController = UIHostingController

    /// The grid of the photos of a place.
    struct PhotoGrid: UIViewRepresentable {
        let model: AppModel
        /// Nil in a tab that a person is not in.
        let index: Int?
        /// What covers it.
        let bars: EdgeInsets
        let behind: GridBehind
        let sectionAtTop: SectionAtTop
        /// Whether the first photos are under the title of a tab (BROWSE-63.3).
        let beginsAtEdge: Bool
        /// Whether the name of the place is in the grid, above everything else.
        let hasName: Bool
        var inset: CGFloat = 0
        @Environment(\.dynamicTypeSize) private var typeSize

        func makeCoordinator() -> GridController {
            GridController(model: model, behind: behind, sectionAtTop: sectionAtTop)
        }
        func makeUIView(context: Context) -> GridView { context.coordinator.view }
        func updateUIView(_ view: GridView, context: Context) {
            // One that a person is not in stays as it was.
            if let index, index < model.grids.count {
                (view.beginsAtEdge, context.coordinator.hasName) = (beginsAtEdge, hasName)
            }
            view.bars = bars
            view.isSelecting = model.isSelecting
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
        /// What the stack is called whose cover that is.
        fileprivate(set) var stackOfMenu: String?
        /// The system asks for a menu while it still lifts the photo, and may never open it.
        fileprivate var isMenuOpen = false
        fileprivate let drag: UIDragInteraction
        fileprivate var isDragged = false
        /// Of a refresh that a person pulls for.
        private let sign = UIRefreshControl()
        /// The finger that selects (SELECTION-4.1).
        fileprivate private(set) lazy var slide = UIPanGestureRecognizer(target: self, action: #selector(slid))
        /// Where that finger came down. The way that the system tells begins only once it has moved a little.
        fileprivate var startOfSlide = CGPoint.zero
        /// A press while ⌘ or ⇧ is held on a keyboard, or while the size changes, when no photo is where its cell is.
        fileprivate private(set) lazy var pressWithKeys = UITapGestureRecognizer(
            target: self, action: #selector(pressedWithKeys))

        init(_ controller: GridController) {
            self.controller = controller
            drag = UIDragInteraction(delegate: controller)
            super.init(frame: .zero, collectionViewLayout: controller.placing)
            backgroundColor = .clear
            alwaysBounceVertical = true
            // It knows itself what covers it, and the photos reach under the camera at the side.
            contentInsetAdjustmentBehavior = .never
            topEdgeEffect.isHidden = true
            register(PhotoCell.self, forCellWithReuseIdentifier: "photo")
            register(HostingCell.self, forCellWithReuseIdentifier: "place")
            register(
                HostingCell.self, forSupplementaryViewOfKind: GridPlacing.head, withReuseIdentifier: GridPlacing.head)
            (dataSource, delegate) = (controller, controller)
            // An iPhone has it off.
            drag.isEnabled = true
            addInteraction(drag)
            slide.maximumNumberOfTouches = 1
            for fingers in [UIPinchGestureRecognizer(target: self, action: #selector(pinch)), slide, pressWithKeys] {
                fingers.delegate = controller
                addGestureRecognizer(fingers)
            }
            sign.addAction(
                UIAction { [unowned self] _ in self.controller?.model.perform(.refresh) }, for: .valueChanged)
            refreshControl = sign
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (grid: GridView, _) in
                grid.controller?.zoom.change()
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            makeRoom()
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
        /// It changes before anything in the window does.
        var windowSize: CGSize { window?.bounds.size ?? .zero }
        var insets: UIEdgeInsets { adjustedContentInset }
        var pixels: CGFloat { traitCollection.displayScale }
        var pictures: CALayer { layer }
        /// What is behind the photos.
        var ground: CGColor { UIColor.systemBackground.resolvedColor(with: traitCollection).cgColor }
        var isOnScreen: Bool { window != nil }
        /// Also while the menu of a photo is open, which stays where that photo was.
        var isMoving: Bool { isDragging || isDecelerating || isMenuOpen }

        var faces: [(IndexPath, PhotoFace)] {
            indexPathsForVisibleItems.compactMap { place in
                (cellForItem(at: place) as? PhotoCell).map { (place, $0.face) }
            }
        }

        /// What covers the grid. The system tells its scroll views only of its own bars, or of none. It adds the room of the
        /// sign to the inset while a refresh runs that was pulled for, and takes as much away at the end.
        var bars = EdgeInsets() {
            didSet { if bars != oldValue { makeRoom() } }
        }
        /// Whether the first photos are under the bar at the top, also before a person scrolls, where all of them together
        /// fill the screen.
        var beginsAtEdge = false {
            didSet { if beginsAtEdge != oldValue { makeRoom() } }
        }
        /// What `contentInset` has of the bars.
        private var room = (top: CGFloat(0), bottom: CGFloat(0))

        /// How far the bars reach into it from above.
        var covered: CGFloat { max(bars.top, insets.top) }

        private func roomAtTop(of plan: GridPlan) -> CGFloat {
            // Not by what is left of the screen: the keyboard comes and goes.
            let isFull = plan.height > viewport.height
            // The line under the title of a tab ends where the bar does.
            return !beginsAtEdge ? bars.top : isFull ? 0 : bars.top + 8
        }

        /// What `insets` has above a plan once the grid has that.
        func insetAtTop(of plan: GridPlan) -> CGFloat { insets.top - room.top + roomAtTop(of: plan) }

        func makeRoom() {
            // It must not scroll while the zoom draws it, and is laid out once more after that.
            guard let controller, controller.canMakeRoom else { return }
            let new = (top: roomAtTop(of: controller.placing.plan), bottom: bars.bottom)
            guard new != room else { return }
            let top = contentOffset
            var inset = contentInset
            inset.top += new.top - room.top
            inset.bottom += new.bottom - room.bottom
            room = new
            contentInset = inset
            // Under a finger the system would put it at its top for a moment.
            if isDragging { contentOffset = top }
            setNeedsLayout()
        }

        /// Shows everything that is no photo so strong.
        func showTexts(_ strength: Double) {
            for text in visibleCells + visibleSupplementaryViews(ofKind: GridPlacing.head) where text is HostingCell {
                text.alpha = strength
            }
        }

        func displayLink(target: Any, selector: Selector) -> CADisplayLink {
            let link = CADisplayLink(target: target, selector: selector)
            // As fast as the system scrolls.
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            return link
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

        var isSelecting = false {
            didSet { if isSelecting != slide.isEnabled { slide.isEnabled = isSelecting } }
        }

        /// From the top left corner of the view, not of its content.
        private func point(_ place: CGPoint) -> CGPoint { CGPoint(x: place.x, y: place.y - top) }

        /// Whether the finger came down among the photos, but not at the left edge of the window, from where it goes back, and
        /// has moved more to the side than up or down.
        fileprivate var slides: Bool {
            let (start, now) = (startOfSlide, slide.location(in: self))
            // Between two photos is near enough.
            let near = CGRect(origin: start, size: .zero).insetBy(dx: -8, dy: -8)
            return convert(start, to: nil).x > 20 && abs(now.x - start.x) > abs(now.y - start.y)
                && indexPathsForVisibleItems.contains {
                    controller?.isPhoto($0) == true && controller?.placing.frame(of: $0).intersects(near) == true
                }
        }

        @objc private func slid(_ finger: UIPanGestureRecognizer) {
            // The photo that the system began to lift is not dragged any more.
            drag.isEnabled = ![.began, .changed].contains(finger.state)
            switch finger.state {
            case .began: controller?.beginSlide(from: point(startOfSlide), to: point(finger.location(in: self)))
            case .changed: controller?.stroke?.move(to: point(finger.location(in: self)))
            case .ended, .cancelled, .failed: controller?.endSlide()
            default: break
            }
        }

        @objc private func pressedWithKeys(_ finger: UITapGestureRecognizer) {
            controller?.endZoom()
            guard let place = indexPathForItem(at: finger.location(in: self)),
                let photo = controller?.photo(at: place)
            else { return }
            press(photo, with: SelectionKeys(finger.modifierFlags))
        }

        fileprivate func press(_ photo: PhotoPath, with keys: SelectionKeys = []) {
            // A person can press photos while the cursor is in the search field.
            if !InputMethod.isInAField { takeKeys() }
            controller?.model.press(photo, with: keys)
        }

        @objc private func pinch(_ fingers: UIPinchGestureRecognizer) {
            switch fingers.state {
            case .began, .changed:
                // The same two fingers would scroll it, too.
                isScrollEnabled = false
                controller?.pinch(to: fingers.scale, at: point(fingers.location(in: self)))
            case .ended, .cancelled, .failed:
                isScrollEnabled = true
                controller?.endPinch(isCancelled: fingers.state != .ended)
            default: break
            }
        }

        override var canBecomeFirstResponder: Bool { true }

        override func willMove(toWindow window: UIWindow?) {
            super.willMove(toWindow: window)
            if window == nil { controller?.viewLeavesWindow() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            takeKeys()
            controller?.goOnPlaying()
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
            let arrows = Self.arrows.keys.flatMap { key in
                [UIKeyModifierFlags(), .shift].map { modifiers in
                    let command = UIKeyCommand(input: key, modifierFlags: modifiers, action: #selector(pressArrow))
                    command.wantsPriorityOverSystemBehavior = true
                    return command
                }
            }
            return arrows + [
                UIKeyCommand(input: " ", modifierFlags: [], action: #selector(pressSpace)),
                UIKeyCommand(heart: #selector(pressHeart)),
            ]
        }

        @objc private func pressSpace() { controller?.model.press(.space) }

        @objc private func pressHeart() { controller?.model.perform(.favorite) }

        private static let arrows: [String: AppModel.Direction] = [
            UIKeyCommand.inputLeftArrow: .left, UIKeyCommand.inputRightArrow: .right,
            UIKeyCommand.inputUpArrow: .up, UIKeyCommand.inputDownArrow: .down,
        ]

        @objc private func pressArrow(_ command: UIKeyCommand) {
            guard let direction = command.input.flatMap({ Self.arrows[$0] }) else { return }
            controller?.model.moveSelection(direction, extends: command.modifierFlags.contains(.shift))
        }
    }

    extension GridController: UIGestureRecognizerDelegate {
        /// The system's swipe over the photos that goes back. Its class is not known.
        private func goesBack(_ finger: UIGestureRecognizer) -> Bool {
            sequence(first: view as UIResponder, next: \.next).contains {
                ($0 as? UINavigationController)?.interactiveContentPopGestureRecognizer === finger
            }
        }

        /// While the grid still glides, a scroll begins with the first finger, and alone it would keep both. And the system
        /// begins to lift a photo soon after a finger is on it, which must not keep that finger from selecting.
        func gestureRecognizer(
            _ fingers: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            if fingers === view.slide {
                return !(other is UIPanGestureRecognizer || other is UIPinchGestureRecognizer || goesBack(other))
            }
            return fingers is UIPinchGestureRecognizer && other === view.panGestureRecognizer
        }

        /// Once the photo is lifted, with its menu open, the finger drags it.
        func gestureRecognizerShouldBegin(_ finger: UIGestureRecognizer) -> Bool {
            finger !== view.slide || !view.isDragged && !view.isMenuOpen && view.slides
        }

        /// The grid scrolls, and the system goes back, only with a finger that does not select.
        func gestureRecognizer(
            _ finger: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            finger === view.slide && (other is UIPanGestureRecognizer || goesBack(other))
        }

        func gestureRecognizer(_ finger: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if finger === view.slide, finger.numberOfTouches == 0 { view.startOfSlide = touch.location(in: view) }
            return true
        }

        func gestureRecognizer(_ finger: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
            finger !== view.pressWithKeys || !SelectionKeys(event.modifierFlags).isEmpty || zoom.isOn
        }
    }

    extension SelectionKeys {
        fileprivate init(_ flags: UIKeyModifierFlags) {
            self = []
            if flags.contains(.command) { insert(.command) }
            if flags.contains(.shift) { insert(.shift) }
        }
    }

    /// The drag of the collection view itself makes a picture of each photo that is dragged, for which the app would stand
    /// still, with thousands for minutes.
    extension GridController: UIDragInteractionDelegate {
        /// One item for each photo. The files are looked for only once they are dropped (SELECTION-9.2).
        func dragInteraction(_ drag: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
            guard let place = view.indexPathForItem(at: session.location(in: view)), let pressed = photo(at: place)
            else { return [] }
            let dragged = model.photosToDrag(from: pressed)
            return dragged.photos.map { photo in
                let item = UIDragItem(
                    itemProvider: NSItemProvider(copyOf: photo.filename) { [model] give in
                        Task {
                            do {
                                try await model.copyDropped(photo, of: dragged) { give(.success($0)) }
                            } catch {
                                give(.failure(error))
                            }
                        }
                    })
                if photo == pressed { item.localObject = place }
                return item
            }
        }

        /// Only the photo under the finger is lifted. The system says how many go with it.
        func dragInteraction(
            _ drag: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession
        ) -> UITargetedDragPreview? {
            guard let place = item.localObject as? IndexPath, let cell = view.cellForItem(at: place) as? PhotoCell
            else { return nil }
            let parameters = UIDragPreviewParameters()
            let picture = cell.face.place(in: cell.face.layer)
            parameters.visiblePath = UIBezierPath(roundedRect: picture.frame, cornerRadius: picture.radius)
            if cell.face.cell?.cards != nil { parameters.showCardsAlone() }
            return UITargetedDragPreview(view: cell, parameters: parameters)
        }

        func dragInteraction(_ drag: UIDragInteraction, sessionAllowsMoveOperation session: any UIDragSession) -> Bool {
            false
        }

        func dragInteraction(_ drag: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
            view.isDragged = true
        }

        func dragInteraction(
            _ drag: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation
        ) {
            view.isDragged = false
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
            if let cell = cell as? HostingCell {
                cell.show(tile(at: place))
                cell.alpha = wantedStrength
            }
            return cell
        }

        func collectionView(
            _ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at place: IndexPath
        ) -> UICollectionReusableView {
            let head = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind, withReuseIdentifier: kind, for: place)
            // It lies over the photos, which can be pressed through it, but for the title of the folders.
            head.isUserInteractionEnabled = isHeadPressed(of: place.section)
            (head as? HostingCell)?.show(self.head(of: place.section))
            head.alpha = wantedStrength
            return head
        }

        func collectionView(
            _ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt place: IndexPath
        ) {
            if let cell = cell as? PhotoCell { show(place, in: cell.face) }
            // The system may have made it while the texts still faded in.
            if cell is HostingCell { cell.alpha = wantedStrength }
        }

        func collectionView(
            _ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt place: IndexPath
        ) {
            if let cell = cell as? PhotoCell { rest(cell.face) }
        }

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt place: IndexPath) {
            collectionView.deselectItem(at: place, animated: false)
            if let photo = photo(at: place) { view.press(photo) }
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
            let cell = cell(of: photo)
            (view.photoOfMenu, view.stackOfMenu) = (photo, cell?.cards == nil ? nil : cell?.name)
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

        /// Nil for a photo, for which the system has its own.
        private func preview(at place: IndexPath) -> UITargetedPreview? {
            guard let cell = view.cellForItem(at: place) as? PhotoCell, cell.window != nil, cell.face.cell?.cards != nil
            else { return nil }
            let parameters = UIPreviewParameters()
            parameters.showCardsAlone()
            return UITargetedPreview(view: cell, parameters: parameters)
        }

        func collectionView(
            _ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration,
            highlightPreviewForItemAt place: IndexPath
        ) -> UITargetedPreview? {
            preview(at: place)
        }

        func collectionView(
            _ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration,
            dismissalPreviewForItemAt place: IndexPath
        ) -> UITargetedPreview? {
            preview(at: place)
        }

        func collectionView(
            _ collectionView: UICollectionView, willDisplayContextMenu configuration: UIContextMenuConfiguration,
            animator: (any UIContextMenuInteractionAnimating)?
        ) {
            view.isMenuOpen = true
        }

        func collectionView(
            _ collectionView: UICollectionView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration,
            animator: (any UIContextMenuInteractionAnimating)?
        ) {
            view.isMenuOpen = false
        }
    }

    extension UIPreviewParameters {
        /// The cards of a stack have their own shadow, and nothing is behind them.
        fileprivate func showCardsAlone() {
            backgroundColor = .clear
            shadowPath = UIBezierPath()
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

        override var accessibilityValue: String? {
            get { face.cell?.isFavorite == true ? String(localized: "喜好項目") : nil }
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
            contentConfiguration = UIHostingConfiguration {
                view.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).ignoresSafeArea()
            }
            .margins(.all, 0)
        }

        /// What has gone under the bar is not pressed there. `covered` has the room of the sign too, while a refresh runs.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard let grid = superview as? GridView else { return super.point(inside: point, with: event) }
            return super.point(inside: point, with: event) && convert(point, to: grid).y > grid.top + grid.bars.top
        }
    }
#endif
