#if os(iOS)
    import PhotocaseAppModel
    import SwiftUI

    /// Tells the model when the app leaves the front and comes back, and covers all of it meanwhile where the model says
    /// so: also the system's windows over it, such as the sharing (BROWSE-40.1).
    struct Cover: UIViewRepresentable {
        let model: AppModel

        func makeUIView(context: Context) -> CoverView { CoverView(model) }
        func updateUIView(_ view: CoverView, context: Context) { view.show(model.isCovered) }
    }

    final class CoverView: UIView {
        private let model: AppModel
        private var cover: UIWindow?
        /// Another app was in front, and not only an alert of the system.
        private var wasAway = false
        private var timeToSave = UIBackgroundTaskIdentifier.invalid

        init(_ model: AppModel) {
            self.model = model
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            let center = NotificationCenter.default
            // At once, and not with SwiftUI's next drawing: the system takes its picture soon after.
            center.addObserver(self, selector: #selector(leaves), name: UIScene.willDeactivateNotification, object: nil)
            center.addObserver(
                self, selector: #selector(isGone), name: UIScene.didEnterBackgroundNotification, object: nil)
            center.addObserver(self, selector: #selector(comesBack), name: UIScene.didActivateNotification, object: nil)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        @objc private func leaves() {
            model.leaveFront()
            show(model.isCovered)
            askForTimeToSave()
        }

        /// The system stops the app soon after it left the front, unless it asks for the time to finish (EDITING-14.1).
        private func askForTimeToSave() {
            guard timeToSave == .invalid else { return }
            timeToSave = UIApplication.shared.beginBackgroundTask(withName: "save") { [weak self] in
                self?.endTimeToSave()
            }
            Task {
                await model.finishWork()
                endTimeToSave()
            }
        }

        private func endTimeToSave() {
            UIApplication.shared.endBackgroundTask(timeToSave)
            timeToSave = .invalid
        }

        @objc private func isGone() { wasAway = true }

        @objc private func comesBack() {
            model.comeToFront(wasAway: wasAway)
            wasAway = false
            show(model.isCovered)
        }

        func show(_ isCovered: Bool) {
            guard isCovered != (cover != nil), let scene = window?.windowScene else { return }
            guard isCovered else {
                cover?.isHidden = true
                cover = nil
                return
            }
            let cover = UIWindow(windowScene: scene)
            cover.windowLevel = .alert + 1
            cover.rootViewController = UIHostingController(
                rootView: Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 60)).foregroundStyle(.tertiary).accessibilityHidden(true))
            cover.isHidden = false
            self.cover = cover
        }
    }
#endif
