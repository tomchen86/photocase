import PhotocaseAppModel
import SwiftUI

// `拷貝` and `全選` are the system's own lines, which go to whoever has the cursor: a text field keeps them. Where nobody
// takes them they end here, and are about the photos (SELECTION-12.3).

#if os(macOS)
    extension Quitting: NSMenuItemValidation {
        @objc func copy(_ sender: Any?) { model?.perform(.copy) }
        @objc func selectAll(_ sender: Any?) {
            // ⌘A opens no menu, so the line can still be sent here from the last time that one was opened elsewhere.
            if InputMethod.isInAField {
                (NSApp.keyWindow?.firstResponder as? NSText)?.selectAll(sender)
            } else {
                model?.perform(.selectAll)
            }
        }

        func applicationDidFinishLaunching(_ notification: Notification) {
            NotificationCenter.default.addObserver(
                self, selector: #selector(menuBarOpens), name: NSMenu.didBeginTrackingNotification, object: nil)
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.takesHeart(event) == true ? nil : event
            }
        }

        /// The key `.` of the heart has no ⌘ (EDITING-20.1). The menu bar would take it before a field or its input method gets
        /// it, also in a window of the system, such as the one to save a file, and again and again while a person holds it. And
        /// it would not know it while an input method is on that has a sign of its own there: with 注音 the key gives ㄡ, and
        /// with ⌘ still a dot.
        private func takesHeart(_ event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            // A French keyboard, and some others, have the dot with ⇧, and the menu bar would take that too.
            let isDot =
                event.charactersIgnoringModifiers == "." && modifiers.isSubset(of: .shift)
                || event.characters(byApplyingModifiers: .command) == "." && modifiers.isEmpty
            guard let window = event.window, isDot else { return false }
            if InputMethod.isInAField || window != NSApp.mainWindow {
                window.sendEvent(event)
                return true
            }
            guard let model, model.state(of: .favorite).isEnabled else { return false }
            if !event.isARepeat { model.perform(.favorite) }
            return true
        }

        /// The list at the side takes `全選`, and can do nothing with it, where a person was there last.
        @objc private func menuBarOpens() {
            let lines = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
            lines.first { $0.action == #selector(selectAll(_:)) }?.target = InputMethod.isInAField ? nil : self
        }

        func validateMenuItem(_ item: NSMenuItem) -> Bool {
            let command: Command? =
                switch item.action {
                case #selector(copy(_:)): .copy
                case #selector(selectAll(_:)) where !InputMethod.isInAField: .selectAll
                default: nil
                }
            guard let command, let state = model?.state(of: command) else { return true }
            item.toolTip = state.help
            return state.isEnabled
        }
    }
#else
    final class EditActions: UIResponder, UIApplicationDelegate {
        var model: AppModel?

        override func copy(_ sender: Any?) { model?.perform(.copy) }
        override func selectAll(_ sender: Any?) { model?.perform(.selectAll) }

        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            let command: Command
            switch action {
            case #selector(copy(_:)): command = .copy
            case #selector(selectAll(_:)): command = .selectAll
            default: return super.canPerformAction(action, withSender: sender)
            }
            // A field in which nothing is marked passes `拷貝` on.
            return !InputMethod.isInAField && model?.state(of: command).isEnabled == true
        }
    }
#endif
