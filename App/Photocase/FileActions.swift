import Observation
import PhotocaseAppModel
import PhotocaseCore
import SwiftUI
import UniformTypeIdentifiers

extension AppModel {
    /// Does what a line of the menu on a photo says.
    /// - Parameter view: What the system's windows point at.
    func perform(_ item: FileMenuItem, on photo: PhotoPath, from view: PlatformView) {
        #if os(macOS)
            if item.action == .showInFinder { NSWorkspace.shared.activateFileViewerSelecting(item.files) }
        #endif
        // The photo can have come into a stack since the menu was opened, whose other pages the line does not name.
        guard item.files.count > 1 || menu(on: photo).first?.files.count == 1 else { return }
        FileActions.anchor = view
        choose(item.action, on: photo)
    }

    /// Shares the open photo, or those that are selected.
    /// - Parameter view: Nil for a line of the menu bar.
    func share(from view: PlatformView?) {
        FileActions.anchor = view
        perform(.share)
    }
}

/// Hands files to the system as `AppModel.handover` says, and takes them back where the model does.
@MainActor enum FileActions {
    /// What the system's windows point at.
    static weak var anchor: PlatformView?
    /// What the system has now, and what ends that before the system is done with it.
    private static var current: (request: Int, takeBack: () -> Void)?

    /// Follows the model for as long as the window is there. SwiftUI would tell of nothing while another app is in front.
    static func follow(_ model: AppModel) async {
        for await (handover, isTakingAlong) in Observations({ (model.handover, model.isTakingAlong) }) {
            #if os(iOS)
                stayAwake(isTakingAlong)
            #endif
            guard handover?.request != current?.request else { continue }
            // The system can say at once that the old one is closed, which is not about the new one.
            let old = current
            current = nil
            old?.takeBack()
            guard let handover else { continue }
            switch handover.use {
            case .copy: copy(handover, model)
            case .share: share(handover, model)
            case .openElsewhere: openElsewhere(handover, model)
            }
        }
    }

    /// The system is done with the files of this request.
    private static func end(_ request: Int, _ model: AppModel, lacking count: Int = 0) {
        guard current?.request == request else { return }
        current = nil
        model.endHandover(lacking: count)
    }

    #if os(macOS)
        private static func copy(_ handover: Handover, _ model: AppModel) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects(handover.files as [NSURL])
            // It takes only the addresses.
            model.endHandover()
        }

        private static func share(_ handover: Handover, _ model: AppModel) {
            let picker = NSSharingServicePicker(items: handover.files)
            let closing = Closing { end(handover.request, model) }
            picker.delegate = closing
            // It keeps its delegate for as long as it is open.
            current = (handover.request, { withExtendedLifetime(closing) { picker.close() } })
            guard let view = anchor?.window == nil ? NSApp.mainWindow?.contentView : anchor else {
                return end(handover.request, model)
            }
            let isWindow = view === view.window?.contentView
            let place = isWindow ? CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1) : view.bounds
            picker.show(relativeTo: place, of: view, preferredEdge: .minY)
        }

        /// Once the person has chosen a service, that has the files, and nothing can close it.
        private final class Closing: NSObject, NSSharingServicePickerDelegate {
            private let end: () -> Void
            init(_ end: @escaping () -> Void) { self.end = end }
            func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) { end() }
        }

        /// Each in the app that the person has chosen for such files, and in one of their choice where there is none.
        private static func openElsewhere(_ handover: Handover, _ model: AppModel) {
            let workspace = NSWorkspace.shared
            let apps = Dictionary(grouping: handover.files) { file in
                workspace.urlForApplication(toOpen: file).flatMap { $0 == Bundle.main.bundleURL ? nil : $0 }
            }
            for (app, files) in apps {
                if let app {
                    workspace.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
                } else {
                    workspace.activateFileViewerSelecting(files)
                }
            }
            model.endHandover()
        }
    #else
        // MARK: Copying

        /// The clipboard answers nothing until it has taken all files of a copy, which can be half a minute. So the main
        /// thread never asks it.
        private static let clipboard = DispatchQueue(label: "clipboard", qos: .userInitiated)

        private static func copy(_ handover: Handover, _ model: AppModel) {
            let request = handover.request
            var left = Set(handover.files.indices)
            var lacking = 0
            var asked = ContinuousClock.now
            // Only the clipboard's queue has these two from here on.
            nonisolated(unsafe) let providers = handover.files.enumerated().map { index, file in
                provider(of: file, for: handover, model) { isGiven in
                    guard current?.request == request, left.remove(index) != nil else { return }
                    asked = .now
                    if !isGiven { lacking += 1 }
                }
            }
            nonisolated(unsafe) var change = 0
            clipboard.async {
                UIPasteboard.general.itemProviders = providers
                change = UIPasteboard.general.changeCount
            }
            // What is hidden meanwhile does not stay on the clipboard either. That comes before the next copy.
            current = (
                request,
                {
                    clipboard.async {
                        if UIPasteboard.general.changeCount == change { UIPasteboard.general.items = [] }
                    }
                }
            )
            giveUpCopy = { end(request, model, lacking: lacking + left.count) }
            Task {
                while true {
                    let isOurs = await withCheckedContinuation { answer in
                        clipboard.async { answer.resume(returning: UIPasteboard.general.changeCount == change) }
                    }
                    guard current?.request == request else { return }
                    if left.isEmpty { return end(request, model, lacking: lacking) }
                    // Another app has put something else on the clipboard, and the system asks for nothing more.
                    if !isOurs { return end(request, model) }
                    if asked.duration(to: .now) > .seconds(20) { return giveUpCopy() }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }

        /// The rest of a copy was not taken.
        private static var giveUpCopy: () -> Void = {}

        /// Gives a file when the system asks for it, and only where the model still hands it over. It answers at once: the
        /// main thread can be waiting for the clipboard, which waits for the file.
        private static func provider(
            of file: URL, for handover: Handover, _ model: AppModel,
            _ done: @escaping @MainActor (_ isGiven: Bool) -> Void = { _ in }
        ) -> NSItemProvider {
            NSItemProvider(copyOf: file.lastPathComponent) { [stillGiven = model.stillGiven] give in
                let isGiven = stillGiven.has(handover.request)
                give(isGiven ? .success(file) : .failure(CocoaError(.userCancelled)))
                Task { await done(isGiven) }
            }
        }

        // MARK: Staying awake

        private static var task = UIBackgroundTaskIdentifier.invalid

        /// An iPhone and an iPad take the files of a copy one after another, and only while the app is awake.
        private static func stayAwake(_ isTakingAlong: Bool) {
            if isTakingAlong, task == .invalid {
                task = UIApplication.shared.beginBackgroundTask {
                    giveUpCopy()
                    sleep()
                }
            } else if !isTakingAlong {
                sleep()
            }
        }

        private static func sleep() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }

        // MARK: Sharing

        private static func share(_ handover: Handover, _ model: AppModel) {
            let sheet = UIActivityViewController(
                activityItems: handover.files.map { provider(of: $0, for: handover, model) }, applicationActivities: nil
            )
            show(sheet, for: handover, model)
        }

        private static func show(_ sheet: UIActivityViewController, for handover: Handover, _ model: AppModel) {
            current = (handover.request, { sheet.presentingViewController?.dismiss(animated: false) })
            sheet.completionWithItemsHandler = { [weak sheet] service, isDone, _, _ in
                // A person can leave one service, and choose another one.
                if isDone || service == nil || sheet?.presentingViewController == nil { end(handover.request, model) }
            }
            var top = (anchor?.window ?? window)?.rootViewController
            while let next = top?.presentedViewController { top = next }
            guard let top else { return end(handover.request, model) }
            let popover = sheet.popoverPresentationController
            if let anchor, anchor.window != nil {
                popover?.sourceView = anchor
            } else {
                popover?.sourceView = top.view
                popover?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
                popover?.permittedArrowDirections = []
            }
            top.present(sheet, animated: true)
        }

        private static var window: UIWindow? {
            UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        }

        /// It still sends the file once its menu is closed, and must be there until then.
        private static var lastMenu: UIDocumentInteractionController?

        /// The apps that can open the file, and the system's sheet where it knows of none.
        private static func openElsewhere(_ handover: Handover, _ model: AppModel) {
            let file = handover.files[0]
            let menu = UIDocumentInteractionController(url: file)
            lastMenu = menu
            let closing = Closing { end(handover.request, model) }
            menu.delegate = closing
            // The system wants both kept for as long as its menu is open.
            current = (handover.request, { withExtendedLifetime(closing) { menu.dismissMenu(animated: false) } })
            // Only what is on top can open something: the details of an iPhone may be.
            if let anchor, let root = anchor.window?.rootViewController, root.presentedViewController == nil,
                menu.presentOpenInMenu(from: anchor.bounds, in: anchor, animated: true)
            {
                return
            }
            show(
                UIActivityViewController(activityItems: [file], applicationActivities: nil), for: handover, model)
        }

        private final class Closing: NSObject, UIDocumentInteractionControllerDelegate {
            private let end: () -> Void
            init(_ end: @escaping () -> Void) { self.end = end }
            func documentInteractionControllerDidDismissOpenInMenu(_ controller: UIDocumentInteractionController) {
                end()
            }
        }
    #endif
}

#if os(iOS)
    extension NSItemProvider {
        /// By the endings of the names. To ask the system takes longer than all else, and thousands are dragged at once.
        @MainActor private static var formats: [String: UTType] = [:]

        /// A photo of which another app gets a copy, and never the file in its place.
        /// - Parameter answer: Is called on a thread of the system when the other app wants the file, and gives it, or why
        ///   there is none. The system has made its copy once `give` returns.
        @MainActor convenience init(
            copyOf name: String,
            _ answer: @escaping @Sendable (_ give: @escaping @Sendable (Result<URL, any Error>) -> Void) -> Void
        ) {
            self.init()
            // Without it Files calls every photo the same.
            suggestedName = name
            let ending = (name as NSString).pathExtension
            let format = Self.formats[ending] ?? UTType(filenameExtension: ending) ?? .data
            Self.formats[ending] = format
            registerFileRepresentation(for: format, openInPlace: false) { give in
                // It may be called from any thread.
                nonisolated(unsafe) let give = give
                answer { result in
                    switch result {
                    case .success(let file): give(file, false, nil)
                    case .failure(let error): give(nil, false, error)
                    }
                }
                return nil
            }
        }
    }
#endif
