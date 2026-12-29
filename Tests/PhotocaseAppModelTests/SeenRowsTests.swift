import PhotocaseAppModel
import Testing

/// The lines of the folders that a Mac shows one after another.
@Suite struct SeenRowsTests {
    private func row(_ path: String, _ inside: [PlaceRow] = []) -> PlaceRow {
        PlaceRow(place: .folder(path), title: path, count: 1, symbol: "folder", help: "", inside: inside)
    }

    private func seen(_ open: String...) -> [String] {
        [row("旅行", [row("旅行/京都", [row("旅行/京都/夜")]), row("旅行/東京")]), row("漫畫", [row("漫畫/第一話")])]
            .seen(open: Set(open.map(Place.folder))).map { "\($0.depth) \($0.row.title)" }
    }

    @Test func showsWhatIsInTheRowsThatAreOpen() {
        #expect(seen() == ["0 旅行", "0 漫畫"])
        #expect(seen("旅行") == ["0 旅行", "1 旅行/京都", "1 旅行/東京", "0 漫畫"])
        #expect(
            seen("旅行", "旅行/京都", "漫畫")
                == ["0 旅行", "1 旅行/京都", "2 旅行/京都/夜", "1 旅行/東京", "0 漫畫", "1 漫畫/第一話"])
    }

    /// It is seen again, and still open, once the outer one is opened again.
    @Test func showsNothingInsideARowThatIsNotOpen() {
        #expect(seen("旅行/京都") == ["0 旅行", "0 漫畫"])
    }

    @Test func knowsNothingOfAFolderThatIsGone() {
        #expect(seen("海邊", "漫畫/第一話") == ["0 旅行", "0 漫畫"])
    }
}
