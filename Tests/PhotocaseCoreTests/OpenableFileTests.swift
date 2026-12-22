import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

@Suite struct OpenableFileTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")

    /// A cloud drive that takes the file away after it was asked for it a number of times.
    final class LeavingDrive: CloudDrive {
        let rest: Mutex<Int>
        init(after count: Int) { rest = Mutex(count) }
        func isDownloaded(_ file: URL) -> Bool {
            rest.withLock {
                $0 -= 1
                return $0 >= 0
            }
        }
        func otherVersions(of file: URL) -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) {}
    }

    @Test func asksBeforeEachAttemptWhetherTheFileIsHere() async throws {
        try Data("a".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var attempts = 0
        let file = OpenableFile(url: url, cloudDrive: LeavingDrive(after: 2))
        let reading = try await file.thumbnail {
            attempts += 1
            return nil
        }
        #expect(attempts == 2)
        guard case .notMade = reading else {
            Issue.record("recorded for good: \(reading)")
            return
        }
    }

    @Test func doesNotOpenAFileThatIsAway() async throws {
        try Data("a".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = OpenableFile(url: url, cloudDrive: LeavingDrive(after: 0))
        #expect(throws: CannotReadNow.self) { try file.checkCanBeRead() }
        await #expect(throws: CannotReadNow.self) { try await VideoFile.read(file, withThumbnail: true) }
        // It would be damaged if it were here, since it is no video.
        let here = try await VideoFile.read(
            OpenableFile(url: url, cloudDrive: SystemCloudDrive()), withThumbnail: true)
        #expect(here.facts == nil)
    }

    /// The first time to learn what the video is, and then for the picture.
    @Test func keepsWhatItReadWhereOnlyThePictureFailsForTheMoment() async throws {
        try FileManager.default.copyItem(at: fixture("utc.mp4"), to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let reading = try await VideoFile.read(
            OpenableFile(url: url, cloudDrive: LeavingDrive(after: 1)), withThumbnail: true)
        #expect(reading.facts?.width == 64)
        guard case .notMade = reading.thumbnail else {
            Issue.record("\(reading.thumbnail)")
            return
        }
    }
}

/// One of the small files that the acceptance tests use.
func fixture(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("AcceptanceTests/Fixtures/\(name)")
}
