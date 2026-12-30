#if os(macOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI

    typealias HostingController = NSHostingController

    /// The grid of the photos of a place.
    struct PhotoGrid: NSViewRepresentable {
        let model: AppModel
        let index: Int?
        /// What covers it. The system tells its scroll view only of the bar of the window.
        let bars: EdgeInsets
        let behind: GridBehind
        let sectionAtTop: SectionAtTop
        /// Only a narrow window has these.
        let beginsAtEdge: Bool
        let hasName: Bool
        var inset: CGFloat = 0
        @Environment(\.dynamicTypeSize) private var typeSize

        func makeCoordinator() -> GridController {
            GridController(model: model, behind: behind, sectionAtTop: sectionAtTop)
        }

        func makeNSView(context: Context) -> NSScrollView {
            let scroller = GridScroller(context.coordinator)
            scroller.documentView = context.coordinator.view
            scroller.drawsBackground = false
            scroller.hasVerticalScroller = true
            return scroller
        }

        func updateNSView(_ scroller: NSScrollView, context: Context) {
            (scroller as? GridScroller)?.bars = bars
            context.coordinator.update(index, typeSize, inset)
        }
    }

    final class GridScroller: NSScrollView {
        /// Gone before the grid is, which the system still lays out while it leaves the window.
        private weak var controller: GridController?

        init(_ controller: GridController) {
            self.controller = controller
            super.init(frame: .zero)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        var bars = EdgeInsets() {
            didSet { if bars != oldValue { needsLayout = true } }
        }

        override func layout() {
            // The system's part is there only once the view is in the window.
            let more = max(0, bars.top - (safeAreaInsets.top - additionalSafeAreaInsets.top))
            if additionalSafeAreaInsets.top != more { additionalSafeAreaInsets.top = more }
            super.layout()
            controller?.viewHasSize()
        }

        override func reflectScrolledClipView(_ clip: NSClipView) {
            super.reflectScrolledClipView(clip)
            // A grid that still glides after a scroll goes on under the zoom.
            controller?.zoom.stayOnScreen()
            controller?.watch()
        }
    }

    /// The system's collection view, with what the grid needs of it.
    final class GridView: NSCollectionView {
        private weak var controller: GridController?

        init(_ controller: GridController) {
            self.controller = controller
            super.init(frame: .zero)
            wantsLayer = true
            backgroundColors = [.clear]
            collectionViewLayout = controller.placing
            register(PhotoItem.self, forItemWithIdentifier: PhotoItem.name)
            register(TileItem.self, forItemWithIdentifier: TileItem.name)
            register(HeadView.self, forSupplementaryViewOfKind: GridPlacing.head, withIdentifier: HeadView.name)
            (dataSource, delegate) = (controller, controller)
            addGestureRecognizer(NSMagnificationGestureRecognizer(target: self, action: #selector(pinch)))
            for name in [
                NSScrollView.willStartLiveScrollNotification, NSScrollView.didLiveScrollNotification,
                NSScrollView.didEndLiveScrollNotification,
            ] {
                NotificationCenter.default.addObserver(self, selector: #selector(scrolls), name: name, object: nil)
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        // MARK: For the controller

        private var clip: NSClipView? { enclosingScrollView?.contentView }
        var top: CGFloat { clip?.bounds.minY ?? 0 }
        var viewport: CGSize { clip?.bounds.size ?? .zero }
        /// Nothing but the viewport changes with that of a Mac.
        var windowSize: CGSize { .zero }
        var insets: NSEdgeInsets { enclosingScrollView?.contentInsets ?? NSEdgeInsets() }
        func insetAtTop(of plan: GridPlan) -> CGFloat { insets.top }
        /// How far the bars reach into it from above.
        var covered: CGFloat { insets.top }
        var pixels: CGFloat { window?.backingScaleFactor ?? 2 }
        var pictures: CALayer { layer ?? CALayer() }
        /// What is behind the photos.
        var ground: CGColor {
            var color = CGColor.clear
            effectiveAppearance.performAsCurrentDrawingAppearance { color = NSColor.windowBackgroundColor.cgColor }
            return color
        }
        var isOnScreen: Bool { window?.occlusionState.contains(.visible) == true }
        /// The wheel of a mouse tells of no end, so the grid is at rest once it has not moved for a moment.
        var isMoving: Bool { lastScroll.map { ContinuousClock.now - $0 < .milliseconds(250) } ?? false }
        private var lastScroll: ContinuousClock.Instant?

        var faces: [(IndexPath, PhotoFace)] {
            indexPathsForVisibleItems().compactMap { place in
                (item(at: place) as? PhotoItem).map { (place, $0.photoView.face) }
            }
        }

        /// Shows everything that is no photo so strong.
        func showTexts(_ strength: Double) {
            for item in visibleItems() where item is TileItem { item.view.alphaValue = strength }
            for head in visibleSupplementaryViews(ofKind: GridPlacing.head) {
                (head as? HeadView)?.alphaValue = strength
            }
        }

        func layOutNow() {
            collectionViewLayout?.invalidateLayout()
            layoutSubtreeIfNeeded()
        }

        func scroll(to top: CGFloat) {
            guard let clip else { return }
            clip.scroll(to: CGPoint(x: clip.bounds.minX, y: top))
            enclosingScrollView?.reflectScrolledClipView(clip)
        }

        func stopScrolling() {
            scroll(to: top)
        }

        /// The frame that a person draws, in the content.
        func show(frame: CGRect?) {
            guard let frame else { return marquee.removeFromSuperlayer() }
            if marquee.superlayer == nil {
                (marquee.borderWidth, marquee.zPosition) = (1, 2)
                marquee.borderColor = NSColor.controlAccentColor.cgColor
                marquee.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
                pictures.addSublayer(marquee)
            }
            marquee.frame = frame
        }

        private let marquee = StillLayer()

        // MARK: Fingers, the pointer, and keys

        /// From the top left corner of the view, not of its content.
        private func point(_ place: CGPoint) -> CGPoint { CGPoint(x: place.x, y: place.y - top) }

        /// The button went down on this photo, and is let go only later: a person may drag it (SELECTION-9.2).
        private var pressed: (photo: PhotoPath, event: NSEvent)?

        override func mouseDown(with event: NSEvent) {
            // The system asks for a menu by itself only with the right button.
            if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
            guard let controller else { return }
            controller.endZoom()
            window?.makeFirstResponder(self)
            let place = convert(event.locationInWindow, from: nil)
            let keys = SelectionKeys(event.modifierFlags)
            guard let item = indexPathForItem(at: place) else {
                return controller.beginFrame(at: point(place), with: keys)
            }
            guard let photo = controller.photo(at: item) else { return }
            // The fourth click of a quick hand is a second double click.
            let isDouble = event.clickCount.isMultiple(of: 2) && keys.isEmpty
            if isDouble { controller.model.view(photo) } else { pressed = (photo, event) }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let pressed else {
                controller?.stroke?.move(to: point(convert(event.locationInWindow, from: nil)))
                return
            }
            let (start, place) = (pressed.event.locationInWindow, event.locationInWindow)
            guard hypot(place.x - start.x, place.y - start.y) > 4 else { return }
            self.pressed = nil
            drag(pressed.photo, pressed.event)
        }

        override func mouseUp(with event: NSEvent) {
            if let pressed {
                controller?.model.press(pressed.photo, with: SelectionKeys(pressed.event.modifierFlags))
                self.pressed = nil
            } else if controller?.stroke != nil {
                controller?.endFrame()
            }
        }

        private func drag(_ photo: PhotoPath, _ event: NSEvent) {
            guard let model = controller?.model else { return }
            let drag = PhotoDrag(model, model.photosToDrag(from: photo))
            let pictures = Dictionary(
                faces.compactMap { place, face in face.photo.map { ($0, (item(at: place)?.view.frame, face)) } },
                uniquingKeysWith: { first, _ in first })
            // Every page of a stack comes from where that stands.
            let covers = Dictionary(
                pictures.keys.flatMap { cover in (controller?.pages(of: cover) ?? []).map { ($0, cover) } },
                uniquingKeysWith: { first, _ in first })
            let start = pictures[photo]?.0 ?? CGRect(origin: convert(event.locationInWindow, from: nil), size: .zero)
            let items = drag.dragged.photos.map { photo in
                let item = NSDraggingItem(pasteboardWriter: PhotoPromise(photo, of: drag))
                let (frame, face) = covers[photo].flatMap { pictures[$0] } ?? (nil, nil)
                let picture = face?.photo == photo ? face?.thumbnail.map { NSImage(cgImage: $0, size: .zero) } : nil
                item.setDraggingFrame(frame.map { face?.pictureFrame(in: $0) ?? $0 } ?? start, contents: picture)
                return item
            }
            if !items.isEmpty { beginDraggingSession(with: items, event: event, source: drag) }
        }

        @objc private func pinch(_ fingers: NSMagnificationGestureRecognizer) {
            switch fingers.state {
            case .began, .changed:
                controller?.pinch(to: 1 + fingers.magnification, at: point(fingers.location(in: self)))
            case .ended, .cancelled, .failed: controller?.endPinch(isCancelled: fingers.state != .ended)
            default: break
            }
        }

        /// Between the beginning and the end of a scroll. The wheel of a mouse has neither.
        private var isScrolling = false

        @objc private func scrolls(_ notification: Notification) {
            guard notification.object as? NSScrollView == enclosingScrollView else { return }
            let isStep = notification.name == NSScrollView.didLiveScrollNotification
            if isStep { lastScroll = .now }
            if !isStep { isScrolling = notification.name == NSScrollView.willStartLiveScrollNotification }
            if isStep != isScrolling, controller?.isPinching == false { controller?.endZoom() }
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            controller?.zoom.change()
        }

        override var acceptsFirstResponder: Bool { true }

        /// A photo that was open before it has been closed.
        func takeKeys() { window?.makeFirstResponder(self) }

        override func viewWillMove(toWindow window: NSWindow?) {
            super.viewWillMove(toWindow: window)
            NotificationCenter.default.removeObserver(
                self, name: NSWindow.didChangeOcclusionStateNotification, object: self.window)
            if window == nil { controller?.viewLeavesWindow() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification,
                    object: window)
                visibilityChanged()
            }
            // The arrow keys go to the photos until a person presses something else. The grid of the place before still has
            // them when this one comes, and takes them along when it goes.
            if let window, window.firstResponder === window || window.firstResponder is GridView {
                window.makeFirstResponder(self)
            }
        }

        @objc private func visibilityChanged() {
            guard let controller else { return }
            controller.model.isWindowVisible = isOnScreen
            guard controller.model.state(of: .playsAnimated).isOn == true else { return }
            if isOnScreen { controller.watch() } else { controller.stopPlaying() }
        }

        override func keyDown(with event: NSEvent) {
            let arrows: [NSEvent.SpecialKey: AppModel.Direction] = [
                .leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down,
            ]
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if modifiers.isSubset(of: .shift), let direction = event.specialKey.flatMap({ arrows[$0] }) {
                controller?.model.moveSelection(direction, extends: modifiers == .shift)
            } else if !modifiers.isEmpty || event.characters != " " || controller?.model.press(.space) != true {
                super.keyDown(with: event)
            }
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let command: Command? =
                switch event.charactersIgnoringModifiers {
                // The plus sign is on the same key, above this one, and few people press ⇧ for it.
                case "=": .larger
                // The list at the side would take these where a person was there last, and has nothing to do with them.
                case "a" where !InputMethod.isInAField: .selectAll
                case "c" where !isCopiedNearer: .copy
                default: nil
                }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard modifiers == .command, let command, let model = controller?.model, model.state(of: command).isEnabled
            else { return super.performKeyEquivalent(with: event) }
            model.perform(command)
            return true
        }

        /// Whether somebody nearer to the cursor copies something: a field, or text that is marked in the details.
        private var isCopiedNearer: Bool {
            var next = window?.firstResponder
            while let one = next, !one.responds(to: #selector(NSText.copy(_:))) { next = one.nextResponder }
            return next != nil
        }

        /// The system's own view would take `全選` for a selection of its own, which this one does not use.
        override func responds(to action: Selector!) -> Bool {
            action != #selector(selectAll(_:)) && super.responds(to: action)
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            controller?.endZoom()
            guard let controller, let place = indexPathForItem(at: convert(event.locationInWindow, from: nil)),
                let photo = controller.photo(at: place)
            else { return nil }
            let menu = NSMenu()
            for item in controller.model.menu(on: photo) {
                menu.addItem(
                    ActingMenuItem(item.title, symbol: item.action.symbol) { [weak self] in
                        guard let self else { return }
                        controller.model.perform(item, on: photo, from: self.item(at: place)?.view ?? self)
                    })
            }
            return menu.items.isEmpty ? nil : menu
        }
    }

    extension GridController: NSCollectionViewDataSource, NSCollectionViewDelegate {
        func numberOfSections(in collectionView: NSCollectionView) -> Int { parts.count }

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
            parts[section].count
        }

        func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt place: IndexPath)
            -> NSCollectionViewItem
        {
            let name = isPhoto(place) ? PhotoItem.name : TileItem.name
            let item = collectionView.makeItem(withIdentifier: name, for: place)
            (item as? PhotoItem)?.show(place, self)
            (item as? TileItem)?.show(tile(at: place))
            if !isPhoto(place) { item.view.alphaValue = wantedStrength }
            return item
        }

        func collectionView(
            _ collectionView: NSCollectionView,
            viewForSupplementaryElementOfKind kind: NSCollectionView.SupplementaryElementKind, at place: IndexPath
        ) -> NSView {
            let view = collectionView.makeSupplementaryView(ofKind: kind, withIdentifier: HeadView.name, for: place)
            (view as? HeadView)?.show(head(of: place.section), isPressed: isHeadPressed(of: place.section))
            view.alphaValue = wantedStrength
            return view
        }

        func collectionView(
            _ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem,
            forRepresentedObjectAt place: IndexPath
        ) {
            (item as? PhotoItem)?.show(place, self)
        }

        func collectionView(
            _ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem,
            forRepresentedObjectAt place: IndexPath
        ) {
            if let item = item as? PhotoItem { rest(item.photoView.face) }
        }
    }

    extension SelectionKeys {
        fileprivate init(_ flags: NSEvent.ModifierFlags) {
            self = []
            if flags.contains(.command) { insert(.command) }
            if flags.contains(.shift) { insert(.shift) }
        }
    }

    private final class PhotoItem: NSCollectionViewItem {
        static let name = NSUserInterfaceItemIdentifier("photo")
        let photoView = PhotoView()

        override func loadView() { view = photoView }

        func show(_ place: IndexPath, _ controller: GridController) {
            photoView.press = { [weak self, weak controller] keys in
                guard let self, let controller, let view = collectionView, let place = view.indexPath(for: self),
                    let photo = controller.photo(at: place)
                else { return }
                controller.model.press(photo, with: keys)
            }
            controller.show(place, in: photoView.face)
        }
    }

    private final class PhotoView: NSView {
        let face = PhotoFace()
        /// For assistive technology. The pointer is for the grid.
        var press: (SelectionKeys) -> Void = { _ in }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(face.layer)
            setAccessibilityElement(true)
            setAccessibilityRole(.image)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            face.layOut(in: bounds.size)
        }

        override func accessibilityLabel() -> String? { face.cell?.name }
        override func accessibilityValue() -> Any? {
            face.cell?.isFavorite == true ? String(localized: "喜好項目") : nil
        }
        override func isAccessibilitySelected() -> Bool { face.isSelected }
        override func accessibilityPerformPress() -> Bool {
            press([])
            return true
        }
        override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
            let name = face.isSelected ? String(localized: "從選取的照片中拿掉") : String(localized: "加入選取的照片")
            return [
                NSAccessibilityCustomAction(name: name) { [weak self] in
                    self?.press(.command)
                    return self != nil
                }
            ]
        }
    }

    /// A place above the photos.
    private final class TileItem: NSCollectionViewItem {
        static let name = NSUserInterfaceItemIdentifier("place")

        override func loadView() { view = TileView(rootView: AnyView(EmptyView())) }

        func show(_ tile: some View) {
            (view as? NSHostingView<AnyView>)?.fill(with: tile)
        }
    }

    private final class TileView: NSHostingView<AnyView> {
        /// A card that has faded out for a zoom is not there. The system would still have it pressed.
        override func hitTest(_ point: NSPoint) -> NSView? { alphaValue > 0 ? super.hitTest(point) : nil }
    }

    /// A text of the grid.
    private final class HeadView: NSView, NSCollectionViewElement {
        static let name = NSUserInterfaceItemIdentifier("head")
        private let host = NSHostingView(rootView: AnyView(EmptyView()))

        override init(frame: NSRect) {
            super.init(frame: frame)
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        private var isPressed = false

        /// It lies over the photos, which can be pressed through it, but for the title of the folders, where that is not under
        /// the bar, and has not faded out for a zoom.
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard isPressed, alphaValue > 0, let grid = superview as? GridView, point.y > grid.top + grid.covered
            else { return nil }
            return super.hitTest(point)
        }

        func show(_ text: some View, isPressed: Bool) {
            self.isPressed = isPressed
            host.fill(with: text)
        }
    }

    extension NSHostingView<AnyView> {
        /// Shows a view in the size that the grid gives it, whatever bar is above.
        fileprivate func fill(with view: some View) {
            (sizingOptions, safeAreaRegions) = ([], [])
            rootView = AnyView(view.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        }
    }

    private final class ActingMenuItem: NSMenuItem {
        private let act: () -> Void

        init(_ title: String, symbol: String, act: @escaping () -> Void) {
            self.act = act
            super.init(title: title, action: #selector(choose), keyEquivalent: "")
            target = self
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }

        @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

        @objc private func choose() { act() }
    }
#endif
