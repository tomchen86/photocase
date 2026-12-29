import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// The way to another size of the thumbnails where sets are stacks, and where something of the grid changes on that way.
@Suite @MainActor struct StacksInAZoomTests {
    private let cover: PhotoPath = "漫畫/1.png"

    /// A set of four pages among other photos.
    private func withASet(
        _ device: Surroundings.Device = .mac, _ body: (AppModel, URL) async throws -> Void
    ) async throws {
        let pages = (1...4).map { "漫畫/\($0).png" }
        try await withLibrary(device, more: pages + ["短/1.png", "短/2.png", "山.png", "海.png"]) { model, library in
            model.sort(by: .filename)
            model.choose(.makeSet, on: .folder("漫畫"))
            await model.finishWork()
            try #require(model.grid.stacks[cover]?.pages.count == 4)
            try await body(model, library)
        }
    }

    private func things(_ model: AppModel) -> [PhotoPath] { model.grid.sections.flatMap(\.items).map(\.photo) }

    // MARK: - What is held

    @Test func holdsAStackWhoseCoverIsHidden() async throws {
        try await withASet { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            model.perform(.stackSets)
            model.choose(.makePrivate, on: cover)
            await model.finishWork()
            model.perform(.stackSets)
            model.pinch(to: 1, around: cover)
            model.pinch(to: 1.2, around: cover)
            let column = model.layers.map(\.held?.column)
            try #require(model.heldPhoto == cover)

            model.perform(.hideRestricted)

            #expect(model.heldPhoto == "漫畫/2.png" && model.isChangingSize)
            #expect(model.grid.stacks["漫畫/2.png"]?.pages.count == 3)
            #expect(model.layers.map(\.held?.column) == column)
            for size in 0..<5 {
                #expect(model.grid(at: size).stacks["漫畫/2.png"]?.pages.count == 3)
                #expect(model.cell(of: cover, in: model.grid(at: size), size: size) == nil)
            }
        }
    }

    /// A page has the place of its stack, so that it is held there, and its own once the stacks are off.
    @Test func holdsAPageWhereTheStacksAreSwitched() async throws {
        try await withASet { model, _ in
            model.perform(.stackSets)
            let page: PhotoPath = "漫畫/3.png"
            model.pinch(to: 1, around: page)
            model.pinch(to: 1.2, around: page)
            let before = things(model)
            // The photos stay as they are under the fingers.
            model.perform(.stackSets)
            #expect(things(model) == before && model.heldPhoto == page)

            model.endPinch()
            #expect(model.heldPhoto == page && model.isChangingSize)
            #expect(model.number(of: page) == things(model).firstIndex(of: cover))

            model.perform(.stackSets)
            #expect(model.heldPhoto == page && model.isChangingSize)
            #expect(model.number(of: page) == things(model).firstIndex(of: page))
        }
    }

    @Test func holdsNothingInAnotherOrder() async throws {
        try await withASet { model, _ in
            let place = Place.folder("短")
            model.sort(by: .taken)
            model.show(place)
            model.pinch(to: 1, around: "短/2.png")
            model.pinch(to: 1.6, around: "短/2.png")
            model.endPinch()
            model.finishZoom()
            try #require(model.heldPhoto == "短/2.png")

            // A set has an order of its own.
            model.choose(.makeSet, on: place)

            #expect(model.heldPhoto == nil && things(model) == ["短/1.png", "短/2.png"])
        }
    }

    @Test func holdsNothingInAnotherTab() async throws {
        try await withASet(.iPhone) { model, _ in
            model.fit(width: 402, isCompact: true)
            model.choose(.library)
            model.pinch(to: 1, around: cover)
            model.pinch(to: 0.5, around: cover)
            model.endPinch()
            model.finishZoom()
            try #require(model.heldPhoto == cover)

            // It looks in the same place.
            model.choose(.search)

            #expect(model.places == [.allPhotos] && model.heldPhoto == nil && !model.isChangingSize)
        }
    }

    /// Both look in the same place, and neither has the photos of the other while the fingers are still there.
    @Test func hasTheThingsOfEachTabUnderTheFingers() async throws {
        try await withASet(.iPhone) { model, _ in
            model.fit(width: 402, isCompact: true)
            let before = things(model)
            model.pinch(to: 1, around: cover)
            model.pinch(to: 1.1, around: cover)

            model.choose(.search)
            #expect(model.places == [.allPhotos] && things(model).isEmpty)
            model.choose(.library)
            #expect(things(model) == before)
        }
    }

    // MARK: - What comes meanwhile

    /// The photos that are shown are all still there, but not the folder above them.
    @Test func namesNoHiddenFolderWhileTheGridMoves() async throws {
        try await withLibrary(.mac, more: ["書/1.png", "書/密/2.png"]) { model, library in
            if model.state(of: .hideRestricted).isOn == false { model.perform(.hideRestricted) }
            model.show(.folder("書"))
            if model.state(of: .includeSubfolders).isOn == true { model.perform(.includeSubfolders) }
            try #require(things(model) == ["書/1.png"])
            try #require(model.grid.inside.map(\.title) == ["密"])
            model.isGridMoving = { true }

            try Data(#"{"records": [{"filename": "2.png", "tags": ["分級|限制級"]}]}"#.utf8)
                .write(to: library.appendingPathComponent("書/密/_photocase.json"))
            model.perform(.refresh)
            await model.finishWork()

            #expect((0..<5).allSatisfy { model.grid(at: $0).inside.isEmpty } && things(model) == ["書/1.png"])
        }
    }

    /// Neither when the fingers are lifted, nor with the next size, but once the grid is at rest.
    @Test func letsNothingInUntilTheGridIsAtRest() async throws {
        try await withASet { model, library in
            var isMoving = false
            model.isGridMoving = { isMoving }
            let before = things(model)
            model.pinch(to: 1, around: cover)
            model.pinch(to: 1.2, around: cover)
            isMoving = true
            try Data("new".utf8).write(to: library.appendingPathComponent("旅行/new.png"))
            model.perform(.refresh)
            await model.finishWork()
            #expect(things(model) == before)

            model.pinch(to: 1.7, around: cover)
            #expect(things(model) == before)
            model.endPinch()
            #expect(things(model) == before)
            model.perform(.larger)
            #expect(things(model) == before)
            for size in 0..<5 { #expect(model.grid(at: size).sections.flatMap(\.items).map(\.photo) == before) }

            isMoving = false
            for _ in 0..<100 where things(model) == before { try await Task.sleep(for: .milliseconds(50)) }
            #expect(Set(things(model)) == Set(before + ["旅行/new.png"]))
        }
    }

    // MARK: - The grids of the other sizes

    /// What a stack looks like is kept for the next picture, but not where its pages are others, also in a grid of before.
    @Test func drawsAStackAsItsPagesAreNow() async throws {
        try await withASet { model, _ in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            model.perform(.stackSets)
            model.choose(.makePrivate, on: "漫畫/2.png")
            await model.finishWork()
            model.perform(.stackSets)
            let grid = model.grid
            @MainActor func cell(_ size: Int = 3) -> Cell? { model.cell(of: cover, in: grid, size: size) }
            let before = try #require(cell())
            #expect(before == cell() && before.badge == .pages("4 頁") && !before.isFavorite)
            #expect(cell(1)?.badge == nil && cell()?.badge != nil)

            model.choose(.favorite, on: cover)
            #expect(cell()?.isFavorite == true)

            model.perform(.hideRestricted)
            #expect(cell()?.badge == .pages("3 頁") && cell()?.name != before.name)
        }
    }

    @Test func marksTheLinesOfSetsAtEachSize() async throws {
        try await withLibrary(.mac, more: ["書/漫畫/1.png", "書/漫畫/2.png", "書/3.png"]) { model, _ in
            model.show(.folder("書"))
            let sizes = 0..<5
            @MainActor func marks() -> [Set<String>] {
                sizes.map { size in
                    Set(model.grid(at: size).inside.filter { $0.symbol == PlaceRow.symbolOfSet }.map(\.title))
                }
            }
            #expect(marks() == sizes.map { _ in [] })
            model.choose(.makeSet, on: .folder("書/漫畫"))
            #expect(marks() == sizes.map { _ in ["漫畫"] })
            await model.finishWork()
            model.choose(.endSet, on: .folder("書/漫畫"))
            #expect(marks() == sizes.map { _ in [] })
        }
    }

    /// A narrow window has no sections, and the page of `選集` no grid.
    @Test func hasOneRunInANarrowWindow() async throws {
        try await withASet(.iPad) { model, _ in
            model.sort(by: .taken)
            #expect(model.sectionPeriod(at: 0) != nil)
            model.fit(width: 402, isCompact: true)
            model.choose(.library)
            #expect((0..<5).allSatisfy { model.sectionPeriod(at: $0) == nil && model.grid(at: $0).sections.count == 1 })

            model.choose(.collections)
            try #require(model.places.isEmpty)
            model.pinch(to: 0.5, around: nil)
            model.endPinch()
            model.finishZoom()
            #expect(model.grids.isEmpty && model.heldPhoto == nil && model.sectionPeriod(at: 0) == nil)
        }
    }
}
