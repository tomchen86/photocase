#if os(macOS)
    import Foundation
    import Testing

    @testable import PhotocaseCore

    @Suite struct FolderChangesTests {
        @Test(arguments: [
            "", "a.jpg", "旅行", "旅行/a.jpg", "旅行/_photocase.json", "_photocase", "_photocase/settings.json",
            "_photocase/tag-list.json", "_photocase/logs", "_photocase/logs/iPhone/1.jsonl",
            "_PHOTOCASE/settings.json", "旅行/_photo-agent/1.jpg", "_photo-agent 2/1.jpg",
        ])
        func mattersToTheList(path: String) {
            #expect(FolderChanges.matters(path))
        }

        @Test(arguments: [
            ".DS_Store", "旅行/.DS_Store", ".git/index", "_photocase/cache", "_photocase/cache/photo-list-1.json",
            "_photocase/cache/thumbnails/a.jpg", "_photocase/templates/a.json", "旅行/_photocase/settings.json",
            "_PHOTOCASE/cache/photo-list-1.json", "旅行/_Photocase/settings.json",
            "_photo-agent", "_photo-agent/index.json", "_Photo-Agent/thumbs/1.jpg",
        ])
        func doesNotMatterToTheList(path: String) {
            #expect(!FolderChanges.matters(path))
        }

        @Test func namesTheFolderThatCannotBeWatched() async throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let library = try Library.open(folder)
            try FileManager.default.removeItem(at: folder)
            var errors: [CocoaError] = []
            for await result in library.watch() {
                if case .failure(let error as CocoaError) = result { errors.append(error) }
            }
            #expect(errors.map(\.filePath) == [folder.path])
        }
    }
#endif
