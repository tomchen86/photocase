import Foundation
import Testing

@testable import PhotocaseCore

/// What becomes of the mark of a set, and of what a tag file holds beside it, where something goes wrong or other programs write.
@Suite final class SetMarksTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("sets-\(UUID().uuidString)")
    private static let folders = ["漫畫/一", "漫畫/二", "漫畫/三"]

    deinit { try? FileManager.default.removeItem(at: root) }

    private func library() throws -> DeviceFolder {
        try DeviceFolder(
            root.appendingPathComponent("mac"), DeviceFolder.mac,
            photos: Self.folders.map { PhotoPath(folder: $0, filename: "1.jpg") })
    }

    private func mark(of folder: String, in mac: DeviceFolder) throws -> SetMark? {
        try TagFile(json: JSONObject(data: mac.contents("\(folder)/\(TagFile.name)"))).mark
    }

    private func sets(of mac: inout DeviceFolder) async throws -> Set<String> {
        try await mac.library.refresh().list.sets
    }

    /// A later version says more of a set, such as which photo lies on top.
    @Test func keepsWhatElseAMarkSays() throws {
        var mac = try library()
        let (folder, file) = (Self.folders[0], "\(Self.folders[0])/\(TagFile.name)")
        try mac.library.mark([folder], asSets: true, at: at(0))
        let written = String(decoding: try mac.contents(file), as: UTF8.self)
        try mac.replace(file, with: Data(written.replacing(/"is": ?true/, with: #""is": true, "cover": "3.jpg""#).utf8))

        let line = try #require(try mac.library.mark([folder], asSets: false, at: at(1)))
        let ended = try mark(of: folder, in: mac)
        let undo = try mac.library.undo(line.id, at: at(2)).undo

        #expect(ended?.isSet == false && ended?.json["cover"] == .string("3.jpg"))
        #expect(undo?.sets.first?.mark.json["cover"] == .string("3.jpg"))
        let last = try mark(of: folder, in: mac)
        #expect(last?.isSet == true && last?.json["cover"] == .string("3.jpg"))
    }

    /// The log has them all, so that the next update writes what is missing, and the list goes by the log until then.
    @Test func marksTheOthersWhereOneTagFileCannotBeWritten() async throws {
        var mac = try library()
        let (locked, others) = (Self.folders[1], [Self.folders[0], Self.folders[2]])
        try mac.library.change(Self.folders.map { PhotoPath(folder: $0, filename: "1.jpg") }, at: at(0)) {
            $1.title = "頁"
        }

        try mac.lock("\(locked)/\(TagFile.name)") {
            #expect(throws: (any Error).self) { try mac.library.mark(Self.folders, asSets: true, at: at(1)) }
        }

        #expect(try others.allSatisfy { try mark(of: $0, in: mac)?.isSet == true })
        #expect(try mark(of: locked, in: mac) == nil)
        #expect(try mac.library.loggedChanges().last?.sets.map(\.folder) == Self.folders)
        #expect(try await sets(of: &mac) == Set(Self.folders))
        #expect(try mark(of: locked, in: mac)?.isSet == true)
        let titles = try Self.folders.map {
            try mac.library.record(of: PhotoPath(folder: $0, filename: "1.jpg"))?.values.title
        }
        #expect(titles == ["頁", "頁", "頁"])
    }

    /// Another program writes a tag file between the moment when it is read and that when the mark comes into it. Of what both
    /// say of the folder, the last counts.
    @Test(arguments: [nil, false, true]) func losesNothingThatIsWrittenMeanwhile(later: Bool?) throws {
        var mac = try library()
        let (photo, folder) = (PhotoPath(folder: Self.folders[0], filename: "1.jpg"), Self.folders[0])
        try mac.library.change([photo], at: at(0)) { ($1.title, $1.tags) = ("舊", ["地點|京都"]) }
        let (now, other) = (try PhotoFolders(in: mac.library), mac.library)
        let mark = SetMark(true, of: folder, after: nil, at: at(5))

        let unsaved = try now.write([folder: mark], in: mac.library) { _ in
            do {
                try other.change([photo], at: at(4)) { ($1.title, $1.tags, $1.rating) = ("新", [], 5) }
                if let later {
                    try other.mark([folder], asSets: true, at: at(later ? 6 : 1))
                    try other.mark([folder], asSets: false, at: at(later ? 7 : 2))
                }
            } catch { Issue.record(error) }
        }

        #expect(unsaved.isEmpty)
        #expect(try mac.library.record(of: photo)?.values == RecordValues(title: "新", rating: 5))
        #expect(try self.mark(of: folder, in: mac)?.isSet == (later != true))
    }

    /// A drive puts the old tag file back each time. The mark is not written for ever, and the folder is a set all the same.
    @Test func leavesATagFileThatADrivePutsBack() async throws {
        var mac = try library()
        let (folder, file) = (Self.folders[0], "\(Self.folders[0])/\(TagFile.name)")
        try mac.library.mark([folder], asSets: true, at: at(0))
        let old = Data(#"{"records": []}"#.utf8)
        var written: [Bool] = []
        for _ in 1...4 {
            try mac.replace(file, with: old)
            #expect(try await sets(of: &mac) == [folder])
            written.append(try mac.contents(file) != old)
        }
        #expect(written == [true, false, false, false] || written == [true, true, false, false])

        // What a person says next is written.
        try mac.library.mark([folder], asSets: false, at: at(9))
        #expect(try mark(of: folder, in: mac)?.isSet == false)
        #expect(try await sets(of: &mac) == [])
    }

    /// The tag file that had the only word of a private tag is gone, such as while a drive replaces it. The mark begins a new
    /// one without a record of the photo, which says nothing of the photo: its record stays unknown, and comes back with the
    /// old file, whether the drive puts that over the new one or keeps both.
    @Test(arguments: [false, true]) func isNoWordAboutAPhotoWhoseRecordIsLost(keepsBoth: Bool) async throws {
        var mac = try library()
        let (folder, file) = (Self.folders[0], "\(Self.folders[0])/\(TagFile.name)")
        let old = Data(#"{"records": [{"filename": "1.jpg", "tags": ["分級|限制級"], "title": "頁"}]}"#.utf8)
        func record() async throws -> ItemRecord? {
            let list = try await mac.library.refresh().list
            #expect(list.sets == [folder])
            return list.items.first { $0.photo.folder == folder }?.record
        }
        try mac.restrict(["分級|限制級"], at: 0)
        try mac.replace(file, with: old)
        _ = try await mac.library.refresh()
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(file))

        try mac.library.mark([folder], asSets: true, at: at(1))

        #expect(try await record() == .unreadable)
        #expect(try await record() == .unreadable)
        if keepsBoth {
            mac.drive.keep(old, of: "\(PhotoPath(folder).filename)/\(TagFile.name)")
        } else {
            try mac.replace(file, with: old)
        }
        #expect(try await record() == .values(RecordValues(tags: ["分級|限制級"], title: "頁")))
        #expect(try mark(of: folder, in: mac)?.isSet == true)
    }

    /// As the app does it, which has shown the folders a moment ago.
    @Test func leavesOutWhatCannotBeASet() throws {
        var mac = try library()
        try FileManager.default.removeItem(at: mac.folder.appendingPathComponent(Self.folders[1]))

        let marked = try mac.library.markThose(of: Self.folders, asSets: true, at: at(0))

        #expect(marked.gone == [Self.folders[1]] && marked.unsaved.isEmpty)
        #expect(marked.change?.sets.map(\.folder) == [Self.folders[0], Self.folders[2]])
        // Of folders that a log speaks of already, only the tag files are written, with what was said last.
        try mac.replace("\(Self.folders[0])/\(TagFile.name)", with: Data(#"{"records": []}"#.utf8))
        let again = try mac.library.markThose(of: Self.folders, asSets: nil, at: at(1))
        #expect(again.change == nil && again.unsaved.isEmpty)
        #expect(try mark(of: Self.folders[0], in: mac)?.isSet == true)
        #expect(try mac.library.loggedChanges().count == 1)
    }

    @Test func aRunThatLeavesAPhotoBehindEndsNoSet() async throws {
        var mac = try DeviceFolder(
            root.appendingPathComponent("run"), DeviceFolder.mac, photos: ["漫畫/一/1.jpg", "漫畫/一/2.jpg"])
        try mac.library.mark(["漫畫/一"], asSets: true, at: at(0))
        let plan = Data(#"{"items": [{"path": "漫畫/一/1.jpg", "folder": "書/一"}]}"#.utf8)

        let report = try await mac.library.organize(by: plan, at: at(1))

        #expect(report.newSets == [] && report.run?.sets == [])
        #expect(try await sets(of: &mac) == ["漫畫/一"])
    }
}
