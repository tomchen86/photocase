import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// What an undo takes back of a change, where undos of undos and other devices come in between, and how it is written.
@Suite final class TakenBackTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("back-\(UUID().uuidString)")
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let secret: TagPath = "分級|限制級"
    private static let tagFile = "旅行/_photocase.json"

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

    /// The photos of an album of several folders, in the order in which they were taken. An older version of the app has logged
    /// them without the identifiers that their records have, so the undo is the first line to state these.
    @Test func writesEachTagFileOnce() throws {
        let photos = (1...12).map { PhotoPath(folder: ["旅行", "京都", "奈良"][$0 % 3], filename: "\($0).jpg") }
        var mac = try library(photos)
        try mac.library.change(photos.reversed(), at: at(10)) { $1.tags = [Self.secret] }
        let line = try #require(try mac.library.change(photos, at: at(20)) { $1.tags = [] })
        for photo in photos.prefix(5) { try mac.library.change([photo], at: at(30)) { $1.rating = 5 } }
        let log = String(decoding: try mac.contents(DeviceFolder.mac.log), as: UTF8.self)
        try mac.replace(DeviceFolder.mac.log, with: Data(log.replacing(/"photo":"[^"]*",/, with: "").utf8))
        let steps = Mutex<[OrganizingStep]>([])

        let left = try mac.library.undo(line.id, at: at(40)) { step in steps.withLock { $0.append(step) } }.left

        #expect(left == [])
        #expect(try photos.allSatisfy { try mac.library.record(of: $0)?.values.tags == [Self.secret] })
        let written = steps.withLock { $0 }.filter { if case .writeTagFile = $0 { true } else { false } }
        #expect(written == ["京都", "奈良", "旅行"].map { .writeTagFile(in: $0) })
    }

    /// Two photos exchanged their names in Finder, and later once more, which the app has not seen yet. So the record at the
    /// place of the photo that an undo changes is that of the other one, which gets it at its own place. No tag is private.
    @Test func keepsTheRecordOfAPhotoThatHadTheName() throws {
        let other: PhotoPath = "旅行/2.jpg"
        var mac = try library([Self.photo, other])
        try mac.restrict([], at: 2)
        let places = [Self.photo.path, other.path, "旅行/3.jpg"].map(mac.folder.appendingPathComponent)
        func exchangeNames() throws {
            for (old, new) in [(0, 2), (1, 0), (2, 1)] {
                try FileManager.default.moveItem(at: places[old], to: places[new])
            }
        }
        try mac.library.change([Self.photo, other], at: at(5)) {
            $1 = RecordValues(tags: [Self.secret], title: $0.path)
        }
        let line = try #require(try mac.library.change([Self.photo], at: at(10)) { $1.tags = [] })
        try exchangeNames()
        try mac.library.bringUpToDate()
        try exchangeNames()

        #expect(try mac.library.undo(line.id, at: at(40)).left == [])

        let file = try TagFile(json: JSONObject(data: mac.contents(Self.tagFile)))
        for photo in [Self.photo, other] {
            #expect(
                file[photo.filename]?.record.values == RecordValues(tags: [Self.secret], title: photo.path))
        }
    }

    /// Somebody gives a photo a value, takes it away, and gives it again, or the other way round, and undoes the first of these
    /// changes. That the photo has what this one gave is from the last, also where the clock has been set back in between.
    @Test(
        arguments: [
            RecordValues(tags: [secret]), RecordValues(title: "清水寺"), RecordValues(description: "夜景"),
            RecordValues(rating: 5), RecordValues(source: "https://example.com"), RecordValues(isNotRestricted: true),
        ], [false, true])
    func leavesWhatALaterChangeGaveAgain(values: RecordValues, isTakenAway: Bool) throws {
        var mac = try library()
        if isTakenAway { try mac.library.change([Self.photo], at: at(5)) { $1 = values } }
        let (first, other) = isTakenAway ? (RecordValues(), values) : (values, RecordValues())
        let line = try #require(try mac.library.change([Self.photo], at: at(10)) { $1 = first })
        try mac.library.change([Self.photo], at: at(9)) { $1 = other }
        try mac.library.change([Self.photo], at: at(8)) { $1 = first }

        #expect(try mac.library.undo(line.id, at: at(40)).left == [Self.photo])
        #expect(try mac.library.record(of: Self.photo)?.values == first)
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

    /// The undo of 20 gave the private tag back and is undone itself. That the photo has the tag again is from the one of 40,
    /// which can be undone.
    @Test func leavesAnUndoThatIsUndoneBesideAnotherOne() throws {
        var mac = try library()
        try mac.library.change([Self.photo], at: at(5)) { $1.tags = [Self.secret] }
        let change = try mac.library.change([Self.photo], at: at(10)) { $1.tags = [] }
        let first = try undo(change, on: &mac, at: 20)
        _ = try undo(first, on: &mac, at: 30)
        let last = try undo(change, on: &mac, at: 40)

        #expect(try mac.library.undo(first.id, at: at(50)).left == [Self.photo])
        #expect(try mac.library.record(of: Self.photo)?.values.tags == [Self.secret])
        #expect(try mac.library.undo(last.id, at: at(60)).left == [])
        #expect(try mac.library.record(of: Self.photo)?.values.tags == [])
    }

    /// Both devices undid the change that took the private tag off, and the iPhone undid its undo last, so the change counts
    /// again. Then another program gives the photo the tag, and leaves the time.
    @Test func leavesAnUndoOnceTheChangeCountsAgain() throws {
        var mac = try library()
        try mac.library.change([Self.photo], at: at(5)) { $1.tags = [Self.secret] }
        let change = try mac.library.change([Self.photo], at: at(10)) { $1.tags = [] }
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        let first = try undo(change, on: &mac, at: 20)
        let other = try undo(change, on: &phone, at: 25)
        _ = try undo(other, on: &phone, at: 35)
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.library.bringUpToDate()
        #expect(try mac.library.record(of: Self.photo)?.values.tags == [])
        var file = try TagFile(json: JSONObject(data: mac.contents(Self.tagFile)))
        file[Self.photo.filename]?.record.values.tags = [Self.secret]
        try file.write(to: mac.folder.appendingPathComponent(Self.tagFile))

        #expect(try mac.library.undo(first.id, at: at(50)).left == [Self.photo])
        #expect(try mac.library.record(of: Self.photo)?.values.tags == [Self.secret])
    }
}
