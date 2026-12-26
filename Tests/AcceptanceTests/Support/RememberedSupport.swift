import Foundation
import PhotocaseAppModel
import Testing

// What the app keeps of a library, and a drive that cannot be reached.

extension TestFolder {
    /// The files with this text in their path or in what they hold.
    func files(holding text: String) -> Set<String> {
        // JSON can write a character as its number.
        let escaped = text.unicodeScalars.map { String(format: "\\u%04x", $0.value) }.joined()
        return Set(
            allFiles.filter { path, data in
                let whole = path + String(decoding: data, as: UTF8.self)
                return whole.contains(text) || whole.lowercased().contains(escaped)
            }.keys)
    }
}

extension TestApp {
    /// Removes a library from the list, and agrees where the app asks.
    func remove(_ name: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await remove(try entry(name, sourceLocation: sourceLocation).id, sourceLocation: sourceLocation)
    }

    func remove(_ library: LibraryEntry.ID, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        model.remove(library)
        try #require(model.question != nil, sourceLocation: sourceLocation)
        model.answer(agree: true)
        await model.finishWork()
    }

    /// The drive has thrown out every file of a library, photos and thumbnails too, and cannot be reached: the files are
    /// there with their sizes and times, and reading one fails.
    func throwOutAll(of folder: TestFolder) throws {
        for file in folder.allFiles.keys { try folder.setReadable(file, false) }
        drive.setNotDownloaded([folder.url.path + "/"])
    }

    /// The drive has brought them back.
    func bringBackAll(of folder: TestFolder) throws {
        for file in folder.contents where !file.hasSuffix("/") { try folder.setReadable(file, true) }
        drive.setNotDownloaded([])
    }
}
