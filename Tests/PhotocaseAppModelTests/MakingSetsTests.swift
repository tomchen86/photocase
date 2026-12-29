import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What happens to a folder that a person makes a set beyond the spec: several presses, another device, hidden folders, and
/// an end of the app that has to wait.
@Suite(.serialized) @MainActor struct MakingSetsTests {
    /// Time that is over at once.
    private struct Hurry: Clock {
        struct Instant: InstantProtocol {
            var offset: Duration = .zero
            func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
            func duration(to other: Instant) -> Duration { other.offset - offset }
            static func < (one: Instant, other: Instant) -> Bool { one.offset < other.offset }
        }
        var now: Instant { Instant() }
        var minimumResolution: Duration { .zero }
        func sleep(until deadline: Instant, tolerance: Duration?) async throws { try Task.checkCancellation() }
    }

    /// Does not answer about one file until `letGo`.
    private final class SlowDrive: CloudDrive, @unchecked Sendable {
        private let condition = NSCondition()
        private var held: String?
        private var waiting = 0

        var isHolding: Bool { condition.withLock { waiting > 0 } }
        func hold(_ file: String) { condition.withLock { held = file } }
        func letGo() {
            condition.withLock {
                held = nil
                condition.broadcast()
            }
        }
        func isDownloaded(_ file: URL) -> Bool {
            condition.withLock {
                guard let held, file.path.hasSuffix(held) else { return }
                waiting += 1
                // A test that failed does not let go.
                let limit = Date(timeIntervalSinceNow: 60)
                while self.held != nil, condition.wait(until: limit) {}
                waiting -= 1
            }
            return true
        }
        func otherVersions(of file: URL) throws -> [FileVersion] { [] }
        func remove(_ versions: [FileVersion], of file: URL) throws {}
    }

    private let one = Place.folder("旅行")

    /// Whether the folder's own tag file has it as a set. Nil where it says nothing.
    private func isSet(_ folder: String, in library: URL) throws -> Bool? {
        let url = library.appendingPathComponent("\(folder)/_photocase.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let file = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (file?["pictureSet"] as? [String: Any])?["is"] as? Bool
    }

    private func setWritable(_ folder: String, in library: URL, _ isWritable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: isWritable ? 0o755 : 0o555], ofItemAtPath: library.appendingPathComponent(folder).path)
    }

    private func wait(_ isSo: () throws -> Bool) async throws -> Bool {
        for _ in 0..<2000 {
            if try isSo() { return true }
            try await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    private func isShownAsSet(_ place: Place, in model: AppModel) -> Bool? {
        model.sidebar.flatMap(\.rows).first { $0.place == place }.map { $0.symbol == PlaceRow.symbolOfSet }
    }

    @Test func endsTheAppOnlyOnceItIsSavedHoweverLongThatTakes() async throws {
        let drive = SlowDrive()
        try await withLibrary(.mac, drive: drive, clock: Hurry()) { model, library in
            // Of a tag file that is there, the core asks first whether it is downloaded.
            try Data(#"{"records": []}"#.utf8).write(to: library.appendingPathComponent("旅行/_photocase.json"))
            drive.hold("旅行/_photocase.json")
            defer { drive.letGo() }
            model.choose(.makeSet, on: one)
            #expect(try await wait { drive.isHolding })
            model.quit()
            // The five seconds after which the app asks about photos are over long since.
            try await Task.sleep(for: .milliseconds(200))
            #expect(!model.quits && model.question == nil)
            // So the person sees why the app is still there.
            #expect(model.activity?.text == "正在儲存…")
            #expect(try isSet("旅行", in: library) == nil)
            drive.letGo()
            #expect(try await wait { model.quits })
            #expect(model.question == nil && model.activity == nil)
            #expect(try isSet("旅行", in: library) == true)
        }
    }

    @Test func savesTheLastOfTwoPressesThatCouldNotBeSaved() async throws {
        try await withLibrary { model, library in
            try setWritable("旅行", in: library, false)
            defer { try? setWritable("旅行", in: library, true) }
            for action in [FileMenuItem.Action.makeSet, .endSet, .makeSet, .endSet] {
                model.choose(action, on: one)
                #expect(isShownAsSet(one, in: model) == (action == .makeSet))
                await model.finishWork()
                #expect(isShownAsSet(one, in: model) == (action == .makeSet))
            }
            #expect("\(String(describing: model.notice))".contains("還沒有存好"))
            try setWritable("旅行", in: library, true)
            model.tryAgain()
            await model.finishWork()
            #expect(model.notice == nil && isShownAsSet(one, in: model) == false)
            #expect(try isSet("旅行", in: library) != true)
            model.perform(.refresh)
            await model.finishWork()
            #expect(isShownAsSet(one, in: model) == false)
        }
    }

    /// The press is in the log since the first try, and only the folder's tag file does not have it. A second line for it
    /// would be newer than what the other device said since.
    @Test func leavesWhatAnotherDeviceSaidSince() async throws {
        try await withLibrary { model, library in
            try setWritable("旅行", in: library, false)
            defer { try? setWritable("旅行", in: library, true) }
            model.choose(.makeSet, on: one)
            #expect(try await wait { model.notice != nil })
            await model.finishWork()
            try setWritable("旅行", in: library, true)
            let own = library.deletingLastPathComponent().appendingPathComponent("other", isDirectory: true)
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            var other = try Library.open(library, as: Device.ofInstall(keptIn: own, name: "other"))
            _ = try await other.refresh()
            _ = try other.mark(["旅行"], asSets: false)
            #expect(try isSet("旅行", in: library) == false)

            model.tryAgain()
            await model.finishWork()

            #expect(model.notice == nil && isShownAsSet(one, in: model) == false)
            #expect(try isSet("旅行", in: library) == false)
        }
    }

    @Test(arguments: [true, false])
    func namesNoFolderThatIsHidden(isGone: Bool) async throws {
        try await withLibrary { model, library in
            let secret = Place.folder("秘密")
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            await model.finishWork()
            #expect(isShownAsSet(secret, in: model) == false)
            if isGone {
                try FileManager.default.moveItem(
                    at: library.appendingPathComponent("秘密"), to: library.appendingPathComponent("別處"))
            } else {
                try setWritable("秘密", in: library, false)
            }
            defer { try? setWritable("秘密", in: library, true) }
            model.choose(.makeSet, on: secret)
            #expect(try await wait { model.notice != nil })
            #expect("\(String(describing: model.notice))".contains("秘密"))
            await model.finishWork()

            model.perform(.hideRestricted)
            #expect(!"\(String(describing: model.notice))".contains("秘密"))
            await model.finishWork()
            #expect(!"\(String(describing: model.notice))".contains("秘密"))
            #expect(isShownAsSet(secret, in: model) == nil && model.menu(on: secret).isEmpty)
        }
    }

    @Test func goesOnInTheLibraryThatIsOpenedAgain() async throws {
        try await withLibrary { model, library in
            try setWritable("旅行", in: library, false)
            defer { try? setWritable("旅行", in: library, true) }
            model.choose(.makeSet, on: one)
            #expect(try await wait { model.notice != nil })
            let other = library.deletingLastPathComponent().appendingPathComponent("其他", isDirectory: true)
            _ = try Library.create(in: other, from: try #require(Template.builtIn.first))
            model.choose(other)
            await model.finishWork()
            // The text says in which library, since another one is open.
            #expect("\(String(describing: model.notice))".contains("旅遊"))
            try setWritable("旅行", in: library, true)
            model.tryAgain()
            await model.finishWork()
            #expect(try isSet("旅行", in: library) == true)
            #expect(model.notice == nil)
            model.choose(library)
            await model.finishWork()
            #expect(isShownAsSet(one, in: model) == true)
        }
    }
}
