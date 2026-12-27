import Testing

@testable import PhotocaseCore

@Suite struct JSONTests {
    @Test(arguments: [
        #"{"a": 1, "b": [true, false, null], "c": {"d": "e"}}"#,
        #"{"number": -12.5e+3, "zero": 0, "fraction": 1.0}"#,
        #"{"escaped": "line\nbreak \"quoted\" back\\slash é 😀 \/"}"#,
        #"[]"#,
        #""text""#,
    ])
    func parsesWhatItWrites(text: String) throws {
        let value = try JSONValue.parse(text)
        #expect(try JSONValue.parse(value.text) == value)
    }

    @Test(arguments: [
        #"{"a": 1,}"#,
        #"{"a" 1}"#,
        #"[1, 2"#,
        #"{"a": 01}"#,
        #"{"a": .5}"#,
        #"{"a": "\x"}"#,
        #"{"a": tru}"#,
        #"{} {}"#,
        "{\"a\": \"tab\there\"}",
        "",
    ])
    func refusesWhatIsNotJSON(text: String) {
        #expect(throws: JSONSyntaxError.self) {
            try JSONValue.parse(text)
        }
    }

    /// Another program can write the fields in its own order, at any depth. The order of a list counts, and so does a field
    /// that only one of the two has.
    @Test(arguments: [
        (#"{"a": 1, "b": {"c": [{"d": 1, "e": null}], "f": ""}}"#, true),
        (#"{"b": {"f": "", "c": [{"e": null, "d": 1}]}, "a": 1}"#, true),
        (#"{"b": {"f": "", "c": [{"e": null, "d": 2}]}, "a": 1}"#, false),
        (#"{"b": {"f": "", "c": [{"d": 1}]}, "a": 1}"#, false),
        (#"{"b": {"f": "", "c": [{"d": 1, "g": null}]}, "a": 1}"#, false),
        (#"{"b": {"f": "", "c": [{"e": null, "d": 1}]}, "g": 1}"#, false),
        (#"{"b": {"f": "", "c": [{"e": null, "d": 1}, 1]}, "a": 1}"#, false),
    ])
    func comparesObjectsInAnyOrder(text: String, isSame: Bool) throws {
        let value = try JSONValue.parse(#"{"a": 1, "b": {"c": [{"d": 1, "e": null}], "f": ""}}"#)
        #expect(try (JSONValue.parse(text) == value) == isSame)
        #expect(try (value == JSONValue.parse(text)) == isSame)
    }

    @Test(arguments: [(#""\u0041\u7d1a""#, "A級"), (#""\ud83d\uDE00""#, "😀")])
    func readsEscapedCharacters(text: String, expected: String) throws {
        #expect(try JSONValue.parse(text) == .string(expected))
    }

    @Test(arguments: [#""\ud83d""#, #""\ud83dx""#, #""\ud83d\u0041""#, #""\ude00""#, #""\u12""#])
    func refusesHalfACharacter(text: String) {
        #expect(throws: JSONSyntaxError.self) {
            try JSONValue.parse(text)
        }
    }

    /// 2026-12-20T09:00:00Z, with 120 milliseconds where the text says so.
    @Test(arguments: [
        ("2026-12-20T09:00:00Z", 0), ("2026-12-20T09:00:00.12Z", 120), ("2026-12-20T09:00:00.1201Z", 120),
        ("2026-12-20T17:00:00+08:00", 0), ("2026-12-20T04:30:00.120-0430", 120),
    ])
    func readsATimeInEachForm(text: String, milliseconds: Int) throws {
        let time = try JSONValue.string(text).date()
        #expect(Int((time.timeIntervalSince1970 * 1000).rounded()) == 1_797_757_200_000 + milliseconds)
    }

    @Test(arguments: [
        "", "2026-12-20", "2026-12-20T09:00:00", "2026-12-20 09:00:00Z", "2026-12-20T09:00:00.Z",
        "2026-12-20T09:00:00Z ",
        "2026-12-20T09:00:00z", "2026-12-20T9:00:00Z", "2026-12-20T09:00:00+8:00", "2026-12-20T09:00:00+08",
        "2026-12-20T09:00:00+08:0", "2026-12-20T09:00:00.12", "20261220T090000Z", "2026-12-２0T09:00:00Z",
        "2026-12-20T09:00:00\u{301}Z", "2026-13-20T09:00:00Z",
    ])
    func refusesWhatIsNoTime(text: String) {
        #expect(throws: (any Error).self) { try JSONValue.string(text).date() }
    }

    @Test func keepsTheOrderOfKeysAndTheTextOfNumbers() throws {
        let value = try JSONValue.parse(#"{"z": 1.50, "a": 2, "m": 3e2}"#)
        guard case .object(let object) = value else {
            Issue.record("not an object")
            return
        }
        #expect(object.keys == ["z", "a", "m"])
        #expect(object["z"] == .number("1.50"))
        #expect(value.text.contains("3e2"))
    }

    @Test func keepsTheLastOfAKeyWrittenTwice() throws {
        let value = try JSONValue.parse(#"{"a": 1, "b": 2, "a": 3}"#)
        guard case .object(let object) = value else {
            Issue.record("not an object")
            return
        }
        #expect(object.keys == ["a", "b"])
        #expect(object["a"] == .number("3"))
    }

    /// Objects with many keys are read in another way.
    @Test func keepsTheLastOfAKeyWrittenTwiceAmongMany() throws {
        let keys = (0..<100).map { "\"\($0)\": \($0)" }.joined(separator: ", ")
        guard case .object(let object) = try JSONValue.parse(#"{"a": 1, \#(keys), "a": 3, "7": 0}"#) else {
            Issue.record("not an object")
            return
        }
        #expect(object.keys == ["a"] + (0..<100).map(String.init))
        #expect(object["a"] == .number("3") && object["7"] == .number("0") && object["8"] == .number("8"))
    }
}
