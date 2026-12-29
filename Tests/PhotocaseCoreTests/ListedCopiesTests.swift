import Foundation
import Testing

@testable import PhotocaseCore

/// What a version of the app from before knew of the small copies of the prototype, which this one leaves out.
@Suite struct ListedCopiesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("listed-\(UUID().uuidString)")

    /// Only a tag file in the folder says that the copy is private, and nobody reads that one any more.
    @Test func keepHidingWhatLooksLikeAPrivateOne() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var mac = try DeviceFolder(
            root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/1.jpg", "old-photo-agent/2.jpg"])
        try mac.restrict(["分級|限制級"], at: 0)
        try mac.library.change(["old-photo-agent/2.jpg"], at: at(10)) { $1.tags = ["分級|限制級"] }
        let (manager, folder) = (FileManager.default, mac.folder)
        try manager.removeItem(at: folder.appendingPathComponent(DeviceLogs.directory))
        try manager.copyItem(
            at: folder.appendingPathComponent("old-photo-agent/2.jpg"),
            to: folder.appendingPathComponent("旅行/3.jpg"))
        mac.library = try mac.open()
        #expect(try await privateOnes(mac.library.refresh().list) == ["old-photo-agent/2.jpg", "旅行/3.jpg"])

        try manager.moveItem(
            at: folder.appendingPathComponent("old-photo-agent"), to: folder.appendingPathComponent("_photo-agent"))
        let list = String(decoding: try mac.contents(PhotoListCache.list), as: UTF8.self)
        try mac.replace(
            PhotoListCache.list, with: Data(list.replacing("old-photo-agent", with: "_photo-agent").utf8))
        mac.library = try mac.open()

        #expect(try privateOnes(mac.library.photoList()) == ["旅行/3.jpg"])
        for _ in 1...2 {
            let list = try await mac.library.refresh().list
            #expect(list.items.map(\.photo.path) == ["旅行/1.jpg", "旅行/3.jpg"])
            #expect(privateOnes(list) == ["旅行/3.jpg"])
        }
    }

    /// A run moved a copy out of the folder, which is gone since. Back there, nobody would see it.
    @Test func stayWhereTheyAreWhenARunIsUndone() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var mac = try DeviceFolder(
            root.appendingPathComponent("mac"), DeviceFolder.mac, photos: ["旅行/1.jpg", "old-photo-agent/2.jpg"])
        let plan = #"{"items": [{"path": "old-photo-agent/2.jpg", "folder": "旅行"}]}"#
        let run = try #require(try await mac.library.organize(by: Data(plan.utf8), at: at(10)).run)
        for file in try mac.files.keys where file.hasSuffix(".jsonl") {
            let text = String(decoding: try mac.contents(file), as: UTF8.self)
            try mac.replace(file, with: Data(text.replacing("old-photo-agent", with: "_photo-agent").utf8))
        }
        mac.library = try mac.open()

        #expect(try mac.library.undo(run.id, at: at(20)).left == ["旅行/2.jpg"])
        let isThere = ["旅行/2.jpg", "_photo-agent"].map {
            FileManager.default.fileExists(atPath: mac.folder.appendingPathComponent($0).path)
        }
        #expect(isThere == [true, false])
    }

    /// The items that have a restricted tag, or look like a photo that has one.
    private func privateOnes(_ list: PhotoList?) -> [String] {
        (list?.items ?? []).filter { item in
            (item.record.values.tags + item.lookAlikes.flatMap(\.tags)).contains("分級|限制級")
        }.map(\.photo.path)
    }
}
