import Foundation
import Testing

@testable import PhotocaseCore

/// What the photo list makes of a record that says that the photo has none, since its first change was undone (RECORDS-51.1).
@Suite final class EmptyRecordsTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("empty-\(UUID().uuidString)")
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let raw: PhotoPath = "旅行/1.CR2"
    private static let tagFile = "旅行/_photocase.json"
    private static let hidden: TagPath = "分級|限制級"

    deinit { try? FileManager.default.removeItem(at: root) }

    private func start(_ photos: [PhotoPath]) throws -> DeviceFolder {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: photos)
        mac.install = root.appendingPathComponent("install")
        mac.library = try mac.open()
        try mac.save(at: 0) { try $0.add(Self.hidden) }
        try mac.restrict([Self.hidden], at: 1)
        return mac
    }

    /// Whether the app leaves out all photos while it hides what is restricted, after a refresh.
    private func isHidden(_ here: inout DeviceFolder) async throws -> Bool {
        let list = try await here.library.refresh().list
        #expect(list.items.count == 1)
        return list.items.filter(PhotoFilter(hiddenTags: [Self.hidden]).matches).isEmpty
    }

    /// The iPhone undoes the change that gave the photo the private tag. So nobody has lost that record.
    @Test func areNotLost() async throws {
        var mac = try start([Self.photo])
        let line = try #require(try mac.library.change([Self.photo], at: at(10)) { $1.tags = [Self.hidden] })
        #expect(try await isHidden(&mac))
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.undo(line.id, at: at(20))
        try mac.replace(Self.tagFile, with: phone.contents(Self.tagFile))

        for _ in 1...2 { #expect(try await !isHidden(&mac)) }
    }

    /// The iPhone has undone its first change of the photo, and another program gave the raw beside it the private tag. The
    /// tag file is lost here before the log of the iPhone comes. What that says is from before the loss, so nobody has seen to
    /// the photo since.
    @Test func hideAPhotoWhoseRawHasLostItsRecord() async throws {
        var mac = try start([Self.photo, Self.raw])
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        let line = try #require(try phone.library.change([Self.photo], at: at(10)) { $1.rating = 4 })
        try phone.library.undo(line.id, at: at(11))
        let text = String(decoding: try phone.contents(Self.tagFile), as: UTF8.self)
        let record = #""records": [{"filename": "1.CR2", "tags": ["分級|限制級"]},"#
        let both = text.replacing(#""records": ["#, with: record)
        #expect(both != text)
        try mac.replace(Self.tagFile, with: Data(both.utf8))
        #expect(try await isHidden(&mac))
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(Self.tagFile))
        #expect(try await isHidden(&mac))

        for (path, log) in try phone.files where path.contains("/logs/\(phone.device.id)/") {
            try mac.replace(path, with: log)
        }
        for _ in 1...2 { #expect(try await isHidden(&mac)) }
        #expect(String(decoding: try mac.contents(Self.tagFile), as: UTF8.self).contains("noRecord"))
    }
}
