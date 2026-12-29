import CoreMedia
import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct StoredPhotoListTests {
    /// A list with one video, of which this is known.
    func list(_ name: String, _ known: FileKnowledge?) -> StoredPhotoList {
        StoredPhotoList(folders: [
            .init(
                path: "旅行", files: [.init(name: name, size: 5, modified: 7, known: known)],
                items: [.init(main: name)])
        ])
    }

    func video(codec: FourCharCode, atoms: [String: Data] = [:]) throws -> VideoCoding {
        var description: CMFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: codec, width: 64, height: 48,
            extensions: [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: atoms] as CFDictionary,
            formatDescriptionOut: &description)
        return VideoCoding(try #require(description))
    }

    @Test func readsWhatItWrites() throws {
        let coding = try video(codec: 0x6176_6331, atoms: ["avcC": Data([1, 2]), "btrt": Data([3])])
        #expect(coding.codec == "avc1")
        #expect(coding.settings == ["avcC": [Data([1, 2])]])
        var known = FileKnowledge(facts: FileFacts(width: 64, height: 48, duration: 1.5, coding: coding))
        known.take(LocalTime(year: 2026, month: 8, day: 14, hour: 23, minute: 30, second: 5), isStated: true)
        let list = list("a.mp4", known)
        #expect(try StoredPhotoList(data: try list.data()) == list)
    }

    /// A photo with nothing but a heart has no record in the list, here as for a version that does not know of hearts: nobody
    /// has said what else it carries.
    @Test func keepsAHeartBesideTheRecord() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photocase-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var mac = try DeviceFolder(folder, DeviceFolder.mac, photos: ["1.jpg", "2.jpg", "3.jpg"])
        try mac.library.change(["1.jpg", "2.jpg"], at: at(0)) { photo, values in
            values.isFavorite = true
            if photo == "2.jpg" { values.rating = 4 }
        }
        _ = try await mac.library.refresh()

        let list = try StoredPhotoList(data: mac.contents(PhotoListCache.list))
        let items = list.folders.flatMap(\.items)
        #expect(items.map { $0.record == nil } == [true, false, true])
        #expect(items.map(\.favorite) == [true, true, nil])
        let records = PhotoList(list).items.map(\.record)
        #expect(
            records == [
                .values(RecordValues(favorite: true)), .values(RecordValues(rating: 4, favorite: true)), .none,
            ])
    }

    /// The same list gives another answer on a device whose system has the support.
    @Test func leavesTheAnswerOfThisDeviceToThisDevice() throws {
        // Another device read this one.
        let known = FileKnowledge(facts: FileFacts(width: 64, height: 48, duration: 1.5))
        let matroska = try #require(PhotoList(list("a.mkv", known)).items.first)
        #expect(matroska.contents == .read)
        #expect(matroska.width == 64)
        #expect(matroska.playback == .unsupportedFormat)
        #expect(PhotoList(list("a.mp4", known)).items.first?.playback == .plays)

        let unknown = FileKnowledge(facts: FileFacts(coding: try video(codec: 0x7A7A_7A7A)))
        #expect(PhotoList(list("a.mp4", unknown)).items.first?.playback == .unsupportedCodec("zzzz"))
        // Motion JPEG needs nothing but its name.
        var garbled = FileKnowledge(facts: FileFacts(coding: try video(codec: 0x6A70_6567)))
        #expect(PhotoList(list("a.mov", garbled)).items.first?.playback == .plays)
        garbled.hasNoThumbnail = true
        #expect(PhotoList(list("a.mov", garbled)).items.first?.playback == .damaged)
        // Another device had a decoder for this one, and got no picture from it.
        var garbledElsewhere = unknown
        garbledElsewhere.hasNoThumbnail = true
        #expect(PhotoList(list("a.mp4", garbledElsewhere)).items.first?.playback == .damaged)
    }

    /// Where the system does not support the format, the file has a date without having been read.
    @Test func givesNoDateOfAPendingVideo() throws {
        var known = FileKnowledge()
        known.take(LocalTime(year: 2026, month: 8, day: 14, hour: 23, minute: 30, second: 5), isStated: false)
        #expect(PhotoList(list("a.mkv", known)).items.first?.taken?.source == .file)
        let pending = try #require(PhotoList(list("a.mp4", known)).items.first)
        #expect(pending.contents == .pending)
        #expect(pending.taken == nil)
        #expect(pending.playback == nil)
    }

    @Test(arguments: [
        #"{"folders":[{"path":"旅行","files":[],"items":[{"main":"a.jpg"}]}]}"#,
        #"{"folders":[{"path":"旅行","files":[{"name":"a.txt","size":1,"modified":1}],"items":[{"main":"a.txt"}]}]}"#,
        #"{"folders":[{"path":"../b","files":[],"items":[]}]}"#,
        #"{"folders":[{"path":"b","files":[],"items":[]},{"path":"b","files":[],"items":[]}]}"#,
        #"{"folders":[{"path":"","files":[{"name":"a.jpg","size":1,"modified":1,"known":{"taken":"soon"}}],"items":[]}]}"#,
        #"{"folders":[{"path":"","files":[{"name":"a.jpg","size":1,"modified":1}],"items":[{"main":"a.jpg","record":{"rating":92234}}]}]}"#,
    ])
    func refusesAListThatCannotBeRight(text: String) {
        #expect(throws: (any Error).self) { try StoredPhotoList(data: Data(text.utf8)) }
    }
}
