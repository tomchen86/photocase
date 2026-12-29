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
        func isDownloaded(_ file: URL) -> Bool {
            asked.withLock { $0.append(file.lastPathComponent) }
            return true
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

        try write(
            """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/" dc:source="here"/></rdf:RDF></x:xmpmeta>
            """, to: sidecar)
        let list = try await library.refresh().list
        #expect(times == 2)
        #expect(list.items.map(\.record) == [.values(RecordValues(source: "here"))])
    }
}
