import Foundation
import Testing

@testable import PhotocaseCore

/// Two devices each give a photo its first record and undo that, before one of them can read what the photo carries: the
/// title `自帶` and the private tag. Then the record of the photo has the time of an undo, and all that it carries.
@Suite final class UndoneFirstChangesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("first-\(UUID().uuidString)")
    private static let photo: PhotoPath = "旅行/1.jpg"
    private static let tagFile = "旅行/_photocase.json"
    private static let hidden: TagPath = "分級|限制級"
    private static let carried = RecordValues(tags: [hidden], title: "自帶")

    deinit { try? FileManager.default.removeItem(at: root) }

    /// The Mac and the iPhone, each with the photo, which neither can read.
    private func devices() throws -> (mac: DeviceFolder, phone: DeviceFolder) {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: [Self.photo])
        try mac.save(at: 0) { try $0.add(Self.hidden) }
        try mac.restrict([Self.hidden], at: 1)
        try mac.replace(Self.photo.path, with: Story.photo(carrying: Self.carried), at: at(0))
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        for device in [mac, phone] { device.drive.throwOut([Self.photo.path]) }
        return (mac, phone)
    }

    private func changeAndUndo(on here: inout DeviceFolder, at minutes: Double) throws {
        let line = try here.library.change([Self.photo], at: at(minutes)) { $1.rating = 4 }
        try here.library.undo(try #require(line).id, at: at(minutes + 1))
    }

    /// The other undo comes after the Mac has read the photo, or before, and is the later one, or the earlier one.
    @Test(arguments: [100, 5], [false, true]) func keepWhatThePhotoCarries(minutes: Double, comesFirst: Bool) throws {
        var (mac, phone) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        try changeAndUndo(on: &phone, at: minutes)
        let (log, tagFile) = (try phone.contents(DeviceFolder.phone.log), try phone.contents(Self.tagFile))
        if comesFirst { try mac.replace(DeviceFolder.phone.log, with: log) }
        mac.drive.throwOut([])
        try mac.library.bringUpToDate()
        try mac.replace(DeviceFolder.phone.log, with: log)
        try mac.library.bringUpToDate()

        let record = try #require(try mac.library.record(of: Self.photo))
        #expect(record.values == Self.carried)
        #expect(record.changed == at(max(minutes, 10) + 1))
        let written = try mac.files
        try mac.library.bringUpToDate()
        #expect(try mac.files == written)

        // The drive keeps the tag file of the iPhone, which still cannot read the photo, and brings the one of the Mac later.
        let own = try mac.contents(Self.tagFile)
        try mac.replace(Self.tagFile, with: tagFile)
        try mac.library.bringUpToDate()
        #expect(try mac.library.record(of: Self.photo)?.values == Self.carried)
        try phone.replace(DeviceFolder.mac.log, with: mac.contents(DeviceFolder.mac.log))
        try phone.replace(Self.tagFile, with: own)
        try phone.library.bringUpToDate()
        #expect(try phone.library.record(of: Self.photo)?.values == Self.carried)
        #expect(try phone.contents(Self.tagFile) == own)
    }

    /// Then somebody who has not read the photo gives it another title. The tag stays beside that.
    @Test func keepTheTagBesideALaterChange() throws {
        var (mac, phone) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        mac.drive.throwOut([])
        try mac.library.bringUpToDate()
        try changeAndUndo(on: &phone, at: 20)
        try phone.library.change([Self.photo], at: at(30)) { $1.title = "清水寺" }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(tags: [Self.hidden], title: "清水寺"))
    }

    /// The Mac had read the photo, and the drive keeps its tag file beside the one of the iPhone, which could not, and which is
    /// newer. The photo is not downloaded any more.
    @Test func keepWhatOnlyAnotherVersionOfTheTagFileHolds() throws {
        var (mac, phone) = try devices()
        mac.drive.throwOut([])
        try mac.library.bringUpToDate()
        try changeAndUndo(on: &phone, at: 20)
        mac.drive.throwOut([Self.photo.path])
        mac.drive.keep(try mac.contents(Self.tagFile), of: Self.tagFile)
        try mac.replace(Self.tagFile, with: phone.contents(Self.tagFile))
        try mac.library.bringUpToDate()

        let record = try #require(try mac.library.record(of: Self.photo))
        #expect(record.values == Self.carried)
        #expect(record.changed == at(21))
    }

    /// Another version of the tag file has the record of another photo that had this name, by its size. It is about that one.
    @Test func takeNothingFromTheRecordOfAnotherPhoto() throws {
        var (mac, _) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        let written = try mac.contents(Self.tagFile)
        let other = #"{"filename": "1.jpg", "size": 5, "tags": ["分級|限制級"], "title": "音羽山", "mood": 3}"#
        mac.drive.keep(Data(#"{"records": [\#(other)]}"#.utf8), of: Self.tagFile)
        try mac.library.bringUpToDate()

        #expect(try mac.contents(Self.tagFile) == written)
    }

    /// The Mac hears of a tag that the iPhone gave the photo, and puts it into the record that its own undo had left. Then it
    /// hears that the iPhone has undone that, too, and has rated the photo since.
    @Test func keepNoTagThatWasUndone() throws {
        var (mac, phone) = try devices()
        let line = try #require(try phone.library.change([Self.photo], at: at(5)) { $1.tags = [Self.hidden] })
        try changeAndUndo(on: &mac, at: 10)
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.library.bringUpToDate()
        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(tags: [Self.hidden]))
        try phone.library.undo(line.id, at: at(6))
        try phone.library.change([Self.photo], at: at(20)) { $1.rating = 3 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues(rating: 3))
    }

    /// An app of the version before keeps `noRecord` as a field that it does not know, also where a person has emptied the
    /// record since. The log does not say it then, so nobody reads again what the photo carries.
    @Test func leaveARecordEmptyThatAnOlderAppEmptied() throws {
        var (mac, _) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        for (minutes, rating) in [(20.0, 3), (21, 0)] {
            try mac.library.change([Self.photo], at: at(minutes)) { $1.rating = rating }
        }
        let text = String(decoding: try mac.contents(Self.tagFile), as: UTF8.self)
        let kept = text.replacing(#""filename""#, with: #""noRecord": true, "filename""#)
        try mac.replace(Self.tagFile, with: Data(kept.utf8))
        mac.drive.throwOut([])
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues())
        #expect(try mac.contents(Self.tagFile) == Data(text.utf8))
    }

    /// The Mac has read the photo since the undo, and then a run moves it. The move states what the photo had by then, and the
    /// run gave it none of that.
    @Test func keepWhatThePhotoCarriesAfterARun() async throws {
        var (mac, _) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        mac.drive.throwOut([])
        try mac.library.bringUpToDate()
        let plan = Data(#"{"items": [{"path": "旅行/1.jpg", "folder": "京都"}]}"#.utf8)
        #expect(try await mac.library.organize(by: plan, at: at(20), restricted: .everything).run != nil)
        mac.drive.throwOut(["京都/1.jpg"])
        try mac.library.bringUpToDate()

        #expect(try mac.library.record(of: "京都/1.jpg")?.values == Self.carried)
    }

    /// The Mac had read the photo. The iPhone, which could not, says after its undo that there is no record, and its tag file
    /// takes the place of the one of the Mac while the drive has thrown out the photo. Once it is back, it is read again.
    @Test(arguments: [false, true]) func areReadAgainOnceThePhotoIsBack(withLog: Bool) async throws {
        var (mac, phone) = try devices()
        mac.install = root.appendingPathComponent("install")
        mac.library = try mac.open()
        mac.drive.throwOut([])
        #expect(try await mac.library.refresh().list.items.map(\.record) == [.values(Self.carried)])
        try changeAndUndo(on: &phone, at: 20)
        mac.drive.throwOut([Self.photo.path])
        try mac.replace(Self.tagFile, with: phone.contents(Self.tagFile))
        if withLog { try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log)) }

        for _ in 1...2 { try await mac.library.refresh() }
        #expect(try mac.library.record(of: Self.photo)?.values == RecordValues())

        mac.drive.throwOut([])
        #expect(try await mac.library.refresh().list.items.map(\.record) == [.values(Self.carried)])
        #expect(try mac.library.record(of: Self.photo)?.changed == at(21))
    }

    /// Neither can read the photo, which has a record that says that there is none, with the time of the last undo.
    @Test func leaveNoRecord() async throws {
        var (mac, phone) = try devices()
        try changeAndUndo(on: &mac, at: 10)
        try changeAndUndo(on: &phone, at: 20)
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let items = try await mac.library.refresh().list.items

        #expect(items.map(\.record) == [.none])
        let file = String(decoding: try mac.contents(Self.tagFile), as: UTF8.self)
        #expect(file.contains(#""noRecord": true"#) && file.contains(#""changed": "2026-12-20T06:21:00.000Z""#))
    }
}
