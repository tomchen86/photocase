import Foundation
import PhotocaseCore
import Synchronization
import Testing

@testable import PhotocaseAppModel

/// Loses a file between the look at the library, which asks for the other versions of the settings, and the first write of
/// a new private tag, before which the core asks once more.
private final class LosingDrive: CloudDrive {
    private let next = Mutex<(file: URL, asked: Int)?>(nil)

    func lose(_ file: URL) { next.withLock { $0 = (file, 0) } }

    func isDownloaded(_ file: URL) -> Bool { true }

    func otherVersions(of file: URL) throws -> [FileVersion] {
        guard file.lastPathComponent == "settings.json" else { return [] }
        try next.withLock { next in
            next?.asked += 1
            guard let lost = next, lost.asked == 2 else { return }
            try FileManager.default.removeItem(at: lost.file)
        }
        return []
    }

    func remove(_ versions: [FileVersion], of file: URL) throws {}
    func download(_ file: URL) throws {}
}

/// What happens to several photos at once beyond the spec: the order of the changes, and a save that ends in the middle.
@MainActor @Suite struct MakingPrivateTogetherTests {
    private let secret: TagPath = "分級|限制級"
    private let tag = PrivateTag.plain

    private func item(_ name: String, _ tags: TagPath...) -> PhotoItem {
        PhotoItem(
            photo: PhotoPath(name), files: [name], kind: .photo, format: "png", size: 1, contents: .read,
            record: .values(RecordValues(tags: tags)))
    }

    private func tags(of photo: PhotoPath, in library: URL) throws -> [TagPath] {
        let device = try Device.ofInstall(keptIn: library.deletingLastPathComponent(), name: "test")
        return try Library.open(library, as: device).record(of: photo)?.values.tags ?? []
    }

    @Test func knowsItsTagByTheNameAlone() {
        #expect(PrivateTag.made(among: [secret, "家人", "私密 3", "私密 2"]) == "私密 2")
        #expect(PrivateTag.made(among: ["私密 2", "私密"], besides: ["私密"]) == "私密 2")
        #expect(PrivateTag.made(among: ["文件|私密", "私密照", "私密 0", "私密 -2", "2", "私密 二"]) == nil)
        let new = PrivateTag.new(besides: ["私密"], isUsed: { $0 == "私密 2" })
        #expect(new == "私密 3")
    }

    // MARK: Before it is saved

    /// The library restricts nothing yet, and has the tag, which no photo has.
    @Test func namesAndShowsNothingOfWhatWillBePrivate() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-together-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try Library.open(folder, as: Device.ofInstall(keptIn: folder, name: "test"))
        let known = KnownPhotos(
            refreshed: SortedPhotos(unsorted: [item("a.png"), item("b.png", "地點|京都")]),
            Restrictions(in: library, notMoved: []))
        var tagList = TagList()
        _ = try tagList.addTag(tag.name, in: nil)
        var photos = PhotosToShow(known, [], tagList: tagList, locale: Locale(identifier: "zh_Hant_TW"))
        #expect(photos.whileHiding?.item("a.png") != nil && photos.whileHiding?.kind(of: tag) != nil)
        let changes = [UnsavedChange(id: 1, photo: "a.png", change: .makePrivate(tag))]
        photos.take(changes)
        #expect(photos.whileHiding?.item("a.png") == nil && photos.whileHiding?.item("b.png") != nil)
        #expect(photos.whileHiding?.kind(of: tag) == nil)
        #expect(photos.arePrivate(["a.png"], with: changes) && !photos.arePrivate(["a.png", "b.png"], with: changes))
        let ended = changes + [UnsavedChange(id: 2, photo: "a.png", change: .takeOff(tag))]
        #expect(!photos.arePrivate(["a.png"], with: ended))
        photos.take(ended)
        #expect(photos.whileHiding?.item("a.png") != nil)
    }

    @Test func overtakesNoEarlierChange() {
        let changes = PhotoChanges()
        changes.add(.takeOff(tag), to: "a.png")
        changes.add(together: ["a.png", "b.png", "c.png"].map { ($0, [.makePrivate(tag)]) })
        changes.add(together: [("b.png", [.takeOff(tag)])])
        let first = changes.all[1]
        func group(without waiting: Set<PhotoPath> = []) -> [PhotoPath] {
            changes.group(of: first, without: waiting).map(\.photo)
        }
        #expect(group() == ["b.png", "c.png"])
        #expect(group(without: ["b.png"]) == ["c.png"])
        changes.update(where: { $0.id == changes.all[0].id }, to: { $0.stage = .saved })
        #expect(group() == ["a.png", "b.png", "c.png"])
        changes.update(where: { $0.photo == "c.png" }, to: { $0.waits = .download })
        #expect(group() == ["a.png", "b.png"])
        // The one after it goes by itself, and takes off what the save has found out.
        #expect(changes.group(of: changes.all[4], without: []).isEmpty)
        changes.makePrivate(Set(changes.all[1...3].map(\.id)), with: "證件")
        #expect(
            changes.all.map(\.change) == [.takeOff(tag)] + [
                .makePrivate("證件"), .makePrivate("證件"), .makePrivate("證件"), .takeOff("證件"),
            ])
    }

    // MARK: Saving

    /// One photo went, and the folder of another cannot be written.
    @Test func savesThoseOfSeveralThatCanBe() async throws {
        try await withLibrary(.mac, more: ["c.png", "d.png", "x/e.png"]) { model, library in
            model.show(.allPhotos)
            for photo: PhotoPath in ["c.png", "d.png", "x/e.png"] { model.press(photo, with: .command) }
            try #require(model.selection.count == 3)
            let folder = library.appendingPathComponent("x")
            try FileManager.default.removeItem(at: library.appendingPathComponent("d.png"))
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }

            model.perform(.makePrivate)
            await model.finishWork()

            #expect(try tags(of: "c.png", in: library) == [tag])
            #expect(model.open?.changes.unsavedPhotos == ["x/e.png"])
            #expect(model.notice?.text.contains("「d.png」已經不在原來的地方") == true)
            model.show(.unfiled)
            #expect(model.notice?.text.contains("「e.png」的更改還沒有存好") == true)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            model.tryAgain()
            await model.finishWork()
            #expect(try tags(of: "x/e.png", in: library) == [tag])
            #expect(model.open?.changes.all.isEmpty == true)
        }
    }

    /// The settings can be written, and the tag list cannot: each refresh that ends tries the save again.
    @Test(.timeLimit(.minutes(2))) func triesOnlyOnceForEachRefresh() async throws {
        try await withLibrary(.mac, more: ["c.png"]) { model, library in
            let list = library.appendingPathComponent("_photocase/tag-list.json").path
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: list)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: list) }
            model.show(.allPhotos)
            model.press("c.png")
            model.perform(.makePrivate)
            await model.finishWork()

            #expect(try tags(of: "c.png", in: library) == [])
            #expect(model.open?.changes.unsavedPhotos == ["c.png"] && model.notice?.offersToTryAgain == true)
            try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: list)
            model.tryAgain()
            await model.finishWork()
            #expect(try tags(of: "c.png", in: library) == [tag])
        }
    }

    /// The first change is not saved yet when the second one is made. The second time, the library has the tag, and no refresh
    /// comes after the save that would try again what is left.
    @Test func endsWhatWasOnlyJustBegun() async throws {
        try await withLibrary(.iPhone, more: ["c.png", "d.png"]) { model, library in
            model.show(.allPhotos)
            for photo: PhotoPath in ["c.png", "d.png"] { model.press(photo, with: .command) }
            for _ in 1...2 {
                try #require(model.state(of: .makePrivate).title == "設為私密")
                model.perform(.makePrivate)
                #expect(model.state(of: .makePrivate).title == "取消私密")
                model.perform(.makePrivate)
                #expect(model.question == nil && model.state(of: .makePrivate).title == "設為私密")
                await model.finishWork()
                for photo: PhotoPath in ["c.png", "d.png"] { #expect(try tags(of: photo, in: library) == []) }
                #expect(model.open?.changes.all.isEmpty == true && model.notice == nil)
            }
        }
    }

    /// One photo goes between the look at the library and the write. The other one is not lost with it.
    @Test func losesOnlyWhatGoesMeanwhile() async throws {
        let drive = LosingDrive()
        try await withLibrary(.mac, more: ["c.png", "d.png"], drive: drive) { model, library in
            model.show(.allPhotos)
            for photo: PhotoPath in ["c.png", "d.png"] { model.press(photo, with: .command) }
            drive.lose(library.appendingPathComponent("d.png"))
            model.perform(.makePrivate)
            await model.finishWork()

            try #require(!FileManager.default.fileExists(atPath: library.appendingPathComponent("d.png").path))
            #expect(try tags(of: "c.png", in: library) == [tag])
            #expect(model.notice?.text == "「d.png」已經不在原來的地方，它的更改沒有存下來。")
            #expect(model.open?.changes.all.isEmpty == true)
        }
    }

    /// No refresh comes after the save, since the library has the tag.
    @Test func showsNothingOfAHiddenOneThatWent() async throws {
        try await withLibrary(.mac, more: ["c.png", "d.png"]) { model, library in
            @MainActor func shown() -> Set<String> {
                Set(model.grids.last?.sections.flatMap(\.items).map(\.photo.path) ?? [])
            }
            model.show(.allPhotos)
            model.choose(.makePrivate, on: "c.png")
            await model.finishWork()
            if model.state(of: .hideRestricted).isOn != true { model.perform(.hideRestricted) }
            await model.finishWork()
            try #require(shown() == ["旅行/a.png", "d.png"])
            try FileManager.default.removeItem(at: library.appendingPathComponent("d.png"))
            model.choose(.makePrivate, on: "d.png")
            await model.finishWork()

            #expect(shown() == ["旅行/a.png"])
            #expect(model.notice?.text == "有一張照片已經不在原來的地方，它的更改沒有存下來。")
        }
    }

    /// To restrict a name restricts every other name of that tag, and its photos would become private too.
    @Test func takesNoNameThatAnotherTagHadBefore() async throws {
        try await withLibrary(.mac, more: ["c.png", "d.png"]) { model, library in
            let device = try Device.ofInstall(keptIn: library, name: "iPad")
            var other = try Library.open(library, as: device)
            var tagList = other.tagList
            try tagList.addTag(tag.name, in: nil)
            try other.save(tagList)
            try other.change(["c.png"]) { $1.tags.append(tag) }
            tagList = other.tagList
            _ = try tagList.rename(tag, to: "日記")
            try other.save(tagList)
            model.show(.allPhotos)
            for photo: PhotoPath in ["d.png", "旅行/a.png"] {
                model.choose(.makePrivate, on: photo)
                await model.finishWork()
                #expect(try tags(of: photo, in: library) == ["私密 2"])
            }
            model.perform(.refresh)
            await model.finishWork()

            #expect(try tags(of: "c.png", in: library) == ["日記"])
            #expect(try Library.open(library, as: device).rules.restrictedTags == [secret, "私密 2"])
        }
    }

    @Test func saysNothingMoreOfOneThatWasLeftOutBefore() async throws {
        try await withLibrary(.mac, more: ["c.png"]) { model, library in
            try Data("{".utf8).write(to: library.appendingPathComponent("秘密/_photocase.json"))
            model.perform(.refresh)
            await model.finishWork()
            model.show(.allPhotos)
            model.choose(.makePrivate, on: "秘密/b.png")
            #expect(model.notice?.text.contains("有 1 張照片讀不到標籤") == true)
            model.choose(.makePrivate, on: "c.png")
            #expect(model.notice?.text.contains("讀不到標籤") == false)
            await model.finishWork()
        }
    }

    /// The question is about what the person has read, and not about what is there by then.
    @Test func asksOnceMoreWhereSomethingElseWouldGo() async throws {
        try await withLibrary(.mac, more: ["c.png"]) { model, library in
            model.show(.allPhotos)
            model.press("秘密/b.png")
            model.perform(.makePrivate)
            let asked = try #require(model.question)
            #expect(asked.text.contains("分級 › 限制級"))
            // Another device gives the photo one more.
            let device = try Device.ofInstall(keptIn: library, name: "iPhone")
            var other = try Library.open(library, as: device)
            var rules = other.rules
            rules.restrictedTags.append("家人")
            try other.save(rules)
            try other.change(["秘密/b.png"]) { $1.tags.append("家人") }
            model.perform(.refresh)
            await model.finishWork()

            model.answer(agree: true)
            #expect(model.question?.text.contains("家人") == true && model.question != asked)
            await model.finishWork()
            #expect(try tags(of: "秘密/b.png", in: library) == [secret, "家人"])
            model.answer(agree: true)
            #expect(model.question == nil)
            await model.finishWork()
            #expect(try tags(of: "秘密/b.png", in: library) == [])
        }
    }
}
