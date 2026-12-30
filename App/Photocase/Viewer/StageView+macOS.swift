#if os(macOS)
    import PhotocaseAppModel
    import SwiftUI

    /// The stage beside the sidebar, and in full screen over all of it.
    struct StageArea: NSViewRepresentable {
        let model: AppModel
        let state: StageState
        let behind: GridBehind
        @Environment(\.accessibilityReduceMotion) private var reducesMotion
        @Environment(\.colorScheme) private var scheme

        func makeCoordinator() -> Stage { Stage(model, state, behind) }
        func makeNSView(context: Context) -> StageView { context.coordinator.view }
        func updateNSView(_ view: StageView, context: Context) {
            // Asked, so that SwiftUI calls again once the Mac turns dark or light: the background has a colour of its own.
            _ = scheme
            context.coordinator.reducesMotion = reducesMotion
            view.updatePointer(for: model.viewer)
            context.coordinator.update()
        }
        static func dismantleNSView(_ view: StageView, coordinator: Stage) { view.close() }
    }

    /// What the stage draws on, and the pointer, the trackpad, and the keys on it.
    final class StageView: NSView {
        private unowned let stage: Stage
        /// Covers the grid, also behind the bar of the window (VIEWER-31.1).
        private let background = NSView()
        /// Cuts the photos off at the bar, but not one that comes out from under it.
        private let photos = Photos()
        /// SwiftUI puts it into the window and lays it out before it is where it belongs, and nobody can say yet where the
        /// cell of a photo is on it.
        private var isInPlace = false
        /// Where the stage begins in the window, from its upper left corner: `y` is how high the bar above it is.
        private var corner = CGPoint.zero
        private var monitor: Any?
        private var isDragging = false
        private var showedControls = false
        /// Whether presses that follow each other quickly began on what lies over the stage: an arrow goes from under the
        /// pointer at the last photo, and the next press is no double click on that.
        private var beganOnButton = false

        init(_ stage: Stage) {
            self.stage = stage
            super.init(frame: .zero)
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                    owner: self))
            for view in [self, background, photos] { view.wantsLayer = true }
            photos.layer?.masksToBounds = true
            subviews = [background, photos]
        }

        private final class Photos: NSView { override var isFlipped: Bool { true } }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            guard isInPlace, let window else { return }
            let place = convert(bounds, to: nil)
            let corner = CGPoint(x: place.minX, y: max(0, window.frame.height - place.maxY))
            stage.shift(by: CGPoint(x: self.corner.x - corner.x, y: self.corner.y - corner.y))
            self.corner = corner
            background.frame = reaching(corner.y)
            stage.arrange()
        }

        /// - Parameter height: How far under the bar.
        private func reaching(_ height: CGFloat) -> CGRect {
            CGRect(x: 0, y: -height, width: bounds.width, height: bounds.height + height)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            (monitor, isInPlace) = (nil, false)
            guard let window else { return }
            // SwiftUI can take the stage out and put it back, also while the photo closes, whose keys are the grid's.
            if stage.open != nil { window.makeFirstResponder(self) }
            DispatchQueue.main.async { [weak self] in
                self?.isInPlace = true
                self?.needsLayout = true
            }
            // What lies over the stage would take them before it.
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.magnify, .smartMagnify, .scrollWheel, .leftMouseDown]
            ) { [weak self] event in
                self?.takes(event) == true ? nil : event
            }
        }

        func close() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            stage.closeAll()
        }

        // MARK: For the stage

        var pixels: CGFloat { window?.backingScaleFactor ?? 2 }
        /// Only fingers on the glass drag a photo out of the grid and back.
        var canPull: Bool { false }
        var opensDetails: Bool { false }

        func addPage(_ page: PageView) { photos.addSubview(page) }
        func arrangeSoon() { needsLayout = true }
        func fade(to alpha: CGFloat) { alphaValue = alpha }
        func show(cover: CGFloat) {
            background.alphaValue = cover
            // In the places of the stage too.
            photos.frame = reaching(corner.y * (1 - cover))
            photos.bounds = photos.frame
        }
        func show(name: String?, on page: PageView) { page.show(name: name) }

        func show(isAlone: Bool) {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                background.layer?.backgroundColor = isAlone ? .black : NSColor.windowBackgroundColor.cgColor
            }
        }

        /// Not from a button to which the person came with Tab.
        func takeKeys() {
            if let window, stage.isOpening || window.firstResponder === window { window.makeFirstResponder(self) }
        }
        /// `PlaceView` does it.
        func hideGrid(_ isHidden: Bool) {}

        func makeLink(_ target: Stage, _ action: Selector) -> CADisplayLink {
            displayLink(target: target, selector: action)
        }

        // MARK: The trackpad and the pointer

        /// - Returns: Whether nobody else gets the event.
        private func takes(_ event: NSEvent) -> Bool {
            let point = convert(event.locationInWindow, from: nil)
            let isPress = event.type == .leftMouseDown
            if isPress, event.clickCount == 1 { beganOnButton = false }
            guard event.window === window, bounds.contains(point), stage.open != nil else { return false }
            guard let hit = window?.contentView?.hitTest(event.locationInWindow), hit.isDescendant(of: self) else {
                if isPress { beganOnButton = true }
                return false
            }
            switch event.type {
            case .magnify:
                switch event.phase {
                case .began:
                    growth = 1
                    stage.beginPinch(at: point)
                case .changed:
                    growth *= 1 + event.magnification
                    stage.pinch(by: growth, at: point)
                case .ended, .cancelled: stage.endPinch()
                default: break
                }
            case .smartMagnify: stage.doubleTap(at: point)
            case .scrollWheel: return scrolls(event)
            case .leftMouseDown:
                guard event.clickCount.isMultiple(of: 2), !beganOnButton else { return false }
                stage.model.perform(.back)
            default: return false
            }
            return true
        }

        private var growth: CGFloat = 1

        private func scrolls(_ event: NSEvent) -> Bool {
            let step = CGPoint(x: event.scrollingDeltaX, y: event.scrollingDeltaY)
            if event.phase == .began { isDragging = false }
            if event.phase == .changed || event.phase == .began, step != .zero {
                if !isDragging {
                    isDragging = true
                    stage.beginDrag(towards: step)
                }
                stage.drag(by: step)
                speed = CGPoint(x: step.x * 60, y: step.y * 60)
            }
            if event.phase == .ended || event.phase == .cancelled, isDragging {
                isDragging = false
                stage.endDrag(speed)
            }
            // What comes after the fingers were lifted is the stage's own.
            return true
        }

        /// Of the fingers on the trackpad, in points a second.
        private var speed = CGPoint.zero

        /// Only when the controls go away over the same video. A bar may have a window of its own.
        func updatePointer(for viewer: Viewer?) {
            defer { showedControls = viewer?.showsControls == true }
            guard showedControls, let viewer, !viewer.showsControls, viewer.isFullScreen, viewer.photo == stage.open,
                let window, window.isKeyWindow, window.styleMask.contains(.fullScreen)
            else { return }
            let point = NSEvent.mouseLocation
            let location = window.convertPoint(fromScreen: point)
            guard NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == window.windowNumber,
                window.contentLayoutRect.contains(location),
                let hit = window.contentView?.hitTest(location), hit.isDescendant(of: self)
            else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
        }

        private func edge(at event: NSEvent) -> ScreenEdge? {
            let point = convert(event.locationInWindow, from: nil)
            guard bounds.contains(point) else { return nil }
            return point.x <= 100 ? .left : point.x >= bounds.width - 100 ? .right : nil
        }

        override func mouseEntered(with event: NSEvent) { stage.model.pointer(at: edge(at: event)) }

        /// Also where the pointer is over what lies on the stage.
        override func mouseMoved(with event: NSEvent) {
            stage.model.pointer(at: edge(at: event))
            stage.model.movePointer()
        }

        override func mouseExited(with event: NSEvent) { stage.model.pointer(at: nil) }

        override func mouseDown(with event: NSEvent) { isDragging = false }

        override func mouseDragged(with event: NSEvent) {
            mouseMoved(with: event)
            guard stage.model.zoom?.isZoomed == true else { return }
            let step = CGPoint(x: event.deltaX, y: event.deltaY)
            if !isDragging {
                isDragging = true
                stage.beginDrag(towards: step)
            }
            stage.drag(by: step)
        }

        override func mouseUp(with event: NSEvent) {
            if isDragging { stage.endDrag(.zero) }
            isDragging = false
        }

        // MARK: Keys

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let key: AppModel.Key? =
                switch (event.specialKey, event.characters) {
                case (.upArrow, _) where modifiers == .command: .up
                case (_, " ") where modifiers.isEmpty: .space
                case (_, "\u{1b}") where modifiers.isEmpty: .escape
                case (_, "\t") where modifiers.isEmpty: .tab
                default: nil
                }
            // Leave the photo alone until the window is out of full screen, which the model hears only at the end.
            let isFullScreen = window?.styleMask.contains(.fullScreen) == true
            let viewer = stage.model.viewer
            if key == .escape, isFullScreen ? viewer?.isOpenedInFullScreen != true : viewer?.isFullScreen == true {
                if isFullScreen { window?.toggleFullScreen(nil) }
            } else if key.map(stage.press) != true {
                super.keyDown(with: event)
            }
        }
    }
#endif
