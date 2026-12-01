import Testing

@testable import PhotocaseCore

@Suite struct VersionTests {
    @Test func versionIsThreeNumbers() {
        let parts = Photocase.version.split(separator: ".", omittingEmptySubsequences: false)
        #expect(parts.count == 3)
        #expect(parts.allSatisfy { Int($0) != nil })
    }
}
