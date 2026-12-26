import Foundation
import PhotocaseCore

// Selecting photos and taking them along (`docs/specs/selection/spec.md`). A view tells which photo was pressed with which
// keys, which photos its frame touches, and on which one the finger is, and decides nothing (ADR-0013).

/// The keys that are held during a press or a frame.
public struct SelectionKeys: OptionSet, Sendable {
    public var rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = SelectionKeys(rawValue: 1)
    public static let shift = SelectionKeys(rawValue: 2)
}

/// Files that the view hands to the system. All of them are on this device, and may be given now.
public struct Handover: Equatable, Sendable {
    public enum Use: Sendable {
        case copy
        /// The view opens the system's sharing, and closes it once `AppModel.handover` is nil.
        case share
        case openElsewhere
    }

    public var use: Use
    /// In the order of the grid.
    public var files: [URL]
    /// Another number each time, so that the view also does it again with the same files. A copy that is still being
    /// taken gets another one where it begins anew, and the view gives no file for the old one any more.
    public var request: Int

    public init(use: Use, files: [URL], request: Int) {
        (self.use, self.files, self.request) = (use, files, request)
    }
}

/// What a person drags out of the grid, until the other app has the files.
public struct DraggedPhotos: Equatable, Sendable {
    /// In the order of the grid.
    public var photos: [PhotoPath]
    /// Another number for each drag, which belongs to the library that was open then.
    public var request: Int

    public init(photos: [PhotoPath], request: Int) {
        (self.photos, self.request) = (photos, request)
    }
}

extension AppModel {
    // MARK: Selecting

    /// The frame that a person draws touches these photos now, also those that were scrolled away since it began. A click
    /// on an empty spot is a frame that touches none.
    public func frame(touches photos: [PhotoPath], with keys: SelectionKeys = []) {}

    /// The button was let go.
    public func endFrame() {}

    /// The finger that selects is on this photo now. The first one after `endSlide` is where it came down.
    public func slide(to photo: PhotoPath) {}

    /// The finger was lifted.
    public func endSlide() {}

    // MARK: Taking along

    /// Does what a line of the menu on a photo says, but for `showInFinder`, which the view does with its files.
    /// `finishWork` waits until `handover` is there, but not for a download.
    public func choose(_ action: FileMenuItem.Action, on photo: PhotoPath) {}

    /// The button beside `activity` while it `offersToStop`: gives up the copy or the sharing that is being downloaded.
    public func stopDownloading() {}

    /// The system has the files of `handover`, or its sharing was closed. An iPhone and an iPad take those of a copy one
    /// after another, and only while the app is awake.
    /// - Parameter count: How many of the files the system did not take.
    public func endHandover(lacking count: Int = 0) {}

    /// The photos that go along when a person drags this one out of the grid. None for a photo that is not there.
    public func photosToDrag(from photo: PhotoPath) -> DraggedPhotos { DraggedPhotos(photos: [], request: 0) }

    /// The library's own file of a photo that was dropped on another app, of which the view gives a copy, never this
    /// address. The view asks for each one only once it was dropped. Throws where the file cannot be given, or may not be
    /// given any more.
    public func fileToDrop(_ photo: PhotoPath, of dragged: DraggedPhotos) async throws -> URL {
        throw CocoaError(.featureUnsupported)
    }
}
