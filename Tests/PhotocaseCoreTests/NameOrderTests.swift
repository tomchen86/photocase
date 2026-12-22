import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct NameOrderTests {
    /// A string as the system's own frameworks store it.
    func stored(_ text: String) -> String {
        NSString(characters: Array(text.utf16), length: text.utf16.count) as String
    }

    @Test(arguments: [
        ["旅行", "旅行記"], ["が", "が一"], ["か\u{3099}", "が一"], ["が", "か\u{3099}一"], ["é.jpg", "é.jpg.jpg"],
        ["B", "a", "é", "が", "旅", "👍"],
    ])
    func ordersNamesHoweverTheyAreStored(names: [String]) {
        for first in [names, names.map(stored)] {
            for second in [names, names.map(stored)] {
                let mixed = zip(first, second).enumerated().map { $0.offset % 2 == 0 ? $0.element.0 : $0.element.1 }
                #expect(mixed.inOrder == names)
                #expect(Array(mixed.reversed()).inOrder == names)
            }
        }
    }
}
