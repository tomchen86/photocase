import Foundation
import Testing

@testable import PhotocaseCore

/// What an undo leaves of the values that a photo has beside its tags.
@Suite final class UndoneValuesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("values-\(UUID().uuidString)")
    private var mac: DeviceFolder
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let tagFile = "旅行/_photocase.json"

    init() throws {
        mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: [Self.photo])
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func changeAndUndo(at minutes: Double) throws {
        let line = try mac.library.change([Self.photo], at: at(minutes)) { $1.rating += 1 }
        try mac.library.undo(try #require(line).id, at: at(minutes + 1))
    }

    /// Somebody corrects the title in the file after an undo, which leaves the record the time of that. Then one more change is
    /// made and undone.
    @Test func keepATitleThatSomebodyCorrectedByHand() throws {
        try mac.library.change([Self.photo], at: at(10)) { $1.title = "清水寺" }
        try changeAndUndo(at: 20)
        let text = String(decoding: try mac.contents(Self.tagFile), as: UTF8.self)
        try mac.replace(Self.tagFile, with: Data(text.replacing("清水寺", with: "音羽山").utf8))
        try changeAndUndo(at: 30)
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(title: "音羽山"))
    }

    /// Both devices gave the photo the same title, before either had heard of the other, and only that of the Mac is undone.
    @Test(arguments: [5, 15]) func keepATitleThatTheOtherDeviceGaveToo(minutes: Double) throws {
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        let line = try #require(try mac.library.change([Self.photo], at: at(10)) { $1.title = "清水寺" })
        try phone.library.change([Self.photo], at: at(minutes)) { $1.title = "清水寺" }
        try mac.library.undo(line.id, at: at(20))
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(title: "清水寺"))
    }
}
