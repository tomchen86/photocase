import Foundation
import PhotocaseCore
import Testing

/// A tag that one device took off, or gave another name, while another device had not heard of it and changed the photo later.
@Suite struct TagsOfTwoDevicesTests {
    let folder: TestFolder
    let photo: PhotoPath = "匯入/IMG_0001.jpg"

    init() throws {
        folder = try TestFolder()
        try folder.setTags(["限制級", "地點|京都", "地點|大阪", "場景|夜景"])
        try folder.setRules { $0.restrictedTags = ["限制級"] }
        try folder.photo("匯入/IMG_0001.jpg", bytes: 1200, modified: at("07:00"))
    }

    /// Changes the photo on a device, in the folder that this device has.
    @discardableResult
    func change(
        _ device: Device, at time: String, in library: TestFolder? = nil, _ edit: (inout RecordValues) -> Void
    ) throws -> LoggedChange {
        try #require(try (library ?? folder).library(as: device).set(photo, at: at(time), edit))
    }

    /// Expects this record on either device, that it stays, and that no device logs anything for it.
    func expect(
        _ values: RecordValues, changed: String, in folder: TestFolder,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let lines = try [macBook, iPhone].map { try folder.logLines($0).count }
        for device in [macBook, iPhone, macBook] {
            try folder.bringUpToDate(as: device)
            let record = Record(filename: photo.filename, size: 1200, values: values, changed: at(changed))
            #expect(try folder.library().record(of: photo) == record, sourceLocation: sourceLocation)
        }
        #expect(try [macBook, iPhone].map { try folder.logLines($0).count } == lines, sourceLocation: sourceLocation)
    }

    // MARK: - Taken off

    /// A run of the iPhone moved the photo, and only the new tag file has come to the MacBook, so the photo has two records there
    /// when the tag is deleted from the tag list.
    @Test func RECORDS_21_3_givesADeletedTagBackToAPhotoWhoseNewTagFileCameFirst() async throws {
        try change(macBook, at: "08:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        try await phone.organize([["path": photo.path, "folder": "旅行"]], at: at("09:00"), as: iPhone)
        try folder.write(try #require(phone.text("旅行/_photocase.json")), to: "旅行/_photocase.json")
        var library = try folder.library(as: macBook)
        let line = try #require(try library.editTagList(at: at("10:00")) { try $0.delete("限制級") }.change)

        try folder.undo(line.id, at: at("11:00"))

        #expect(try folder.library().record(of: photo)?.values.tags == ["限制級"])
        try folder.move(photo.path, to: "旅行/IMG_0001.jpg")
        try folder.take(iPhone, from: phone, tagFilesIn: [])
        for device in [macBook, iPhone] {
            try folder.bringUpToDate(as: device)
            #expect(try folder.library().record(of: "旅行/IMG_0001.jpg")?.values.tags == ["限制級"])
        }
    }

    /// Each device undid the change that took the tag off, and had not heard of the other. So the photo has it from both undos.
    @Test(arguments: [0, 1]) func RECORDS_21_3_leavesATagThatAnotherUndoGaveBackToo(number: Int) throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let line = try change(macBook, at: "10:00") { $0.tags = [] }
        let phone = try folder.copyOfLibrary()
        let undos = [
            try folder.undo(line.id, at: at("11:00")).undo,
            try phone.undo(line.id, at: at("11:05"), as: iPhone).undo,
        ]
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        let report = try folder.undo(try #require(undos[number]).id, at: at("12:00"))

        #expect(report == UndoReport(undo: nil, left: [photo]))
        try expect(RecordValues(tags: ["限制級"]), changed: "11:05", in: folder)
    }

    @Test(arguments: ["限制級", "地點|京都"] as [TagPath], [true, false])
    func RECORDS_64_1_leavesATagOffThatAnotherDeviceOnlyFound(tag: TagPath, isUndo: Bool) throws {
        try change(macBook, at: "08:00") { $0.tags = ["場景|夜景"] }
        let given = try change(macBook, at: "09:00") { $0.tags.append(tag) }
        let phone = try folder.copyOfLibrary()
        if isUndo {
            #expect(try folder.undo(given.id, at: at("10:00")).left == [])
        } else {
            try change(macBook, at: "10:00") { $0.tags.removeAll { $0 == tag } }
        }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }
        try change(iPhone, at: "10:06", in: phone) { $0.title = "清水寺" }

        for folders in [["匯入"], []] {
            let folder = try folder.copyOfLibrary()
            try folder.take(iPhone, from: phone, tagFilesIn: folders)
            try expect(
                RecordValues(tags: ["場景|夜景"], title: "清水寺", rating: 4), changed: "10:06", in: folder)
        }
    }

    /// The MacBook takes the tag off by mistake, the iPhone rates the photo without having heard of it, and somebody undoes the
    /// first once both have synced.
    @Test(arguments: [macBook, iPhone], [["匯入"], []])
    func RECORDS_21_3_givesATagBackToAPhotoThatAnotherDeviceRatedMeanwhile(
        undoing device: Device, tagFilesIn folders: [String]
    ) throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級", "場景|夜景"] }
        let phone = try folder.copyOfLibrary()
        let mistake = try change(macBook, at: "10:00") { $0.tags = ["場景|夜景"] }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }
        try folder.take(iPhone, from: phone, tagFilesIn: folders)
        try expect(RecordValues(tags: ["場景|夜景"], rating: 4), changed: "10:05", in: folder)

        let report = try folder.undo(mistake.id, at: at("11:00"), as: device)

        #expect(report.left == [])
        #expect(try folder.library().values(of: photo)?.tags.contains("限制級") == true)
        try expect(RecordValues(tags: ["限制級", "場景|夜景"], rating: 4), changed: "11:00", in: folder)
    }

    /// The clock of the MacBook was ahead, so both changes get the millisecond after the time that they found.
    @Test func RECORDS_64_1_leavesATagOffWhereTwoChangesHaveOneTime() throws {
        try change(macBook, at: "20:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        try change(macBook, at: "10:00") { $0.tags = [] }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }

        for folders in [["匯入"], []] {
            let folder = try folder.copyOfLibrary()
            try folder.take(iPhone, from: phone, tagFilesIn: folders)
            try expect(RecordValues(rating: 4), changed: "20:00:00.001", in: folder)
        }
    }

    /// The record is from another program, or the photo carries the tag.
    @Test(arguments: ["08:00", nil])
    func RECORDS_64_1_leavesATagOffThatNoChangeGave(changed: String?) throws {
        try folder.writeTagFile(
            in: "匯入",
            [written("IMG_0001.jpg", size: 1200, changed: changed.map(at), ["tags": ["限制級", "場景|夜景"]])])
        let phone = try folder.copyOfLibrary()
        try change(macBook, at: "10:00") { $0.tags = ["場景|夜景"] }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: ["場景|夜景"], rating: 4), changed: "10:05", in: folder)
    }

    // MARK: - In the tag list

    enum Edit: CaseIterable {
        case rename, move, merge, delete

        /// What the tag list does with `限制級`, and the tag that takes its place.
        func make(_ list: inout TagList) throws {
            switch self {
            case .rename: try list.rename("限制級", to: "成人")
            case .move: try list.move("限制級", to: "場景")
            case .merge: try list.merge("限制級", into: "地點|大阪")
            case .delete: try list.delete("限制級")
            }
        }

        var tag: TagPath? {
            switch self {
            case .rename: "成人"
            case .move: "場景|限制級"
            case .merge: "地點|大阪"
            case .delete: nil
            }
        }
    }

    @Test(arguments: Edit.allCases, [true, false])
    func RECORDS_64_1_leavesTheOldNameOfATagOff(edit: Edit, bringsTagFile: Bool) throws {
        try change(macBook, at: "09:00") { $0.tags = ["地點|京都", "限制級"] }
        let phone = try folder.copyOfLibrary()
        var library = try folder.library()
        try library.editTagList(at: at("10:00")) { try edit.make(&$0) }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }

        try folder.take(iPhone, from: phone, tagFilesIn: bringsTagFile ? ["匯入"] : [])

        try expect(
            RecordValues(tags: ["地點|京都", edit.tag].compactMap(\.self), rating: 4), changed: "10:05", in: folder)
        // What is private stays so, under either name.
        if let tag = edit.tag {
            #expect(try folder.library().rules.restrictedTags.contains(tag))
            #expect(try folder.library().rules.restrictedTags.contains("限制級"))
        }
        #expect(try !folder.library().tagList.tags.contains("限制級"))
    }

    // MARK: - What stays

    /// Each of the two devices gave the photo the tag. One of them took back what it had given itself.
    @Test(arguments: [true, false])
    func RECORDS_64_1_keepsATagThatAnotherDeviceGaveToo(isUndo: Bool) throws {
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:50", in: phone) { $0.tags = ["限制級"] }
        let given = try change(macBook, at: "09:55") { $0.tags = ["限制級"] }
        if isUndo {
            try folder.undo(given.id, at: at("10:05"))
        } else {
            try change(macBook, at: "10:05") { $0.tags = [] }
        }
        try change(iPhone, at: "10:10", in: phone) { $0.rating = 4 }

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: ["限制級"], rating: 4), changed: "10:10", in: folder)
    }

    /// The MacBook took the tag off, and undid that or gave the photo the tag again.
    @Test(arguments: [true, false])
    func RECORDS_64_1_keepsATagThatTheDeviceGaveBack(isUndo: Bool) throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        let taken = try change(macBook, at: "10:00") { $0.tags = [] }
        let first = try folder.copyOfLibrary()
        if isUndo {
            try folder.undo(taken.id, at: at("10:02"))
        } else {
            try change(macBook, at: "10:02") { $0.tags = ["限制級"] }
        }
        try change(iPhone, at: "10:05", in: phone) { $0.rating = 4 }

        // The iPhone hears of the first alone, and then of the rest.
        try phone.take(macBook, from: first)
        try phone.bringUpToDate(as: iPhone)
        try phone.take(macBook, from: folder)
        try expect(RecordValues(tags: ["限制級"], rating: 4), changed: "10:05", in: phone)

        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(RecordValues(tags: ["限制級"], rating: 4), changed: "10:05", in: folder)
    }

    /// The tag that the photo got back is taken out of the tag file by hand. The line that once took it off says nothing of that.
    @Test(arguments: [true, false])
    func RECORDS_64_1_leavesATagOutThatSomebodyTookOutOfTheTagFile(isUndo: Bool) throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let taken = try change(macBook, at: "10:00") { $0.tags = [] }
        if isUndo {
            try folder.undo(taken.id, at: at("10:02"))
        } else {
            try change(macBook, at: "10:02") { $0.tags = ["限制級"] }
        }
        try change(macBook, at: "10:05") { $0.rating = 4 }
        var record = try #require(folder.writtenRecord(photo))
        #expect(record["tags"] as? [String] == ["限制級"])
        record["tags"] = [String]()

        try folder.writeTagFile(in: "匯入", [record])

        try expect(RecordValues(rating: 4), changed: "10:05", in: folder)
    }

    /// Both devices took the tag off, and the iPhone thought better of it once it had heard of the MacBook.
    @Test func RECORDS_64_1_keepsATagThatAnUndoGaveBack() throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        try change(macBook, at: "10:00") { $0.tags = [] }
        let taken = try change(iPhone, at: "10:05", in: phone) { $0.tags = [] }
        try phone.take(macBook, from: folder)
        #expect(try phone.undo(taken.id, at: at("10:20"), as: iPhone).left == [])
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])
        try expect(RecordValues(tags: ["限制級"]), changed: "10:20", in: folder)

        try change(macBook, at: "11:00") { $0.rating = 4 }
        try expect(RecordValues(tags: ["限制級"], rating: 4), changed: "11:00", in: folder)

        // Who takes it off now takes it off for good.
        let before = try folder.copyOfLibrary()
        try change(macBook, at: "11:30") { $0.tags = [] }
        try change(iPhone, at: "11:35", in: before) { $0.title = "清水寺" }
        try folder.take(iPhone, from: before, tagFilesIn: ["匯入"])
        try expect(RecordValues(title: "清水寺", rating: 4), changed: "11:35", in: folder)
    }

    /// The iPhone gave the tag back, which the MacBook had not heard of when it changed the photo. The drive brings the tag file that
    /// says so before the log. With a title, the two had changed the photo once before without having heard of each other.
    @Test(arguments: ["", "清水寺"])
    func RECORDS_64_1_keepsATagWhoseLogIsStillOnItsWay(title: String) throws {
        if !title.isEmpty {
            let phone = try folder.copyOfLibrary()
            try change(macBook, at: "08:00") { $0.title = title }
            try change(iPhone, at: "08:05", in: phone) { $0.title = title }
            try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])
        }
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        try change(iPhone, at: "09:30", in: phone) { $0.tags = [] }
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])
        try expect(RecordValues(title: title), changed: "09:30", in: folder)
        try change(iPhone, at: "10:00", in: phone) { $0.tags = ["限制級"] }
        try change(macBook, at: "10:05") { $0.rating = 4 }
        try phone.take(macBook, from: folder)
        try phone.bringUpToDate(as: iPhone)

        try folder.write(try #require(phone.text("匯入/_photocase.json")), to: "匯入/_photocase.json")
        try expect(RecordValues(tags: ["限制級"], title: title, rating: 4), changed: "10:05", in: folder)

        try folder.take(iPhone, from: phone)
        try expect(RecordValues(tags: ["限制級"], title: title, rating: 4), changed: "10:05", in: folder)
    }

    /// Another program wrote the tag into the tag file after a change had taken it off, with a time of its own or with the one that
    /// was there. The iPhone, which changes the photo last, has heard of neither.
    @Test(arguments: ["11:00", "10:30"])
    func RECORDS_64_1_keepsATagThatAnotherProgramGaveBack(changed: String) throws {
        try change(macBook, at: "09:00") { $0.tags = ["限制級"] }
        let phone = try folder.copyOfLibrary()
        try change(macBook, at: "10:00") { $0.tags = [] }
        try change(macBook, at: "10:30") { $0.rating = 4 }
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0001.jpg", size: 1200, changed: at(changed), ["tags": ["限制級"], "rating": 4])])
        try expect(RecordValues(tags: ["限制級"], rating: 4), changed: changed, in: folder)

        try change(macBook, at: "12:00") { $0.title = "清水寺" }

        try expect(RecordValues(tags: ["限制級"], title: "清水寺", rating: 4), changed: "12:00", in: folder)

        try change(iPhone, at: "12:05", in: phone) { $0.description = "京都" }
        try folder.take(iPhone, from: phone, tagFilesIn: ["匯入"])

        try expect(
            RecordValues(tags: ["限制級"], title: "清水寺", description: "京都", rating: 4), changed: "12:05", in: folder)
    }
}
