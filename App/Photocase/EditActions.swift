import PhotocaseAppModel
import SwiftUI

// `拷貝` and `全選` are the system's own lines, which go to whoever has the cursor: a text field keeps them. Where nobody
// takes them they end here, and are about the photos (SELECTION-12.1).

#if os(macOS)
    extension Quitting: NSMenuItemValidation {
        @objc func copy(_ sender: Any?) { model?.perform(.copy) }
        @objc func selectAll(_ sender: Any?) { model?.perform(.selectAll) }

        func validateMenuItem(_ item: NSMenuItem) -> Bool {
            let command: Command? =
                switch item.action {
                case #selector(copy(_:)): .copy
                case #selector(selectAll(_:)): .selectAll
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
            switch action {
            case #selector(copy(_:)): model?.state(of: .copy).isEnabled == true
            case #selector(selectAll(_:)): model?.state(of: .selectAll).isEnabled == true
            default: super.canPerformAction(action, withSender: sender)
            }
        }
    }
#endif
