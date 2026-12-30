import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// The folders above the photos while the size of the thumbnails changes: another order, folding, and what comes or is
/// hidden meanwhile.
@Suite @MainActor struct FoldersInAZoomTests {
    private let held: PhotoPath = "作品/0.png"
    private let sizes = 0..<5

    /// `甲` has one photo and `乙` two.
    private func inAFolder(_ body: (AppModel, URL) async throws -> Void) async throws {
        try await withLibrary(.mac, more: ["作品/0.png", "作品/甲/1.png", "作品/乙/2.png", "作品/乙/3.png"]) { model, library in
            if model.state(of: .hideRestricted).isOn == false { model.perform(.hideRestricted) }
            model.show(.folder("作品"))
            model.sortFolders(by: .count)
            try #require(folders(model) == sizes.map { _ in ["乙", "甲"] })
            try await body(model, library)
        }
    }

    /// Those above the photos at each size, as the zoom draws them.
    private func folders(_ model: AppModel) -> [[String]] {
        sizes.map { model.grid(at: $0).inside.map(\.title) }
    }

    private func things(_ model: AppModel) -> Set<PhotoPath> {
        Set(model.grid.sections.flatMap(\.items).map(\.photo))
    }

    private func pinch(_ model: AppModel) throws {
        model.pinch(to: 1, around: held)
        model.pinch(to: 1.2, around: held)
        try #require(model.heldPhoto == held && model.isChangingSize)
    }

    @Test func sortsAndFoldsEachSizeAtOnceAndHoldsThePhoto() async throws {
        try await inAFolder { model, _ in
            @MainActor func check(_ titles: [String], isFolded: Bool, _ when: Comment) {
                #expect(folders(model) == sizes.map { _ in titles }, when)
                #expect(sizes.allSatisfy { model.grid(at: $0).isInsideFolded == isFolded }, when)
                #expect(model.grid.inside == model.grid(at: model.layout.size).inside, when)
                #expect(model.heldPhoto == held && model.isChangingSize, when)
            }
            try pinch(model)
            model.sortFolders(ascending: true)
            check(["甲", "乙"], isFolded: false, "under the fingers")
            model.foldInside(true)
            check(["甲", "乙"], isFolded: true, "under the fingers")

            model.isGridMoving = { true }
            model.endPinch()
            model.foldInside(false)
            check(["甲", "乙"], isFolded: false, "in the glide")
            model.sortFolders(ascending: false)
            check(["乙", "甲"], isFolded: false, "in the glide")
        }
    }

    /// As new photos do. Another order of the folders that are there does not let them in.
    @Test func letsNoFolderInUntilTheGridIsAtRest() async throws {
        try await inAFolder { model, library in
            var isMoving = false
            model.isGridMoving = { isMoving }
            let before = (grid: model.grid(at: 0), things: things(model))
            try pinch(model)
            isMoving = true
            let new = library.appendingPathComponent("作品/丙", isDirectory: true)
            try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
            for name in ["4.png", "5.png", "6.png"] { try Data(name.utf8).write(to: new.appendingPathComponent(name)) }
            model.perform(.refresh)
            await model.finishWork()
            #expect(model.grid(at: 0) == before.grid && things(model) == before.things)

            model.sortFolders(ascending: true)
            #expect(folders(model) == sizes.map { _ in ["甲", "乙"] } && things(model) == before.things)
            model.endPinch()
            #expect(folders(model) == sizes.map { _ in ["甲", "乙"] } && things(model) == before.things)
            model.foldInside(true)
            model.sortFolders(ascending: false)
            #expect(folders(model) == sizes.map { _ in ["乙", "甲"] } && things(model) == before.things)
            #expect(model.grid.isInsideFolded && model.grid.insideCount == "2 個" && model.heldPhoto == held)

            isMoving = false
            for _ in 0..<100 where things(model) == before.things { try await Task.sleep(for: .milliseconds(50)) }
            #expect(folders(model) == sizes.map { _ in ["丙", "乙", "甲"] } && model.grid.insideCount == "3 個")
            #expect(things(model).count == before.things.count + 3)
        }
    }

    /// Also where all photos of the grid itself are still shown.
    @Test(arguments: [true, false])
    func hidesAFolderAtOnceAtEachSize(underTheFingers: Bool) async throws {
        try await inAFolder { model, library in
            model.perform(.includeSubfolders)
            try #require(things(model) == [held])
            try pinch(model)
            if !underTheFingers {
                model.isGridMoving = { true }
                model.endPinch()
            }
            let records = #"{"records": [{"filename": "1.png", "tags": ["分級|限制級"]}]}"#
            try Data(records.utf8).write(to: library.appendingPathComponent("作品/甲/_photocase.json"))
            model.perform(.refresh)
            await model.finishWork()

            #expect(folders(model) == sizes.map { _ in ["乙"] } && things(model) == [held])
            #expect(sizes.allSatisfy { model.grid(at: $0).insideCount == "1 個" } && model.heldPhoto == held)
        }
    }
}
