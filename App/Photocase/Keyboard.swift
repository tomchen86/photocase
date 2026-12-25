#if os(iOS)
    import GameController
    import UIKit

    extension UIView {
        /// The keys of an iPad's keyboard go to this view. Without one the system would show its own, on the screen,
        /// with every menu that is opened over the view.
        func takeKeysOfKeyboard() {
            if traitCollection.userInterfaceIdiom == .pad, GCKeyboard.coalesced != nil { becomeFirstResponder() }
        }
    }
#endif
