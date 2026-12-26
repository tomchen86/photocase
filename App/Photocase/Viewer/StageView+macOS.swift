#if os(macOS)
    import PhotocaseAppModel
    import SwiftUI

    /// The stage beside the sidebar, and in full screen over all of it.
    struct StageArea: NSViewRepresentable {
        let model: AppModel
        let state: StageState
        let behind: GridBehind

        func makeCoordinator() -> Stage { Stage(model, state, behind) }
        func makeNSView(context: Context) -> StageView { context.coordinator.view }
        func updateNSView(_ view: StageView, context: Context) {
            context.coordinator.update()
            view.show(isFullScreen: model.viewer?.isFullScreen == true)
        }
        static func dismantleNSView(_ view: StageView, coordinator: Stage) { view.close() }
    }

    /// What the stage draws on, and the pointer, the trackpad, and the keys on it.
    final class StageView: NSView {
        private unowned let stage: Stage
        private let background = NSView()
        private var monitor: Any?
        private var isDragging = false

        init(_ stage: Stage) {
            self.stage = stage
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            background.wantsLayer = true
            addSubview(background)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            background.frame = bounds
            stage.arrange()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard let window else { return }
            window.makeFirstResponder(self)
            // The system's view of a video takes them before the stage would get them.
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

        func addPage(_ page: PageView) { addSubview(page) }
        func arrangeSoon() { needsLayout = true }
        func fade(to alpha: CGFloat) { alphaValue = alpha }
        func show(cover: CGFloat) {}
        func show(name: String?, on page: PageView) { page.show(name: name) }

        func show(isAlone: Bool) {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                background.layer?.backgroundColor = isAlone ? .black : NSColor.windowBackgroundColor.cgColor
            }
        }

        /// Esc in full screen has only told the model.
        func show(isFullScreen: Bool) {
            guard let window, window.styleMask.contains(.fullScreen), !isFullScreen, stage.open != nil else { return }
            window.toggleFullScreen(nil)
        }

        /// Not from a button to which the person came with Tab.
        func takeKeys() {
            if let window, window.firstResponder === window { window.makeFirstResponder(self) }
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
            guard event.window === window, bounds.contains(point), stage.open != nil,
                let hit = window?.contentView?.hitTest(event.locationInWindow), hit.isDescendant(of: self)
            else { return false }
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
                guard event.clickCount == 2, stage.video?.hasControl(at: event.locationInWindow) != true else {
                    return false
                }
                stage.model.perform(.back)
            default: return false
            }
            return true
        }

        private var growth: CGFloat = 1

        private func scrolls(_ event: NSEvent) -> Bool {
            // The system's view moves its video by itself.
            if stage.video != nil, stage.model.zoom?.isZoomed == true { return false }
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

        override func mouseDown(with event: NSEvent) { isDragging = false }

        override func mouseDragged(with event: NSEvent) {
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
            if key.map(stage.press) != true { super.keyDown(with: event) }
        }
    }
#endif
