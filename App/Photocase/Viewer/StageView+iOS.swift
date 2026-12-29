#if os(iOS)
    import PhotocaseAppModel
    import SwiftUI

    /// The stage over the whole window. Without an open photo the fingers go through it to the grid.
    struct StageArea: UIViewRepresentable {
        let model: AppModel
        let state: StageState
        let behind: GridBehind
        /// How far the open photo goes up for its details.
        let room: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reducesMotion

        func makeCoordinator() -> Stage { Stage(model, state, behind) }
        func makeUIView(context: Context) -> StageView { context.coordinator.view }
        func updateUIView(_ view: StageView, context: Context) {
            context.coordinator.reducesMotion = reducesMotion
            context.coordinator.room = room
            context.coordinator.update()
        }
    }

    /// What the stage draws on, and the fingers and the keys on it.
    final class StageView: UIView, UIGestureRecognizerDelegate {
        private unowned let stage: Stage
        private let background = UIView()
        private var isAlone: Bool?
        private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(dragged))

        init(_ stage: Stage) {
            self.stage = stage
            super.init(frame: .zero)
            background.alpha = 0
            addSubview(background)
            let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
            twice.numberOfTapsRequired = 2
            let once = UITapGestureRecognizer(target: self, action: #selector(tapped))
            once.require(toFail: twice)
            pan.maximumNumberOfTouches = 1
            // The trackpad of an iPad.
            pan.allowedScrollTypesMask = .continuous
            for fingers in [pinch, pan, twice, once] {
                fingers.delegate = self
                addGestureRecognizer(fingers)
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            background.frame = bounds
            stage.arrange()
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            stage.open != nil && super.point(inside: point, with: event)
        }

        // MARK: For the stage

        var pixels: CGFloat { traitCollection.displayScale }
        var canPull: Bool { true }
        /// Whether a drag up opens the details, which are at the side of an iPad.
        var opensDetails: Bool { traitCollection.userInterfaceIdiom == .phone }

        func addPage(_ page: PageView) { addSubview(page) }
        func arrangeSoon() { setNeedsLayout() }
        func fade(to alpha: CGFloat) { self.alpha = alpha }
        func show(cover: CGFloat) { background.alpha = cover }
        func show(name: String?, on page: PageView) { page.show(name: name) }

        func show(isAlone: Bool) {
            guard isAlone != self.isAlone else { return }
            let isFirst = self.isAlone == nil || stage.open == nil
            self.isAlone = isAlone
            UIView.animate(withDuration: isFirst ? 0 : 0.2) { [background] in
                background.backgroundColor = isAlone ? .black : .systemBackground
            }
        }

        /// The keys of an iPad go to the photo, and back to the grid once it is closed.
        func takeKeys() {
            if traitCollection.userInterfaceIdiom == .pad { becomeFirstResponder() }
        }

        /// Hides the grid and the sidebar from assistive technology. SwiftUI would leave it the bars above them.
        func hideGrid(_ isHidden: Bool) {
            var controllers = [window?.rootViewController].compactMap(\.self)
            while let controller = controllers.popLast() {
                if controller is UISplitViewController { controller.view.accessibilityElementsHidden = isHidden }
                controllers += controller.children
            }
        }

        func makeLink(_ target: Stage, _ action: Selector) -> CADisplayLink {
            CADisplayLink(target: target, selector: action)
        }

        // MARK: Fingers

        func gestureRecognizer(
            _ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            // A second finger may come down while the first one moves the photo.
            [pinch, pan].contains(one) && [pinch, pan].contains(other)
        }

        @objc private func tapped() { stage.tap() }
        @objc private func tappedTwice(_ finger: UITapGestureRecognizer) {
            stage.doubleTap(at: finger.location(in: self))
        }

        @objc private func pinched(_ fingers: UIPinchGestureRecognizer) {
            switch fingers.state {
            case .began: stage.beginPinch(at: fingers.location(in: self))
            case .changed:
                // With one finger left it says where that one is, and no longer the middle.
                if fingers.numberOfTouches > 1 { stage.pinch(by: fingers.scale, at: fingers.location(in: self)) }
            case .ended, .cancelled, .failed: stage.endPinch()
            default: break
            }
        }

        @objc private func dragged(_ finger: UIPanGestureRecognizer) {
            switch finger.state {
            case .began:
                let (way, speed) = (finger.translation(in: self), finger.velocity(in: self))
                stage.beginDrag(towards: way == .zero ? speed : way)
                finger.setTranslation(.zero, in: self)
            case .changed:
                stage.drag(by: finger.translation(in: self))
                finger.setTranslation(.zero, in: self)
                moved = CACurrentMediaTime()
            case .cancelled, .failed: stage.cancelDrag()
            case .ended:
                // The system still says how fast a finger was that has rested since.
                let rests = CACurrentMediaTime() - moved > 0.08
                stage.endDrag(rests ? .zero : finger.velocity(in: self))
            default: break
            }
        }

        /// When the finger moved last.
        private var moved: CFTimeInterval = 0

        // MARK: Keys

        override var canBecomeFirstResponder: Bool { stage.open != nil }

        /// Without a view of its own the system would show its keyboard with every menu that is opened over the photo.
        override var inputView: UIView? { noInput }
        private let noInput = UIView()

        override var keyCommands: [UIKeyCommand]? {
            guard traitCollection.userInterfaceIdiom == .pad else { return super.keyCommands }
            // Without the details there is no field to go to with Tab, and it is the system's.
            let keys = Self.keys.filter { $0.key != .tab || stage.showsDetails }.map { key in
                UIKeyCommand(input: key.input, modifierFlags: key.flags, action: #selector(pressed))
            }
            let arrows = Self.arrows.keys.map {
                UIKeyCommand(input: $0, modifierFlags: [], action: #selector(pressArrow))
            }
            for command in keys + arrows { command.wantsPriorityOverSystemBehavior = true }
            return keys + arrows + [UIKeyCommand(heart: #selector(pressHeart))]
        }

        /// The menu bar has these keys too. But with one that it has no use for, such as ← at the first photo, the system
        /// would go into a field of the details.
        private static let arrows: [String: Command?] = [
            UIKeyCommand.inputLeftArrow: .previous, UIKeyCommand.inputRightArrow: .next,
            UIKeyCommand.inputUpArrow: nil, UIKeyCommand.inputDownArrow: nil,
        ]

        @objc private func pressHeart() { stage.model.perform(.favorite) }

        @objc private func pressArrow(_ key: UIKeyCommand) {
            if let command = key.input.flatMap({ Self.arrows[$0] ?? nil }) { stage.model.perform(command) }
        }

        private static let keys: [(input: String, flags: UIKeyModifierFlags, key: AppModel.Key)] = [
            (" ", [], .space), (UIKeyCommand.inputEscape, [], .escape), (UIKeyCommand.inputUpArrow, .command, .up),
            ("\t", [], .tab),
        ]

        @objc private func pressed(_ command: UIKeyCommand) {
            let pressed = Self.keys.first { $0.input == command.input && $0.flags == command.modifierFlags }
            if let pressed { _ = stage.press(pressed.key) }
        }
    }

    extension UIKeyCommand {
        /// The key for the heart in a view that takes keys itself. One press counts once, however long a person holds the key
        /// (EDITING-20.1): the system goes on pressing the one of the menu bar.
        convenience init(heart action: Selector) {
            self.init(input: ".", modifierFlags: [], action: action)
            repeatBehavior = .nonRepeatable
        }
    }
#endif
