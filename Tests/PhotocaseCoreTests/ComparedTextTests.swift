import Testing

@testable import PhotocaseCore

@Suite struct ComparedTextTests {
    /// Characters that are one or two scalars, in the order that shows most: some are one character with the scalar that
    /// follows, and some only look so.
    static let characters = [
        "e", "\u{E9}", "e\u{301}", "\u{1EC7}", "e\u{302}\u{323}", "ハ", "バ", "ﾊﾞ", "ﾊ", "゛", "が", "か\u{3099}", "髮", "发",
        "銀", "ガ", "👩",
        "👩‍💻", "❤", "❤️", "🇹", "🇹🇼", "가", "\u{1100}\u{1161}", "\r\n", "\n", "İ", "葛\u{E0100}", "𠮷",
    ]

    /// What a text is found in is written down once more here, slowly: any characters that follow each other and are the
    /// same name.
    @Test func findsATextExactlyWhereItIsTheSameNameAsSomeCharacters() {
        let texts =
            Self.characters
            + Self.characters.flatMap { one in Self.characters.map { one + $0 } }
            + zip(Self.characters, Self.characters.reversed()).map { "海\($0)邊\($1)" }
        for word in stride(from: 0, to: texts.count, by: 4).map({ texts[$0] }) {
            let compared = ComparedText(word)
            for text in texts {
                let characters = Array(text)
                let isFound = characters.indices.contains { start in
                    (start..<characters.count).contains { end in
                        TagList.isSameName(String(characters[start...end]), word)
                    }
                }
                #expect(compared.isIn(ComparedText(text)) == isFound, "\(word) in \(text)")
                let begins = characters.indices.contains { TagList.isSameName(String(characters[0...$0]), word) }
                #expect(compared.begins(ComparedText(text)) == begins, "\(word) at the start of \(text)")
                #expect(ComparedText.areSame(word, text) == TagList.isSameName(word, text), "\(word) and \(text)")
            }
        }
    }
}
