import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// Runs, their undos, and conversions where the drive has thrown out some of the library's own files. What this device
/// remembers of them is good enough to go by, and never to write from (ADR-0017). Another program can have changed such a file
/// and left it its size and its time, so that the device does not see it.
@Suite final class RunsWithoutFilesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("without-\(UUID().uuidString)")
    private static let (there, here, own) = ("旅行/_photocase.json", "京都/_photocase.json", DeviceFolder.mac.log)
    private static let photos: [PhotoPath] = ["旅行/1.jpg", "旅行/2.jpg", "京都/3.jpg"]

    deinit { try? FileManager.default.removeItem(at: root) }

    /// A library whose own files this device remembers. `旅行/1.jpg` has the source `one`, and the others the title `one`.
    private func library(restricting restricted: [TagPath] = []) throws -> DeviceFolder {
        var mac = try DeviceFolder(root.appendingPathComponent("mac"), DeviceFolder.mac, photos: Self.photos)
        mac.install = root.appendingPathComponent("install")
        mac.library = try mac.open()
        try mac.save(at: 0) { for tag in ["私人|日記", "地點|京都"] as [TagPath] { try $0.add(tag) } }
        try mac.library.change(Self.photos, at: at(10)) { photo, values in
            values.tags = ["地點|京都"]
            if photo == Self.photos[0] { values.source = "one" } else { values.title = "one" }
        }
        try mac.restrict(restricted, at: 20)
        try mac.library.bringUpToDate()
        return mac
    }

    private static func plan(_ items: [String: any Sendable]...) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["items": items])
    }
    private static let toKyoto: [String: any Sendable] = ["path": "旅行/1.jpg", "folder": "京都"]

    private func values(of photo: PhotoPath, in mac: DeviceFolder) throws -> RecordValues? {
        let file = mac.folder.appendingPathComponent(TagFile.path(in: photo.folder))
        return try TagFile(json: JSONObject(data: Data(contentsOf: file)))[photo.filename]?.record.values
    }

    /// The run of `toKyoto`, or its undo.
    private static func work(_ isUndo: Bool, in mac: inout DeviceFolder) async throws -> (
        inout Library, @escaping @Sendable (OrganizingStep) -> Void
    ) async throws -> Int {
        let plan = try plan(toKyoto)
        guard isUndo else {
            return { try await $0.organize(by: plan, at: at(200), restricted: .everything, onStep: $1).left.count }
        }
        let id = try #require(try await mac.library.organize(by: plan, at: at(30), restricted: .everything).run).id
        return { try $0.undo(id, at: at(200), onStep: $1).left.count }
    }

    // MARK: - Before the line

    /// Another program made the photo private, and has changed the photos beside it. The run had not been worked out from
    /// that, and starts over.
    @Test(arguments: [false, true]) func goesByWhatTheDriveBrings(isUndo: Bool) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        for file in [Self.there, Self.here] {
            try mac.replace(file) {
                $0.replacingOccurrences(of: "one", with: "two").replacingOccurrences(of: "地點|京都", with: "私人|日記")
            }
        }
        let steps = Mutex<[OrganizingStep]>([])

        let (left, last) = try await mac.without([Self.there, Self.here], canFetch: true) {
            let left = try await work(&mac.library) { step in steps.withLock { $0.append(step) } }
            return (left, try mac.library.loggedChanges().last)
        }

        // What another program has changed is no longer what the run gave it, but a run that only moves gives nothing.
        #expect(left == 0 && last?.moves.count == 1 && last?.records == [])
        #expect(steps.withLock { $0.first == .log && $0.count { $0 == .log } == 1 })
        let place: PhotoPath = isUndo ? "旅行/1.jpg" : "京都/1.jpg"
        for _ in 1...2 {
            #expect(try values(of: place, in: mac) == RecordValues(tags: ["私人|日記"], source: "two"))
            #expect(try values(of: "旅行/2.jpg", in: mac) == RecordValues(tags: ["私人|日記"], title: "two"))
            #expect(try values(of: "京都/3.jpg", in: mac) == RecordValues(tags: ["私人|日記"], title: "two"))
            try mac.library.bringUpToDate()
        }
    }

    /// The log of the iPhone has just come, so the update that a run begins with has something to write in a third folder.
    @Test(arguments: [false, true], [there, here, own])
    func writesNothingWithoutAFileThatItChanges(isUndo: Bool, file: String) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        if !mac.library.tagList.tags.contains("地點|大阪") { try mac.save(at: 40) { try $0.addTag("大阪", in: "地點") } }
        try mac.replace("大阪/4.jpg", with: Data("another photo".utf8))
        try mac.library.change(["大阪/4.jpg"], at: at(50)) { $1.rating = 1 }
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["大阪/4.jpg"], at: at(60)) { $1.rating = 4 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        if file == Self.own, isUndo {
            // The log of the day on which the undo is made.
            try #require(mac.files[file] != nil)
        }
        func paths() throws -> [String] {
            try FileManager.default.subpathsOfDirectory(atPath: mac.folder.path).sorted()
        }
        let (files, all) = (try mac.files, try paths())

        await #expect(throws: LibraryError.self) {
            try await mac.without([file]) { _ = try await work(&mac.library) { _ in } }
        }

        #expect(try mac.files == files && paths() == all)
        _ = try await work(&mac.library) { _ in }
        #expect(try values(of: "大阪/4.jpg", in: mac)?.rating == 4)
        #expect(try values(of: isUndo ? "旅行/1.jpg" : "京都/1.jpg", in: mac)?.source == "one")
    }

    /// An update writes no tag file where it cannot change all of them. The run goes on without that, and what the update left
    /// is written later.
    @Test func runsWhereOnlyTheUpdateLacksAFile() async throws {
        var mac = try library()
        try mac.replace("大阪/4.jpg", with: Data("another photo".utf8))
        try mac.library.change(["大阪/4.jpg"], at: at(25)) { $1.rating = 1 }
        let work = try await Self.work(false, in: &mac)
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["大阪/4.jpg", "旅行/1.jpg"], at: at(60)) { $1.rating = 4 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))

        let left = try await mac.without(["大阪/_photocase.json"]) { try await work(&mac.library) { _ in } }

        #expect(left == 0)
        #expect(try values(of: "京都/1.jpg", in: mac) == RecordValues(tags: ["地點|京都"], rating: 4, source: "one"))
        #expect(try values(of: "大阪/4.jpg", in: mac)?.rating == 1)
        try mac.library.bringUpToDate()
        #expect(try values(of: "大阪/4.jpg", in: mac)?.rating == 4)
        #expect(try values(of: "京都/1.jpg", in: mac)?.rating == 4)
    }

    /// A photo without a record changes no tag file where it only goes to another folder.
    @Test func needsNoFileThatItDoesNotChange() async throws {
        var mac = try library()
        try mac.replace("旅行/5.jpg", with: Data("a new photo".utf8))
        let plan = try Self.plan(["path": "旅行/5.jpg", "folder": "京都"])

        let report = try await mac.without([Self.there, Self.here]) {
            let report = try await mac.library.organize(by: plan, at: at(200))
            #expect(try mac.library.undo(try #require(report.run).id, at: at(210), onStep: nil).left == [])
            return try await mac.library.organize(by: plan, at: at(220))
        }

        #expect(report.left == [] && mac.isThere("京都/5.jpg") && !mac.isThere("旅行/5.jpg"))
    }

    // MARK: - In the middle

    /// The drive throws the tag files out once the line is logged, and another program changes the photos beside the one that
    /// moves.
    @Test(arguments: [false, true]) func writesFromNothingThatItRemembers(isUndo: Bool) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        let device = mac

        let left = try await work(&mac.library) { step in
            guard step == .log else { return }
            device.drive.throwOut([Self.there, Self.here])
            do {
                for file in [Self.there, Self.here] {
                    try device.replace(file) {
                        $0.replacingOccurrences(of: #""title": "one""#, with: #""title": "two""#)
                    }
                }
            } catch { Issue.record(error) }
        }

        #expect(left == 0)
        for _ in 1...2 {
            #expect(try values(of: isUndo ? "旅行/1.jpg" : "京都/1.jpg", in: mac)?.source == "one")
            #expect(try values(of: "旅行/2.jpg", in: mac)?.title == "two")
            #expect(try values(of: "京都/3.jpg", in: mac)?.title == "two")
            mac.drive.throwOut([])
            try mac.library.bringUpToDate()
        }
    }

    /// Once the line is logged, another program makes the photo private that is to move.
    @Test(arguments: [false, true]) func seesWhatBecameOfThePhotoItself(isUndo: Bool) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        let device = mac
        let old = isUndo ? Self.here : Self.there
        let lines = Mutex(0)

        let left = try await work(&mac.library) { step in
            // The second line takes back what the first one says of this photo.
            guard step == .log,
                lines.withLock({
                    $0 += 1
                    return $0
                }) == 1
            else { return }
            device.drive.throwOut([old])
            do {
                try device.replace(old) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }
            } catch { Issue.record(error) }
        }

        #expect(left == 1)
        for _ in 1...2 {
            let record = try values(of: isUndo ? "京都/1.jpg" : "旅行/1.jpg", in: mac)
            #expect(record == RecordValues(tags: ["私人|日記"], source: "one"))
            mac.drive.throwOut([])
            try mac.library.bringUpToDate()
        }
    }

    /// The same, where the drive cannot bring them back. The photo stays, and keeps its record.
    @Test(arguments: [false, true], [there, here])
    func leavesAPhotoWhoseTagFileTheDriveCannotFetch(isUndo: Bool, file: String) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        let device = mac
        let url = mac.folder.appendingPathComponent(file)
        func allow(_ permissions: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        }

        let left = try await work(&mac.library) { step in
            guard step == .log else { return }
            device.drive.throwOut([file])
            do {
                try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
            } catch { Issue.record(error) }
        }

        try allow(0o644)
        mac.drive.throwOut([])
        #expect(left == 1)
        for _ in 1...2 {
            try mac.library.bringUpToDate()
            #expect(mac.isThere("京都/1.jpg") == isUndo && mac.isThere("旅行/1.jpg") == !isUndo)
            #expect(try values(of: isUndo ? "京都/1.jpg" : "旅行/1.jpg", in: mac)?.source == "one")
        }
    }

    /// The drive brings the record of a photo that has not come yet into the tag file of a folder that a run empties.
    @Test func removesNoTagFileByWhatItRemembers() async throws {
        var mac = try library()
        let tagFile = "大阪/_photocase.json"
        let record = #"{"records": [{"filename": "9.jpg", "tags": ["私人|日記"]}]}"#
        let empty = #"{"records": []"#
        let isAsLong = empty + String(repeating: " ", count: record.utf8.count - empty.utf8.count - 1) + "}"
        try mac.replace("大阪/5.jpg", with: Data("a new photo".utf8))
        try mac.replace(tagFile, with: Data(isAsLong.utf8))
        try mac.library.bringUpToDate()
        let device = mac

        try await mac.library.organize(
            by: Self.plan(["path": "大阪/5.jpg", "folder": "京都"]), at: at(200),
            onStep: { step in
                guard step == .log else { return }
                device.drive.throwOut([tagFile])
                do { try device.replace(tagFile) { _ in record } } catch { Issue.record(error) }
            })

        #expect(mac.isThere("京都/5.jpg") && !mac.isThere("大阪/5.jpg"))
        #expect(try values(of: "大阪/9.jpg", in: mac)?.tags == ["私人|日記"])
    }

    /// Something has the name that the photo would get, and another program has just made the photo private. The line that
    /// takes the run back says what the photo has.
    @Test func takesBackWhatTheDriveBrings() async throws {
        var mac = try library()
        let device = mac

        let report = try await mac.library.organize(
            by: Self.plan(["path": "旅行/1.jpg", "folder": "京都", "rating": 5]), at: at(200),
            onStep: { step in
                guard case .move = step else { return }
                device.drive.throwOut([Self.there])
                do {
                    try device.replace("京都/1.jpg", with: Data("another photo".utf8))
                    try device.replace(Self.there) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }
                } catch { Issue.record(error) }
            })

        #expect(report.left == [LeftItem(photo: "旅行/1.jpg", reason: .nameTaken)])
        for _ in 1...2 {
            #expect(try values(of: "旅行/1.jpg", in: mac) == RecordValues(tags: ["私人|日記"], source: "one"))
            mac.drive.throwOut([])
            try mac.library.bringUpToDate()
        }
    }

    // MARK: - A dry run

    /// The log of the iPhone has come, which restricts a tag, and the drive cannot fetch what this changes.
    @Test func previewsWithoutWhatItWouldWrite() async throws {
        let mac = try library()
        var phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["旅行/1.jpg"], at: at(50)) { $1.tags = ["私人|日記"] }
        try phone.restrict(["私人|日記"], at: 60)
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let (files, plan) = (try mac.files, try Self.plan(Self.toKyoto))

        let item = try await mac.without([Library.tagListFile, Self.there, Self.here]) {
            try await mac.library.dryRun(of: plan).items.first
        }

        #expect(item?.isRestricted == true && item?.files.first?.to == "京都/1.jpg")
        #expect(try mac.files == files)
    }

    /// The drive could fetch the tag file that the change of the iPhone belongs in. What this device remembers is enough.
    @Test func fetchesNothingForADryRun() async throws {
        let mac = try library()
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["旅行/1.jpg"], at: at(50)) { $1.rating = 4 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        try mac.replace(Self.there) { $0.replacingOccurrences(of: #""title": "one""#, with: #""title": "two""#) }
        let plan = try Self.plan(["path": "旅行/2.jpg", "folder": "京都"])

        let title = try await mac.without([Self.there, Self.here], canFetch: true) {
            try await mac.library.dryRun(of: plan).items.first?.before?.title
        }

        #expect(title == "one")
    }

    /// The core leaves the tag files as they are once it has made the same changes to them twice (RECORDS-43.2). A dry run
    /// makes none.
    @Test func countsNoChangeOfADryRun() async throws {
        var mac = try library()
        let phone = try mac.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["旅行/2.jpg"], at: at(50)) { $1.rating = 4 }
        try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
        let plan = try Self.plan(Self.toKyoto)

        for _ in 1...3 { _ = try await mac.library.dryRun(of: plan) }
        try mac.library.bringUpToDate()

        #expect(try values(of: "旅行/2.jpg", in: mac)?.rating == 4)
    }

    /// Only the tag file said that the photo is private, and it is gone. This device's last refresh knew that, and the list of
    /// another device, which has just come, does not name the photo.
    @Test func hidesWhatOnlyItsOwnLastListKnows() async throws {
        var mac = try library(restricting: ["私人|日記"])
        try mac.replace("大阪/4.jpg", with: Data("a private photo".utf8))
        try mac.replace(
            "大阪/_photocase.json", with: Data(#"{"records": [{"filename": "4.jpg", "tags": ["私人|日記"]}]}"#.utf8))
        let other = try mac.copy(to: root.appendingPathComponent("other"), as: DeviceFolder.phone)
        try FileManager.default.removeItem(at: other.folder.appendingPathComponent("大阪"))
        var phone = other.library
        try await phone.refresh()
        try await mac.library.refresh()
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent("大阪/_photocase.json"))
        try mac.replace(PhotoListCache.list, with: other.contents(PhotoListCache.list))
        let item: [String: any Sendable] = ["path": "大阪/4.jpg", "folder": "京都"]

        #expect(try await mac.library.dryRun(of: Self.plan(item)).items.first?.isRestricted == true)
        await #expect(throws: PlanError.self) {
            try await mac.library.organize(by: Self.plan(item.merging(["rating": 5]) { $1 }), at: at(200))
        }
        // It is hidden at its new place too, once this device has moved it there.
        try await mac.library.organize(by: Self.plan(item), at: at(210))
        let back = try Self.plan(["path": "京都/4.jpg", "folder": "大阪"])
        #expect(try await mac.library.dryRun(of: back).items.first?.isRestricted == true)
    }

    /// The `.xmp` file that has come can make the raw private, and the app leaves the whole item out (PHOTOLIST-6.3).
    @Test func hidesAnItemOfWhichOnePhotoWaitsForItsFile() async throws {
        let mac = try library(restricting: ["私人|日記"])
        try mac.replace("旅行/1.CR2", with: Data("a raw".utf8))
        let xmp = #"""
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="3"/></rdf:RDF></x:xmpmeta>
            """#
        try mac.replace("旅行/1.xmp", with: Data(xmp.utf8))
        let plan = try Self.plan(Self.toKyoto)

        let hidden = try await mac.without(["旅行/1.xmp"]) { try await mac.library.dryRun(of: plan).items.first }

        #expect(hidden?.isRestricted == true && hidden?.before == nil)
        #expect(try await mac.library.dryRun(of: plan).items.first?.isRestricted == false)
    }

    // MARK: - A conversion

    private struct Converter: VideoConverter {
        func codecs(of video: URL) -> VideoCodecs {
            VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: "aac")
        }
        func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) throws {
            let video = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("AcceptanceTests/Fixtures/utc.mp4")
            try FileManager.default.copyItem(at: video, to: copy)
        }
    }

    /// Another program made the original private, and the device does not see that. The copy would be public.
    @Test func givesACopyWhatTheDriveBrings() async throws {
        var mac = try library(restricting: ["私人|日記"])
        try mac.replace("旅行/6.mkv", with: Data("a video".utf8))
        try mac.library.change(["旅行/6.mkv"], at: at(30)) { $1.tags = ["地點|京都"] }
        try mac.library.bringUpToDate()
        let files = try mac.files

        await #expect(throws: LibraryError.self) {
            try await mac.without([Self.there]) {
                _ = try await mac.library.convert("旅行/6.mkv", with: Converter(), at: at(40))
            }
        }
        #expect(try mac.files == files && !mac.isThere("旅行/6.mp4"))

        try mac.replace(Self.there) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }
        let copy = try await mac.without([Self.there], canFetch: true) {
            try await mac.library.convert("旅行/6.mkv", with: Converter(), at: at(50))
        }
        #expect(try values(of: copy, in: mac)?.tags == ["私人|日記"])
    }
}

extension DeviceFolder {
    fileprivate func isThere(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
    }
}
