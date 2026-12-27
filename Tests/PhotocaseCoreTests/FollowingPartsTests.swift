import Foundation
import Testing

@testable import PhotocaseCore

/// A raw that follows its photo (`docs/specs/records/spec.md`, RECORDS-56.1, RECORDS-57.1, RECORDS-60.1) in the same step in
/// which the record of the photo changes, where something comes in between. `人物|乙` is private.
@Suite final class FollowingPartsTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("following-\(UUID().uuidString)")
    private let secret: TagPath = "人物|乙"

    deinit { try? FileManager.default.removeItem(at: root) }

    private func library() throws -> DeviceFolder {
        var mac = try DeviceFolder(
            root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/a.jpg", "旅行/a.CR2"])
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

    /// The log had the change of the photo, and the tag file could not be written. One tag has the old name of the other one
    /// now, so a raw that followed the renames twice, or not at all, would have another tag than its photo.
    @Test func followsOnceWhereASaveIsMadeAgain() throws {
        var mac = try library()
        try mac.library.change(["旅行/a.jpg"], at: at(10)) { $1.tags = [secret] }
        var tagList = mac.library.tagList
        try tagList.rename("人物|甲", to: "丙")
        try tagList.rename(secret, to: "甲")
        let folder = mac.folder.appendingPathComponent("旅行").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        #expect(throws: (any Error).self) { try mac.library.save(tagList, at: at(20)) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(try tags(in: mac) == ["旅行/a.jpg": [secret], "旅行/a.CR2": [secret]])

        try mac.library.save(tagList, at: at(30))
        #expect(try tags(in: mac) == ["旅行/a.jpg": ["人物|甲"], "旅行/a.CR2": ["人物|甲"]])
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
}
