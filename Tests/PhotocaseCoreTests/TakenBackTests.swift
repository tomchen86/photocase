import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// What an undo takes back of a change, where undos of undos and other devices come in between, and how it is written.
@Suite final class TakenBackTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("back-\(UUID().uuidString)")
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let secret: TagPath = "分級|限制級"

    deinit { try? FileManager.default.removeItem(at: root) }

    private func library(_ photos: [PhotoPath] = [TakenBackTests.photo]) throws -> DeviceFolder {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: photos)
        try mac.save(at: 0) { try $0.add(Self.secret) }
        try mac.restrict([Self.secret], at: 1)
        return mac
    }

    private func undo(_ line: LoggedChange?, on device: inout DeviceFolder, at minutes: Double) throws -> LoggedChange {
        let id = try #require(line).id
        let undo = try device.library.undo(id, at: at(minutes)).undo
        return try #require(undo)
    }

    /// The photos of an album of several folders, in the order in which they were taken.
    @Test func writesEachTagFileOnce() throws {
        let photos = (1...12).map { PhotoPath(folder: ["旅行", "京都", "奈良"][$0 % 3], filename: "\($0).jpg") }
        var mac = try library(photos)
        try mac.library.change(photos.reversed(), at: at(10)) { $1.tags = [Self.secret] }
        let line = try #require(try mac.library.change(photos, at: at(20)) { $1.tags = [] })
        for photo in photos.prefix(5) { try mac.library.change([photo], at: at(30)) { $1.rating = 5 } }
        let steps = Mutex<[OrganizingStep]>([])

        let left = try mac.library.undo(line.id, at: at(40)) { step in steps.withLock { $0.append(step) } }.left

        #expect(left == [])
        #expect(try photos.allSatisfy { try mac.library.record(of: $0)?.values.tags == [Self.secret] })
        let written = steps.withLock { $0 }.filter { if case .writeTagFile = $0 { true } else { false } }
        #expect(written == ["京都", "奈良", "旅行"].map { .writeTagFile(in: $0) })
    }

    /// A change, its undo, the undo of that, and once more. Each line can be undone that nothing has undone itself.
    @Test func undoesOfUndosWhatStillStands() throws {
        var mac = try library()
        var lines = [try #require(try mac.library.change([Self.photo], at: at(10)) { $1.tags = [Self.secret] })]
        for minutes in [20.0, 30, 40] { lines.append(try undo(lines.last, on: &mac, at: minutes)) }

        for (number, line) in lines.enumerated() {
            var copy = try mac.copy(to: root.appendingPathComponent("\(number)"))
            let left = try copy.library.undo(line.id, at: at(50)).left
            #expect(left == (number % 2 == 0 ? [Self.photo] : []))
            let tags = try #require(try copy.library.record(of: Self.photo)).values.tags
            #expect(tags == (number % 2 == 0 ? [] : [Self.secret]))
        }
    }

    /// The undo of 20 gave the private tag back and is undone itself. That the photo has the tag again is from the one of 40.
    @Test func leavesAnUndoThatIsUndoneBesideAnotherOne() throws {
        var mac = try library()
        try mac.library.change([Self.photo], at: at(5)) { $1.tags = [Self.secret] }
        let change = try mac.library.change([Self.photo], at: at(10)) { $1.tags = [] }
        let first = try undo(change, on: &mac, at: 20)
        _ = try undo(first, on: &mac, at: 30)
        _ = try undo(change, on: &mac, at: 40)

        #expect(try mac.library.undo(first.id, at: at(50)).left == [Self.photo])
        #expect(try mac.library.record(of: Self.photo)?.values.tags == [Self.secret])
    }
}
