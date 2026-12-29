import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// What happens to a folder that a person makes a set beyond the spec: several presses, another device, hidden folders, and
/// a save that takes long.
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

    /// Does not answer about one file until `letGo`, or until it holds another one.
    private final class SlowDrive: CloudDrive, @unchecked Sendable {
        private let condition = NSCondition()
        private var held: String?
        private var waiting = 0

        var isHolding: Bool { condition.withLock { waiting > 0 } }
        func hold(_ file: String) {
            condition.withLock {
                held = file
                condition.broadcast()
            }
        }
        func letGo() {
            condition.withLock {
                held = nil
                condition.broadcast()
            }
        }
        func isDownloaded(_ file: URL) -> Bool {
            condition.withLock {
                // A test that failed does not let go.
                let limit = Date(timeIntervalSinceNow: 60)
                while let held, file.path.hasSuffix(held) {
                    waiting += 1
                    defer { waiting -= 1 }
                    guard condition.wait(until: limit) else { break }
                }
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

    /// A question that a person says no to leaves the save as it is.
    @Test func goesOnToSaveWhereThePersonStays() async throws {
        let drive = SlowDrive()
        try await withLibrary(.mac, drive: drive, clock: Hurry()) { model, library in
            // Of a tag file that is there, the core asks first whether it is downloaded.
            try Data(#"{"records": []}"#.utf8).write(to: library.appendingPathComponent("旅行/_photocase.json"))
            drive.hold("旅行/_photocase.json")
            defer { drive.letGo() }
            model.choose(.makeSet, on: one)
            #expect(try await wait { drive.isHolding })
            model.quit()
            #expect(try await wait { model.question != nil })
            #expect(model.question?.text == "有 1 個資料夾的套圖設定還沒有存好，結束就會失去這些更改。")
            // So the person sees what the app is still doing.
            #expect(model.activity?.text == "正在儲存…")
            #expect(try !model.quits && isSet("旅行", in: library) == nil)
            model.answer(agree: false)
            drive.letGo()
            await model.finishWork()
            #expect(!model.quits && !model.isQuitting && model.activity == nil && model.notice == nil)
            #expect(try isSet("旅行", in: library) == true)
            model.quit()
            #expect(try await wait { model.quits })
            #expect(model.question == nil)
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

    /// No log has the first press, and the second one finds nothing to do.
    @Test func forgetsAPressThatTheNextOneTakesBack() async throws {
        try await withLibrary { model, library in
            // The app cannot begin its log.
            try setWritable("_photocase", in: library, false)
            defer { try? setWritable("_photocase", in: library, true) }
            model.choose(.makeSet, on: one)
            #expect(try await wait { model.notice != nil })
            model.choose(.endSet, on: one)
            await model.finishWork()
            #expect(model.notice == nil && isShownAsSet(one, in: model) == false)
            try setWritable("_photocase", in: library, true)
            model.perform(.refresh)
            await model.finishWork()
            #expect(try isShownAsSet(one, in: model) == false && isSet("旅行", in: library) != true)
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

    /// The list by which a library is shown first is older than what was saved just before it came.
    @Test func showsWhatWasSavedWhileTheLibraryIsOpenedAgain() async throws {
        let drive = SlowDrive()
        try await withLibrary(drive: drive) { model, library in
            try setWritable("旅行", in: library, false)
            defer { try? setWritable("旅行", in: library, true) }
            model.choose(.makeSet, on: one)
            #expect(try await wait { model.notice != nil })
            let other = library.deletingLastPathComponent().appendingPathComponent("其他", isDirectory: true)
            _ = try Library.create(in: other, from: try #require(Template.builtIn.first))
            model.choose(other)
            await model.finishWork()
            try setWritable("旅行", in: library, true)
            let cache = library.appendingPathComponent("_photocase/cache").path
            let files = try FileManager.default.contentsOfDirectory(atPath: cache)
            drive.hold(try #require(files.first { $0.hasPrefix("photo-list-") }))
            defer { drive.letGo() }
            model.choose(library)
            #expect(try await wait { drive.isHolding })
            model.tryAgain()
            #expect(try await wait { try model.notice == nil && isSet("旅行", in: library) == true })

            // The list comes, and the refresh after it does not get to its end.
            drive.hold("旅行/_photocase.json")

            #expect(try await wait { isShownAsSet(one, in: model) != nil && drive.isHolding })
            #expect(isShownAsSet(one, in: model) == true)
            drive.letGo()
            await model.finishWork()
            #expect(isShownAsSet(one, in: model) == true)
        }
    }

    /// The person agreed to lose what was not saved yet, and only one save was under way.
    @Test func savesNothingMoreInALibraryThatIsTakenFromTheList() async throws {
        let drive = SlowDrive()
        try await withLibrary(more: ["書/1.png"], drive: drive, clock: Hurry()) { model, library in
            try Data(#"{"records": []}"#.utf8).write(to: library.appendingPathComponent("旅行/_photocase.json"))
            drive.hold("旅行/_photocase.json")
            defer { drive.letGo() }
            model.choose(.makeSet, on: one)
            model.choose(.makeSet, on: Place.folder("書"))
            #expect(try await wait { drive.isHolding })
            model.remove(try #require(model.libraries.first).id)
            #expect(try await wait { model.question != nil })
            model.answer(agree: true)
            drive.letGo()
            await model.finishWork()
            #expect(try model.libraries.isEmpty && isSet("書", in: library) == nil)
        }
    }
}
