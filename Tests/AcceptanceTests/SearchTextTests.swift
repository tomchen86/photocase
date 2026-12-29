import PhotocaseCore
import Testing

/// Where the text of a word or of a condition is looked for, and how it is compared.
@Suite struct SearchTextTests {
    /// An item for each place that can have the word 京都, which has it only there and is named after the place.
    static let places: [PhotoItem] = [
        item("京都.jpg"),
        item("title.jpg", record: .holding(title: "古都京都")),
        item("description.jpg", record: .holding(description: "在京都的清晨")),
        item("source.jpg", record: .holding(source: "https://example.com/京都/1")),
        item("tag.jpg", record: .holding(["主題|夜景", "地點|京都"])),
        item("category.jpg", record: .holding(["京都|清水寺"])),
        item("旅行/京都/folder.jpg"),
        item("camera.jpg", camera: "京都 K1"),
        item("other.jpg", files: ["other.jpg", "other.CR2"], otherTags: ["地點|京都"]),
    ]

    // MARK: - Words

    @Test func SEARCH_4_2_looksForAWordInSixPlacesAndNowhereElse() {
        #expect(
            found("京都", in: Self.places) == [
                "京都.jpg", "title.jpg", "description.jpg", "source.jpg", "tag.jpg", "category.jpg",
                "旅行/京都/folder.jpg",
            ])
    }

    @Test(arguments: [
        ("旅行", ["旅行/京都/夜/a.jpg", "旅行/b.jpg"]), ("京都", ["旅行/京都/夜/a.jpg"]), ("旅行/京都", ["旅行/京都/夜/a.jpg"]),
        ("行/京", ["旅行/京都/夜/a.jpg"]), ("旅行 夜", ["旅行/京都/夜/a.jpg"]), ("-京都", ["旅行/b.jpg", "c.jpg"]),
        ("-旅行", ["c.jpg"]), ("旅行京都", []), ("夜/a", []), ("旅行/b.jpg", []),
    ])
    func SEARCH_4_2_looksInThePathOfTheFolder(expression: String, paths: [String]) {
        let items = [item("旅行/京都/夜/a.jpg"), item("旅行/b.jpg"), item("c.jpg")]

        #expect(found(expression, in: items) == paths)
    }

    @Test func SEARCH_4_2_looksOnlyAtTheNameOfTheMainFile() {
        let items = [item("IMG_0001.jpg", files: ["IMG_0001.jpg", "IMG_0001.mov"])]

        #expect(found("jpg", in: items) == ["IMG_0001.jpg"])
        #expect(found("mov", in: items).isEmpty)
    }

    @Test func SEARCH_4_2_findsWordsInDifferentPlaces() {
        let items = [
            item("a.jpg", record: .holding(["主題|夜景"], title: "京都")),
            item("b.jpg", record: .holding(title: "京都")),
        ]

        #expect(found("京都 夜景", in: items) == ["a.jpg"])
    }

    @Test(arguments: ["\"京都 夜景\"", "京都夜景", "\"海邊 地點\"", "海邊地點", "#tag:\"海邊 地點\""])
    func SEARCH_4_2_doesNotFindOneTextInTwoPlaces(expression: String) {
        let items = [item("a.jpg", record: .holding(["主題|海邊", "地點|日本"], title: "京都", description: "夜景"))]

        #expect(found(expression, in: items).isEmpty)
        #expect(found("京都 夜景 海邊 地點", in: items) == ["a.jpg"])
    }

    @Test func SEARCH_4_2_looksInThePathOfATagAsItIsWritten() {
        let items = [item("a.jpg", record: .holding(["角色|原神|雷電將軍"]))]

        #expect(found("\"原神|雷電\"", in: items) == ["a.jpg"])
        #expect(found("神雷", in: items).isEmpty)
    }

    // MARK: - Comparing

    @Test(arguments: [
        ("雷电", "雷電將軍", true),
        ("將軍", "雷电将军", true),
        ("cos", "Ｃｏｓｐｌａｙ", true),
        ("ＰＬＡＹ", "cosplay", true),
        ("ミク", "初音ﾐｸ", true),
        ("銀", "銀髮", true),
        ("髮", "銀髮", true),
        ("銀发", "銀髮少女", true),
        ("著", "著作", true),
        ("畫", "計畫", true),
        ("乾", "乾坤", true),
        ("\u{E9}", "Poke\u{301}mon", true),
        ("\u{304C}", "\u{306A}\u{304B}\u{3099}\u{308C}", true),
        ("Pokemon", "Pokémon", false),
        ("ハ", "バス", false),
        ("みく", "初音ミク", false),
        ("1", "①", false),
        ("雷電將軍", "雷電", false),
    ])
    func SEARCH_5_1_comparesAsTheNamesOfTagsAreCompared(word: String, title: String, isFound: Bool) {
        #expect(foundTitles(word, in: [title, title + " 2"]).count == (isFound ? 2 : 0))
        #expect(foundTitles("#title:\(word)", in: [title, title + " 2"]).count == (isFound ? 2 : 0))
        #expect(foundTitles("-\(word)", in: [title]).count == (isFound ? 0 : 1))
    }

    /// Where the comparison of names changes, that of words changes with it.
    @Test(arguments: [("计划", "計畫"), ("什么", "甚麼"), ("银发", "銀髮"), ("着作", "著作"), ("原神", "崩壞")])
    func SEARCH_5_1_findsAWholeTitleWhereItIsTheSameName(word: String, title: String) {
        #expect(foundTitles(word, in: [title]).isEmpty == !TagList.isSameName(word, title))
        #expect(foundTitles(title, in: [title]) == [title])
    }

    // MARK: - Conditions on the text of one field

    @Test(arguments: [
        ("filename", ["京都.jpg"]),
        ("title", ["title.jpg"]),
        ("caption", ["description.jpg"]),
        ("source", ["source.jpg"]),
        ("tag", ["tag.jpg", "category.jpg"]),
        ("folder", ["旅行/京都/folder.jpg"]),
        ("camera", ["camera.jpg"]),
    ])
    func SEARCH_7_1_looksInOneField(name: String, paths: [String]) {
        #expect(found("#\(name):京都", in: Self.places) == paths)
        #expect(found("#\(name.uppercased()):京都", in: Self.places) == paths)
    }

    @Test func SEARCH_7_1_takesEverythingAfterTheFirstColonAsTheText() {
        let items = [
            item("a.jpg", record: .holding(source: "https://example.com/a-b?id=1")),
            item("b.jpg", record: .holding(source: "https://example.com/2")),
            item("c.jpg", record: .holding(source: "http://example.com/a-b?id=1")),
        ]

        #expect(found("#source:https://example.com/a-b?id=1", in: items) == ["a.jpg"])
        #expect(found("#source:https://example.com/", in: items) == ["a.jpg", "b.jpg"])
    }

    @Test(arguments: ["#folder:京都", "#folder:旅行/京都", "#tag:原神", "#tag:\"角色|原神\""])
    func SEARCH_7_1_looksInTheWholePathOfAFolderAndOfATag(expression: String) {
        let items = [item("旅行/京都/夜/a.jpg", record: .holding(["角色|原神|胡桃"])), item("旅行/b.jpg")]

        #expect(found(expression, in: items) == ["旅行/京都/夜/a.jpg"])
    }
}
