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
            var kept = Kept(
                libraries: [library], size: 4, isSquare: false, withSubfolders: false, hidesRestricted: true,
                folded: ["pins"], hidesFilterBar: true)
            kept.unsaved = 2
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

    /// An earlier version did not write where a folder was found last.
    @Test func readsAListWithoutPaths() throws {
        try withFolder {
            let library =
                #"{"id": "\#(UUID())", "access": "YQ==", "name": "照片", "above": "", "isMissing": false, "#
                + #""sortedBy": "rating", "isAscending": true}"#
            let list =
                #"{"libraries": [\#(library)], "size": 4, "isSquare": false, "withSubfolders": true, "#
                + #""hidesRestricted": false, "folded": []}"#
            try Data(list.utf8).write(to: folder.appendingPathComponent("app.json"))
            let kept = Kept.read(in: folder)
            #expect(kept.libraries.map(\.name) == ["照片"] && kept.libraries.first?.access == Data("a".utf8))
            #expect(kept.size == 4 && !kept.hidesRestricted && kept.paths.isEmpty)
        }
    }

    /// The direction of an order that nobody knows here would be that of another one.
    @Test func sortsFoldersByNameWhereALaterVersionKeptAnotherOrder() throws {
        try withFolder {
            var library = KeptLibrary(access: Data("a".utf8), name: "照片")
            library.folderOrder = FolderOrder(.newest, ascending: false)
            try Kept(libraries: [library], size: 4).write(in: folder)
            #expect(Kept.read(in: folder).libraries.first?.folderOrder == library.folderOrder)
            let file = folder.appendingPathComponent("app.json")
            let written = try String(contentsOf: file, encoding: .utf8)
            try Data(written.replacingOccurrences(of: #""newest""#, with: #""size""#).utf8).write(to: file)
            #expect(Kept.read(in: folder).libraries.first?.folderOrder == FolderOrder(.name, ascending: true))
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

    @Test func ignoresAnUnknownSkipWithoutLosingTheOtherPreferences() throws {
        try withFolder {
            try Kept(stopsVideos: true, skip: 20).write(in: folder)
            let kept = Kept.read(in: folder)
            #expect(kept.skip == nil && kept.stopsVideos == true)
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
