import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct KnownFilesTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let stamp = FileStamp(size: 5, modified: 7)

    /// A cloud drive with nothing on this device.
    struct EmptyDevice: CloudDrive {
        func isDownloaded(_ file: URL) -> Bool { false }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
    }

    /// What is known of `丙/a.jpg` once it takes the place of `甲/a.jpg` and `乙/a.jpg`, whose thumbnails are given.
    func found(in drive: any CloudDrive, thumbnails: [Data]) throws -> KnownFiles.File? {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent(PhotoListCache.thumbnails)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (path, data) in zip(["甲", "乙"], thumbnails) {
            let name = Thumbnails.name(of: PhotoPath(folder: path, filename: "a.jpg"), stamp)
            try data.write(to: folder.appendingPathComponent(name))
        }
        let known = FileKnowledge(facts: FileFacts(width: 80, height: 60))
        let last = StoredPhotoList(
            folders: ["甲", "乙"].map {
                .init(
                    path: $0, files: [.init(name: "a.jpg", size: stamp.size, modified: stamp.modified, known: known)],
                    items: [.init(main: "a.jpg")])
            })
        let library = try Library.open(root, as: nil, cloudDrive: drive)
        return KnownFiles(["丙": ["a.jpg": stamp]], last: last, thumbnails: try Thumbnails(in: library))["丙/a.jpg"]
    }

    @Test func reusesWhatTwoFilesWithTheSameThumbnailHaveInCommon() throws {
        let file = try found(in: SystemCloudDrive(), thumbnails: [Data([1]), Data([1])])
        #expect(file?.known.facts?.width == 80)
        #expect(file?.origins.count == 2)
    }

    @Test func guessesNothingFromTwoFilesWithOtherThumbnails() throws {
        #expect(try found(in: SystemCloudDrive(), thumbnails: [Data([1]), Data([2])])?.known == FileKnowledge())
        #expect(try found(in: SystemCloudDrive(), thumbnails: [Data([1])])?.known == FileKnowledge())
    }

    /// To compare them would fetch them.
    @Test func guessesNothingFromThumbnailsThatAreNotDownloaded() throws {
        #expect(try found(in: EmptyDevice(), thumbnails: [Data([1]), Data([1])])?.known == FileKnowledge())
    }
}
