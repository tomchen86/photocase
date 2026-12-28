import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What the app hides of the copies of a private photo before a refresh has told it.
@Suite final class CopiesOfPrivatePhotosTests {
    private let locale = Locale(identifier: "zh_Hant_TW")
    private let secret: TagPath = "分級|限制級"
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-copies-\(UUID().uuidString)", isDirectory: true)
    private var photos: URL { folder.appendingPathComponent("photos", isDirectory: true) }

    /// `b.png` is a copy of `a.png`.
    init() throws {
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        for (name, text) in [("a.png", "a photo"), ("b.png", "a photo"), ("c.png", "another one")] {
            try write(text, to: name)
        }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func write(_ text: String, to name: String) throws {
        let file = photos.appendingPathComponent(name)
        try Data(text.utf8).write(to: file)
        let time = Date(timeIntervalSince1970: 1_790_000_000)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: file.path)
    }

    /// The library right after a refresh. It restricts `secret`.
    private func refreshed(
        notMoved: [RecordWithoutFile] = [], _ change: (inout Library) throws -> Void = { _ in }
    ) async throws -> (library: Library, known: KnownPhotos) {
        var library = try Library.open(photos, as: Device.ofInstall(keptIn: folder, name: "Mac"))
        var rules = library.rules
        rules.restrictedTags = [secret]
        try library.save(rules)
        try change(&library)
        let list = SortedPhotos(try await library.refresh().list, locale: locale)
        return (library, KnownPhotos(refreshed: list, Restrictions(in: library, notMoved: notMoved)))
    }

    private func change(_ photo: PhotoPath, _ change: PhotoChange) -> UnsavedChange {
        UnsavedChange(id: 0, photo: photo, change: change)
    }

    private func toShow(_ known: KnownPhotos, _ changes: [UnsavedChange] = []) -> PhotosToShow {
        PhotosToShow(known.settled(locale), changes, tagList: TagList(), locale: locale)
    }

    private func shown(_ photos: PhotosToShow) throws -> [String] {
        try #require(photos.whileHiding).items.map(\.photo.path).sorted()
    }

    @Test func hidesThemWithAPhotoThatAChangeMakesPrivate() async throws {
        let known = try await refreshed().known
        let given = [change("a.png", .add(secret))]
        var photos = toShow(known)
        #expect(try shown(photos) == ["a.png", "b.png", "c.png"])
        #expect(photos.hides("b.png", with: given) && !photos.hides("c.png", with: given))
        let copy = try #require(photos.whileShowing.item("b.png"))
        #expect(photos.item(copy, with: given).lookAlikes == [LookAlike(photo: "a.png", tags: [secret])])

        photos.take(given)
        #expect(try shown(photos) == ["c.png"] && photos.madePrivate == ["a.png"])
        #expect(try shown(toShow(known, given)) == ["c.png"])
        // The person took it off again before it was saved.
        photos.take(given + [change("a.png", .takeOff(secret))])
        #expect(try shown(photos) == ["a.png", "b.png", "c.png"])
    }

    /// The copy is from before another program changed the photo.
    @Test func hidesACopyOfWhatAPhotoWasThatAChangeMakesPrivate() async throws {
        let known = try await refreshed { library in
            try library.change(["a.png"]) { $1.rating = 3 }
            try write("the photo, edited", to: "a.png")
        }.known
        #expect(try shown(toShow(known)) == ["a.png", "b.png", "c.png"])
        #expect(try shown(toShow(known, [change("a.png", .add(secret))])) == ["c.png"])
    }

    /// Only the next refresh knows whether the copy looks like another private photo, too.
    @Test func hidesThemUntilARefreshWhereTheTagIsTakenOff() async throws {
        var known = try await refreshed().known
        var item = try #require(known.item("a.png"))
        item.record = .values(RecordValues(tags: [secret]))
        known.take([item])
        #expect(try shown(toShow(known)) == ["c.png"])
        known = known.settled(locale)
        #expect(known.item("b.png")?.lookAlikes == [LookAlike(photo: "a.png", tags: [secret])])

        item.record = .values(RecordValues(rating: 4))
        known.take([item])
        #expect(try shown(toShow(known)) == ["a.png", "c.png"])
    }

    /// Another copy that gets a tag does not take the private photo's place.
    @Test func hidesThemWhereAnotherCopyGetsATag() async throws {
        var known = try await refreshed { library in
            try write("a photo", to: "d.png")
            try library.change(["a.png"]) { [secret] in $1.tags = [secret] }
        }.known
        var copy = try #require(known.item("d.png"))
        copy.record = .values(RecordValues(tags: ["地點|京都"]))
        known.take([copy])
        #expect(try shown(toShow(known)) == ["c.png"])
    }

    /// The library's files can have changed since the last list.
    @Test func hidesThemWithAPhotoThatIsPrivateByNow() async throws {
        var (library, known) = try await refreshed()
        try library.change(["a.png"]) { [secret] in $1.tags = [secret] }
        known.take(allOf: try library.bringUpToDateWithList().list)
        #expect(try shown(toShow(known)) == ["c.png"])
    }

    /// What a person said counts once it is saved, and only for what the photo looks like or could be.
    @Test func showsOneOfWhichAPersonSaidThatItIsNotPrivate() async throws {
        let copies = RecordWithoutFile(record: "旅行/a.png", couldTake: ["a.png", "b.png"])
        let known = try await refreshed(notMoved: [copies]).known
        #expect(try shown(toShow(known)) == ["c.png"])
        #expect(try shown(toShow(known, [change("b.png", .notRestricted)])) == ["c.png"])

        var (library, answered) = try await refreshed(notMoved: [copies]) { library in
            try library.change(["b.png"]) { $1.isNotRestricted = true }
        }
        #expect(try shown(toShow(answered)) == ["b.png", "c.png"])
        #expect(try shown(toShow(answered, [change("a.png", .add(secret))])) == ["b.png", "c.png"])
        #expect(try shown(toShow(answered, [change("b.png", .add(secret))])) == ["c.png"])

        // Another photo has come there, of which the list does not know.
        try write("a new photo", to: "b.png")
        answered.hideToo(try Restrictions(bringingUpToDate: &library, comparedWith: answered))
        #expect(try shown(toShow(answered)) == ["c.png"])
    }

    /// Each of two copies could be the photo that is missing. Until it is saved, the one gets the tags that the person was told of.
    @Test func hidesOneOfWhichAPersonSaidThatItIsTheMissingOne() async throws {
        let known = try await refreshed { library in
            try library.change(["a.png"]) { [secret] in $1.tags = [secret, "地點|京都"] }
            try write("a photo", to: "d.png")
            try FileManager.default.removeItem(at: photos.appendingPathComponent("a.png"))
        }.known
        let look = LookAlike(photo: "a.png", tags: [secret, "地點|京都"])
        #expect(known.item("b.png")?.lookAlikes == [look])

        let said = change("b.png", .isThatPhoto(look))
        let photos = toShow(known, [said])
        #expect(try shown(photos) == ["c.png"])
        var values = RecordValues(tags: ["海邊", "地點|京都"])
        said.change.apply(to: &values)
        #expect(values.tags == ["海邊", "地點|京都", secret])
        // The tags follow a change of them, and what the person said stays.
        let renamed = LookAlike(photo: "a.png", tags: ["分級|成人", "地點|京都"])
        #expect(said.following([.rename(secret, to: "成人")], in: photos)?.change == .isThatPhoto(renamed))
        let deleted = LookAlike(photo: "a.png", tags: ["地點|京都"])
        #expect(said.following([.delete(secret)], in: photos)?.change == .isThatPhoto(deleted))
    }

    /// Where a save restricts more, a photo that could have a tag of that kind is hidden, unless a person has said so.
    @Test func hidesWhatCouldHaveATagThatIsRestrictedByNow() async throws {
        var (library, known) = try await refreshed { library in
            try library.change(["b.png"]) { $1.isNotRestricted = true }
        }
        var waiting = RecordWithoutFile(record: "旅行/a.png", couldTake: ["a.png", "b.png"])
        waiting.tags = ["地點|京都"]
        known.hideToo(Restrictions(in: library, notMoved: [waiting]))
        #expect(try shown(toShow(known)) == ["a.png", "b.png", "c.png"])
        known.saved(restricting: ["地點|京都"])
        #expect(try shown(toShow(known)) == ["b.png", "c.png"])
        _ = try library.photoList()
    }

    /// Two records wait for their files, and either could be that of one photo. What was made to show before is made anew.
    @Test func hidesWhatOneOfSeveralRecordsCouldBelongTo() async throws {
        let (library, before) = try await refreshed()
        let waiting = [["地點|京都"], [secret]].map { tags in
            var record = RecordWithoutFile(record: "旅行/a.png", couldTake: ["c.png"])
            record.tags = tags
            return record
        }
        for notMoved in [waiting, waiting.reversed()] {
            var known = before
            known.hideToo(Restrictions(in: library, notMoved: notMoved))
            #expect(try shown(toShow(known)) == ["a.png", "b.png"])
            #expect(!toShow(before).areMade(from: known, [], tagList: TagList()))
        }
    }

    /// Only a log can have a restricted tag that the app knows of, and the photo looks like a private one besides.
    @Test func keepsATagOfItsOwnBesideThoseThatItLooksLike() async throws {
        let known = try await refreshed().known
        var now = try #require(known.item("a.png"))
        now.lookAlikes = [LookAlike(photo: "b.png", tags: [secret])]
        var old = now
        old.record = .values(RecordValues(tags: [secret]))
        #expect(now.keepingRestricted([secret], of: old, but: []) == old)
    }

    /// Runs `body` with an app that shows private photos and the details of a copy, `旅行/c.png`, of the private photo
    /// `秘密/b.png`. This one gets the name `now` in Finder first.
    @MainActor private func withOpenCopy(
        now: String = "秘密/b.png", _ body: (AppModel, URL) async throws -> Void
    ) async throws {
        try await withLibrary { model, library in
            let (files, photo) = (FileManager.default, library.appendingPathComponent("秘密/b.png"))
            // Its record then states a size and a time.
            var saved = try Library.open(library, as: Device.ofInstall(keptIn: folder, name: "test"))
            try saved.change(["秘密/b.png"]) { $1.tags.insert("地點|京都", at: 0) }
            try files.copyItem(at: photo, to: library.appendingPathComponent("旅行/c.png"))
            if now != "秘密/b.png" { try files.moveItem(at: photo, to: library.appendingPathComponent(now)) }
            model.perform(.refresh)
            await model.finishWork()
            model.view("旅行/c.png")
            model.perform(.details)
            await model.finishWork()
            let text = try #require(model.viewer?.restrictedLook?.text)
            #expect(text.contains("「秘密/b.png」") && text.contains("「分級 › 限制級」"))
            try await body(model, library)
        }
    }

    /// Only a refresh knows whether a copy looks like another private photo, too.
    @Test @MainActor func refreshesOnceAPhotoIsNoLongerPrivate() async throws {
        try await withOpenCopy { model, _ in
            model.jump(to: "秘密/b.png")
            model.takeOff(secret)
            await model.finishWork()
            model.jump(to: "旅行/c.png")
            #expect(model.viewer?.restrictedLook == nil)
            model.perform(.hideRestricted)
            #expect(model.viewer?.photo == "旅行/c.png")
        }
    }

    /// Also where the app knows of no copy: it may have saved the tag only just now, and be about to hide one.
    @Test @MainActor func refreshesOnceAPhotoIsNoLongerPrivateThatNothingIsKnownToLookLike() async throws {
        try await withLibrary { model, library in
            model.view("秘密/b.png")
            await model.finishWork()
            // Only a refresh finds this one.
            try Data("a new photo".utf8).write(to: library.appendingPathComponent("旅行/c.png"))
            model.takeOff(secret)
            await model.finishWork()
            #expect(model.open?.photos?.whileShowing.item("旅行/c.png") != nil)
        }
    }

    /// The other file that could be the private photo is that one then.
    @Test @MainActor func refreshesOnceAPersonSaidWhichPhotoIsNotPrivate() async throws {
        try await withOpenCopy(now: "秘密/d.png") { model, library in
            model.sayThatItIsNotRestricted()
            await model.finishWork()
            let device = try Device.ofInstall(keptIn: folder, name: "test")
            let record = try Library.open(library, as: device).record(of: "秘密/d.png")
            #expect(record?.values.tags.contains(secret) == true)
        }
    }

    /// What waits to be saved counts in what the details say.
    @Test @MainActor func tellsOfWhatIsNotSavedYet() async throws {
        try await withOpenCopy { model, library in
            let (files, path) = (FileManager.default, library.appendingPathComponent("旅行").path)
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: path)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
            // Nothing is offered here, so nothing is said.
            model.jump(to: "旅行/a.png")
            model.sayThatItIsNotRestricted()
            #expect(model.open?.changes.all.isEmpty == true)
            model.jump(to: "旅行/c.png")
            model.sayThatItIsNotRestricted()
            #expect(model.viewer?.restrictedLook == nil)
            await model.finishWork()
            #expect(model.viewer?.restrictedLook == nil && model.notice?.text.contains("還沒有存好") == true)
        }
    }

    /// The details name the first of several private photos, also where only a change that waits makes it private.
    @Test @MainActor func tellsOfTheFirstPrivatePhoto() async throws {
        try await withOpenCopy { model, library in
            let (files, path) = (FileManager.default, library.appendingPathComponent("旅行").path)
            try files.copyItem(atPath: path + "/c.png", toPath: path + "/b.png")
            // `秘密/b.png` is private by this tag, too.
            var saved = try Library.open(library, as: Device.ofInstall(keptIn: folder, name: "test"))
            var rules = saved.rules
            rules.restrictedTags.append("地點|京都")
            try saved.save(rules)
            model.perform(.refresh)
            await model.finishWork()
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: path)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
            // The photos of the viewer are those of the time when it was opened.
            model.closePhoto()
            model.view("旅行/b.png")
            model.perform(.details)
            model.add(secret)
            model.jump(to: "旅行/c.png")
            let text = try #require(model.viewer?.restrictedLook?.text)
            #expect(text.contains("「旅行/b.png」") && text.contains("「分級 › 限制級」"))
        }
    }

    @Test(arguments: [.notRestricted, .isThatPhoto(LookAlike(photo: "c.png", tags: ["分級|限制級"]))] as [PhotoChange])
    @MainActor func tellsOfWhatAPersonSaidOnlyWhilePrivatePhotosShow(_ said: PhotoChange) {
        let changes = PhotoChanges()
        changes.add(said, to: "a.png")
        #expect(changes.unsaved(hiding: false).map(\.photo) == ["a.png"] && changes.unsaved(hiding: true).isEmpty)
        changes.add(.rating(3), to: "b.png")
        #expect(changes.unsaved(hiding: true).map(\.photo) == ["b.png"])
        // This one waits for the first, and cannot be saved either.
        changes.add(.rating(3), to: "a.png")
        #expect(changes.unsaved(hiding: true).map(\.photo) == ["a.png", "b.png", "a.png"])
    }
}
