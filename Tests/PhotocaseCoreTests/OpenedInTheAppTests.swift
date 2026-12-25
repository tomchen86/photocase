import Foundation
import Testing

@testable import PhotocaseCore

/// What the app asks of a library that it opened, where files of it are not there.
@Suite struct OpenedInTheAppTests {
    let folder: URL
    let settings: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-core-test-\(UUID().uuidString)", isDirectory: true)
        settings = folder.appendingPathComponent(Library.settingsFile)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A library with `旅行/a.png`, which is damaged, and with 私人 restricted in the log and the settings.
    private func makeLibrary() throws -> Library {
        let photo = folder.appendingPathComponent("旅行/a.png")
        try FileManager.default.createDirectory(
            at: photo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a".utf8).write(to: photo)
        let device = Device(id: UUID().uuidString.lowercased(), name: "Mac")
        var library = try Library.open(folder, as: device)
        var tags = library.tagList
        try tags.addTag("私人", in: nil)
        try library.save(tags)
        var rules = library.rules
        rules.restrictedTags = ["私人"]
        try library.save(rules)
        return library
    }

    /// Every file of the library with what it holds.
    private var files: [String: Data] {
        let paths = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
        return Dictionary(
            uniqueKeysWithValues: paths.compactMap { path in
                (try? Data(contentsOf: folder.appendingPathComponent(path))).map { (path, $0) }
            })
    }

    @Test func givesTheListOfARefreshWithoutReadingAPhoto() async throws {
        var library = try makeLibrary()
        let list = try await library.refresh().list
        try Data("another".utf8).write(to: folder.appendingPathComponent("旅行/b.png"))

        let report = try library.bringUpToDateWithList()

        #expect(list.items.map(\.photo) == ["旅行/a.png"])
        #expect(report.list.items.map(\.photo) == ["旅行/a.png", "旅行/b.png"])
        #expect(report.list.items.map(\.contents) == [.damaged, .pending])
        #expect(try library.photoList() == list)
    }

    /// The log has more than the settings, so that there is something to write.
    @Test func bringsNothingUpToDateWhereNoPhotoIsAtItsPlace() async throws {
        var library = try makeLibrary()
        try await library.refresh()
        try Data("{}".utf8).write(to: settings)
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent("旅行"), to: folder.appendingPathComponent("遊記"))
        let before = files

        #expect(throws: LibraryError.foundNoPhotos) { try library.bringUpToDateWithList() }

        #expect(files == before)
        try FileManager.default.moveItem(
            at: folder.appendingPathComponent("遊記"), to: folder.appendingPathComponent("旅行"))
        #expect(try library.bringUpToDateWithList().list.items.count == 1)
        #expect(files != before)
    }

    /// Settings that are gone for good are asked for at each start until a person saves new ones, and these can be right as
    /// they are. What the log restricts is in them at once.
    @Test(arguments: [["私人"], []] as [[TagPath]]) func makesSettingsThatAPersonSavesAsTheyAre(restricted: [TagPath])
        throws
    {
        var before = try makeLibrary()
        var rules = before.rules
        rules.restrictedTags = restricted
        try before.save(rules)
        let device = try #require(before.device)
        try FileManager.default.removeItem(at: settings)
        var library = try Library.open(folder, as: device)
        library.makesNoSettings = true
        try library.bringUpToDate()
        #expect(library.filesNotHad == [Library.settingsFile])

        try library.save(library.rules)

        #expect(library.filesNotHad.isEmpty)
        #expect(try Library.open(folder).rules.restrictedTags == restricted)
    }

    /// The new name of a restricted tag is in the log, and the settings are made only where a person saves them.
    @Test func makesNoSettingsWhereATagIsRenamed() throws {
        let device = try #require(try makeLibrary().device)
        try FileManager.default.removeItem(at: settings)
        var library = try Library.open(folder, as: device)
        library.makesNoSettings = true
        #expect(library.filesNotHad == [Library.settingsFile])
        try library.bringUpToDate()
        #expect(library.rules.restrictedTags == ["私人"])
        var tags = library.tagList
        try tags.rename("私人", to: "秘密")

        try library.save(tags)
        try library.bringUpToDate()

        #expect(Set(library.rules.restrictedTags) == ["私人", "秘密"])
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        var rules = library.rules
        rules.folderRule = "{yyyy}"
        try library.save(rules)
        try library.bringUpToDate()
        #expect(library.filesNotHad.isEmpty)
        let saved = try Library.open(folder).rules
        #expect(saved.folderRule == "{yyyy}" && Set(saved.restrictedTags) == ["私人", "秘密"])
    }
}
