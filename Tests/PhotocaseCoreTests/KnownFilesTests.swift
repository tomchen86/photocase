import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct KnownFilesTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let stamp = FileStamp(size: 5, modified: 7)

    /// The thumbnails of a library that has none.
    func noThumbnails() throws -> Thumbnails {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return try Thumbnails(in: Library.open(root))
    }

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
        let files = KnownFiles(["丙": ["a.jpg": stamp]], last: last, thumbnails: try Thumbnails(in: library)) { _ in
            false
        }
        return files["丙/a.jpg"]
    }

    @Test func reusesWhatTwoFilesWithTheSameThumbnailHaveInCommon() throws {
        let file = try found(in: SystemCloudDrive(), thumbnails: [Data([1]), Data([1])])
        #expect(file?.known.facts?.width == 80)
        #expect(file?.origin?.isGone == true)
    }

    /// The list keeps the photo of a folder that lists nothing, so its thumbnail is not to be moved.
    @Test func leavesAFolderThatListsNothingItsThumbnail() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let last = list(["甲"], files: ["a.jpg"], main: "a.jpg", known: FileKnowledge())
        let thumbnails = try noThumbnails()
        for isUnlisted in [false, true] {
            let files = KnownFiles(["乙": ["a.jpg": stamp]], last: last, thumbnails: thumbnails) { _ in isUnlisted }
            #expect(files["乙/a.jpg"]?.origin?.photo == "甲/a.jpg")
            #expect(files["乙/a.jpg"]?.origin?.isShared == isUnlisted)
        }
    }

    @Test func guessesNothingFromTwoFilesWithOtherThumbnails() throws {
        #expect(try found(in: SystemCloudDrive(), thumbnails: [Data([1]), Data([2])])?.known == FileKnowledge())
        #expect(try found(in: SystemCloudDrive(), thumbnails: [Data([1])])?.known == FileKnowledge())
    }

    /// Every folder has the same cover, and the folder with all of them is renamed.
    @Test func givesEachOfManyFilesThatAreTheSameAPlaceOfItsOwn() throws {
        let known = FileKnowledge(facts: FileFacts(width: 80, height: 60))
        let last = list((0..<500).map { "舊/\($0)" }, files: ["a.jpg"], main: "a.jpg", known: known)
        func origins(_ folders: [String]) throws -> [KnownFiles.Origin] {
            let listing = Dictionary(uniqueKeysWithValues: folders.map { ($0, ["a.jpg": stamp]) })
            let files = KnownFiles(listing, last: last, thumbnails: try noThumbnails()) { _ in false }
            return folders.filter { $0.hasPrefix("新") }.compactMap {
                files[PhotoPath(folder: $0, filename: "a.jpg")]?.origin
            }
        }
        let new = (0..<500).map { "新/\($0)" }
        let moved = try origins(new)
        #expect(Set(moved.map(\.photo)).count == 500)
        #expect(moved.allSatisfy { $0.isGone && !$0.isShared })
        // More files than places: two of them share one.
        let more = try origins(new + ["新/500"])
        #expect(more.count == 501)
        #expect(more.filter(\.isShared).count == 501)
        // One of the old ones is still there, for the two that have no place of their own.
        let copied = try origins(new + ["新/500", "舊/7"])
        #expect(copied.filter { !$0.isGone }.map(\.photo) == ["舊/7/a.jpg", "舊/7/a.jpg"])
        #expect(copied.allSatisfy { !$0.isShared })
    }

    /// A list with an item of these files in each of the folders.
    func list(_ folders: [String], files: [String], main: String, known: FileKnowledge? = nil) -> StoredPhotoList {
        StoredPhotoList(
            folders: folders.map {
                .init(
                    path: $0,
                    files: files.map { .init(name: $0, size: stamp.size, modified: stamp.modified, known: known) },
                    items: [.init(main: main, others: files.filter { $0 != main })])
            })
    }

    @Test func keepsTheMainFileOfAnItemThatWasMovedAsAWhole() throws {
        let names = ["a.m4v", "a.mp4", "a.txt"]
        let last = list(["甲"], files: names, main: "a.mp4")
        func main(_ listing: [String: [String]]) throws -> String? {
            let files = KnownFiles(
                listing.mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0, stamp) }) }, last: last,
                thumbnails: try noThumbnails()
            ) { _ in false }
            let item = try #require(ItemFiles.items(in: "乙", names: listing["乙"] ?? []).first)
            #expect(item.candidates == ["a.m4v", "a.mp4"])
            return files.lastMain(of: item)
        }
        #expect(try main(["乙": names]) == "a.mp4")
        // One of its files stayed behind, or did not come from there.
        #expect(try main(["甲": ["a.txt"], "乙": ["a.m4v", "a.mp4"]]) == nil)
        #expect(try main(["乙": names + ["a.srt"]]) == nil)
        // A copy is another item.
        #expect(try main(["甲": names, "乙": names]) == nil)
    }

    /// To compare them would fetch them.
    @Test func guessesNothingFromThumbnailsThatAreNotDownloaded() throws {
        #expect(try found(in: EmptyDevice(), thumbnails: [Data([1]), Data([1])])?.known == FileKnowledge())
    }
}
