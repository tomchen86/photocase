import Foundation
import Testing

@testable import PhotocaseCore

/// Which name a photo had before the first run, where the logs of several devices have to say it.
@Suite struct FirstNamesTests {
    let mac = Device(id: "11111111-1111-4111-8111-111111111111", name: "MacBook")
    let phone = Device(id: "22222222-2222-4222-8222-222222222222", name: "iPhone")
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-names-\(UUID().uuidString)")

    /// The phone has only got the photo itself when it runs, so it takes the name from the first run for the first name.
    @Test(arguments: [false, true])
    func isTheOneFromBeforeARunThatTheNextDeviceHadNotHeardOf(isMovedInFinder: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let (one, other) = (base.appendingPathComponent("one"), base.appendingPathComponent("other"))
        for folder in [one, other] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var library = try Library.open(folder)
            var rules = library.rules
            (rules.renaming, rules.filenameRule) = (true, "{keywords}")
            try library.save(rules)
        }
        let modified = Date(timeIntervalSince1970: 1_798_000_000)
        func write(_ name: String, in folder: URL) throws {
            let file = folder.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("a photo".utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        }
        func run(_ path: String, _ keywords: String, in folder: URL, as device: Device) async throws {
            var library = try Library.open(folder, as: device)
            let plan = ["items": [["path": path, "keywords": keywords]]]
            let report = try await library.organize(by: JSONSerialization.data(withJSONObject: plan))
            #expect(report.run != nil && report.left == [])
        }

        try write("IMG_0001.jpg", in: one)
        try await run("IMG_0001.jpg", "海邊", in: one, as: mac)
        let between = isMovedInFinder ? "旅行/海邊.jpg" : "海邊.jpg"
        try write(between, in: other)
        try await run(between, "夕陽", in: other, as: phone)

        // The drive brings the log of the phone and what it did to the photo, and drops the tag file.
        let last = isMovedInFinder ? "旅行/夕陽.jpg" : "夕陽.jpg"
        try FileManager.default.removeItem(at: one.appendingPathComponent("海邊.jpg"))
        try FileManager.default.removeItem(at: one.appendingPathComponent(TagFile.name))
        try write(last, in: one)
        try FileManager.default.copyItem(
            at: other.appendingPathComponent("_photocase/logs/\(phone.id)"),
            to: one.appendingPathComponent("_photocase/logs/\(phone.id)"))
        var library = try Library.open(one, as: mac)
        try library.bringUpToDate()

        let place = PhotoPath(last)
        let tags = try TagFile(
            json: JSONObject(data: Data(contentsOf: one.appendingPathComponent(TagFile.path(in: place.folder)))))
        #expect(tags[place.filename]?.originalFilename == "IMG_0001.jpg")
    }

    /// A run renames a photo, and a change then gives it the name that an older library knew. The drive brings the tag file from
    /// before that back.
    @Test func isTheOneThatTheLastChangeGave() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-names-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        var mac = try DeviceFolder(base, DeviceFolder.mac, photos: ["旅行/IMG_0001.jpg"])
        var rules = mac.library.rules
        (rules.renaming, rules.filenameRule) = (true, "{keywords}")
        try mac.library.save(rules, at: at(0))
        let plan = Data(#"{"items": [{"path": "旅行/IMG_0001.jpg", "keywords": "海邊"}]}"#.utf8)
        #expect(try await mac.library.organize(by: plan, at: at(10), restricted: .everything).run != nil)
        let (photo, tagFile): (PhotoPath, String) = ("旅行/海邊.jpg", "旅行/_photocase.json")
        let older = try mac.contents(tagFile)
        #expect(String(decoding: older, as: UTF8.self).contains("IMG_0001.jpg"))
        try mac.library.change([photo], at: at(20), originalFilenames: [photo: "DSC_0005.jpg"]) { _, _ in }

        for _ in 1...2 {
            try mac.library.bringUpToDate()
            let tags = try TagFile(json: JSONObject(data: mac.contents(tagFile)))
            #expect(tags[photo.filename]?.originalFilename == "DSC_0005.jpg")
            try mac.replace(tagFile, with: older)
        }
    }
}
