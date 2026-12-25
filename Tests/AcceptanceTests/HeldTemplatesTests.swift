import Foundation
import PhotocaseAppModel
import Testing

/// Templates of a library that does not answer.
extension HeldLibraryTests {
    @Test func TEMPLATES_1_1_waitsForNoOtherLibrary() async throws {
        let other = try TestFolder(named: "乙")
        try other.makeLibrary()
        try other.library(as: nil).saveAsTemplate(named: "工作")
        try await app.add(other)
        let held = await HeldFile(other.url.appendingPathComponent("_photocase/templates/工作.json"))
        defer { held.letGo() }

        try folder.image("a.png")
        app.model.choose(folder.url)

        #expect(try await app.wait(seconds: 5) { app.model.question != nil })
        #expect(app.model.templates.prefix(2).map(\.title) == ["生活照片", "插畫與動漫收藏"])
        app.model.answer(agree: true)
        #expect(try await app.wait(seconds: 5) { app.photos == ["a.png"] })
        held.letGo()
        await app.model.finishWork()
        #expect(app.model.templates.last?.title == "工作" && app.model.templates.last?.detail == "乙")
    }
}
