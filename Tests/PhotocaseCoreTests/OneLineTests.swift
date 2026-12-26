import Testing

@testable import PhotocaseCore

@Suite struct OneLineTests {
    /// Anybody can have given a photo its name. The user agrees to what such a line says.
    @Test func aNameCannotHideWhatALineSays() {
        let name = "旅行/a\u{1B}[2K\r\u{202E}gnp\n-\u{2028}b.png\u{7}"
        #expect(name.inOneLine == "旅行/a [2K gnp - b.png")
        #expect("👨‍👩‍👧 e\u{301}".inOneLine == "👨‍👩‍👧 e\u{301}")
        let mistake = PlanMistake(item: 0, path: name, field: "path", explanation: "沒有")
        #expect(PlanError(mistakes: [mistake]).localizedDescription.components(separatedBy: "\n").count == 2)
    }
}
