import Foundation
import PhotocaseCore
import Testing

/// A file of the library that is not downloaded and that the cloud drive cannot fetch.
@Suite struct NotDownloadedFilesTests {
    static let tagFile = "旅行/_photocase.json"
    static let phoneLog = "_photocase/logs/\(iPhoneID)/2026-12-20.jsonl"
    static let template = templatesFolder + "/旅行.json"

    let folder: TestFolder
    let drive: TestCloudDrive

    /// A library with settings, a tag list, a template, two tag files, and a log of the iPhone.
    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("京都/IMG_0002.jpg", bytes: 800)
        var phone = try folder.library(as: iPhone)
        try phone.save(try makeTagList(tags: ["人物|家人"]))
        try phone.restrict(["私人"], at: at("08:00"))
        try phone.set("旅行/IMG_0001.jpg", at: at("08:10")) { $0.rating = 4 }
        try phone.set("京都/IMG_0002.jpg", at: at("08:20")) { $0.tags = ["人物|家人"] }
        try folder.write(#"{"x-author": "小明", "tagList": {"tags": ["待整理"]}, "rules": {}}"#, to: Self.template)
    }

    /// Runs `body` while a file is not downloaded and reading it fails.
    func withoutFetching(_ file: String, _ body: () throws -> Void) throws {
        drive.setNotDownloaded([file])
        defer { drive.setNotDownloaded([]) }
        try folder.withPermissions(0o000, on: file, body)
    }

    /// Expects `body` to report the file as not downloaded, with the error that the system gave.
    func expectNotDownloaded(
        _ file: String,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ body: () throws -> Void
    ) {
        do {
            try body()
            Issue.record("reported nothing", sourceLocation: sourceLocation)
        } catch LibraryError.notDownloaded(let reported, let system) {
            #expect(reported == file, sourceLocation: sourceLocation)
            #expect(
                [NSCocoaErrorDomain, NSPOSIXErrorDomain].contains(system?.domain ?? "none"),
                "not an error of the system: \(String(describing: system))", sourceLocation: sourceLocation)
        } catch {
            Issue.record("reported as \(error)", sourceLocation: sourceLocation)
        }
    }

    // MARK: - Reading

    @Test(arguments: [settingsFile, tagListFile])
    func LIBRARY_31_2_reportsAFileThatOpeningAFolderNeeds(file: String) throws {
        try withoutFetching(file) {
            expectNotDownloaded(file) { _ = try folder.library(in: drive) }
        }
        #expect(try folder.library(in: drive).rules.restrictedTags == ["私人"])
    }

    @Test func LIBRARY_31_2_reportsATagFileAndALogThatAreRead() throws {
        let library = try folder.library(in: drive)
        try withoutFetching(Self.tagFile) {
            expectNotDownloaded(Self.tagFile) { _ = try library.record(of: "旅行/IMG_0001.jpg") }
        }
        try withoutFetching(Self.phoneLog) {
            expectNotDownloaded(Self.phoneLog) { _ = try library.loggedChanges() }
        }
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 4))
        #expect(try library.loggedChanges().count == 3)
    }

    @Test func LIBRARY_31_2_reportsAFileThatIsDownloadedAsOneThatCannotBeRead() throws {
        let library = try folder.library(in: drive)
        try folder.withPermissions(0o000, on: Self.tagFile) {
            #expect(throws: LibraryError.unreadable(file: Self.tagFile)) {
                try library.record(of: "旅行/IMG_0001.jpg")
            }
        }
    }

    @Test func LIBRARY_31_2_readsEveryFileThatTheDriveFetches() throws {
        drive.setNotDownloaded([settingsFile, tagListFile, Self.template, Self.tagFile, Self.phoneLog])

        var library = try folder.library(in: drive)

        #expect(library.rules.restrictedTags == ["私人"])
        #expect(try library.template(named: "旅行").tagList.tags == ["待整理"])
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 4))
        #expect(try library.loggedChanges().count == 3)
        let report = try library.bringUpToDate()
        #expect(report == UpToDateReport())
    }

    // MARK: - Nothing is written

    @Test func LIBRARY_31_2_neitherReadsNorReplacesATemplate() throws {
        let library = try folder.library(in: drive)
        let files = folder.allFiles
        try withoutFetching(Self.template) {
            expectNotDownloaded(Self.template) { _ = try library.template(named: "旅行") }
            expectNotDownloaded(Self.template) { try library.saveAsTemplate(named: "旅行") }
        }
        #expect(folder.allFiles == files)
    }

    @Test(arguments: [NotDownloadedFilesTests.tagFile, NotDownloadedFilesTests.phoneLog])
    func LIBRARY_31_2_savesNoRenamedTag(file: String) throws {
        var library = try folder.library(in: drive)
        let files = folder.allFiles
        try withoutFetching(file) {
            expectNotDownloaded(file) {
                try library.editTagList(at: at("09:00")) { try $0.rename("人物|家人", to: "親人") }
            }
        }
        #expect(folder.allFiles == files)
        #expect(library.tagList.tags == ["人物|家人"])
    }

    @Test func LIBRARY_31_2_changesNoRecordWithoutOneOfTheLogs() throws {
        let library = try folder.library(as: macBook, in: drive)
        let files = folder.allFiles
        try withoutFetching(Self.phoneLog) {
            expectNotDownloaded(Self.phoneLog) {
                try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
            }
        }
        #expect(folder.allFiles == files)
    }

    @Test(arguments: [NotDownloadedFilesTests.tagFile, NotDownloadedFilesTests.phoneLog])
    func LIBRARY_31_2_bringsNothingUpToDate(file: String) throws {
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["朋友"]}]}"#, asVersion: "v1", of: tagListFile)
        var library = try folder.library(in: drive)
        let files = folder.allFiles
        try withoutFetching(file) {
            expectNotDownloaded(file) { try library.bringUpToDate() }
        }
        #expect(folder.allFiles == files)
        #expect(drive.versions(of: tagListFile) == ["v1"])
    }

    /// The settings and the tag list, once the library is open: a log holds a rating that the tag file lacks, and the
    /// drive keeps another version of the tag list, so there is something to write before either is needed.
    @Test(arguments: [settingsFile, tagListFile])
    func LIBRARY_31_2_bringsNothingUpToDateWithoutTheSettingsOrTheTagList(file: String) throws {
        drive.keep(#"{"categories": [{"name": "人物", "tags": ["朋友"]}]}"#, asVersion: "v1", of: tagListFile)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["rating": 4],
                            after: ["rating": 5])
                    ])
            ])
        var library = try folder.library(in: drive)
        let files = folder.allFiles
        try withoutFetching(file) {
            expectNotDownloaded(file) { try library.bringUpToDate() }
        }
        #expect(folder.allFiles == files)
        #expect(drive.versions(of: tagListFile) == ["v1"])
    }

    /// A listing, a dry run, a run, and the undo of one need every file of the library, whichever photo they are about.
    @Test(arguments: [settingsFile, tagListFile, NotDownloadedFilesTests.tagFile, NotDownloadedFilesTests.phoneLog])
    func LIBRARY_31_2_organizesNothing(file: String) async throws {
        let cache = try TestFolder()
        let first = try await folder.organize([["path": "京都/IMG_0002.jpg", "folder": "大阪"]], in: drive)
        let run = try #require(first.run)
        var library = try folder.library(in: drive)
        let next = plan([["path": "大阪/IMG_0002.jpg", "folder": "奈良"]])
        let state = folder.state

        for action in ["list", "dry run", "run", "undo"] {
            let error = await #expect(throws: LibraryError.self, "\(action)") {
                drive.setNotDownloaded([file])
                try folder.setRights(0o000, of: file)
                defer {
                    drive.setNotDownloaded([])
                    try? folder.setRights(0o644, of: file)
                }
                switch action {
                case "list": _ = try await library.list(.unfiled, previews: false, places: nil, cache: cache.url)
                case "dry run": _ = try await library.dryRun(of: next)
                case "run": _ = try await library.organize(by: next, at: at("10:30"))
                default: _ = try library.undo(run.id, at: at("11:00"), onStep: nil)
                }
            }
            guard case .notDownloaded(file, _?) = error else {
                Issue.record("\(action) reported \(String(describing: error))")
                continue
            }
        }
        #expect(folder.state == state)
    }

    // MARK: - A template holds nothing up

    @Test func LIBRARY_31_2_bringsTheRestUpToDateWithoutATemplate() throws {
        drive.keep(#"{"tagList": {"tags": ["精選"]}, "rules": {}}"#, asVersion: "v1", of: Self.template)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"), [],
                    restrictedTags: loggedRestricted(changed: at("09:00"), added: ["人物|家人"]))
            ])
        var library = try folder.library(in: drive)
        let template = try #require(folder.data(Self.template))

        try withoutFetching(Self.template) {
            let report = try library.bringUpToDate()
            #expect(report.unreadable == [Self.template])
        }

        try folder.expectRestricted(["私人", "人物|家人"], in: library)
        #expect(folder.data(Self.template) == template)
        #expect(drive.versions(of: Self.template) == ["v1"])
    }
}
