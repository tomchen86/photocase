import Foundation
import Testing

@testable import PhotocaseCore

/// A raw that follows its photo (`docs/specs/records/spec.md`, RECORDS-56.1, RECORDS-57.1, RECORDS-60.1) in the same step in
/// which the record of the photo changes, where something comes in between. `人物|乙` is private.
@Suite final class FollowingPartsTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("following-\(UUID().uuidString)")
    private let secret: TagPath = "人物|乙"

    deinit { try? FileManager.default.removeItem(at: root) }

    private func library(_ photos: [PhotoPath] = ["旅行/a.jpg", "旅行/a.CR2"]) throws -> DeviceFolder {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: photos)
        try mac.save(at: 0) { for tag in ["人物|甲", secret, "地點|京都"] { try $0.add(tag) } }
        try mac.restrict([secret], at: 1)
        return mac
    }

    /// The tags that the tag files have, without the records that have none.
    private func tags(in mac: DeviceFolder) throws -> [String: [TagPath]] {
        var found: [String: [TagPath]] = [:]
        for (path, contents) in try mac.files where path.hasSuffix(TagFile.name) {
            for (name, stored) in try TagFile(json: JSONObject(data: contents)).records {
                found[path.dropLast(TagFile.name.count) + name] = stored.record.values.tags
            }
        }
        return found.filter { !$0.value.isEmpty }
    }

    /// All in the same step as the change, and also where the video of one of the photos is missing by then.
    @Test func followsEachPhotoThatIsChangedAtOnce() throws {
        let mac = try library(["旅行/a.jpg", "旅行/a.CR2", "旅行/b.HEIC", "旅行/b.MOV"])
        let photos: [PhotoPath] = ["旅行/a.jpg", "旅行/b.HEIC"]
        try mac.library.change(photos, at: at(10)) { $1.tags = [secret] }
        #expect(try tags(in: mac).keys.sorted() == ["旅行/a.CR2", "旅行/a.jpg", "旅行/b.HEIC", "旅行/b.MOV"])

        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent("旅行/b.MOV"))
        try mac.library.change(photos, at: at(20)) { $1.tags = [] }
        #expect(try tags(in: mac).isEmpty)
    }

    /// Nothing restricts the old name when the rename is undone, but the undo does (LIBRARY-25.1).
    @Test func getsATagThatOnlyTheUndoRestricts() throws {
        var mac = try library()
        try mac.library.change(["旅行/a.jpg"], at: at(10)) { $1.tags = [secret] }
        try mac.save(at: 20) { try $0.rename(secret, to: "丙") }
        try mac.restrict(["人物|丙"], at: 30)
        #expect(try tags(in: mac) == ["旅行/a.jpg": ["人物|丙"], "旅行/a.CR2": ["人物|丙"]])

        let rename = try #require(try mac.library.loggedChanges().last { !$0.tagChanges.isEmpty })
        try mac.library.undo(rename.id, at: at(40))
        #expect(try tags(in: mac) == ["旅行/a.jpg": [secret], "旅行/a.CR2": [secret]])
    }

    /// The log had the change of the photo, and the tag list, or the tag file, could not be written. One tag has the old name of
    /// the other one now, so a raw that followed the renames twice, or not at all, would have another tag than its photo.
    @Test(arguments: [Library.tagListFile, "旅行/\(TagFile.name)"])
    func followsOnceWhereASaveIsMadeAgain(without file: String) throws {
        let mac = try library()
        try mac.library.change(["旅行/a.jpg"], at: at(10)) { $1.tags = [secret] }
        var (library, tagList) = (mac.library, mac.library.tagList)
        try tagList.rename("人物|甲", to: "丙")
        try tagList.rename(secret, to: "甲")
        try mac.lock(file) { #expect(throws: (any Error).self) { try library.save(tagList, at: at(20)) } }
        #expect(try tags(in: mac) == ["旅行/a.jpg": [secret], "旅行/a.CR2": [secret]])

        try library.save(tagList, at: at(30))
        #expect(try tags(in: mac) == ["旅行/a.jpg": ["人物|甲"], "旅行/a.CR2": ["人物|甲"]])
    }

    /// Another device found the photo in another folder and changed it there, before this one saw that the photo has left its
    /// raw. The raw gets the tag that the photo has now, and keeps one of its own (RECORDS-59.1). First records state no time.
    @Test(arguments: [
        ["a.jpg": RecordValues(rating: 3)],
        ["a.jpg": RecordValues(tags: ["人物|乙"]), "a.CR2": RecordValues(tags: ["人物|乙"])],
    ])
    func getsWhatItsPhotoHasElsewhereByNow(records: [String: RecordValues]) throws {
        var mac = try library()
        var file = TagFile()
        for (name, values) in records {
            let place = PhotoPath(folder: "旅行", filename: name)
            let stamp = try #require(FileStamp(of: mac.folder.appendingPathComponent(place.path)))
            file[name] = StoredRecord(Record(filename: name, size: stamp.size, values: values, changed: nil))
            file[name]?.modified = stamp.modified
            file[name]?.stated.photo = PhotoIdentifier(place: place, stamp: stamp).text
        }
        try file.write(to: mac.folder.appendingPathComponent("旅行/\(TagFile.name)"))
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        for folder in [mac.folder, phone.folder] {
            let other = folder.appendingPathComponent("匯出")
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            try FileManager.default.moveItem(
                at: folder.appendingPathComponent("旅行/a.jpg"), to: other.appendingPathComponent("a.jpg"))
        }
        let getsTag = records.count == 1
        try phone.library.change(["匯出/a.jpg"], at: at(20)) { $1.tags = getsTag ? [secret] : [] }
        // The drive brings the logs first.
        for (path, log) in try phone.files where path.hasSuffix(".jsonl") { try mac.replace(path, with: log) }

        try mac.library.bringUpToDate()
        let ofPhoto = try #require(try mac.library.record(of: "匯出/a.jpg")?.values)
        #expect(ofPhoto.tags == (getsTag ? [secret] : []) && ofPhoto.rating == (getsTag ? 3 : 0))
        #expect(try tags(in: mac)["旅行/a.CR2"] == [secret])
    }

    /// The drive brings the tag of another device once the folders are listed. Somebody had copied the raw before.
    @Test func hasItsCopyHiddenWhereTheTagComesDuringARefresh() async throws {
        var mac = try library()
        try FileManager.default.createDirectory(
            at: mac.folder.appendingPathComponent("匯出"), withIntermediateDirectories: true)
        try mac.copyFile("旅行/a.CR2", to: "匯出/a.CR2")
        try await mac.library.refresh()

        let file = mac.folder.appendingPathComponent("旅行/_photocase.json")
        let text = #"{"records": [{"filename": "a.jpg", "tags": ["人物|乙"], "changed": "2026-12-20T08:00:00.000Z"}]}"#
        let list = try await mac.library.refresh { step in
            if step.done == 0 { #expect(throws: Never.self) { try Data(text.utf8).write(to: file) } }
        }.list
        #expect(list.items.count == 2)
        #expect(list.items.filter(PhotoFilter(hiddenTags: [secret]).matches).isEmpty)
    }

    /// The app brings the library up to date while the run moves the files, and so gives the raw the tag too. One file cannot
    /// be moved, so the run puts all of them back.
    @Test func losesTheTagWhereARunLeavesThePhoto() async throws {
        var mac = try library()
        let phone = Device(id: DeviceFolder.phone.id, name: "iPhone")
        let sidecar = mac.folder.appendingPathComponent("旅行/a.xmp")
        try Data("no XMP".utf8).write(to: sidecar)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar.path) }

        let item: [String: any Sendable] = ["path": "旅行/a.jpg", "folder": "京都", "tags": [secret.text]]
        let folder = mac.folder
        let report = try await mac.library.organize(
            by: JSONSerialization.data(withJSONObject: ["items": [item]]), at: at(10), restricted: .everything
        ) { step in
            guard case .move("旅行/a.xmp", _) = step else { return }
            #expect(throws: Never.self) {
                var app = try Library.open(folder, as: phone)
                try app.bringUpToDate()
                #expect(try app.record(of: "京都/a.CR2")?.values.tags == ["人物|乙"])
            }
        }
        #expect(report.left.map(\.photo) == ["旅行/a.jpg"])
        #expect(try tags(in: mac).isEmpty)
    }

    enum Afterwards: CaseIterable { case nothing, isDeleted, isMovedOn, isBackAgain, isDeletedLater, isMovedOnLater }

    /// A run gives the photo the tag, and is cut off before it moves the raw. While the photo is where the run took it, the
    /// record of the raw is not known (PHOTOLIST-38.2). Once somebody has deleted the photo or moved it on, the raw has the tag
    /// (RECORDS-59.1), also where no record of the photo is beside it any more. The same with a video and a raw without a JPEG.
    @Test(arguments: Afterwards.allCases, [["a.jpg", "a.CR2"], ["a.CR2", "a.MOV"]])
    func isHiddenWhereARunWasCutOff(photo afterwards: Afterwards, item: [String]) async throws {
        func plan(_ item: [String: any Sendable]) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["items": [item]])
        }
        let (main, part) = (item[0], PhotoPath(folder: "旅行", filename: item[1]))
        var mac = try library(item.map { PhotoPath(folder: "旅行", filename: $0) })
        let isLater = [.isDeletedLater, .isMovedOnLater].contains(afterwards)
        if !isLater { try mac.library.change([PhotoPath(folder: "旅行", filename: main)], at: at(10)) { $1.rating = 3 } }
        let (folder, copy) = (mac.folder, root.appendingPathComponent("cut off"))
        _ = try await mac.library.organize(
            by: plan(["path": "旅行/\(main)", "folder": "京都", "tags": [secret.text]]), at: at(20), restricted: .everything
        ) { step in
            guard case .move(part, _) = step else { return }
            #expect(throws: Never.self) { try FileManager.default.copyItem(at: folder, to: copy) }
        }
        switch afterwards {
        case .nothing: break
        case .isDeleted: try FileManager.default.removeItem(at: copy.appendingPathComponent("京都/\(main)"))
        case .isMovedOn, .isBackAgain:
            let tagFile = copy.appendingPathComponent("旅行/\(TagFile.name)")
            let late = try Data(contentsOf: tagFile)
            var library = try Library.open(copy, as: DeviceFolder.mac)
            let run = try await library.organize(
                by: plan(["path": "京都/\(main)", "folder": "大阪"]), at: at(30), restricted: .everything
            ).run
            if afterwards == .isBackAgain { try library.undo(#require(run).id, at: at(40)) }
            try late.write(to: tagFile)
        case .isDeletedLater, .isMovedOnLater:
            var library = try Library.open(copy, as: DeviceFolder.mac)
            let raw = try await library.refresh().list.items.first { $0.photo == part }
            #expect(raw?.record == .unreadable)
            let photo = copy.appendingPathComponent("京都/\(main)")
            if afterwards == .isDeletedLater {
                try FileManager.default.removeItem(at: photo)
            } else {
                try FileManager.default.moveItem(at: photo, to: copy.appendingPathComponent(main))
            }
        }

        var library = try Library.open(copy, as: DeviceFolder.phone)
        for _ in 1...2 {
            let items = try await library.refresh().list.items
            #expect(items.count == ([.isDeleted, .isDeletedLater].contains(afterwards) ? 1 : 2))
            #expect(items.filter(PhotoFilter(hiddenTags: [secret]).matches).isEmpty)
            let raw = items.first { $0.photo == part }
            let isThere = [.nothing, .isBackAgain].contains(afterwards)
            #expect(raw?.record == (isThere ? .unreadable : .values(RecordValues(tags: [secret]))))
        }
    }
}
