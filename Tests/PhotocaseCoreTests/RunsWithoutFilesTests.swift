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

    /// A run that only rates a photo, and one that empties a folder whose tag file holds no record: no record goes elsewhere.
    @Test(arguments: [false, true])
    func writesNothingWithoutTheTagFileOfAFolderThatStaysOrGoes(isEmptied: Bool) async throws {
        var mac = try library()
        let file = isEmptied ? "大阪/_photocase.json" : Self.there
        if isEmptied {
            try mac.replace("大阪/5.jpg", with: Data("a new photo".utf8))
            try mac.replace(file, with: Data(#"{"records": []}"#.utf8))
            try mac.library.bringUpToDate()
        }
        let plan =
            try isEmptied
            ? Self.plan(["path": "大阪/5.jpg", "folder": "京都"]) : Self.plan(["path": "旅行/1.jpg", "rating": 5])
        let files = try mac.files

        await #expect(throws: LibraryError.self) {
            try await mac.without([file]) { _ = try await mac.library.organize(by: plan, at: at(200)) }
        }

        #expect(try mac.files == files && mac.isThere("大阪/5.jpg") == isEmptied)
        #expect(try await mac.library.organize(by: plan, at: at(200)).left == [])
        #expect(mac.isThere("大阪") == false)
    }

    /// The log of the iPhone has just come, so the library is read once to find out what changes, and once more for what the
    /// update writes. At each of these times the drive throws out the tag file of the photo, and cannot bring it back.
    @Test(arguments: [false, true]) func logsNothingWithoutAFileThatGoesWhileItLooks(isUndo: Bool) async throws {
        var start = try library()
        try start.replace("大阪/4.jpg", with: Data("another photo".utf8))
        try start.library.change(["大阪/4.jpg"], at: at(25)) { $1.rating = 1 }
        let work = try await Self.work(isUndo, in: &start)
        let phone = try start.copy(to: root.appendingPathComponent("phone"), as: DeviceFolder.phone)
        try phone.library.change(["大阪/4.jpg"], at: at(60)) { $1.rating = 4 }
        let file = isUndo ? Self.here : Self.there
        var times = 0
        while true {
            var mac = try start.copy(to: root.appendingPathComponent("mac-\(times)"), as: DeviceFolder.mac)
            mac.install = root.appendingPathComponent("install-\(times)")
            mac.library = try mac.open()
            try mac.library.bringUpToDate()
            try mac.replace(DeviceFolder.phone.log, with: phone.contents(DeviceFolder.phone.log))
            let (device, time) = (mac, times + 1)
            let isOut = Atomic(false)
            let isLogged = Atomic(false)
            @Sendable func allow(_ permissions: Int) throws {
                let path = device.folder.appendingPathComponent(file).path
                try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
            }
            mac.drive.whenAsked(for: file) { now in
                guard now == time, !isLogged.load(ordering: .relaxed) else { return }
                isOut.store(true, ordering: .relaxed)
                device.drive.throwOut([file])
                try allow(0o000)
            }

            let left = try? await work(&mac.library) { step in
                if step == .log { isLogged.store(true, ordering: .relaxed) }
            }

            try allow(0o644)
            guard isOut.load(ordering: .relaxed) else { break }
            times += 1
            #expect(left == nil && !isLogged.load(ordering: .relaxed), "time \(times)")
            #expect(mac.isThere("京都/1.jpg") == isUndo && mac.isThere("旅行/1.jpg") == !isUndo)
        }
        #expect(times > 1)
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
    /// moves. The drive brings them when the core asks for them, or just before a file is written, for somebody else.
    @Test(arguments: [false, true], [false, true])
    func writesFromNothingThatItRemembers(isUndo: Bool, comesBefore: Bool) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        let device = mac

        let left = try await work(&mac.library) { step in
            if comesBefore, case .writeTagFile = step { device.drive.throwOut([]) }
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

    /// Once the line is logged, or just before the photo moves, another program makes it private.
    @Test(arguments: [false, true], [false, true])
    func seesWhatBecameOfThePhotoItself(isUndo: Bool, isAtTheLastMoment: Bool) async throws {
        var mac = try library()
        let work = try await Self.work(isUndo, in: &mac)
        let device = mac
        let old = isUndo ? Self.here : Self.there
        let isDone = Mutex(false)

        let left = try await work(&mac.library) { step in
            let isMove = if case .move = step { true } else { false }
            guard isAtTheLastMoment ? isMove : step == .log else { return }
            // Later the photo goes back, and a second line takes back what the first one says of it.
            guard
                !isDone.withLock({ isDone in
                    defer { isDone = true }
                    return isDone
                })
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

    /// The undo of a run has moved a photo back, and the file beside it cannot move. By then the drive has brought the record of
    /// another photo to that place, and has thrown out the tag file of the folder that the undo took the photo from, and cannot
    /// bring that again. So nothing says that the photo cannot go there once more, and here it would get this record, or the next
    /// update would drop that.
    @Test(arguments: [false, true]) func leavesItsNewPlaceToARecordThatTheDriveBrings(statesPhoto: Bool) async throws {
        var mac = try library(restricting: ["私人|日記"])
        try mac.replace("旅行/1.xmp", with: Data("no XMP".utf8))
        let undo = try await Self.work(true, in: &mac)
        let sidecar = mac.folder.appendingPathComponent("京都/1.xmp").path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar) }
        let size = try #require(FileStamp(of: mac.folder.appendingPathComponent("京都/1.jpg"))).size + 1
        var other = StoredRecord(
            Record(filename: "1.jpg", size: size, values: RecordValues(tags: ["私人|日記"]), changed: at(100)))
        if statesPhoto {
            other.modified = 1_700_000_000
            other.stated.photo =
                PhotoIdentifier(place: "旅行/1.jpg", stamp: FileStamp(size: size, modified: 1_700_000_000)).text
        } else {
            other.record.size = nil
        }
        let (device, brought) = (mac, other)
        let there = mac.folder.appendingPathComponent(Self.there)
        let here = mac.folder.appendingPathComponent(Self.here)

        let left = try await undo(&mac.library) { step in
            guard step == .move("旅行/1.jpg", to: "京都/1.jpg") else { return }
            do {
                var tags = try TagFile(json: JSONObject(data: Data(contentsOf: there)))
                tags["1.jpg"] = brought
                try tags.write(to: there)
                try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: here.path)
            } catch { Issue.record(error) }
            device.drive.throwOut([Self.here])
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: here.path)
        mac.drive.throwOut([])
        #expect(left == 1)
        for _ in 1...2 {
            #expect(mac.isThere("京都/1.jpg") && !mac.isThere("旅行/1.jpg"))
            #expect(try values(of: "旅行/1.jpg", in: mac) == other.record.values)
            #expect(try values(of: "京都/1.jpg", in: mac)?.source == "one")
            try mac.library.bringUpToDate()
        }
    }

    /// A drive whose answer about the tag file of `旅行` depends on the number of the question.
    private final class AskedDrive: CloudDrive {
        let isThere: @Sendable (Int) -> Bool
        let asked = Mutex(0)

        init(_ isThere: @escaping @Sendable (Int) -> Bool) { self.isThere = isThere }

        func isDownloaded(_ file: URL) -> Bool {
            guard file.path.hasSuffix(RunsWithoutFilesTests.there) else { return true }
            return isThere(
                asked.withLock { asked in
                    asked += 1
                    return asked
                })
        }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
    }

    /// The record of another photo comes to the place that a photo has just left, and the drive throws the tag file out before
    /// the core has read it, whichever question it asks then, and can bring it again or not. The file beside the photo cannot
    /// move, and the photo does not go back there.
    @Test(arguments: [false, true]) func leavesItsOldPlaceToARecordThatTheDriveBrings(canFetch: Bool) async throws {
        let start = try library()
        try start.replace("旅行/1.xmp", with: Data("no XMP".utf8))
        let size = try #require(FileStamp(of: start.folder.appendingPathComponent("旅行/1.jpg"))).size
        var (moment, asked) = (0, 1)
        while moment < asked {
            moment += 1
            var mac = try start.copy(to: root.appendingPathComponent("mac-\(moment)"), as: DeviceFolder.mac)
            mac.install = root.appendingPathComponent("install-\(moment)")
            mac.library = try mac.open()
            try mac.library.bringUpToDate()
            let sidecar = mac.folder.appendingPathComponent("旅行/1.xmp").path
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar) }
            let url = mac.folder.appendingPathComponent(Self.there)
            let hasCome = Mutex(false)
            let drive = AskedDrive { [moment] time in !hasCome.withLock { $0 } || time < moment }
            var library = try Library.open(mac.folder, as: DeviceFolder.mac, cloudDrive: drive, keptIn: mac.install)

            let report = try await library.organize(by: Self.plan(Self.toKyoto), at: at(200)) { step in
                guard step == .move("京都/1.jpg", to: "旅行/1.jpg") else { return }
                do {
                    let time = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]
                    let old = try Data(contentsOf: url)
                    var tags = try TagFile(json: JSONObject(data: old))
                    var record = try #require(tags["1.jpg"])
                    let photo = try #require(record.stated.photo.flatMap(PhotoIdentifier.init))
                    record.record.size = size + 1
                    record.stated.photo =
                        PhotoIdentifier(
                            place: "旅行/1.jpg", stamp: FileStamp(size: size + 1, modified: photo.stamp.modified)
                        ).text
                    tags["1.jpg"] = record
                    try tags.write(to: url)
                    try #require(Data(contentsOf: url).count == old.count)
                    try FileManager.default.setAttributes(
                        [.modificationDate: time as Any, .posixPermissions: canFetch ? 0o644 : 0o000],
                        ofItemAtPath: url.path)
                } catch { Issue.record(error) }
                hasCome.withLock { $0 = true }
                drive.asked.withLock { $0 = 0 }
            }

            // Where the drive cannot bring it, only the first question is worth a look: one that is there can be read.
            if canFetch { asked = max(asked, drive.asked.withLock { $0 }) }
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
            #expect(report.left.count == 1 && hasCome.withLock { $0 })
            for _ in 1...2 {
                #expect(mac.isThere("京都/1.jpg") && !mac.isThere("旅行/1.jpg"), "question \(moment)")
                let record = try TagFile(json: JSONObject(data: Data(contentsOf: url)))["1.jpg"]
                #expect(record?.record.size == size + 1, "question \(moment)")
                #expect(try values(of: "京都/1.jpg", in: mac)?.source == "one", "question \(moment)")
                try mac.library.bringUpToDate()
            }
        }
        #expect(moment > 2 || !canFetch)
    }

    enum Brought: CaseIterable { case forTheRun, forAnItemThatIsLeft, forSomebodyElse }

    /// The drive brings the record of a photo that has not come yet into the tag file of a folder that a run empties: when the
    /// run is about to remove that, or before, since the run leaves an item that was to go there, or for somebody else.
    @Test(arguments: Brought.allCases) func removesNoTagFileByWhatItRemembers(_ brought: Brought) async throws {
        var mac = try library()
        let locked = mac.folder.appendingPathComponent("旅行/1.jpg").path
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked) }
        let tagFile = "大阪/_photocase.json"
        let record = #"{"records": [{"filename": "9.jpg", "tags": ["私人|日記"]}]}"#
        let empty = #"{"records": []"#
        let isAsLong = empty + String(repeating: " ", count: record.utf8.count - empty.utf8.count - 1) + "}"
        try mac.replace("大阪/5.jpg", with: Data("a new photo".utf8))
        try mac.replace(tagFile, with: Data(isAsLong.utf8))
        try mac.library.bringUpToDate()
        let device = mac
        let isLeft = brought == .forAnItemThatIsLeft
        if isLeft { try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked) }
        let isDone = Mutex(false)

        let report = try await mac.library.organize(
            by: Self.plan(
                ["path": "大阪/5.jpg", "folder": "京都"], ["path": "旅行/1.jpg", "folder": isLeft ? "大阪" : "京都"]),
            at: at(200),
            onStep: { step in
                if step == .removeFolder("大阪"), brought == .forSomebodyElse { device.drive.throwOut([]) }
                let wasDone = isDone.withLock { isDone in
                    defer { isDone = isDone || step == .log }
                    return isDone
                }
                guard step == .log, !wasDone else { return }
                device.drive.throwOut([tagFile])
                do { try device.replace(tagFile) { _ in record } } catch { Issue.record(error) }
            })

        #expect(report.left.count == (isLeft ? 1 : 0))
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

    /// The `.xmp` file that has come can make the raw private, and the app leaves the whole item out (PHOTOLIST-6.4).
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
        var meanwhile: @Sendable () throws -> Void = {}

        func codecs(of video: URL) -> VideoCodecs {
            VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: "aac")
        }
        func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) throws {
            let video = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("AcceptanceTests/Fixtures/utc.mp4")
            try FileManager.default.copyItem(at: video, to: copy)
            try meanwhile()
        }
    }

    /// Another program made the original private, and the device does not see that: it remembers another record of the video, or
    /// none. The copy would be public.
    @Test(arguments: [false, true]) func givesACopyWhatTheDriveBrings(hasRecord: Bool) async throws {
        var mac = try library(restricting: ["私人|日記"])
        try mac.replace("旅行/6.mkv", with: Data("a video".utf8))
        if hasRecord { try mac.library.change(["旅行/6.mkv"], at: at(30)) { $1.tags = ["地點|京都"] } }
        try mac.library.bringUpToDate()
        let text = String(decoding: try mac.contents(Self.there), as: UTF8.self)
        let end = try #require(text.range(of: "]", options: .backwards))
        let secret =
            hasRecord
            ? text.replacingOccurrences(of: "地點|京都", with: "私人|日記")
            : text.replacingCharacters(in: end, with: #", {"filename": "6.mkv", "tags": ["私人|日記"]}]"#)
        if !hasRecord {
            // As long as with the record.
            try mac.replace(Self.there) { $0 + String(repeating: " ", count: secret.utf8.count - $0.utf8.count) }
            try mac.library.bringUpToDate()
        }
        let files = try mac.files

        await #expect(throws: LibraryError.self) {
            try await mac.without([Self.there]) {
                _ = try await mac.library.convert("旅行/6.mkv", with: Converter(), at: at(40))
            }
        }
        #expect(try mac.files == files && !mac.isThere("旅行/6.mp4"))

        try mac.replace(Self.there) { _ in secret }
        let copy = try await mac.without([Self.there], canFetch: true) {
            try await mac.library.convert("旅行/6.mkv", with: Converter(), at: at(50))
        }
        #expect(try values(of: copy, in: mac)?.tags == ["私人|日記"])
    }

    /// The same while the converter works, and the drive brings the tag file by itself, whichever question the core asks then.
    @Test func givesACopyWhatTheDriveBringsByItself() async throws {
        let start = try library(restricting: ["私人|日記"])
        try start.replace("旅行/6.mkv", with: Data("a video".utf8))
        try start.library.change(["旅行/6.mkv"], at: at(30)) { $1.tags = ["地點|京都"] }
        var (moment, asked) = (0, 1)
        while moment < asked {
            moment += 1
            var mac = try start.copy(to: root.appendingPathComponent("mac-\(moment)"), as: DeviceFolder.mac)
            mac.install = root.appendingPathComponent("install-\(moment)")
            mac.library = try mac.open()
            try mac.library.bringUpToDate()
            let converter = Converter { [mac] in
                try mac.replace(Self.there) { $0.replacingOccurrences(of: "地點|京都", with: "私人|日記") }
            }
            let drive = AskedDrive { [moment] in $0 >= moment }
            var library = try Library.open(mac.folder, as: DeviceFolder.mac, cloudDrive: drive, keptIn: mac.install)

            let copy = try await library.convert("旅行/6.mkv", with: converter, at: at(50))

            asked = max(asked, drive.asked.withLock { $0 })
            #expect(try values(of: copy, in: mac)?.tags == ["私人|日記"], "question \(moment)")
        }
        #expect(moment > 3)
    }
}

extension DeviceFolder {
    fileprivate func isThere(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
    }
}
