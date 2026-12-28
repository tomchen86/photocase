import Foundation
import Testing

@testable import PhotocaseAppModel

/// Which copies that other apps got are deleted at the next start, and which are not.
@Suite struct LentCopiesTests {
    private let own = FileManager.default.temporaryDirectory
        .appendingPathComponent("photocase-lent-\(UUID().uuidString)", isDirectory: true)

    /// Runs `body` with a copy of a photo that an earlier start has lent, and gives what the next start tells of.
    private func afterRestart(_ body: (URL) throws -> Void) async throws -> (told: [String], copy: URL) {
        let copy = try lend("a.png")
        try body(copy)
        return (await LentCopies(in: own).removeUnchanged().map(\.lastPathComponent).sorted(), copy)
    }

    private func lend(_ name: String) throws -> URL {
        let photo = own.appendingPathComponent(UUID().uuidString, isDirectory: true).appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: photo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: photo)
        return try #require(LentCopies(in: own).add(photo))
    }

    private func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    @Test func deletesACopyBesideWhichOnlyTheFinderWrote() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        let (told, copy) = try await afterRestart { copy in
            try Data().write(to: copy.deletingLastPathComponent().appendingPathComponent(".DS_Store"))
        }

        #expect(told == [] && !isThere(copy.deletingLastPathComponent()))
        // Not even an empty folder of that start is left.
        #expect(!isThere(copy.deletingLastPathComponent().deletingLastPathComponent()))
    }

    @Test func tellsOnlyOfTheFileThatWasSavedBesideACopy() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        let (told, copy) = try await afterRestart { copy in
            try Data("drawn".utf8).write(to: copy.deletingLastPathComponent().appendingPathComponent("a 2.png"))
        }

        #expect(told == ["a 2.png"] && isThere(copy))
    }

    /// The Finder hides a file without a dot in its name too, and a copy is hidden as the photo is.
    @Test func tellsOfAChangedFileThatTheFinderHides() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        let (told, copy) = try await afterRestart { copy in
            try Data("drawn on".utf8).write(to: copy)
            try #require(chflags(copy.path, UInt32(UF_HIDDEN)) == 0)
        }

        #expect(told == ["a.png"] && isThere(copy))
    }

    @Test func leavesWhatItCannotLookInto() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        var folder = own
        let (told, copy) = try await afterRestart { copy in
            folder = copy.deletingLastPathComponent()
            try Data("drawn on".utf8).write(to: copy)
            try #require(chmod(folder.path, 0) == 0)
        }
        try #require(chmod(folder.path, 0o755) == 0)

        #expect(told == [] && isThere(copy))
    }

    @Test func tellsOfAChangedFileUntilItWasSeen() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        let (told, copy) = try await afterRestart { try Data("drawn on".utf8).write(to: $0) }
        #expect(told == ["a.png"])

        let again = LentCopies(in: own)
        let files = await again.removeUnchanged()
        #expect(files.map(\.lastPathComponent) == ["a.png"] && isThere(copy))
        again.noteSeen(files)

        #expect(await LentCopies(in: own).removeUnchanged() == [] && isThere(copy))
    }

    /// Whoever got the address of a copy in this start may still read it.
    @Test func leavesTheCopiesOfThisStart() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        let copies = LentCopies(in: own)
        let photo = own.appendingPathComponent("a.png")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: photo)
        let copy = try #require(copies.add(photo))

        #expect(await copies.removeUnchanged() == [] && isThere(copy))
        copies.remove([copy])
        #expect(!isThere(copy) && isThere(photo))
    }

    /// The app deletes nothing in there that it has not made.
    @Test func leavesAFolderOfAPerson() async throws {
        defer { try? FileManager.default.removeItem(at: own) }
        var mine = own
        let (told, _) = try await afterRestart { copy in
            mine = copy.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("畫好的")
            try FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
            try Data("drawn".utf8).write(to: mine.appendingPathComponent("b.png"))
        }

        #expect(told == [] && isThere(mine.appendingPathComponent("b.png")))
    }
}
