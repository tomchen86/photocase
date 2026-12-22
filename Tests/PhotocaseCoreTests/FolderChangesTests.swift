#if os(macOS)
    import Testing

    @testable import PhotocaseCore

    @Suite struct FolderChangesTests {
        @Test(arguments: [
            "", "a.jpg", "旅行", "旅行/a.jpg", "旅行/_photocase.json", "_photocase", "_photocase/settings.json",
            "_photocase/tag-list.json", "_photocase/logs", "_photocase/logs/iPhone/1.jsonl",
        ])
        func mattersToTheList(path: String) {
            #expect(FolderChanges.matters(path))
        }

        @Test(arguments: [
            ".DS_Store", "旅行/.DS_Store", ".git/index", "_photocase/cache", "_photocase/cache/photo-list-1.json",
            "_photocase/cache/thumbnails/a.jpg", "_photocase/templates/a.json", "旅行/_photocase/settings.json",
        ])
        func doesNotMatterToTheList(path: String) {
            #expect(!FolderChanges.matters(path))
        }
    }
#endif
