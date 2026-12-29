import Foundation
import PhotocaseCore
import Testing

@testable import PhotocaseAppModel

/// The order of the folders where a set is one of them, and at the moments in which the grid itself stays as it is.
@Suite @MainActor struct SortedFoldersTests {
    private static let files = ["作品/甲/1.png", "作品/乙/2.png", "作品/乙/3.png"]

    private func folders(_ rows: [PlaceRow]?) -> [String] { rows?.map(\.title) ?? [] }

    /// Two devices, or a program beside the app, can make a photo private at any moment.
    private func makePrivate(_ names: String..., in folder: URL) throws {
        let records = names.map { #"{"filename": "\#($0)", "tags": ["分級|限制級"]}"# }.joined(separator: ", ")
        try Data(#"{"records": [\#(records)]}"#.utf8).write(to: folder.appendingPathComponent("_photocase.json"))
    }

    @Test func leavesOutAHiddenFolderAtOnceWhileAFingerMovesTheGrid() async throws {
        try await withLibrary(more: Self.files) { model, library in
            if model.state(of: .hideRestricted).isOn == false { model.perform(.hideRestricted) }
            await model.finishWork()
            model.show(.folder("作品"))
            // So that none of the grid's own photos is hidden.
            model.perform(.includeSubfolders)
            model.sortFolders(by: .count)
            #expect(folders(model.grid.inside) == ["乙", "甲"] && model.grid.insideCount == "2 個")
            model.isGridMoving = { true }

            try makePrivate("1.png", in: library.appendingPathComponent("作品/甲"))
            model.perform(.refresh)
            await model.finishWork()

            #expect(folders(model.grid.inside) == ["乙"] && model.grid.insideCount == "1 個")
        }
    }

    @Test func sortsByWhatIsShownWhileTwoFingersAreOnTheGrid() async throws {
        try await withLibrary(more: Self.files + ["作品/乙/4.png", "作品/甲/5.png"]) { model, library in
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            try makePrivate("2.png", "3.png", in: library.appendingPathComponent("作品/乙"))
            model.perform(.refresh)
            await model.finishWork()
            model.show(.folder("作品"))
            model.sortFolders(by: .count)
            #expect(folders(model.grid.inside) == ["乙", "甲"])
            model.pinch(to: 1.1, around: nil)

            model.perform(.hideRestricted)

            // 乙 has one that is shown, and 甲 two, so that the order of before is wrong in every language.
            #expect(folders(model.grid.inside) == ["甲", "乙"] && model.grid.inside.map(\.count) == [2, 1])
            let lines = model.sidebar.first { $0.kind == .folders }?.rows.first { $0.title == "作品" }
            #expect(folders(lines?.inside) == ["甲", "乙"])
            model.sortFolders(ascending: true)
            #expect(folders(model.grid.inside) == ["乙", "甲"])
        }
    }

    @Test func stillSaysInAnotherOrderWhichFolderIsASet() async throws {
        try await withLibrary(more: Self.files) { model, _ in
            model.choose(.makeSet, on: .folder("作品/乙"))
            await model.finishWork()
            model.show(.folder("作品"))
            @MainActor func sets() -> [[String]] {
                let sidebar = model.sidebar.first { $0.kind == .folders }?.rows.first { $0.title == "作品" }?.inside
                return [sidebar ?? [], model.grid.inside].map { rows in
                    folders(rows.filter { $0.symbol == PlaceRow.symbolOfSet })
                }
            }
            for key in FolderOrder.Key.allCases {
                model.sortFolders(by: key)
                #expect(sets() == [["乙"], ["乙"]], "by \(key)")
                model.sortFolders(ascending: !model.folderSortMenu.order.ascending)
                #expect(sets() == [["乙"], ["乙"]], "by \(key), the other way")
            }
            // Folded or not, its stack is among the photos.
            model.foldInside(true)
            #expect(model.grid.stacks.values.map(\.place) == [.folder("作品/乙")])
        }
    }

    @Test func sortsTheCardsOfTheCollectionsToo() async throws {
        try await withLibrary(more: Self.files) { model, _ in
            model.fit(width: 390, isCompact: true)
            model.sortFolders(by: .count)
            let cards = model.collections.first { $0.kind == .folders }?.rows
            #expect(folders(cards).first == "作品")
            model.sortFolders(ascending: true)
            #expect(folders(model.collections.first { $0.kind == .folders }?.rows).last == "作品")
        }
    }
}
