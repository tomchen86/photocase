import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

@Suite struct KeptTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-kept-\(UUID().uuidString)", isDirectory: true)

    private func withFolder(_ body: () throws -> Void) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body()
    }

    @Test func readsWhatItWrote() throws {
        try withFolder {
            var library = KeptLibrary(access: Data("a".utf8), name: "照片")
            library.order = PhotoOrder(.rating, ascending: true)
            let kept = Kept(
                libraries: [library], size: 4, isSquare: false, withSubfolders: false, hidesRestricted: true,
                folded: ["pins"], hidesFilterBar: true)
            try kept.write(in: folder)
            #expect(Kept.read(in: folder) == kept)
        }
    }

    /// A version without the row of capsules wrote no such preference. That is no damage.
    @Test func readsWhatAnEarlierVersionWrote() throws {
        try withFolder {
            let kept = Kept(libraries: [KeptLibrary(access: Data("a".utf8), name: "照片")], size: 4)
            try kept.write(in: folder)
            let file = folder.appendingPathComponent("app.json")
            #expect(try !String(contentsOf: file, encoding: .utf8).contains("hidesFilterBar"))
            #expect(Kept.read(in: folder) == kept)
            #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("app-unreadable.json").path))
        }
    }

    @Test func showsRestrictedPhotosOnlyWhereNobodyEverHidThem() throws {
        try withFolder {
            #expect(!Kept.read(in: folder).hidesRestricted)
            // What was written is gone, so nobody knows how the switch was.
            for broken in ["", "{", "{}", #"{"hidesRestricted": false}"#] {
                try Data(broken.utf8).write(to: folder.appendingPathComponent("app.json"))
                #expect(Kept.read(in: folder).hidesRestricted, "\(broken)")
            }
        }
    }

    @Test func keepsAFileThatItCannotRead() throws {
        try withFolder {
            try Data("{\"libraries\": 1}".utf8).write(to: folder.appendingPathComponent("app.json"))
            try Kept.read(in: folder).write(in: folder)
            let old = try String(contentsOf: folder.appendingPathComponent("app-unreadable.json"), encoding: .utf8)
            #expect(old == "{\"libraries\": 1}")
        }
    }

    @Test func givesNoSizeThatThereIsNot() throws {
        try withFolder {
            for (written, read) in [(-1, 0), (9, 4)] {
                try Kept(size: written).write(in: folder)
                #expect(Kept.read(in: folder).size == read)
            }
        }
    }
}
