import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// A person takes a private tag off a file beside the open photo.
@Suite @MainActor struct FilesBesidePhotosTests {
    private let secret: TagPath = "分級|限制級"

    /// Says that one photo is not downloaded.
    private struct Drive: CloudDrive {
        var missing: String?

        func isDownloaded(_ file: URL) -> Bool { file.lastPathComponent != missing }
        func otherVersions(of file: URL) throws -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    /// Goes on fetching a photo for as long as the test runs.
    private struct SlowDownloads: PhotoDownloads {
        func download(_ photo: URL) async throws { try await Task.sleep(for: .seconds(3600)) }
    }

    /// Runs `body` with an app that shows private photos and the details of `旅行/a.png`, beside which `a.cr2` and `a.mov` have
    /// the private tag.
    private func withOpenPhoto(missing: String? = nil, _ body: (AppModel, URL) async throws -> Void) async throws {
        let files: [PhotoPath] = ["旅行/a.cr2", "旅行/a.mov"]
        try await withLibrary(
            more: files.map(\.path), drive: Drive(missing: missing), photoDownloads: SlowDownloads()
        ) { model, library in
            try open(library).change(files) { $1.tags = [secret] }
            model.perform(.refresh)
            await model.finishWork()
            model.view("旅行/a.png")
            model.perform(.details)
            await model.finishWork()
            #expect(model.viewer?.restrictedFile?.text.contains("「a.cr2」") == true)
            try await body(model, library)
        }
    }

    private func open(_ library: URL) throws -> Library {
        try Library.open(
            library, as: Device.ofInstall(keptIn: library.deletingLastPathComponent(), name: "test"))
    }

    private func isShownWhileHiding(_ model: AppModel) -> Bool {
        model.open?.photos(hiding: true)?.item("旅行/a.png") != nil
    }

    /// The log can be written then, but not the tag file. What waits counts in what the details say, and shows nothing.
    @Test func goesOnToTheNextFileBeforeTheFirstIsSaved() async throws {
        try await withOpenPhoto { model, library in
            let (files, path) = (FileManager.default, library.appendingPathComponent("旅行").path)
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: path)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
            model.takeTagOffTheFile()
            #expect(model.viewer?.restrictedFile?.text.contains("「a.mov」") == true)
            model.takeTagOffTheFile()
            #expect(model.viewer?.restrictedFile == nil && model.viewer?.restrictedLook == nil)
            // Nothing is offered any more.
            model.takeTagOffTheFile()
            #expect(model.open?.changes.all.count == 2 && !isShownWhileHiding(model))
            await model.finishWork()
            #expect(model.notice?.text.contains("「a.png」的更改還沒有存好") == true && !isShownWhileHiding(model))

            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)
            model.perform(.refresh)
            await model.finishWork()
            #expect(model.notice == nil && model.open?.changes.all.isEmpty == true && isShownWhileHiding(model))
            for file: PhotoPath in ["旅行/a.cr2", "旅行/a.mov"] {
                let tags = try open(library).record(of: file)?.values.tags
                #expect(tags == [], "\(file)")
            }
        }
    }

    /// Whoever looks for it finds no file, and the photo itself is still there.
    @Test func losesNothingWhereTheFileIsGone() async throws {
        try await withOpenPhoto { model, library in
            try FileManager.default.removeItem(at: library.appendingPathComponent("旅行/a.cr2"))
            model.takeTagOffTheFile()
            await model.finishWork()
            #expect(model.notice == nil && model.open?.changes.all.isEmpty == true)
            #expect(model.viewer?.photo == "旅行/a.png")
            #expect(model.viewer?.restrictedFile?.text.contains("「a.mov」") == true)
        }
    }

    /// Nobody needs to know what the photo carries, which the app fetches meanwhile to show it.
    @Test func doesNotWaitForThePhoto() async throws {
        try await withOpenPhoto(missing: "a.png") { model, library in
            #expect(model.shown?.item("旅行/a.png")?.isUnread == true)
            model.takeTagOffTheFile()
            await model.finishWork()
            #expect(model.open?.changes.all.isEmpty == true)
            let tags = try open(library).record(of: "旅行/a.cr2")?.values.tags
            #expect(tags == [])
        }
    }

    @Test func doesNothingWhilePrivatePhotosAreHidden() async throws {
        try await withOpenPhoto { model, _ in
            model.jump(to: "秘密/b.png")
            model.takeTagOffTheFile()
            model.jump(to: "旅行/a.png")
            model.perform(.details)
            model.takeTagOffTheFile()
            model.perform(.details)
            model.perform(.hideRestricted)
            model.takeTagOffTheFile()
            #expect(model.open?.changes.all.isEmpty == true)
        }
    }

    /// Only a log can have a tag of another file that the app knows of, until the next refresh writes it.
    @Test func keepsTheTagsOfTheOtherFiles() {
        let now = PhotoItem(
            photo: "a.png", files: ["a.cr2", "a.mov", "a.png"], kind: .photo, format: "png", size: 1, contents: .read)
        var old = now
        (old.otherTags, old.tagsOfOthers) = ([secret, "地點|京都"], ["a.cr2": [secret, "地點|京都"], "a.mov": [secret]])
        let off = ["a.cr2", "a.mov"].map { PhotoChange.takeOffFile(secret, $0) }
        for (changes, left) in [
            ([], ["a.cr2": [secret], "a.mov": [secret]]), ([off[0]], ["a.mov": [secret]]),
            ([off[1]], ["a.cr2": [secret]]), (off, [:]), ([.takeOff(secret)], [:]),
        ] as [([PhotoChange], [String: [TagPath]])] {
            let kept = now.keepingRestricted([secret], of: old, after: changes)
            #expect(kept.tagsOfOthers == left && kept.otherTags == (left.isEmpty ? [] : [secret]), "\(changes)")
        }
    }

    /// It follows as a tag that is taken off a photo, by the tags of the file.
    @Test func followsAChangeOfTheTags() {
        var item = PhotoItem(
            photo: "a.png", files: ["a.cr2", "a.png"], kind: .photo, format: "png", size: 1, contents: .read,
            record: .values(RecordValues(tags: ["人物|小華"])))
        item.tagsOfOthers = ["a.cr2": [secret, "人物|小明"]]
        let known = KnownPhotos(last: SortedPhotos(unsorted: [item]), restrictedTags: [secret])
        let photos = PhotosToShow(known, [], tagList: TagList(), locale: Locale(identifier: "zh_Hant_TW"))
        func following(_ edit: TagEdit) -> PhotoChange? {
            UnsavedChange(id: 0, photo: "a.png", change: .takeOffFile(secret, "a.cr2")).following([edit], in: photos)?
                .change
        }
        #expect(following(.rename(secret, to: "成人")) == .takeOffFile("分級|成人", "a.cr2"))
        #expect(following(.merge(secret, into: "人物|小華")) == .takeOffFile("人物|小華", "a.cr2"))
        #expect(following(.merge(secret, into: "人物|小明")) == nil)
        #expect(following(.delete(secret)) == nil)
    }

    /// Only a library that no device has refreshed has no photo list, whatever can be read of it.
    @Test func knowsWhetherSomeDeviceHasRefreshed() async throws {
        try await withLibrary { _, folder in
            let list = folder.appendingPathComponent("_photocase/cache/photo-list-1.json")
            #expect(try open(folder).hasPhotoList)
            try Data("{".utf8).write(to: list)
            #expect(try open(folder).hasPhotoList)
            try FileManager.default.removeItem(at: list)
            #expect(try !open(folder).hasPhotoList)
        }
    }
}
