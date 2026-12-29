import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// To look into tens of thousands of files for what they carry takes minutes on a cloud drive. An app does it as it opens a
/// library, and does not do it again in the refresh that follows.
@Suite final class OpenedOnceTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let sidecar = "旅行/a.xmp"
    private let drive = AskedDrive()

    /// It is asked right before a file is opened.
    private final class AskedDrive: CloudDrive {
        let asked = Mutex<[String]>([])
        let missing = Mutex<Set<String>>([])
        func isDownloaded(_ file: URL) -> Bool {
            asked.withLock { $0.append(file.lastPathComponent) }
            return !missing.withLock { $0.contains(file.lastPathComponent) }
        }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private var times: Int { drive.asked.withLock { $0.count { $0 == "a.xmp" } } }

    private func write(_ text: String, to path: String) throws {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func xmp(_ source: String) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/" dc:source="\(source)"/></rdf:RDF></x:xmpmeta>
        """
    }

    @Test func opensAFileThatCarriesNothingOnlyOnceUntilItChanges() async throws {
        try write("no photo", to: "旅行/a.jpg")
        try write("no XMP", to: sidecar)
        var library = try Library.open(root, as: nil, cloudDrive: drive)
        _ = try library.bringUpToDateWithList()
        #expect(times == 1)

        // The app gives the refresh a copy.
        var copy = library
        _ = try await copy.refresh()
        #expect(times == 1)

        try write(xmp("here"), to: sidecar)
        let list = try await library.refresh().list
        #expect(times == 2)
        #expect(list.items.map(\.record) == [.values(RecordValues(source: "here"))])
    }

    /// What it holds by then comes before what the photo carries. A record made without it would keep it out for good.
    @Test func waitsForAnXMPFileThatChangedSinceItWasListed() async throws {
        let carried = Data("http://ns.adobe.com/xap/1.0/\0\(xmp("photo"))".utf8)
        let photo = Data([0xFF, 0xD8, 0xFF, 0xE1, UInt8((carried.count + 2) >> 8), UInt8((carried.count + 2) & 0xFF)])
        try write("no XMP", to: sidecar)
        try (photo + carried + [0xFF, 0xD9]).write(to: root.appendingPathComponent("旅行/a.jpg"))
        drive.missing.withLock { $0 = ["a.jpg"] }
        var library = try Library.open(root, as: nil, cloudDrive: drive)
        _ = try library.bringUpToDateWithList()

        // The drive has brought the photo, and another program writes the `.xmp` file once the refresh has listed it.
        drive.missing.withLock { $0 = [] }
        let (file, text) = (root.appendingPathComponent(sidecar), xmp("beside"))
        let list = try await library.refresh(progress: { progress in
            if progress.done == 0 { try? Data(text.utf8).write(to: file) }
        }).list
        #expect(list.items.map(\.record) == [.unreadable])
        let next = try await library.refresh().list
        #expect(next.items.map(\.record) == [.values(RecordValues(source: "beside"))])
    }

    /// Several are opened at the same time. One that was replaced since it was listed, or that cannot be read now, waits, and
    /// no other one gets what it holds.
    @Test func givesEachOfManyPhotosWhatItCarriesItself() async throws {
        let all = Dictionary(uniqueKeysWithValues: (0..<60).map { ("旅行/\($0).jpg", RecordValues(source: "\($0)")) })
        for number in 0..<60 {
            try write("no photo", to: "旅行/\(number).jpg")
            try write(xmp("\(number)"), to: "旅行/\(number).xmp")
        }
        let (replaced, locked) = (root.appendingPathComponent("旅行/7.xmp"), root.appendingPathComponent("旅行/8.xmp"))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        func records(_ list: PhotoList) -> [String: RecordValues] {
            let items = list.items.filter { $0.record.values != RecordValues() }
            return Dictionary(uniqueKeysWithValues: items.map { ($0.photo.path, $0.record.values) })
        }

        var library = try Library.open(root, as: nil, cloudDrive: drive)
        let text = xmp("another one")
        let first = try await library.refresh(progress: { progress in
            if progress.done == 0 { try? Data(text.utf8).write(to: replaced) }
        }).list
        #expect(first.items.count == 60)
        #expect(records(first) == all.filter { !["旅行/7.jpg", "旅行/8.jpg"].contains($0.key) })

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
        let next = try await library.refresh().list
        #expect(records(next) == all.merging(["旅行/7.jpg": RecordValues(source: "another one")]) { $1 })
    }

    /// What a photo carries is written down only once the library is up to date (PHOTOLIST-42.1).
    @Test func writesNothingBesideTheCacheBeforeTheUpdate() async throws {
        try write("no photo", to: "旅行/a.jpg")
        try write(xmp("here"), to: sidecar)
        let root = self.root
        let seen = Mutex<[[String]]>([])
        @Sendable func files() -> [String] {
            (FileManager.default.subpaths(atPath: root.path) ?? [])
                .filter { $0 != "_photocase" && !$0.hasPrefix("_photocase/cache") }.sorted()
        }
        let before = files()
        var library = try Library.open(root, as: nil, cloudDrive: drive)
        _ = try await library.refresh(early: { photos in
            if case .found = photos { return }
            seen.withLock { $0.append(files()) }
        })
        let found = seen.withLock { $0 }
        #expect(found == [before, before])
        #expect(files().contains("旅行/_photocase.json"))
    }
}
