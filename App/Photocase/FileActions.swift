import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

extension AppModel {
    /// Does what a line of the menu on a photo says.
    /// - Parameter view: What the system's windows point at.
    func perform(_ item: FileMenuItem, on photo: PhotoPath, from view: PlatformView) {
        switch item.action {
        case .open: self.view(photo)
        case .showInFolder: showInFolder(photo)
        case .openElsewhere: FileActions.openElsewhere(item.file, from: view)
        case .copy: FileActions.copy(item.file)
        case .share: FileActions.share(item.file, from: view)
        case .showInFinder:
            #if os(macOS)
                NSWorkspace.shared.activateFileViewerSelecting([item.file])
            #endif
        }
    }
}

/// What the system does with a file.
@MainActor enum FileActions {
    #if os(macOS)
        static func copy(_ file: URL) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([file as NSURL])
        }

        static func share(_ file: URL, from view: NSView) {
            NSSharingServicePicker(items: [file]).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }

        /// In the app that the person has chosen for such files, and in one of their choice where there is none.
        static func openElsewhere(_ file: URL, from view: NSView) {
            let workspace = NSWorkspace.shared
            if let app = workspace.urlForApplication(toOpen: file), app != Bundle.main.bundleURL {
                workspace.open([file], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            } else {
                workspace.activateFileViewerSelecting([file])
            }
        }
    #else
        /// The system wants it kept for as long as its menu is open.
        private static var menu: UIDocumentInteractionController?

        static func copy(_ file: URL) {
            if let file = NSItemProvider(contentsOf: file) { UIPasteboard.general.itemProviders = [file] }
        }

        static func share(_ file: URL, from view: UIView) {
            let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            var top = view.window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            top?.present(sheet, animated: true)
        }

        /// The apps that can open the file, and the system's sheet where it knows of none.
        static func openElsewhere(_ file: URL, from view: UIView) {
            let menu = UIDocumentInteractionController(url: file)
            self.menu = menu
            // Only what is on top can open something: the details of an iPhone may be.
            let isCovered = view.window?.rootViewController?.presentedViewController != nil
            if isCovered || !menu.presentOpenInMenu(from: view.bounds, in: view, animated: true) {
                share(file, from: view)
            }
        }
    #endif
}
