#if os(macOS)
    import Foundation
    import Synchronization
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

        /// Nothing is there that the system could be asked about.
        @Test func knowsMostPackagesByTheirNames() {
            let nowhere = URL(fileURLWithPath: "/nowhere")
            #expect(Package.holds("旅行/相片圖庫.photoslibrary/originals/1.jpg", in: nowhere))
            #expect(Package.holds("旅行/手稿.rtfd/圖.jpg", in: nowhere))
            #expect(!Package.holds("旅行/2026.12/1.jpg", in: nowhere))
        }

        @Test func restsForAsLongAsARefreshTookAndForAMinuteAtMost() {
            #expect(FolderChanges.pause(after: .seconds(7)) == .seconds(7))
            #expect(FolderChanges.pause(after: .seconds(600)) == .seconds(60))
        }

        /// `/Library/CloudStorage/` is where a Mac has the drives that are not iCloud. A person can keep a copy of it in
        /// iCloud Drive.
        @Test func asksOnlyICloudForOtherVersions() throws {
            let asked = Mutex<[String]>([])
            var drive = SystemCloudDrive()
            drive.conflicts = { file in
                asked.withLock { $0.append(file.path) }
                return []
            }
            let iCloud = "/Users/a/Library/Mobile Documents/com~apple~CloudDocs"
            let files = [
                "/Users/a/Library/CloudStorage/GoogleDrive-b/_photocase.json", iCloud + "/_photocase.json",
                iCloud + "/Mac/Library/CloudStorage/GoogleDrive-b/_photocase.json", "/Users/a/Pictures/_photocase.json",
            ]
            for file in files { #expect(try drive.otherVersions(of: URL(fileURLWithPath: file)).isEmpty) }
            #expect(asked.withLock { $0 } == Array(files.dropFirst()))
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
