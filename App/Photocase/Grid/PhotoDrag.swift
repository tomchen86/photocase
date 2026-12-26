#if os(macOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI
    import UniformTypeIdentifiers

    /// What the pointer drags out of the grid. Another app can only copy it, and never gets the address of a file of the
    /// library (SELECTION-9.1).
    @MainActor final class PhotoDrag: NSObject, NSDraggingSource, NSFilePromiseProviderDelegate {
        private let model: AppModel
        let dragged: DraggedPhotos
        fileprivate let lent: [PhotoPath: URL]

        init(_ model: AppModel, _ dragged: DraggedPhotos) {
            (self.model, self.dragged, lent) = (model, dragged, model.lend(dragged))
        }

        func draggingSession(
            _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
        ) -> NSDragOperation {
            .copy
        }

        func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

        func draggingSession(
            _ session: NSDraggingSession, endedAt place: NSPoint, operation: NSDragOperation
        ) {
            model.endDrag(dragged, wasDropped: !operation.isEmpty)
        }

        func filePromiseProvider(_ promise: NSFilePromiseProvider, fileNameForType type: String) -> String {
            // Of a photo that was hidden meanwhile, not even its name is told.
            guard let photo = (promise as? PhotoPromise)?.photo, model.cell(of: photo) != nil else {
                return String(localized: "照片")
            }
            return URL(fileURLWithPath: photo.path).lastPathComponent
        }

        func filePromiseProvider(
            _ promise: NSFilePromiseProvider, writePromiseTo place: URL,
            completionHandler done: @escaping ((any Error)?) -> Void
        ) {
            guard let photo = (promise as? PhotoPromise)?.photo else { return done(CocoaError(.fileNoSuchFile)) }
            // It may be called from any thread.
            nonisolated(unsafe) let done = done
            Task {
                do {
                    try await Self.copy(try await model.fileToDrop(photo, of: dragged), to: place)
                    done(nil)
                } catch {
                    done(error)
                }
            }
        }

        @concurrent private static func copy(_ file: URL, to place: URL) async throws {
            try FileManager.default.copyItem(at: file, to: place)
        }
    }

    /// One photo of a drag: a file that is written once it was dropped, and for an app that takes only an address, that of
    /// a copy.
    final class PhotoPromise: NSFilePromiseProvider {
        fileprivate private(set) var photo: PhotoPath?
        private var address: URL?
        /// The system does not keep its delegate.
        private var drag: PhotoDrag?

        @MainActor convenience init(_ photo: PhotoPath, of drag: PhotoDrag) {
            let type = UTType(filenameExtension: URL(fileURLWithPath: photo.path).pathExtension)
            let known = type?.isDynamic == false ? type : nil
            self.init(fileType: (known ?? .data).identifier, delegate: drag)
            (self.photo, address, self.drag) = (photo, drag.lent[photo], drag)
        }

        override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
            super.writableTypes(for: pasteboard) + (address == nil ? [] : [.fileURL])
        }

        override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
            guard type == .fileURL else { return super.pasteboardPropertyList(forType: type) }
            return (address as NSURL?)?.pasteboardPropertyList(forType: type)
        }
    }
#endif
