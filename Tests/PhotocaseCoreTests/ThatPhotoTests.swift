import Foundation
import Testing

@testable import PhotocaseCore

/// A person says that `龍/b.jpg` is the missing `旅行/a.jpg`, whose record waits (VIEWER-30.1).
@Suite final class ThatPhotoTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("that-\(UUID().uuidString)")
    private static let old: PhotoPath = "旅行/a.jpg"
    private static let new: PhotoPath = "龍/b.jpg"
    private static let tags: [TagPath] = ["分級|限制級", "地點|京都"]
    private static let missing = LookAlike(photo: old, tags: ["分級|限制級"])
    private let mac: DeviceFolder

    init() throws { mac = try DeviceFolder(root, DeviceFolder.mac, photos: [Self.old, Self.new]) }
    deinit { try? FileManager.default.removeItem(at: root) }

    private func change(_ photo: PhotoPath, _ minutes: Double, _ edit: (inout RecordValues) -> Void) throws {
        try mac.library.change([photo], at: at(minutes)) { edit(&$1) }
    }

    private func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(path))
    }

    /// The photo's values once the person has said it.
    private func joined() throws -> RecordValues? {
        try mac.library.change(Self.new, toBe: Self.missing, at: at(60))
        return try mac.library.record(of: Self.new)?.values
    }

    @Test func takesOfEachValueTheOneThatWasChangedLater() throws {
        try change(Self.old, 10) { $0 = RecordValues(tags: Self.tags, title: "清水寺", description: "晴") }
        try change(Self.new, 20) { $0 = RecordValues(tags: ["海邊"], title: "音羽山", rating: 2, source: "相機") }
        try change(Self.old, 30) { ($0.description, $0.rating) = ("雨", 4) }
        try remove(Self.old.path)

        let values = RecordValues(
            tags: ["海邊"] + Self.tags, title: "音羽山", description: "雨", rating: 4, source: "相機")
        #expect(try joined() == values)
        let waiting = RecordValues(tags: Self.tags, title: "清水寺", description: "雨", rating: 4)
        #expect(try mac.library.record(of: Self.old)?.values == waiting)
        // As when the app saves it again, since it could not tell whether it had.
        #expect(try mac.library.change(Self.new, toBe: Self.missing, at: at(70)) == nil)
    }

    @Test(arguments: [true, false])
    func takesATextAwayThatSomebodyTookAwayLater(isOwn: Bool) throws {
        try change(Self.old, 10) { $0 = RecordValues(tags: Self.tags, title: "清水寺") }
        try change(Self.new, 10) { $0.title = "音羽山" }
        try change(isOwn ? Self.new : Self.old, 20) { $0.title = "" }
        try remove(Self.old.path)

        #expect(try joined() == RecordValues(tags: Self.tags))
    }

    /// Nothing says when the values of the record that waits were changed, and least of all of those that it does not have.
    @Test func keepsATextThatTheOtherRecordNeverHad() throws {
        try change(Self.new, 10) { ($0.title, $0.rating) = ("音羽山", 2) }
        try change(Self.old, 20) { $0 = RecordValues(tags: Self.tags, rating: 4) }
        try remove("_photocase/logs")
        try remove(Self.old.path)

        #expect(try joined() == RecordValues(tags: Self.tags, title: "音羽山", rating: 4))
    }

    /// The photo came back since the last refresh.
    @Test func changesNothingWhereNoRecordWaits() throws {
        try change(Self.old, 10) { $0 = RecordValues(tags: Self.tags, title: "清水寺", rating: 4) }
        try change(Self.new, 20) { $0.title = "音羽山" }
        let files = try mac.files

        #expect(try joined() == RecordValues(title: "音羽山"))
        #expect(try mac.files == files)
    }
}
